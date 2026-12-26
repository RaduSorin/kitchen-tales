import SwiftUI

struct LoginView: View {
    enum Mode: Equatable {
        case signIn
        case newPassword(session: String, username: String)
        case forgot
        case confirmCode
    }

    enum Field: Hashable { case email, password, newPassword, code }

    @Environment(AuthModel.self) private var auth
    @State private var mode: Mode = LoginView.initialMode
    @State private var email = ""
    @State private var password = ""
    @State private var newPassword = ""
    @State private var code = ""
    @State private var error: String?
    @State private var notice: String?
    @State private var busy = false
    /// Which way the forms are walked, so one leaves the way it came.
    @State private var forward = true
    /// Each refusal adds one and the card shakes its head.
    @State private var refusals = 0
    @FocusState private var focus: Field?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(spacing: FamilyLayout.section) {
                    if mode == .signIn {
                        brand.transition(.scale(scale: 0.9).combined(with: .opacity))
                    }
                    form
                }
                .frame(maxWidth: 480)
                .padding(FamilyLayout.gutter)
                .frame(maxWidth: .infinity)
            }
            .defaultScrollAnchor(.center, for: .alignment)
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: error) {
                if error != nil { reader.scrollTo("login-error", anchor: .bottom) }
            }
        }
        .background { FamilyPaper(palette: .kitchen).ignoresSafeArea() }
        .tint(Theme.accent)
        .keyboardDoneButton()
    }

    private var brand: some View {
        VStack(spacing: 8) {
            Image("LoginIcon")
                .resizable()
                .frame(width: 104, height: 104)
                .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.sheet, style: .continuous))
                .softShadow()
                .accessibilityHidden(true)
            Text("Bucătăria cu povești")
                .font(.ktLargeTitle).foregroundStyle(Theme.text)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
        }
    }

    private var form: some View {
        VStack(spacing: 16) {
            Group {
                switch mode {
                case .signIn: signInForm
                case .newPassword(let session, let username): newPasswordForm(session: session, username: username)
                case .forgot: forgotForm
                case .confirmCode: codeForm
                }
            }
            .transition(reduceMotion ? .opacity : .push(from: forward ? .trailing : .leading))
            if let error {
                Text(error).font(.ktFootnote).foregroundStyle(Theme.danger)
                    .frame(maxWidth: .infinity, alignment: .leading).transition(.opacity)
                    .id("login-error")
            }
        }
        .padding(FamilyLayout.gutter)
        .background(Theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.sheet, style: .continuous))
        .softShadow()
        .phaseAnimator([CGFloat(0), -10, 8, -5, 3, 0], trigger: reduceMotion ? 0 : refusals) { card, x in
            card.offset(x: x)
        } animation: { _ in .easeInOut(duration: 0.07) }
    }

    private var signInForm: some View {
        VStack(spacing: 16) {
            LoginField(placeholder: "E-mail", text: $email, kind: .email)
                .focused($focus, equals: .email)
                .submitLabel(.next)
                .onSubmit { focus = .password }
            LoginField(placeholder: "Parolă", text: $password, kind: .password)
                .focused($focus, equals: .password)
                .submitLabel(.go)
                .onSubmit { Task { await signIn() } }
            Button { Task { await signIn() } } label: { label("Intră în cont") }
                .buttonStyle(.ktPrimaryWide)
                .disabled(busy || email.isEmpty || password.isEmpty)
                .padding(.top, 4)
            Button("Ai uitat parola?") { switchTo(.forgot) }
                .disabled(busy)
                .font(.ktBodyEmphasis).foregroundStyle(Theme.accent)
                .frame(minHeight: FamilyLayout.target)
            if let notice {
                Text(notice).font(.ktFootnote).foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Text("Acces pe bază de invitație. Cere o invitație de la administratorul familiei.")
                .font(.ktFootnote).foregroundStyle(Theme.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 4)
        }
    }

    private func newPasswordForm(session: String, username: String) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Alege o parolă").font(.ktTitle)
            Text("Ai intrat cu parola din invitație. Alege una a ta, pe care o vei folosi de acum.")
                .font(.ktCallout).foregroundStyle(Theme.muted)
            LoginField(placeholder: "Parolă nouă", text: $newPassword, kind: .newPassword)
                .focused($focus, equals: .newPassword)
                .submitLabel(.go)
                .onSubmit { Task { await completeNewPassword(session: session, username: username) } }
            Button { Task { await completeNewPassword(session: session, username: username) } } label: { label("Salvează și intră") }
                .buttonStyle(.ktPrimaryWide)
                .disabled(busy || newPassword.count < 8)
            Text("Cel puțin 8 caractere, cu literă mare, literă mică, cifră și simbol.")
                .font(.ktFootnote).foregroundStyle(Theme.muted)
        }
        .foregroundStyle(Theme.text)
    }

    private var forgotForm: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Ai uitat parola?").font(.ktTitle)
            Text("Îți trimitem un cod pe e-mail ca să alegi o parolă nouă.")
                .font(.ktCallout).foregroundStyle(Theme.muted)
            LoginField(placeholder: "E-mail", text: $email, kind: .email)
                .focused($focus, equals: .email)
                .submitLabel(.send)
                .onSubmit { Task { await sendCode() } }
            Button { Task { await sendCode() } } label: { label("Trimite codul") }
                .buttonStyle(.ktPrimaryWide)
                .disabled(busy || email.isEmpty)
            Button("Înapoi la intrare") { switchTo(.signIn) }
                .disabled(busy)
                .font(.ktBodyEmphasis).foregroundStyle(Theme.accent).frame(maxWidth: .infinity, minHeight: FamilyLayout.target)
                .padding(.top, 4)
        }
        .foregroundStyle(Theme.text)
    }

    private var codeForm: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Verifică e-mailul").font(.ktTitle)
            Text("Am trimis un cod la \(email.isEmpty ? "adresa ta" : email). Scrie-l aici.")
                .font(.ktCallout).foregroundStyle(Theme.muted)
            CodeField(code: $code)
                .focused($focus, equals: .code)
            LoginField(placeholder: "Parolă nouă", text: $newPassword, kind: .newPassword)
                .focused($focus, equals: .newPassword)
                .submitLabel(.go)
                .onSubmit { Task { await confirmCode() } }
            Text("Cel puțin 8 caractere, cu literă mare, literă mică, cifră și simbol.")
                .font(.ktFootnote).foregroundStyle(Theme.muted)
            Button { Task { await confirmCode() } } label: { label("Schimbă parola") }
                .buttonStyle(.ktPrimaryWide)
                .disabled(busy || code.count != 6 || newPassword.count < 8)
            Button("Trimite din nou codul") { Task { await sendCode() } }
                .disabled(busy)
                .font(.ktBodyEmphasis).foregroundStyle(Theme.accent).frame(maxWidth: .infinity, minHeight: FamilyLayout.target)
                .padding(.top, 4)
            Button("Înapoi la intrare") { switchTo(.signIn) }
                .disabled(busy)
                .font(.ktBodyEmphasis).foregroundStyle(Theme.accent)
                .frame(maxWidth: .infinity, minHeight: FamilyLayout.target)
        }
        .foregroundStyle(Theme.text)
    }

    private func label(_ text: String) -> some View {
        ZStack {
            Text(text).opacity(busy ? 0 : 1)
            if busy { ProgressView().tint(Theme.onAccent) }
        }
    }

    // MARK: Actions

    private func switchTo(_ next: Mode) {
        error = nil
        notice = nil
        go(to: next, forward: next != .signIn)
    }

    /// The direction first and the form a moment later, so the form that leaves knows it too.
    private func go(to next: Mode, forward: Bool = true, field: Field? = nil) {
        self.forward = forward
        focus = nil
        Task { @MainActor in
            withAnimation(.spring(response: 0.42, dampingFraction: 0.94)) { mode = next }
            focus = field
        }
    }

    private func run(_ work: () async throws -> Void) async {
        guard !busy else { return }
        busy = true
        error = nil
        defer { busy = false }
        do {
            try await work()
        } catch {
            focus = nil
            Haptics.warning()
            refusals += 1
            withAnimation(.snappy(duration: 0.24)) {
                self.error = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
        }
    }

    private func signIn() async {
        await run {
            switch try await auth.signIn(email: email, password: password) {
            case .done:
                Haptics.success()
            case .newPasswordRequired(let session, let username):
                newPassword = ""
                go(to: .newPassword(session: session, username: username), field: .newPassword)
            }
        }
    }

    private func completeNewPassword(session: String, username: String) async {
        await run {
            try await auth.completeNewPassword(session: session, username: username, newPassword: newPassword)
            Haptics.success()
        }
    }

    private func sendCode() async {
        await run {
            try await auth.forgotPassword(email: email)
            code = ""
            newPassword = ""
            go(to: .confirmCode, field: .code)
        }
    }

    private func confirmCode() async {
        await run {
            try await auth.confirmForgotPassword(email: email, code: code, newPassword: newPassword)
            Haptics.success()
            password = ""
            notice = "Parola a fost schimbată. Intră cu parola nouă."
            go(to: .signIn, forward: false, field: .password)
        }
    }

    /// For the simulator screenshots: `-screen login-new-password` or `-screen login-code`.
    private static var initialMode: Mode {
        #if DEBUG
        switch LaunchOptions.screen {
        case "login-new-password": return .newPassword(session: "demo", username: "demo")
        case "login-code": return .confirmCode
        default: return .signIn
        }
        #else
        return .signIn
        #endif
    }
}

