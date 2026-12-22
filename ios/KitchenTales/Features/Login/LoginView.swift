import SwiftUI

/// The way in, laid out like a magazine's cover: the app's icon, its name in the big serif, one
/// line under it, a rule, and the form straight on the paper. The same page walks through the
/// first sign-in with an invitation's temporary password and through "Ai uitat parola?".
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
    @FocusState private var focus: Field?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                LoginMasthead(compact: mode != .signIn, greeting: greeting)
                form
            }
            .padding(.horizontal, 24)
            .padding(.top, 40)
            .padding(.bottom, 24)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .ktBackground()
        .animation(.spring(duration: 0.4, bounce: 0.15), value: mode)
    }

    private var greeting: String? {
        switch mode {
        case .newPassword: "Bun venit"
        default: nil
        }
    }

    // MARK: Forms

    private var form: some View {
        VStack(spacing: 12) {
            switch mode {
            case .signIn: signInForm
            case .newPassword(let session, let username): newPasswordForm(session: session, username: username)
            case .forgot: forgotForm
            case .confirmCode: codeForm
            }
            if let error {
                Text(error).font(.ktFootnote).foregroundStyle(Theme.danger).multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity).transition(.opacity)
            }
        }
    }

    private var signInForm: some View {
        VStack(spacing: 12) {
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
                .font(.ktBodyEmphasis).foregroundStyle(Theme.accent)
                .frame(minHeight: 44)
            if let notice {
                Text(notice).font(.ktFootnote).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
            }
            Text("Doar cu invitație. Cere-i lui Sorin un cont.")
                .font(.ktFootnote).foregroundStyle(Theme.muted)
                .padding(.top, 2)
        }
    }

    private func newPasswordForm(session: String, username: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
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
                .font(.ktFootnote).foregroundStyle(Theme.muted).frame(maxWidth: .infinity)
        }
        .foregroundStyle(Theme.text)
    }

    private var forgotForm: some View {
        VStack(alignment: .leading, spacing: 12) {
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
                .font(.ktBodyEmphasis).foregroundStyle(Theme.accent).frame(maxWidth: .infinity)
                .padding(.top, 4)
        }
        .foregroundStyle(Theme.text)
    }

    private var codeForm: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Verifică e-mailul").font(.ktTitle)
            Text("Am trimis un cod la \(email.isEmpty ? "adresa ta" : email). Scrie-l aici.")
                .font(.ktCallout).foregroundStyle(Theme.muted)
            CodeField(code: $code)
                .focused($focus, equals: .code)
            LoginField(placeholder: "Parolă nouă", text: $newPassword, kind: .newPassword)
                .focused($focus, equals: .newPassword)
                .submitLabel(.go)
                .onSubmit { Task { await confirmCode() } }
            Button { Task { await confirmCode() } } label: { label("Schimbă parola") }
                .buttonStyle(.ktPrimaryWide)
                .disabled(busy || code.count != 6 || newPassword.count < 8)
            Button("Trimite din nou codul") { Task { await sendCode() } }
                .font(.ktBodyEmphasis).foregroundStyle(Theme.accent).frame(maxWidth: .infinity)
                .padding(.top, 4)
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
        mode = next
    }

    private func run(_ work: () async throws -> Void) async {
        guard !busy else { return }
        busy = true
        error = nil
        defer { busy = false }
        do {
            try await work()
        } catch {
            Haptics.warning()
            self.error = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    private func signIn() async {
        await run {
            switch try await auth.signIn(email: email, password: password) {
            case .done:
                Haptics.success()
            case .newPasswordRequired(let session, let username):
                newPassword = ""
                mode = .newPassword(session: session, username: username)
                focus = .newPassword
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
            mode = .confirmCode
            focus = .code
        }
    }

    private func confirmCode() async {
        await run {
            try await auth.confirmForgotPassword(email: email, code: code, newPassword: newPassword)
            Haptics.success()
            password = ""
            mode = .signIn
            notice = "Parola a fost schimbată. Intră cu parola nouă."
            focus = .password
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

/// The top of the page: the icon, the app's name (or a greeting), a line about it and a rule.
private struct LoginMasthead: View {
    /// In the middle of a form only the small icon and the greeting stay.
    var compact: Bool
    var greeting: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Image("LoginIcon")
                .resizable()
                .frame(width: side, height: side)
                .clipShape(RoundedRectangle(cornerRadius: side * 0.23, style: .continuous))
                .shadow(color: .black.opacity(0.18), radius: 10, y: 5)
                .accessibilityHidden(true)
            if let title {
                Text(title)
                    .font(.system(.largeTitle, design: .serif, weight: .bold))
                    .foregroundStyle(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
            }
            if !compact {
                Text("Rețete și povești pentru acasă")
                    .font(.system(.title3, design: .serif).italic())
                    .foregroundStyle(Theme.muted)
            }
            PageRule()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var side: CGFloat { compact ? 56 : 84 }

    private var title: String? {
        if let greeting { return greeting }
        return compact ? nil : "Bucătăria\ncu povești"
    }
}

/// A text box with the right keyboard and iCloud Keychain autofill.
struct LoginField: View {
    enum Kind { case email, password, newPassword }
    let placeholder: String
    @Binding var text: String
    let kind: Kind
    @State private var reveal = false

    var body: some View {
        HStack(spacing: 10) {
            Group {
                switch kind {
                case .email:
                    TextField("", text: $text, prompt: prompt)
                        .textContentType(.username)
                        .keyboardType(.emailAddress)
                case .password, .newPassword:
                    if reveal {
                        TextField("", text: $text, prompt: prompt)
                    } else {
                        SecureField("", text: $text, prompt: prompt)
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
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(reveal ? "Ascunde parola" : "Arată parola")
            }
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 52)
        .fieldBox()
    }

    private var prompt: Text { Text(placeholder).foregroundStyle(Theme.muted) }
}

/// Six boxes for the e-mailed code; iOS offers the code from Mail above the keyboard.
struct CodeField: View {
    @Binding var code: String

    var body: some View {
        ZStack {
            TextField("", text: $code)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .foregroundStyle(.clear)
                .tint(.clear)
                .onChange(of: code) { _, next in
                    let digits = String(next.filter(\.isNumber).prefix(6))
                    if digits != next { code = digits }
                }
                .accessibilityLabel("Cod din e-mail")
            HStack(spacing: 8) {
                ForEach(0..<6, id: \.self) { i in
                    box(i)
                }
            }
            .allowsHitTesting(false)
        }
    }

    private func box(_ i: Int) -> some View {
        let chars = Array(code)
        let digit: String = i < chars.count ? String(chars[i]) : ""
        let edge: Color
        if i < chars.count { edge = Theme.accent } else if i == chars.count { edge = Theme.accent.opacity(0.5) } else { edge = Theme.border }
        return Text(digit)
            .font(.system(.title2, weight: .semibold))
            .foregroundStyle(Theme.text)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.surface))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(edge))
    }
}
