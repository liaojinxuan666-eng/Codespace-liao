import Foundation

enum GitHubAPIError: LocalizedError {
    case missingToken
    case invalidURL
    case httpError(statusCode: Int, message: String)
    case decodingError(String)

    var errorDescription: String? {
        switch self {
        case .missingToken:
            return "请先在「设置」中填入 GitHub Personal Access Token。"
        case .invalidURL:
            return "请求地址格式无效。"
        case .httpError(let code, let message):
            return "GitHub API 错误 (\(code)): \(message)"
        case .decodingError(let detail):
            return "数据解析失败: \(detail)"
        }
    }
}

private struct GitHubErrorPayload: Decodable {
    let message: String?
}

final class GitHubAPI {
    private let baseURL = "https://api.github.com"
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    private func makeRequest(
        path: String,
        method: String = "GET",
        token: String,
        body: Data? = nil,
        queryItems: [URLQueryItem]? = nil
    ) throws -> URLRequest {
        guard !token.isEmpty else { throw GitHubAPIError.missingToken }
        guard var components = URLComponents(string: baseURL + path) else {
            throw GitHubAPIError.invalidURL
        }
        if let queryItems, !queryItems.isEmpty {
            components.queryItems = queryItems
        }
        guard let url = components.url else { throw GitHubAPIError.invalidURL }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        request.setValue("GitPocket-iOS/1.0", forHTTPHeaderField: "User-Agent")
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return request
    }

