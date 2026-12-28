import SwiftUI

struct AuthView: View {
    @Environment(AuthSession.self) private var authSession
    @State private var isRegistering = false
    @State private var email = ""
    @State private var password = ""
    @State private var showingResetPassword = false
    @State private var showingResetResult = false
    @State private var resetMessage: String?

    var body: some View {
        ZStack {
            Palette.background
                .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 24) {
                    Spacer(minLength: 44)

                    VStack(spacing: 12) {
                        LexiNoteMark(size: 82)

                        Text("詞記 LexiNote")
                            .font(.largeTitle.weight(.semibold))
                            .foregroundStyle(Palette.textPrimary)

                        Text(isRegistering ? "建立帳號，開始保存你的學習進度" : "登入後同步你的學習旅程")
                            .font(.subheadline)
                            .foregroundStyle(Palette.textSecondary)
                            .multilineTextAlignment(.center)
                    }

                    VStack(spacing: 14) {
                        TextField("電子郵件", text: $email)
                            .textContentType(.emailAddress)
                            .keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .padding(14)
                            .background(Palette.surface, in: RoundedRectangle(cornerRadius: 14))
                            .overlay {
                                RoundedRectangle(cornerRadius: 14)
                                    .stroke(Palette.hairline, lineWidth: 1)
                            }

                        SecureField("密碼（至少 6 個字元）", text: $password)
                            .textContentType(isRegistering ? .newPassword : .password)
                            .padding(14)
                            .background(Palette.surface, in: RoundedRectangle(cornerRadius: 14))
                            .overlay {
                                RoundedRectangle(cornerRadius: 14)
                                    .stroke(Palette.hairline, lineWidth: 1)
                            }

                        if let errorMessage = authSession.errorMessage {
                            Text(errorMessage)
                                .font(.footnote)
                                .foregroundStyle(.red)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        if let resetMessage {
                            Text(resetMessage)
                                .font(.footnote)
                                .foregroundStyle(Palette.mint)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        Button {
                            Task {
                                if isRegistering {
                                    await authSession.createAccount(email: normalizedEmail, password: password)
                                } else {
                                    await authSession.signIn(email: normalizedEmail, password: password)
                                }
                            }
                        } label: {
                            HStack {
                                if authSession.isLoading {
                                    ProgressView()
                                        .tint(.white)
                                }
                                Text(isRegistering ? "建立帳號" : "登入")
                            }
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(!canSubmit || authSession.isLoading)

                        if !isRegistering {
                            Button("忘記密碼？") {
                                resetMessage = nil
                                showingResetPassword = true
                            }
                            .font(.subheadline)
                            .foregroundStyle(Palette.primary)
                        }
                    }

                    HStack(spacing: 12) {
                        Rectangle()
                            .fill(Palette.hairline)
                            .frame(height: 1)

                        Text("或")
                            .font(.caption)
                            .foregroundStyle(Palette.textSecondary)

                        Rectangle()
                            .fill(Palette.hairline)
                            .frame(height: 1)
                    }

                    Button {
                        Task {
                            await authSession.signInWithGoogle()
                        }
                    } label: {
                        HStack(spacing: 10) {
                            Image("GoogleMark")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 22, height: 22)
                            Text("使用 Google 登入")
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(Palette.textPrimary)
                    .disabled(authSession.isLoading)

                    Button(isRegistering ? "已經有帳號？登入" : "還沒有帳號？建立帳號") {
                        authSession.errorMessage = nil
                        withAnimation(.easeInOut(duration: 0.2)) {
                            isRegistering.toggle()
                        }
                    }
                    .font(.subheadline)
                    .foregroundStyle(Palette.primary)

                    Spacer(minLength: 32)
                }
                .padding(.horizontal, 24)
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
            }
        }
        .alert("重設密碼", isPresented: $showingResetPassword) {
            TextField("電子郵件", text: $email)
                .textInputAutocapitalization(.never)
                .keyboardType(.emailAddress)
            Button("寄送") {
                Task {
                    await authSession.sendPasswordReset(email: normalizedEmail)
                    resetMessage = authSession.errorMessage
                        ?? "重設密碼的郵件已交由 Firebase 寄出，請查看信箱與垃圾郵件。"
                    showingResetPassword = false
                    showingResetResult = true
                }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("輸入註冊時使用的電子郵件。")
        }
        .alert("重設密碼結果", isPresented: $showingResetResult) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text(resetMessage ?? "請稍後再試。")
        }
    }

    private var normalizedEmail: String {
        email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private var canSubmit: Bool {
        normalizedEmail.contains("@") && password.count >= 6
    }
}
