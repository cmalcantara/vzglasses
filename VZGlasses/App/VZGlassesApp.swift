import SwiftUI
import AppKit

@main
struct VZGlassesApp: App {
    @StateObject private var vm = AppViewModel()

    init() {
        NSWindow.allowsAutomaticWindowTabbing = false
    }

    var body: some Scene {
        Window("VZGlasses", id: "main") {
            ContentView()
                .environmentObject(vm)
                .onOpenURL { url in
                    NSApp.activate(ignoringOtherApps: true)
                    vm.handle(url: url)
                }
        }
        .commands {
            CommandMenu("Glasses") {
                Button("Show Text") { vm.router.run(.showText) }
                    .keyboardShortcut("t", modifiers: [.command])
                Button("Hide Text") { vm.router.run(.hideText) }
                    .keyboardShortcut("t", modifiers: [.command, .shift])
                Divider()
                Button("Next Page") { vm.router.run(.textPageNext) }
                    .keyboardShortcut("]", modifiers: [.command])
                Button("Previous Page") { vm.router.run(.textPagePrevious) }
                    .keyboardShortcut("[", modifiers: [.command])
                Button("Reload File") { vm.router.run(.textReload) }
                    .keyboardShortcut("r", modifiers: [.command])
                Divider()
                Button("Toggle Border") { vm.router.run(.toggleBorder) }
                    .keyboardShortcut("b", modifiers: [.command])
                Button("Toggle Status Bar") {
                    vm.router.run(.hideStatusBar(!vm.glasses.statusBarHidden))
                }
                .keyboardShortcut("h", modifiers: [.command, .shift])
                Divider()
                Button("Stop All Timers") { vm.router.run(.timerStopAll) }
                    .keyboardShortcut(".", modifiers: [.command])
                Divider()
                Button("Scan / Connect") { vm.router.run(.connectScan) }
                    .keyboardShortcut("k", modifiers: [.command])
                Button("Disconnect") { vm.router.run(.disconnect) }
                    .keyboardShortcut("k", modifiers: [.command, .shift])
            }
        }
    }
}
