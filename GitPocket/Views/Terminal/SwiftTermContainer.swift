import SwiftUI
import UIKit
import SwiftTerm

@MainActor
final class TerminalSessionController: ObservableObject {
    @Published var connectionState: TTYDConnectionState = .disconnected
    @Published var terminalTitle: String = "GitPocket Terminal"
    @Published var isCtrlArmed: Bool = false
    @Published var fontSize: CGFloat = 13

    let client = TTYDClient()
    weak var terminalView: WebSocketTerminalView?

    init() {
        client.onOutput = { [weak self] bytes in
            let copy = Array(bytes)
            Task { @MainActor [weak self] in
                self?.terminalView?.feedSender.feed(byteArray: copy[...])
            }
        }
        client.onTitleChanged = { [weak self] title in
            Task { @MainActor [weak self] in
                self?.terminalTitle = title
            }
        }
        client.onStateChanged = { [weak self] state in
            Task { @MainActor [weak self] in
                self?.connectionState = state
                if case .failed(let msg) = state {
                    self?.terminalView?.feedSender.feed(text: "\r\n\u{001B}[31m[GitPocket] \(msg)\u{001B}[0m\r\n")
                }
            }
        }
    }

    func connect(profile: TerminalProfile) {
        let rawCols = terminalView?.terminalDimensions.cols ?? 80
        let rawRows = terminalView?.terminalDimensions.rows ?? 24
        let cols = rawCols > 0 ? rawCols : 80
        let rows = rawRows > 0 ? rawRows : 24

        terminalView?.feedSender.feed(text: "\u{001B}[36m[GitPocket] 正在连接 \(profile.name)...\u{001B}[0m\r\n")
        client.connect(profile: profile, cols: cols, rows: rows)
        _ = terminalView?.becomeFirstResponder()
    }

    func disconnect() {
        client.disconnect()
        terminalView?.feedSender.feed(text: "\r\n\u{001B}[33m[GitPocket] 已断开连接\u{001B}[0m\r\n")
    }

    func sendSpecial(_ bytes: [UInt8]) {
        client.sendInput(bytes[...])
    }

    func sendText(_ text: String) {
        client.sendText(text)
    }

    func adjustFontSize(delta: CGFloat) {
        let next = min(max(fontSize + delta, 9), 22)
        fontSize = next
        terminalView?.font = UIFont.monospacedSystemFont(ofSize: next, weight: .regular)
    }

    func dismissKeyboard() {
        _ = terminalView?.resignFirstResponder()
    }
}

final class WebSocketTerminalView: TerminalView, TerminalViewDelegate {
    weak var controller: TerminalSessionController?

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupAppearance()
        terminalDelegate = self
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupAppearance() {
        nativeBackgroundColor = UIColor(red: 0.05, green: 0.06, blue: 0.09, alpha: 1.0)
        nativeForegroundColor = UIColor(red: 0.90, green: 0.93, blue: 0.96, alpha: 1.0)
        font = UIFont.monospacedSystemFont(ofSize: 13, weight: .regular)
    }

    // MARK: - TerminalViewDelegate (SwiftTerm 1.99.3)

    func scrolled(source: TerminalView, position: Double) {}

    func setTerminalTitle(source: TerminalView, title: String) {
        controller?.terminalTitle = title
    }

    func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {
        controller?.client.sendResize(cols: newCols, rows: newRows)
    }

    func send(source: TerminalView, data: ArraySlice<UInt8>) {
        guard let controller else { return }
        if controller.isCtrlArmed, data.count == 1, let byte = data.first {
            let ctrlByte = byte & 0x1F
            controller.client.sendInput([ctrlByte][...])
            controller.isCtrlArmed = false
            return
        }
        controller.client.sendInput(data)
    }

    func clipboardCopy(source: TerminalView, content: Data) {
        if let str = String(bytes: content, encoding: .utf8) {
            UIPasteboard.general.string = str
        }
    }

    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}

    func requestOpenLink(source: TerminalView, request: TerminalLinkRequest) {
        guard let url = URL(string: request.link),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              url.host?.isEmpty == false else {
            return
        }
        UIApplication.shared.open(url)
    }

    func rangeChanged(source: TerminalView, startY: Int, endY: Int) {}
}

struct SwiftTermContainer: UIViewRepresentable {
    @ObservedObject var controller: TerminalSessionController

    func makeUIView(context: Context) -> WebSocketTerminalView {
        let view = WebSocketTerminalView(frame: .zero)
        view.controller = controller
        view.font = UIFont.monospacedSystemFont(ofSize: controller.fontSize, weight: .regular)
        controller.terminalView = view
        return view
    }

    func updateUIView(_ uiView: WebSocketTerminalView, context: Context) {
        uiView.controller = controller
    }
}
