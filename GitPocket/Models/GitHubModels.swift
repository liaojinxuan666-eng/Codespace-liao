import Foundation

struct GitHubUser: Codable, Identifiable, Equatable {
    let id: Int
    let login: String
    let name: String?
    let avatarUrl: String?
    let bio: String?
    let publicRepos: Int?
    let totalPrivateRepos: Int?

    enum CodingKeys: String, CodingKey {
        case id, login, name, bio
        case avatarUrl = "avatar_url"
        case publicRepos = "public_repos"
        case totalPrivateRepos = "total_private_repos"
    }
}

struct RepositoryOwner: Codable, Equatable {
    let login: String
    let avatarUrl: String?

    enum CodingKeys: String, CodingKey {
        case login
        case avatarUrl = "avatar_url"
    }
}

struct Repository: Codable, Identifiable, Equatable, Hashable {
    let id: Int
    let name: String
    let fullName: String
    let owner: RepositoryOwner
    let isPrivate: Bool
    let description: String?
    let language: String?
    let stargazersCount: Int
    let forksCount: Int
    let defaultBranch: String
    let updatedAt: String?
    let htmlUrl: String

    enum CodingKeys: String, CodingKey {
        case id, name, owner, description, language
        case fullName = "full_name"
        case isPrivate = "private"
        case stargazersCount = "stargazers_count"
        case forksCount = "forks_count"
        case defaultBranch = "default_branch"
        case updatedAt = "updated_at"
        case htmlUrl = "html_url"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        fullName = try c.decode(String.self, forKey: .fullName)
        owner = try c.decode(RepositoryOwner.self, forKey: .owner)
        isPrivate = try c.decodeIfPresent(Bool.self, forKey: .isPrivate) ?? false
        description = try c.decodeIfPresent(String.self, forKey: .description)
        language = try c.decodeIfPresent(String.self, forKey: .language)
        stargazersCount = try c.decodeIfPresent(Int.self, forKey: .stargazersCount) ?? 0
        forksCount = try c.decodeIfPresent(Int.self, forKey: .forksCount) ?? 0
        defaultBranch = try c.decodeIfPresent(String.self, forKey: .defaultBranch) ?? "main"
        updatedAt = try c.decodeIfPresent(String.self, forKey: .updatedAt)
        htmlUrl = try c.decodeIfPresent(String.self, forKey: .htmlUrl) ?? ""
    }

    static func == (lhs: Repository, rhs: Repository) -> Bool {
        lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

struct RepoBranch: Codable, Identifiable, Equatable {
    var id: String { name }
    let name: String
}

struct RepoContentItem: Codable, Identifiable, Equatable {
    var id: String { path }
    let name: String
    let path: String
    let sha: String
    let size: Int?
    let type: String // "file" or "dir"
    let content: String?
    let encoding: String?
    let downloadUrl: String?

    enum CodingKeys: String, CodingKey {
        case name, path, sha, size, type, content, encoding
        case downloadUrl = "download_url"
    }

    var isDirectory: Bool { type == "dir" }

    var decodedUTF8Content: String? {
        guard let content else { return nil }
        let cleaned = content.replacingOccurrences(of: "\n", with: "")
            .replacingOccurrences(of: "\r", with: "")
        guard let data = Data(base64Encoded: cleaned) else { return nil }
        return String(data: data, encoding: .utf8)
    }
}

struct WorkflowRunsResponse: Codable {
    let workflowRuns: [WorkflowRun]

    enum CodingKeys: String, CodingKey {
        case workflowRuns = "workflow_runs"
    }
}

struct WorkflowRun: Codable, Identifiable, Equatable {
    let id: Int
    let name: String?
    let displayTitle: String?
    let status: String?
    let conclusion: String?
    let headBranch: String?
    let runNumber: Int?
    let createdAt: String?
    let htmlUrl: String?

    enum CodingKeys: String, CodingKey {
        case id, name, status, conclusion
        case displayTitle = "display_title"
        case headBranch = "head_branch"
        case runNumber = "run_number"
        case createdAt = "created_at"
        case htmlUrl = "html_url"
    }
}

struct CodespacesListResponse: Codable {
    let totalCount: Int?
    let codespaces: [Codespace]

    enum CodingKeys: String, CodingKey {
        case totalCount = "total_count"
        case codespaces
    }
}

struct CodespaceMachine: Codable, Equatable, Identifiable {
    var id: String { name }
    let name: String
    let displayName: String?
    let cpus: Int?
    let memoryInBytes: Int64?
    let storageInBytes: Int64?

    enum CodingKeys: String, CodingKey {
        case name, cpus
        case displayName = "display_name"
        case memoryInBytes = "memory_in_bytes"
        case storageInBytes = "storage_in_bytes"
    }

    var readableSummary: String {
        if let displayName, !displayName.isEmpty {
            return displayName
        }
        let cpuText = cpus.map { "\($0) 核" } ?? ""
        let ramGB = memoryInBytes.map { "\(Int($0 / 1_073_741_824))GB" } ?? ""
        return [cpuText, ramGB].filter { !$0.isEmpty }.joined(separator: " / ")
    }
}

struct CodespaceGitStatus: Codable, Equatable {
    let ref: String?
    let ahead: Int?
    let behind: Int?
    let hasUncommittedChanges: Bool?

    enum CodingKeys: String, CodingKey {
        case ref, ahead, behind
        case hasUncommittedChanges = "has_uncommitted_changes"
    }
}

struct Codespace: Codable, Identifiable, Equatable {
    var id: String { name }
    let name: String
    let displayName: String?
    let state: String
    let repository: Repository
    let machine: CodespaceMachine?
    let gitStatus: CodespaceGitStatus?
    let webUrl: String?
    let lastUsedAt: String?

    enum CodingKeys: String, CodingKey {
        case name, state, repository, machine
        case displayName = "display_name"
        case gitStatus = "git_status"
        case webUrl = "web_url"
        case lastUsedAt = "last_used_at"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        displayName = try c.decodeIfPresent(String.self, forKey: .displayName)
        state = try c.decodeIfPresent(String.self, forKey: .state) ?? "Unknown"
        repository = try c.decode(Repository.self, forKey: .repository)
        machine = try c.decodeIfPresent(CodespaceMachine.self, forKey: .machine)
        gitStatus = try c.decodeIfPresent(CodespaceGitStatus.self, forKey: .gitStatus)
        webUrl = try c.decodeIfPresent(String.self, forKey: .webUrl)
        lastUsedAt = try c.decodeIfPresent(String.self, forKey: .lastUsedAt)
    }

    var isRunning: Bool {
        state.lowercased() == "available"
    }

    var isTransitioning: Bool {
        let lower = state.lowercased()
        return lower == "starting" || lower == "stopping" || lower == "rebuilding" || lower == "queued" || lower == "provisioning"
    }

    var branchName: String {
        gitStatus?.ref ?? repository.defaultBranch
    }
}

struct CodespaceMachinesResponse: Codable {
    let machines: [CodespaceMachine]
}

struct CreateRepoRequest: Encodable {
    let name: String
    let description: String
    let isPrivate: Bool
    let autoInit: Bool

    enum CodingKeys: String, CodingKey {
        case name, description
        case isPrivate = "private"
        case autoInit = "auto_init"
    }
}

struct UpdateFileRequest: Encodable {
    let message: String
    let content: String
    let sha: String?
    let branch: String?
}

struct CreateCodespaceRequest: Encodable {
    let ref: String?
    let machine: String?
    let displayName: String?

    enum CodingKeys: String, CodingKey {
        case ref, machine
        case displayName = "display_name"
    }
}
