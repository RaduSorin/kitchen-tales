#!/usr/bin/env python3
"""App Store signing for the TestFlight workflow, through the App Store Connect API.

Why this exists: the team's certificate name is "Apple Distribution: CATÁLIN SORIN (...)". When
Xcode exports with its cloud-managed certificate it writes the designated requirement with the
composed "Á" while the certificate holds "A" + a combining accent, so App Store Connect answers
"Invalid Signature. Code failed to satisfy specified code requirement(s)". Signing locally with
codesign's own designated requirement avoids that, and local signing needs a certificate whose
private key is on the runner. So each run:

  setup    makes a key and a CSR, creates an Apple Distribution certificate from it, creates an
           App Store profile per bundle ID, imports the identity into a temporary keychain,
           installs the profiles and writes ExportOptions.plist for manual signing.
  cleanup  revokes that certificate and deletes the profiles. Builds already uploaded stay valid.

Only the standard library and the macOS tools (openssl, security) are used.

Environment: ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_PATH (the .p8), APPLE_TEAM_ID, RUNNER_TEMP.
"""

import base64
import json
import os
import plistlib
import subprocess
import sys
import time
import urllib.error
import urllib.request
import uuid

API = "https://api.appstoreconnect.apple.com/v1"
OPENSSL = "/usr/bin/openssl"  # LibreSSL on macOS: its .p12 files import with `security`.


