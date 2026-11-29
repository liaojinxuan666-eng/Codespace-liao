import SwiftUI

struct RootTabView: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        TabView(selection: $appState.selectedTab) {
            ReposView()
                .tabItem {
                    Label("仓库", systemImage: "folder.fill")
                }
                .tag(MainTab.repos)

            CodespacesView()
                .tabItem {
                    Label("Codespaces", systemImage: "cloud.fill")
                }
                .tag(MainTab.codespaces)

            TerminalTabView()
                .tabItem {
                    Label("终端", systemImage: "terminal.fill")
                }
                .tag(MainTab.terminal)

            SettingsView()
                .tabItem {
                    Label("设置", systemImage: "gearshape.fill")
                }
                .tag(MainTab.settings)
        }
        .tint(Color("AccentColor"))
    }
}
