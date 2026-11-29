import SwiftUI
import UIKit

struct TerminalTabView: View {
    @EnvironmentObject private var appState: AppState
    @StateObject private var controller = TerminalSessionController()
    @State private var showProfileEditor = false
    @State private var editingProfile: TerminalProfile?
    @State private var keepScreenAwake = true

    private var activeProfile: TerminalProfile? {
        appState.terminalProfiles.first(where: { $0.id == appState.activeProfileID })
            ?? appState.terminalProfiles.first
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                topStatusBar

                SwiftTermContainer(controller: controller)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(red: 0.05, green: 0.06, blue: 0.09))

                TerminalAccessoryBar(controller: controller)
            }
            .navigationTitle("终端")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarLeading) {
                    Menu {
                        ForEach(appState.terminalProfiles) { profile in
                            Button {
                                appState.activeProfileID = profile.id
                                controller.connect(profile: profile)
                            } label: {
                                if profile.id == activeProfile?.id {
                                    Label(profile.name, systemImage: "checkmark")
                                } else {
                                    Text(profile.name)
                                }
                            }
                        }
                        if !appState.terminalProfiles.isEmpty {
                            Divider()
                        }
                        Button {
                            editingProfile = nil
                            showProfileEditor = true
                        } label: {
                            Label("新增连接配置", systemImage: "plus")
                        }
                        if let active = activeProfile {
                            Button {
                                editingProfile = active
                                showProfileEditor = true
                            } label: {
                                Label("编辑当前配置", systemImage: "pencil")
                            }
                        }
                    } label: {
                        Label(activeProfile?.name ?? "选择主机", systemImage: "server.rack")
                            .font(.subheadline)
                    }
                }

                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        controller.adjustFontSize(delta: -1)
                    } label: {
                        Image(systemName: "textformat.size.smaller")
                    }

                    Button {
                        controller.adjustFontSize(delta: 1)
                    } label: {
                        Image(systemName: "textformat.size.larger")
                    }

                    Button {
                        if controller.connectionState == .connected || controller.connectionState == .connecting {
                            controller.disconnect()
                        } else if let profile = activeProfile {
                            controller.connect(profile: profile)
                        } else {
                            editingProfile = nil
                            showProfileEditor = true
                        }
                    } label: {
                        Image(systemName: controller.connectionState == .connected ? "bolt.slash.fill" : "bolt.fill")
                            .foregroundStyle(controller.connectionState == .connected ? .orange : .green)
                    }
                }
            }
            .sheet(isPresented: $showProfileEditor) {
                TerminalProfileSheet(existingProfile: editingProfile) { saved in
                    appState.addOrUpdateProfile(saved)
                    controller.connect(profile: saved)
                }
            }
            .onAppear {
                UIApplication.shared.isIdleTimerDisabled = keepScreenAwake
            }
            .onDisappear {
                UIApplication.shared.isIdleTimerDisabled = false
            }
        }
    }

    private var topStatusBar: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(statusDotColor)
                .frame(width: 8, height: 8)
            Text(controller.connectionState.label)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer()
            Toggle("常亮", isOn: $keepScreenAwake)
                .labelsHidden()
                .scaleEffect(0.75)
                .onChange(of: keepScreenAwake) { _, val in
                    UIApplication.shared.isIdleTimerDisabled = val
                }
            Text("常亮")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
        .background(Color(red: 0.08, green: 0.09, blue: 0.12))
    }

    private var statusDotColor: Color {
        switch controller.connectionState {
        case .connected: return .green
        case .connecting: return .yellow
        case .failed: return .red
        case .disconnected: return .gray
        }
    }
}

private struct TerminalProfileSheet: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss

    let existingProfile: TerminalProfile?
    let onSave: (TerminalProfile) -> Void

    @State private var name = ""
    @State private var urlString = ""
    @State private var username = "dev"
    @State private var password = ""
    @State private var linkedCodespaceName = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("连接信息（ttyd WebSocket）") {
                    TextField("名称（例如 Codespace-liao）", text: $name)
                    TextField("地址（https://xxx.trycloudflare.com 或 http://IP:7681）", text: $urlString)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                    TextField("用户名（默认 dev）", text: $username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("密码（若未设密码可留空）", text: $password)
                }

                if !appState.codespaces.isEmpty {
                    Section("关联 Codespace（可选）") {
                        Picker("关联实例", selection: $linkedCodespaceName) {
                            Text("不关联").tag("")
                            ForEach(appState.codespaces) { cs in
                                Text(cs.displayName ?? cs.name).tag(cs.name)
                            }
                        }
                    }
                }

                Section("如何获取 Codespace 终端地址？") {
                    Text("在 Codespace 中运行 `bash .devcontainer/start-terminal.sh info`，即可看到隧道地址与随机密码；也可直接填写任意 VPS / Tailscale 上运行的 ttyd 地址。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                if let existing = existingProfile {
                    Section {
                        Button("删除该配置", role: .destructive) {
                            appState.deleteProfile(id: existing.id)
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(existingProfile == nil ? "新增终端配置" : "编辑终端配置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存并连接") {
                        var profile = existingProfile ?? TerminalProfile(name: "", urlString: "")
                        profile.name = name.isEmpty ? "Codespace 终端" : name
                        profile.urlString = urlString
                        profile.username = username
                        profile.password = password
                        profile.linkedCodespaceName = linkedCodespaceName.isEmpty ? nil : linkedCodespaceName
                        onSave(profile)
                        dismiss()
                    }
                    .disabled(urlString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear {
                if let p = existingProfile {
                    name = p.name
                    urlString = p.urlString
                    username = p.username
                    password = p.password
                    linkedCodespaceName = p.linkedCodespaceName ?? ""
                }
            }
        }
    }
}
