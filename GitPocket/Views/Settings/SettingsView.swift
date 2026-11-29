import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var appState: AppState
    @State private var tokenInput = ""
    @State private var isSaving = false

    var body: some View {
        NavigationStack {
            Form {
                if let user = appState.currentUser {
                    Section("当前账号") {
                        HStack(spacing: 12) {
                            AsyncImage(url: URL(string: user.avatarUrl ?? "")) { image in
                                image.resizable().scaledToFill()
                            } placeholder: {
                                Image(systemName: "person.crop.circle.fill")
                                    .resizable()
                                    .foregroundStyle(.secondary)
                            }
                            .frame(width: 48, height: 48)
                            .clipShape(Circle())

                            VStack(alignment: .leading, spacing: 3) {
                                Text(user.name ?? user.login)
                                    .font(.headline)
                                Text("@\(user.login)")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 4)

                        Button("退出登录", role: .destructive) {
                            appState.signOut()
                            tokenInput = ""
                        }
                    }
                }

                Section {
                    SecureField("粘贴 GitHub Personal Access Token (ghp_...)", text: $tokenInput)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    Button {
                        Task {
                            isSaving = true
                            await appState.saveToken(tokenInput)
                            isSaving = false
                        }
                    } label: {
                        HStack {
                            Text(isSaving ? "验证并同步中..." : "保存 Token 并登录")
                            Spacer()
                            if isSaving {
                                ProgressView()
                            }
                        }
                    }
                    .disabled(tokenInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSaving)
                } header: {
                    Text("GitHub 认证")
                } footer: {
                    Text("Token 仅加密保存在本机 iOS Keychain 中。建议在 GitHub Settings → Developer settings → Personal access tokens (classic) 生成，并勾选 repo、codespace、workflow 权限。")
                }

                if let err = appState.errorMessage {
                    Section("最近错误") {
                        Text(err)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }

                Section("快捷链接") {
                    if let url = URL(string: "https://github.com/settings/tokens/new?scopes=repo,codespace,workflow&description=GitPocket-iOS") {
                        Link(destination: url) {
                            Label("在浏览器中一键生成 Token", systemImage: "safari")
                        }
                    }
                }
            }
            .navigationTitle("设置")
            .onAppear {
                if tokenInput.isEmpty && !appState.token.isEmpty {
                    tokenInput = appState.token
                }
            }
        }
    }
}
