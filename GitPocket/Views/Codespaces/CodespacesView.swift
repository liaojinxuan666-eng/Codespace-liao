import SwiftUI

struct CodespacesView: View {
    @EnvironmentObject private var appState: AppState
    @State private var showCreateSheet = false
    @State private var busyCodespaceName: String?
    @State private var alertError: String?

    var body: some View {
        NavigationStack {
            Group {
                if !appState.isAuthenticated {
                    ContentUnavailableView(
                        "尚未登录 GitHub",
                        systemImage: "cloud.slash",
                        description: Text("请先在「设置」中填入包含 codespace 权限的 Token。")
                    )
                } else if appState.isLoadingCodespaces && appState.codespaces.isEmpty {
                    ProgressView("加载 Codespaces...")
                } else if appState.codespaces.isEmpty {
                    ContentUnavailableView(
                        "暂无 Codespace",
                        systemImage: "cloud",
                        description: Text("点击右上角 + 为你的仓库新建一个云端开发环境。")
                    )
                } else {
                    List {
                        ForEach(appState.codespaces) { cs in
                            CodespaceCardView(
                                codespace: cs,
                                isBusy: busyCodespaceName == cs.name,
                                onStart: { Task { await start(cs) } },
                                onStop: { Task { await stop(cs) } },
                                onDelete: { Task { await delete(cs) } },
                                onOpenTerminal: { appState.openTerminal(for: cs) }
                            )
                        }
                    }
                    .listStyle(.insetGrouped)
                    .refreshable {
                        await appState.refreshCodespaces()
                    }
                }
            }
            .navigationTitle("Codespaces")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        Task { await appState.refreshCodespaces() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .disabled(!appState.isAuthenticated)

                    Button {
                        showCreateSheet = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .disabled(!appState.isAuthenticated)
                }
            }
            .sheet(isPresented: $showCreateSheet) {
                CreateCodespaceSheet(preselectedRepo: nil)
            }
            .alert("操作失败", isPresented: Binding(
                get: { alertError != nil },
                set: { if !$0 { alertError = nil } }
            )) {
                Button("知道了", role: .cancel) {}
            } message: {
                Text(alertError ?? "")
            }
        }
    }

    private func start(_ cs: Codespace) async {
        busyCodespaceName = cs.name
        defer { busyCodespaceName = nil }
        do {
            _ = try await appState.api.startCodespace(token: appState.token, name: cs.name)
            await appState.refreshCodespaces()
        } catch {
            alertError = error.localizedDescription
        }
    }

    private func stop(_ cs: Codespace) async {
        busyCodespaceName = cs.name
        defer { busyCodespaceName = nil }
        do {
            _ = try await appState.api.stopCodespace(token: appState.token, name: cs.name)
            await appState.refreshCodespaces()
        } catch {
            alertError = error.localizedDescription
        }
    }

    private func delete(_ cs: Codespace) async {
        busyCodespaceName = cs.name
        defer { busyCodespaceName = nil }
        do {
            try await appState.api.deleteCodespace(token: appState.token, name: cs.name)
            await appState.refreshCodespaces()
        } catch {
            alertError = error.localizedDescription
        }
    }
}

private struct CodespaceCardView: View {
    let codespace: Codespace
    let isBusy: Bool
    let onStart: () -> Void
    let onStop: () -> Void
    let onDelete: () -> Void
    let onOpenTerminal: () -> Void

    private var statusColor: Color {
        if codespace.isRunning { return .green }
        if codespace.isTransitioning { return .yellow }
        return .gray
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Circle()
                    .fill(statusColor)
                    .frame(width: 9, height: 9)
                Text(codespace.displayName ?? codespace.name)
                    .font(.headline)
                    .lineLimit(1)
                Spacer()
                Text(codespace.state)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(statusColor)
            }

            VStack(alignment: .leading, spacing: 4) {
                Label(codespace.repository.fullName, systemImage: "folder")
                HStack(spacing: 12) {
                    Label(codespace.branchName, systemImage: "arrow.triangle.branch")
                    if let machine = codespace.machine {
                        Label(machine.readableSummary, systemImage: "cpu")
                    }
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                if codespace.isRunning {
                    Button(action: onOpenTerminal) {
                        Label("打开终端", systemImage: "terminal.fill")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.borderedProminent)

                    Button(action: onStop) {
                        Label("停止", systemImage: "stop.fill")
                            .font(.caption)
                    }
                    .buttonStyle(.bordered)
                    .tint(.orange)
                } else {
                    Button(action: onStart) {
                        Label("启动", systemImage: "play.fill")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)
                }

                Spacer()

                if isBusy {
                    ProgressView()
                        .scaleEffect(0.8)
                } else {
                    Menu {
                        if let web = codespace.webUrl, let url = URL(string: web) {
                            Link(destination: url) {
                                Label("在 Safari 中打开", systemImage: "safari")
                            }
                        }
                        Button(role: .destructive, action: onDelete) {
                            Label("删除 Codespace", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding(.vertical, 6)
    }
}
