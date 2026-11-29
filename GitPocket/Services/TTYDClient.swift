import Foundation

enum TTYDConnectionState: Equatable {
    case disconnected
    case connecting
    case connected
    case failed(String)

    var label: String {
        switch self {
        case .disconnected: return "未连接"
        case .connecting: return "连接中..."
        case .connected: return "已连接"
        case .failed(let msg): return "连接失败: \(msg)"
        }
    }
}

/// 纯 Swift 实现的 ttyd 二进制 WebSocket 客户端（基于 Apple 原生 URLSessionWebSocketTask）
/// 协议规范:
/// - 子协议: "tty"
/// - 握手首包: JSON_DATA -> {"AuthToken":"...","columns":W,"rows":H}
/// - Client -> Server: '0' + input bytes | '1' + {"columns":W,"rows":H}
/// - Server -> Client: '0' + output bytes | '1' + window title | '2' + preferences
final class TTYDClient: NSObject, URLSessionWebSocketDelegate {
    private var session: URLSession?
    private var webSocketTask: URLSessionWebSocketTask?
    private var pingTimer: DispatchSourceTimer?
    private var authToken: String = ""
    private var initialCols: Int = 80
    private var initialRows: Int = 24
    private var isManuallyClosed = false

    var onOutput: ((ArraySlice<UInt8>) -> Void)?
    var onTitleChanged: ((String) -> Void)?
    var onStateChanged: ((TTYDConnectionState) -> Void)?

    func connect(profile: TerminalProfile, cols: Int, rows: Int) {
        disconnect()
        isManuallyClosed = false
        initialCols = max(cols, 20)
        initialRows = max(rows, 10)

        guard let urls = profile.resolvedURLs() else {
            emitState(.failed("终端 URL 格式无效"))
            return
        }

        emitState(.connecting)

        Task { [weak self] in
            guard let self else { return }
            let token = await self.fetchAuthToken(
                tokenURL: urls.tokenURL,
                username: profile.username,
                password: profile.password
            )
            self.authToken = token
            self.openWebSocket(
                wsURL: urls.wsURL,
                username: profile.username,
                password: profile.password
            )
        }
    }

    func disconnect() {
        isManuallyClosed = true
        stopPingTimer()
        webSocketTask?.cancel(with: .normalClosure, reason: nil)
        webSocketTask = nil
        session?.invalidateAndCancel()
        session = nil
        emitState(.disconnected)
    }

    func sendInput(_ bytes: ArraySlice<UInt8>) {
        guard !bytes.isEmpty, let task = webSocketTask else { return }
        var payload = Data(capacity: bytes.count + 1)
        payload.append(UInt8(ascii: "0"))
        payload.append(contentsOf: bytes)
        task.send(.data(payload)) { _ in }
    }

    func sendText(_ text: String) {
        let bytes = Array(text.utf8)
        sendInput(bytes[...])
    }

    func sendResize(cols: Int, rows: Int) {
        guard cols > 0, rows > 0, let task = webSocketTask else { return }
        initialCols = cols
        initialRows = rows
        let json = "{\"columns\":\(cols),\"rows\":\(rows)}"
        var payload = Data(capacity: json.utf8.count + 1)
        payload.append(UInt8(ascii: "1"))
        payload.append(contentsOf: json.utf8)
        task.send(.data(payload)) { _ in }
    }

    // MARK: - Private

    private func basicAuthHeader(username: String, password: String) -> String? {
        guard !password.isEmpty else { return nil }
        let raw = "\(username):\(password)"
        let encoded = Data(raw.utf8).base64EncodedString()
        return "Basic \(encoded)"
    }

    private func fetchAuthToken(tokenURL: URL, username: String, password: String) async -> String {
        var request = URLRequest(url: tokenURL)
        request.timeoutInterval = 8
        if let auth = basicAuthHeader(username: username, password: password) {
            request.setValue(auth, forHTTPHeaderField: "Authorization")
        }
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let token = obj["token"] as? String {
                return token
            }
        } catch {
            // 部分 ttyd 实例未启用 /token 鉴权，直接继续握手
        }
        return ""
    }

    private func openWebSocket(wsURL: URL, username: String, password: String) {
        let config = URLSessionConfiguration.default
        config.waitsForConnectivity = true
        let session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
        self.session = session

        var request = URLRequest(url: wsURL)
        request.setValue("tty", forHTTPHeaderField: "Sec-WebSocket-Protocol")
        if let auth = basicAuthHeader(username: username, password: password) {
            request.setValue(auth, forHTTPHeaderField: "Authorization")
        }

        let task = session.webSocketTask(with: request)
        self.webSocketTask = task
        task.resume()
        receiveNextMessage()
    }

    private func sendHandshake() {
        guard let task = webSocketTask else { return }
        let handshake: [String: Any] = [
            "AuthToken": authToken,
            "columns": initialCols,
            "rows": initialRows
        ]
        guard let jsonData = try? JSONSerialization.data(withJSONObject: handshake) else { return }
        task.send(.data(jsonData)) { [weak self] error in
            if let error {
                self?.emitState(.failed(error.localizedDescription))
            }
        }
    }

    private func receiveNextMessage() {
        webSocketTask?.receive { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let message):
                switch message {
                case .data(let data):
                    self.handleFrame(data)
                case .string(let text):
                    self.handleFrame(Data(text.utf8))
                @unknown default:
                    break
                }
                self.receiveNextMessage()
            case .failure(let error):
                if !self.isManuallyClosed {
                    self.stopPingTimer()
                    self.emitState(.failed(error.localizedDescription))
                }
            }
        }
    }

    private func handleFrame(_ data: Data) {
        guard let first = data.first else { return }
        let body = data.dropFirst()
        switch first {
        case UInt8(ascii: "0"): // OUTPUT
            let bytes = Array(body)
            onOutput?(bytes[...])
        case UInt8(ascii: "1"): // SET_WINDOW_TITLE
            if let title = String(data: Data(body), encoding: .utf8) {
                DispatchQueue.main.async { [weak self] in
                    self?.onTitleChanged?(title)
                }
            }
        default:
            break
        }
    }

    private func startPingTimer() {
        stopPingTimer()
        let timer = DispatchSource.makeTimerSource(queue: DispatchQueue.global(qos: .utility))
        timer.schedule(deadline: .now() + 5, repeating: 5)
        timer.setEventHandler { [weak self] in
            self?.webSocketTask?.sendPing { _ in }
        }
        timer.resume()
        pingTimer = timer
    }

    private func stopPingTimer() {
        pingTimer?.cancel()
        pingTimer = nil
    }

    private func emitState(_ state: TTYDConnectionState) {
        DispatchQueue.main.async { [weak self] in
            self?.onStateChanged?(state)
        }
    }

    // MARK: - URLSessionWebSocketDelegate

    func urlSession(
        _ session: URLSession,
        webSocketTask: URLSessionWebSocketTask,
        didOpenWithProtocol protocol: String?
    ) {
        sendHandshake()
        startPingTimer()
        emitState(.connected)
    }

    func urlSession(
        _ session: URLSession,
        webSocketTask: URLSessionWebSocketTask,
        didCloseWith closeCode: URLSessionWebSocketTask.CloseCode,
        reason: Data?
    ) {
        stopPingTimer()
        if !isManuallyClosed {
            emitState(.disconnected)
        }
    }
}
