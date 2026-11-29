import SwiftUI
import UIKit

struct TerminalAccessoryBar: View {
    @ObservedObject var controller: TerminalSessionController

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                keyButton("ESC") { controller.sendSpecial([0x1B]) }
                keyButton("TAB") { controller.sendSpecial([0x09]) }

                Button {
                    controller.isCtrlArmed.toggle()
                } label: {
                    Text("CTRL")
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            controller.isCtrlArmed ? Color("AccentColor") : Color.white.opacity(0.14),
                            in: RoundedRectangle(cornerRadius: 6)
                        )
                        .foregroundStyle(.white)
                }

                keyButton("^C") { controller.sendSpecial([0x03]) }
                keyButton("^D") { controller.sendSpecial([0x04]) }

                Divider().frame(height: 18)

                keyButton("↑") { controller.sendSpecial([0x1B, 0x5B, 0x41]) }
                keyButton("↓") { controller.sendSpecial([0x1B, 0x5B, 0x42]) }
                keyButton("←") { controller.sendSpecial([0x1B, 0x5B, 0x44]) }
                keyButton("→") { controller.sendSpecial([0x1B, 0x5B, 0x43]) }

                Divider().frame(height: 18)

                keyButton("|") { controller.sendText("|") }
                keyButton("/") { controller.sendText("/") }
                keyButton("~") { controller.sendText("~") }
                keyButton("-") { controller.sendText("-") }

                Divider().frame(height: 18)

                keyButton("粘贴") {
                    if let text = UIPasteboard.general.string {
                        controller.sendText(text)
                    }
                }
                keyButton("收起") {
                    controller.dismissKeyboard()
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
        }
        .background(Color(red: 0.11, green: 0.12, blue: 0.16))
    }

    private func keyButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.monospaced().weight(.semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 6))
                .foregroundStyle(.white)
        }
    }
}
