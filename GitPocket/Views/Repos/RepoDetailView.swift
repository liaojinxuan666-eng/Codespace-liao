import SwiftUI

struct RepoDetailView: View {
    @EnvironmentObject private var appState: AppState
    let repo: Repository

    @State private var selectedSegment = 0 // 0: 文件, 1: Actions
    @State private var currentBranch: String
    @State private var branches: [RepoBranch] = []
    @State private var pathStack: [String] = [""]
    @State private var items: [RepoContentItem] = []
    @State private var runs: [WorkflowRun] = []
    @State private var isLoading = false
    @State private var errorText: String?
    @State private var showCreateCodespace = false
    @State private var selectedFile: RepoContentItem?

    init(repo: Repository) {
        self.repo = repo
        _currentBranch = State(initialValue: repo.defaultBranch)
    }

    private var currentPath: String {
        pathStack.last ?? ""
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker("模式", selection: $selectedSegment) {
                Text("文件").tag(0)
                Text("Actions").tag(1)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
            .padding(.vertical, 8)

            if selectedSegment == 0 {
                filesContent
            } else {
                actionsContent
            }
        }
        .navigationTitle(repo.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Menu {
                    ForEach(branches) { b in
                        Button {
                            currentBranch = b.name
                            pathStack = [""]
                            Task { await loadFiles() }
                        } label: {
                            if b.name == currentBranch {
                                Label(b.name, systemImage: "checkmark")
                            } else {
                                Text(b.name)
                            }
                        }
                    }
                } label: {
                    Label(currentBranch, systemImage: "arrow.triangle.branch")
                        .font(.caption)
                }

                Button {
                    showCreateCodespace = true
                } label: {
                    Image(systemName: "cloud.fill")
                }
            }
        }
        .task {
            await loadBranches()
            await loadFiles()
            await loadActions()
        }
        .sheet(isPresented: $showCreateCodespace) {
            CreateCodespaceSheet(preselectedRepo: repo)
        }
        .sheet(item: $selectedFile) { file in
            FileEditorView(repo: repo, branch: currentBranch, fileItem: file) {
                Task { await loadFiles() }
            }
        }
    }

    @ViewBuilder
    private var filesContent: some View {
        List {
            if pathStack.count > 1 {
                Button {
                    pathStack.removeLast()
                    Task { await loadFiles() }
                } label: {
                    Label("..（返回上一级）", systemImage: "arrow.uturn.left")
                        .foregroundStyle(.secondary)
                }
            }

            if let errorText {
                Text(errorText)
                    .foregroundStyle(.red)
                    .font(.footnote)
            }

            if isLoading && items.isEmpty {
                ProgressView("加载目录...")
            } else {
                ForEach(items) { item in
                    Button {
                        if item.isDirectory {
                            pathStack.append(item.path)
                            Task { await loadFiles() }
                        } else {
                            selectedFile = item
                        }
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: item.isDirectory ? "folder.fill" : "doc.text")
                                .foregroundStyle(item.isDirectory ? Color("AccentColor") : .secondary)
                            Text(item.name)
                                .foregroundStyle(.primary)
                            Spacer()
                            if let size = item.size, !item.isDirectory {
                                Text(ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .listStyle(.plain)
        .refreshable {
            await loadFiles()
        }
    }

    @ViewBuilder
    private var actionsContent: some View {
        List {
            if runs.isEmpty {
                ContentUnavailableView("暂无 Actions 记录", systemImage: "play.circle")
            } else {
                ForEach(runs) { run in
                    HStack(spacing: 12) {
                        statusIcon(for: run)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(run.displayTitle ?? run.name ?? "Workflow")
                                .font(.subheadline.weight(.medium))
                                .lineLimit(1)
                            HStack(spacing: 8) {
                                if let num = run.runNumber {
                                    Text("#\(num)")
                                }
                                if let branch = run.headBranch {
                                    Text(branch)
                                }
                                Text(run.conclusion ?? run.status ?? "")
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if let urlStr = run.htmlUrl, let url = URL(string: urlStr) {
                            Link(destination: url) {
                                Image(systemName: "arrow.up.right.square")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .listStyle(.plain)
        .refreshable {
            await loadActions()
        }
    }

    @ViewBuilder
    private func statusIcon(for run: WorkflowRun) -> some View {
        switch run.conclusion ?? run.status {
        case "success":
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        case "failure":
            Image(systemName: "xmark.circle.fill").foregroundStyle(.red)
        case "in_progress", "queued":
            Image(systemName: "clock.fill").foregroundStyle(.yellow)
        default:
            Image(systemName: "circle.dashed").foregroundStyle(.secondary)
        }
    }

    private func loadBranches() async {
        do {
            branches = try await appState.api.fetchBranches(
                token: appState.token,
                owner: repo.owner.login,
                repo: repo.name
            )
        } catch {
            // 保持默认分支
        }
    }

    private func loadFiles() async {
        isLoading = true
        errorText = nil
        defer { isLoading = false }
        do {
            items = try await appState.api.fetchContents(
                token: appState.token,
                owner: repo.owner.login,
                repo: repo.name,
                path: currentPath,
                ref: currentBranch
            )
        } catch {
            errorText = error.localizedDescription
        }
    }

    private func loadActions() async {
        do {
            runs = try await appState.api.fetchWorkflowRuns(
                token: appState.token,
                owner: repo.owner.login,
                repo: repo.name
            )
        } catch {
            // 忽略无 Actions 权限时的报错
        }
    }
}
