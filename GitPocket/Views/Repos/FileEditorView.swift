import SwiftUI

struct FileEditorView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss

    let repo: Repository
    let branch: String
    let fileItem: RepoContentItem
    let onSaved: () -> Void

    @State private var contentText = ""
    @State private var originalSHA: String?
    @State private var commitMessage = ""
    @State private var isLoading = true
    @State private var isSaving = false
    @State private var showCommitSheet = false
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            Group {
                if isLoading {
                    ProgressView("读取文件内容...")
                } else if let errorText, contentText.isEmpty {
                    ContentUnavailableView("无法读取文件", systemImage: "exclamationmark.triangle", description: Text(errorText))
                } else {
                    TextEditor(text: $contentText)
                        .font(.system(.footnote, design: .monospaced))
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .padding(8)
                }
            }
            .navigationTitle(fileItem.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("提交") {
                        commitMessage = "Update \(fileItem.name) via GitPocket"
                        showCommitSheet = true
                    }
                    .disabled(isLoading || isSaving)
                }
            }
            .task {
                await loadContent()
            }
            .alert("提交更改到 \(branch)", isPresented: $showCommitSheet) {
                TextField("Commit message", text: $commitMessage)
                Button("取消", role: .cancel) {}
                Button("确认提交") {
                    Task { await saveContent() }
                }
            } message: {
                Text(fileItem.path)
            }
        }
    }

    private func loadContent() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let item = try await appState.api.fetchFileContent(
                token: appState.token,
                owner: repo.owner.login,
                repo: repo.name,
                path: fileItem.path,
                ref: branch
            )
            originalSHA = item.sha
            if let decoded = item.decodedUTF8Content {
                contentText = decoded
            } else {
                errorText = "该文件不是 UTF-8 文本或体积过大。"
            }
        } catch {
            errorText = error.localizedDescription
        }
    }

    private func saveContent() async {
        isSaving = true
        defer { isSaving = false }
        do {
            try await appState.api.updateFileContent(
                token: appState.token,
                owner: repo.owner.login,
                repo: repo.name,
                path: fileItem.path,
                content: contentText,
                sha: originalSHA,
                branch: branch,
                commitMessage: commitMessage.isEmpty ? "Update \(fileItem.name)" : commitMessage
            )
            onSaved()
            dismiss()
        } catch {
            errorText = error.localizedDescription
        }
    }
}