def b64url(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def der_to_raw(sig: bytes) -> bytes:
    """ECDSA DER (SEQUENCE of two INTEGERs) to the 64-byte r||s that JWT ES256 wants."""
    assert sig[0] == 0x30
    i = 2 if sig[1] < 0x80 else 2 + (sig[1] & 0x7F)
    out = b""
    for _ in range(2):
        assert sig[i] == 0x02
        n = sig[i + 1]
        val = sig[i + 2 : i + 2 + n].lstrip(b"\x00")
        out += val.rjust(32, b"\x00")
        i += 2 + n
    return out


def token() -> str:
    head = b64url(json.dumps({"alg": "ES256", "kid": os.environ["ASC_KEY_ID"], "typ": "JWT"}).encode())
    now = int(time.time())
    body = b64url(json.dumps({"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 1100,
                              "aud": "appstoreconnect-v1"}).encode())
    signing_input = f"{head}.{body}".encode()
    der = subprocess.run([OPENSSL, "dgst", "-sha256", "-sign", os.environ["ASC_KEY_PATH"]],
                         input=signing_input, capture_output=True, check=True).stdout
    return f"{head}.{body}.{b64url(der_to_raw(der))}"


def api(method: str, path: str, body=None):
    req = urllib.request.Request(API + path, method=method,
                                 data=json.dumps(body).encode() if body is not None else None)
    req.add_header("Authorization", "Bearer " + token())
    req.add_header("Content-Type", "application/json")
    try:
        with urllib.request.urlopen(req) as resp:
            raw = resp.read()
            return json.loads(raw) if raw else None
    except urllib.error.HTTPError as err:
        detail = err.read().decode(errors="replace")
        sys.exit(f"::error::App Store Connect {method} {path} failed ({err.code}): {detail}")


def run(*cmd, **kw):
    return subprocess.run(list(cmd), check=True, **kw)


def setup(bundle_ids: list[str]) -> None:
    tmp = os.path.join(os.environ["RUNNER_TEMP"], "signing")
    os.makedirs(tmp, exist_ok=True)
    key, csr, cer, pem, p12 = (os.path.join(tmp, n) for n in
                               ("dist.key", "dist.csr", "dist.cer", "dist.pem", "dist.p12"))

    run(OPENSSL, "req", "-new", "-newkey", "rsa:2048", "-nodes", "-keyout", key, "-out", csr,
        "-subj", "/CN=GitHub Actions/emailAddress=ci@example.invalid", capture_output=True)
    created = api("POST", "/certificates", {"data": {"type": "certificates", "attributes": {
        "certificateType": "DISTRIBUTION", "csrContent": open(csr).read()}}})
    cert_id = created["data"]["id"]
    state = {"certificate": cert_id, "profiles": []}
    state_path = os.path.join(tmp, "state.json")
    json.dump(state, open(state_path, "w"))
    print(f"Created distribution certificate {cert_id}")

    open(cer, "wb").write(base64.b64decode(created["data"]["attributes"]["certificateContent"]))
    run(OPENSSL, "x509", "-inform", "der", "-in", cer, "-out", pem)
    p12_pass = uuid.uuid4().hex
    run(OPENSSL, "pkcs12", "-export", "-inkey", key, "-in", pem, "-out", p12,
        "-passout", "pass:" + p12_pass)
    sha1 = subprocess.run([OPENSSL, "x509", "-in", pem, "-noout", "-fingerprint", "-sha1"],
                          capture_output=True, text=True, check=True).stdout
    sha1 = sha1.strip().split("=", 1)[1].replace(":", "")

    keychain = os.path.join(tmp, "signing.keychain-db")
    kc_pass = uuid.uuid4().hex
    run("security", "create-keychain", "-p", kc_pass, keychain)
    run("security", "set-keychain-settings", "-lut", "7200", keychain)
    run("security", "unlock-keychain", "-p", kc_pass, keychain)
    run("security", "import", p12, "-k", keychain, "-P", p12_pass, "-f", "pkcs12",
        "-T", "/usr/bin/codesign", "-T", "/usr/bin/security")
    run("security", "set-key-partition-list", "-S", "apple-tool:,apple:,codesign:", "-s",
        "-k", kc_pass, keychain, capture_output=True)
    current = subprocess.run(["security", "list-keychains", "-d", "user"], capture_output=True,
                             text=True, check=True).stdout.split()
    run("security", "list-keychains", "-d", "user", "-s", keychain,
        *[k.strip('"') for k in current])

    home = os.path.expanduser("~")
    profile_dirs = [os.path.join(home, "Library/MobileDevice/Provisioning Profiles"),
                    os.path.join(home, "Library/Developer/Xcode/UserData/Provisioning Profiles")]
    for d in profile_dirs:
        os.makedirs(d, exist_ok=True)

    run_no = os.environ.get("GITHUB_RUN_NUMBER", "local")
    mapping = {}
    for bid in bundle_ids:
        found = api("GET", f"/bundleIds?filter[identifier]={bid}&limit=200")
        match = [b for b in found["data"] if b["attributes"]["identifier"] == bid]
        if not match:
            sys.exit(f"::error::App ID {bid} is not registered (developer.apple.com › Identifiers).")
        prof = api("POST", "/profiles", {"data": {
            "type": "profiles",
            "attributes": {"name": f"CI {bid} {run_no}", "profileType": "IOS_APP_STORE"},
            "relationships": {
                "bundleId": {"data": {"type": "bundleIds", "id": match[0]["id"]}},
                "certificates": {"data": [{"type": "certificates", "id": cert_id}]}}}})
        attrs = prof["data"]["attributes"]
        state["profiles"].append(prof["data"]["id"])
        json.dump(state, open(state_path, "w"))
        content = base64.b64decode(attrs["profileContent"])
        for d in profile_dirs:
            open(os.path.join(d, attrs["uuid"] + ".mobileprovision"), "wb").write(content)
        mapping[bid] = attrs["uuid"]
        print(f"Profile for {bid}: {attrs['uuid']}")

    options = {
        "method": "app-store-connect",
        "destination": "export",
        "signingStyle": "manual",
        "signingCertificate": sha1,
        "teamID": os.environ["APPLE_TEAM_ID"],
        "provisioningProfiles": mapping,
        "uploadSymbols": True,
        "manageAppVersionAndBuildNumber": False,
    }
    if os.environ.get("TESTFLIGHT_INTERNAL_ONLY") == "1":
        options["testFlightInternalTestingOnly"] = True
    with open(os.path.join(tmp, "ExportOptions.plist"), "wb") as fh:
        plistlib.dump(options, fh)

    with open(os.environ["GITHUB_ENV"], "a") as env:
        env.write(f"SIGN_IDENTITY={sha1}\nSIGN_KEYCHAIN={keychain}\n"
                  f"EXPORT_OPTIONS={os.path.join(tmp, 'ExportOptions.plist')}\n")
        # Each profile's UUID, for archiving with manual signing (PROFILE_APP_KITCHENTALES_IOS…).
        for bid, profile_uuid in mapping.items():
            env.write(f"PROFILE_{bid.replace('.', '_').upper()}={profile_uuid}\n")


def cleanup() -> None:
    state_path = os.path.join(os.environ["RUNNER_TEMP"], "signing", "state.json")
    if not os.path.exists(state_path):
        return
    state = json.load(open(state_path))
    for pid in state.get("profiles", []):
        api("DELETE", f"/profiles/{pid}")
    if state.get("certificate"):
        api("DELETE", f"/certificates/{state['certificate']}")
        print(f"Revoked distribution certificate {state['certificate']}")


if __name__ == "__main__":
    if sys.argv[1:2] == ["setup"]:
        setup(sys.argv[2:])
    elif sys.argv[1:2] == ["cleanup"]:
        cleanup()
    else:
        sys.exit("usage: appstore_signing.py setup <bundle id>... | cleanup")
