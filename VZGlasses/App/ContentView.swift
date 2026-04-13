import SwiftUI

struct ContentView: View {
    @EnvironmentObject var vm: AppViewModel

    var body: some View {
        HStack(spacing: 0) {
            TextColumn()
            Divider()
            MarkdownColumn()
            Divider()
            TimersColumn()
            Divider()
            StatusColumn()
        }
        .frame(minWidth: 1180, minHeight: 720)
        .onAppear { vm.startUp() }
        .onDisappear { vm.shutdown() }
    }
}
