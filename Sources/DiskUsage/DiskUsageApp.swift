import SwiftUI

@main
struct DiskUsageApp: App {
    @StateObject private var state = AppState()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(state)
                .frame(minWidth: 1120, minHeight: 720)
        }
        .windowStyle(.titleBar)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button(L10n.string("menu.choose_directory")) {
                    state.chooseDirectory()
                }
                .keyboardShortcut("o", modifiers: [.command])
            }
        }
    }
}
