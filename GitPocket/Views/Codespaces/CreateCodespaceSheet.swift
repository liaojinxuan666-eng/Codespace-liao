import SwiftUI

struct CreateCodespaceSheet: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss

    let preselectedRepo: Repository?

    @State private var selectedRepo: Repository?
    @State private var branchName = "main"
    @State private var displayName = ""
    @State private var machines: [CodespaceMachine] = []
    @State private var selectedMachineName: String = ""
    @State private var isCreating = false
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("目标仓库") {
                    Picker("选择仓库", selection: $selectedRepo) {
                        Text("请选择").tag(Repository?.none)
                        ForEach(appState.repositories) { repo in
                            Text(repo.fullName).tag(Repository?.some(repo))
                        }
                    }
                    .onChange(of: selectedRepo) { _, newRepo in
                        if let newRepo {
                            branchName = newRepo.defaultBranch
                            Task { await loadMachines(for: newRepo) }
                        }
                    }

                    TextField("分支名（默认 main）", text: $branchName)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    TextField("自定义名称（可选）", text: $displayName)
                }

                if !machines.isEmpty {
                    Section("机器规格") {
                        Picker("配置", selection: $selectedMachineName) {
                            ForEach(machines) { machine in
                                Text(machine.readableSummary).tag(machine.name)
                            }
                        }
                    }
                }

                if let errorText {
                    Section {
                        Text(errorText)
                            .foregroundStyle(.red)
                            .font(.footnote)
                    }
                }
            }
            .navigationTitle("新建 Codespace")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("创建") {
                        Task { await create() }
                    }
                    .disabled(selectedRepo == nil || isCreating)
                }
            }
            .task {
                if let preselectedRepo {
                    selectedRepo = preselectedRepo
                    branchName = preselectedRepo.defaultBranch
                    await loadMachines(for: preselectedRepo)
                } else if let first = appState.repositories.first {
                    selectedRepo = first
                    branchName = first.defaultBranch
                    await loadMachines(for: first)
                }
            }
        }
    }

    private func loadMachines(for repo: Repository) async {
        do {
            let list = try await appState.api.fetchCodespaceMachines(
                token: appState.token,
                owner: repo.owner.login,
                repo: repo.name
            )
            machines = list
            selectedMachineName = list.first?.name ?? ""
        } catch {
            machines = []
        }
    }

    private func create() async {
        guard let repo = selectedRepo else { return }
        isCreating = true
        errorText = nil
        defer { isCreating = false }
        do {
            _ = try await appState.api.createCodespace(
                token: appState.token,
                owner: repo.owner.login,
                repo: repo.name,
                branch: branchName.isEmpty ? repo.defaultBranch : branchName,
                machine: selectedMachineName.isEmpty ? nil : selectedMachineName,
                displayName: displayName.isEmpty ? nil : displayName
            )
            await appState.refreshCodespaces()
            dismiss()
        } catch {
            errorText = error.localizedDescription
        }
    }
}
