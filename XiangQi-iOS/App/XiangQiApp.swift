import SwiftUI

@main
struct XiangQiApp: App {
    @State private var vm = GameViewModel()

    var body: some Scene {
        WindowGroup {
            MatchView()
                .environment(vm)
        }
    }
}
