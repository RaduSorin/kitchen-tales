import { createPublicKey, verify, type JsonWebKey } from 'node:crypto'

// Checks a Cognito ID token without extra packages: RS256 signature against the user pool's
// public keys (fetched once per container), issuer, audience, token use and expiry.

type Jwk = JsonWebKey & { kid: string }
let keys: Promise<Jwk[]> | undefined

const decode = (part: string) => JSON.parse(Buffer.from(part, 'base64url').toString('utf8')) as Record<string, unknown>

export class Unauthorized extends Error {}

/** Returns the person's `sub` when the token is a valid, unexpired ID token of this user pool. */
export async function verifyIdToken(token: string, region: string, userPoolId: string, clientId: string): Promise<string> {
  const parts = token.split('.')
  if (parts.length !== 3) throw new Unauthorized('token')
  const header = decode(parts[0])
  const claims = decode(parts[1])
  if (header.alg !== 'RS256' || typeof header.kid !== 'string') throw new Unauthorized('alg')

  const issuer = `https://cognito-idp.${region}.amazonaws.com/${userPoolId}`
  keys ??= fetch(`${issuer}/.well-known/jwks.json`)
    .then((r) => r.json() as Promise<{ keys: Jwk[] }>)
    .then((j) => j.keys)
    .catch((err) => { keys = undefined; throw err })
  const jwk = (await keys).find((k) => k.kid === header.kid)
  if (!jwk) throw new Unauthorized('kid')

  const ok = verify('RSA-SHA256', Buffer.from(`${parts[0]}.${parts[1]}`), createPublicKey({ key: jwk, format: 'jwk' }), Buffer.from(parts[2], 'base64url'))
  if (!ok) throw new Unauthorized('signature')
  if (claims.iss !== issuer || claims.aud !== clientId || claims.token_use !== 'id') throw new Unauthorized('claims')
  if (typeof claims.exp !== 'number' || claims.exp * 1000 < Date.now()) throw new Unauthorized('expired')
  if (typeof claims.sub !== 'string') throw new Unauthorized('sub')
  return claims.sub
}