struct LoginField: View {
    enum Kind { case email, password, newPassword }
    let placeholder: String
    @Binding var text: String
    let kind: Kind
    @State private var reveal = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(placeholder).font(.subheadline.bold()).foregroundStyle(Theme.text)
                .accessibilityHidden(true)
            input
        }
    }

    private var input: some View {
        HStack(spacing: 8) {
            Group {
                switch kind {
                case .email:
                    TextField(placeholder, text: $text)
                        .keyboardType(.emailAddress)
                case .password, .newPassword:
                    if reveal {
                        TextField(placeholder, text: $text)
                    } else {
                        SecureField(placeholder, text: $text)
                    }
                }
            }
            .textContentType(kind == .password ? .password : kind == .newPassword ? .newPassword : .username)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .font(.ktBody)
            .foregroundStyle(Theme.text)
            if kind != .email {
                Button { reveal.toggle() } label: {
                    Image(systemName: reveal ? "eye.slash" : "eye").foregroundStyle(Theme.muted)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(reveal ? "Ascunde parola" : "Arată parola")
            }
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 52)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.surface2))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.border))
    }
}

struct CodeField: View {
    @Binding var code: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Cod din e-mail").font(.subheadline.bold()).accessibilityHidden(true)
            TextField("Cod din e-mail", text: $code)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .font(.title3.monospacedDigit())
                .foregroundStyle(Theme.text)
                .padding(.horizontal, 16)
                .frame(minHeight: 52)
                .background(Theme.surface2, in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.border))
                .onChange(of: code) { _, next in
                    let digits = String(next.filter(\.isNumber).prefix(6))
                    if digits != next { code = digits }
                }
        }
    }
}
