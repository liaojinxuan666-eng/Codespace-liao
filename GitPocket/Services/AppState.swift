import Foundation
import SwiftUI

enum MainTab: Int, Hashable {
    case repos = 0
    case codespaces = 1
    case terminal = 2
    case settings = 3
}

@MainActor
final class AppState: ObservableObject {
    private static let tokenKey = "github_pat_token"
    private static let profilesKey = "gitpocket_terminal_profiles_v1"

    let api = GitHubAPI()

    @Published var selectedTab: MainTab = .repos
    @Published var token: String = ""
    @Published var currentUser: GitHubUser?
    @Published var repositories: [Repository] = []
    @Published var codespaces: [Codespace] = []
    @Published var terminalProfiles: [TerminalProfile] = []
    @Published var activeProfileID: UUID?

    @Published var isLoadingRepos = false
    @Published var isLoadingCodespaces = false
    @Published var errorMessage: String?

    init() {
        self.token = KeychainHelper.load(forKey: Self.tokenKey) ?? ""
        self.terminalProfiles = Self.loadProfiles()
        self.activeProfileID = self.terminalProfiles.first?.id
        if !token.isEmpty {
            Task { await refreshAll() }
        } else {
            self.selectedTab = .settings
        }
    }

    var isAuthenticated: Bool {
        !token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func saveToken(_ newToken: String) async {
        let trimmed = newToken.trimmingCharacters(in: .whitespacesAndNewlines)
        token = trimmed
        if trimmed.isEmpty {
            KeychainHelper.delete(forKey: Self.tokenKey)
            currentUser = nil
            repositories = []
            codespaces = []
            return
        }
        KeychainHelper.save(trimmed, forKey: Self.tokenKey)
        await refreshAll()
    }

    func signOut() {
        token = ""
        KeychainHelper.delete(forKey: Self.tokenKey)
        currentUser = nil
        repositories = []
        codespaces = []
    }

    func refreshAll() async {
        guard isAuthenticated else { return }
        errorMessage = nil
        do {
            currentUser = try await api.fetchCurrentUser(token: token)
        } catch {
            errorMessage = error.localizedDescription
        }
        await refreshRepositories()
        await refreshCodespaces()
    }

    func refreshRepositories() async {
        guard isAuthenticated else { return }
        isLoadingRepos = true
        defer { isLoadingRepos = false }
        do {
            repositories = try await api.fetchRepositories(token: token)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func refreshCodespaces() async {
        guard isAuthenticated else { return }
        isLoadingCodespaces = true
        defer { isLoadingCodespaces = false }
        do {
            codespaces = try await api.fetchCodespaces(token: token)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Terminal Profiles

    func addOrUpdateProfile(_ profile: TerminalProfile) {
        if let idx = terminalProfiles.firstIndex(where: { $0.id == profile.id }) {
            terminalProfiles[idx] = profile
        } else {
            terminalProfiles.insert(profile, at: 0)
        }
        activeProfileID = profile.id
        persistProfiles()
    }

    func deleteProfile(id: UUID) {
        terminalProfiles.removeAll { $0.id == id }
        if activeProfileID == id {
            activeProfileID = terminalProfiles.first?.id
        }
        persistProfiles()
    }

    func openTerminal(for codespace: Codespace) {
        if let existing = terminalProfiles.first(where: { $0.linkedCodespaceName == codespace.name }) {
            activeProfileID = existing.id
        }
        selectedTab = .terminal
    }

    private func persistProfiles() {
        if let data = try? JSONEncoder().encode(terminalProfiles) {
            UserDefaults.standard.set(data, forKey: Self.profilesKey)
        }
    }

    private static func loadProfiles() -> [TerminalProfile] {
        guard let data = UserDefaults.standard.data(forKey: profilesKey),
              let decoded = try? JSONDecoder().decode([TerminalProfile].self, from: data) else {
            return []
        }
        return decoded
    }
}
