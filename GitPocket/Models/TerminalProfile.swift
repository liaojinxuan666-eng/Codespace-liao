import Foundation

struct TerminalProfile: Codable, Identifiable, Equatable, Hashable {
    var id: UUID = UUID()
    var name: String
    var urlString: String
    var username: String = "dev"
    var password: String = ""
    var linkedCodespaceName: String? = nil

    /// 将用户输入的 http(s):// 或 ws(s):// 地址规范化为基础 HTTP URL（用于获取 /token）与 WebSocket URL（/ws）
    func resolvedURLs() -> (tokenURL: URL, wsURL: URL)? {
        var raw = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.isEmpty { return nil }
        if !raw.contains("://") {
            raw = "https://" + raw
        }
        while raw.hasSuffix("/") {
            raw.removeLast()
        }
        if raw.hasSuffix("/ws") {
            raw = String(raw.dropLast(3))
        }

        let httpBase: String
        let wsBase: String
        if raw.hasPrefix("wss://") {
            wsBase = raw
            httpBase = "https://" + raw.dropFirst(6)
        } else if raw.hasPrefix("ws://") {
            wsBase = raw
            httpBase = "http://" + raw.dropFirst(5)
        } else if raw.hasPrefix("https://") {
            httpBase = raw
            wsBase = "wss://" + raw.dropFirst(8)
        } else if raw.hasPrefix("http://") {
            httpBase = raw
            wsBase = "ws://" + raw.dropFirst(7)
        } else {
            return nil
        }

        guard let tokenURL = URL(string: httpBase + "/token"),
              let wsURL = URL(string: wsBase + "/ws") else {
            return nil
        }
        return (tokenURL, wsURL)
    }
}