    private func perform<T: Decodable>(_ request: URLRequest, as type: T.Type) async throws -> T {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw GitHubAPIError.httpError(statusCode: -1, message: "无响应")
        }
        guard (200...299).contains(http.statusCode) else {
            let msg = (try? JSONDecoder().decode(GitHubErrorPayload.self, from: data).message)
                ?? HTTPURLResponse.localizedString(forStatusCode: http.statusCode)
            throw GitHubAPIError.httpError(statusCode: http.statusCode, message: msg)
        }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw GitHubAPIError.decodingError(error.localizedDescription)
        }
    }

    private func performNoContent(_ request: URLRequest) async throws {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw GitHubAPIError.httpError(statusCode: -1, message: "无响应")
        }
        guard (200...299).contains(http.statusCode) else {
            let msg = (try? JSONDecoder().decode(GitHubErrorPayload.self, from: data).message)
                ?? HTTPURLResponse.localizedString(forStatusCode: http.statusCode)
            throw GitHubAPIError.httpError(statusCode: http.statusCode, message: msg)
        }
    }

    // MARK: - User

    func fetchCurrentUser(token: String) async throws -> GitHubUser {
        let req = try makeRequest(path: "/user", token: token)
        return try await perform(req, as: GitHubUser.self)
    }

    // MARK: - Repositories

    func fetchRepositories(token: String) async throws -> [Repository] {
        let req = try makeRequest(
            path: "/user/repos",
            token: token,
            queryItems: [
                URLQueryItem(name: "sort", value: "updated"),
                URLQueryItem(name: "per_page", value: "100"),
                URLQueryItem(name: "affiliation", value: "owner,collaborator,organization_member")
            ]
        )
        return try await perform(req, as: [Repository].self)
    }

    func createRepository(token: String, name: String, description: String, isPrivate: Bool) async throws -> Repository {
        let payload = CreateRepoRequest(name: name, description: description, isPrivate: isPrivate, autoInit: true)
        let body = try JSONEncoder().encode(payload)
        let req = try makeRequest(path: "/user/repos", method: "POST", token: token, body: body)
        return try await perform(req, as: Repository.self)
    }

    func fetchBranches(token: String, owner: String, repo: String) async throws -> [RepoBranch] {
        let req = try makeRequest(path: "/repos/\(owner)/\(repo)/branches", token: token)
        return try await perform(req, as: [RepoBranch].self)
    }

    func fetchContents(token: String, owner: String, repo: String, path: String, ref: String) async throws -> [RepoContentItem] {
        let encodedPath = path.split(separator: "/")
            .map { String($0).addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? String($0) }
            .joined(separator: "/")
        let apiPath = encodedPath.isEmpty
            ? "/repos/\(owner)/\(repo)/contents"
            : "/repos/\(owner)/\(repo)/contents/\(encodedPath)"
        let req = try makeRequest(
            path: apiPath,
            token: token,
            queryItems: [URLQueryItem(name: "ref", value: ref)]
        )
        let items = try await perform(req, as: [RepoContentItem].self)
        return items.sorted { lhs, rhs in
            if lhs.isDirectory != rhs.isDirectory {
                return lhs.isDirectory
            }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    func fetchFileContent(token: String, owner: String, repo: String, path: String, ref: String) async throws -> RepoContentItem {
        let encodedPath = path.split(separator: "/")
            .map { String($0).addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? String($0) }
            .joined(separator: "/")
        let req = try makeRequest(
            path: "/repos/\(owner)/\(repo)/contents/\(encodedPath)",
            token: token,
            queryItems: [URLQueryItem(name: "ref", value: ref)]
        )
        return try await perform(req, as: RepoContentItem.self)
    }

    func updateFileContent(
        token: String,
        owner: String,
        repo: String,
        path: String,
        content: String,
        sha: String?,
        branch: String,
        commitMessage: String
    ) async throws {
        let encodedPath = path.split(separator: "/")
            .map { String($0).addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? String($0) }
            .joined(separator: "/")
        let base64 = Data(content.utf8).base64EncodedString()
        let payload = UpdateFileRequest(message: commitMessage, content: base64, sha: sha, branch: branch)
        let body = try JSONEncoder().encode(payload)
        let req = try makeRequest(
            path: "/repos/\(owner)/\(repo)/contents/\(encodedPath)",
            method: "PUT",
            token: token,
            body: body
        )
        try await performNoContent(req)
    }

    // MARK: - GitHub Actions

    func fetchWorkflowRuns(token: String, owner: String, repo: String) async throws -> [WorkflowRun] {
        let req = try makeRequest(
            path: "/repos/\(owner)/\(repo)/actions/runs",
            token: token,
            queryItems: [URLQueryItem(name: "per_page", value: "20")]
        )
        return try await perform(req, as: WorkflowRunsResponse.self).workflowRuns
    }

    // MARK: - Codespaces

    func fetchCodespaces(token: String) async throws -> [Codespace] {
        let req = try makeRequest(path: "/user/codespaces", token: token)
        return try await perform(req, as: CodespacesListResponse.self).codespaces
    }

    func fetchCodespaceMachines(token: String, owner: String, repo: String) async throws -> [CodespaceMachine] {
        let req = try makeRequest(path: "/repos/\(owner)/\(repo)/codespaces/machines", token: token)
        return try await perform(req, as: CodespaceMachinesResponse.self).machines
    }

    func createCodespace(
        token: String,
        owner: String,
        repo: String,
        branch: String,
        machine: String?,
        displayName: String?
    ) async throws -> Codespace {
        let payload = CreateCodespaceRequest(ref: branch, machine: machine, displayName: displayName)
        let body = try JSONEncoder().encode(payload)
        let req = try makeRequest(
            path: "/repos/\(owner)/\(repo)/codespaces",
            method: "POST",
            token: token,
            body: body
        )
        return try await perform(req, as: Codespace.self)
    }

    func startCodespace(token: String, name: String) async throws -> Codespace {
        let req = try makeRequest(path: "/user/codespaces/\(name)/start", method: "POST", token: token)
        return try await perform(req, as: Codespace.self)
    }

    func stopCodespace(token: String, name: String) async throws -> Codespace {
        let req = try makeRequest(path: "/user/codespaces/\(name)/stop", method: "POST", token: token)
        return try await perform(req, as: Codespace.self)
    }

    func deleteCodespace(token: String, name: String) async throws {
        let req = try makeRequest(path: "/user/codespaces/\(name)", method: "DELETE", token: token)
        try await performNoContent(req)
    }
}
