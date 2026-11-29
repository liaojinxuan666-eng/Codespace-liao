import SwiftUI

struct ReposView: View {
    @EnvironmentObject private var appState: AppState
    @State private var searchText = ""
    @State private var showCreateRepo = false

    private var filteredRepos: [Repository] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return appState.repositories }
        return appState.repositories.filter {
            $0.fullName.localizedCaseInsensitiveContains(query) ||
            ($0.description?.localizedCaseInsensitiveContains(query) ?? false)
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if !appState.isAuthenticated {
                    ContentUnavailableView(
                        "尚未登录 GitHub",
                        systemImage: "key.fill",
                        description: Text("请先前往「设置」填入 Personal Access Token。")
                    )
                } else if appState.isLoadingRepos && appState.repositories.isEmpty {
                    ProgressView("加载仓库中...")
                } else if filteredRepos.isEmpty {
                    ContentUnavailableView(
                        "没有找到仓库",
                        systemImage: "tray",
                        description: Text("下拉刷新或点击右上角新建仓库。")
                    )
                } else {
                    List(filteredRepos) { repo in
                        NavigationLink(value: repo) {
                            RepoRowView(repo: repo)
                        }
                    }
                    .listStyle(.plain)
                    .refreshable {
                        await appState.refreshRepositories()
                    }
                }
            }
            .navigationTitle("仓库")
            .searchable(text: $searchText, prompt: "搜索仓库名称或简介")
            .navigationDestination(for: Repository.self) { repo in
                RepoDetailView(repo: repo)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showCreateRepo = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .disabled(!appState.isAuthenticated)
                }
            }
            .sheet(isPresented: $showCreateRepo) {
                CreateRepoSheet()
            }
        }
    }
}

private struct RepoRowView: View {
    let repo: Repository

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: repo.isPrivate ? "lock.fill" : "book.closed.fill")
                    .font(.caption)
                    .foregroundStyle(repo.isPrivate ? .orange : .secondary)
                Text(repo.fullName)
                    .font(.headline)
                    .lineLimit(1)
            }

            if let desc = repo.description, !desc.isEmpty {
                Text(desc)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            HStack(spacing: 14) {
                if let lang = repo.language {
                    Label(lang, systemImage: "chevron.left.forwardslash.chevron.right")
                }
                Label("\(repo.stargazersCount)", systemImage: "star")
                Label("\(repo.forksCount)", systemImage: "tuningfork")
                Spacer()
                Text(repo.defaultBranch)
                    .font(.caption2)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.secondary.opacity(0.18), in: Capsule())
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}

private struct CreateRepoSheet: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var description = ""
    @State private var isPrivate = true
    @State private var isSubmitting = false
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("基本信息") {
                    TextField("仓库名称（例如 Codespace-liao）", text: $name)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("简介（可选）", text: $description)
                    Toggle("私有仓库", isOn: $isPrivate)
                }

                if let errorText {
                    Section {
                        Text(errorText)
                            .foregroundStyle(.red)
                            .font(.footnote)
                    }
                }
            }
            .navigationTitle("新建仓库")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("创建") {
                        Task { await submit() }
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || isSubmitting)
                }
            }
        }
    }

    private func submit() async {
        isSubmitting = true
        errorText = nil
        defer { isSubmitting = false }
        do {
            _ = try await appState.api.createRepository(
                token: appState.token,
                name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                description: description,
                isPrivate: isPrivate
            )
            await appState.refreshRepositories()
            dismiss()
        } catch {
            errorText = error.localizedDescription
        }
    }
}
