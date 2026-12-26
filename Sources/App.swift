import SwiftUI

@main
struct AuvaMiniApp: App {
    @StateObject private var player = Player()
    @StateObject private var library = LocalLibrary()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(player)
                .environmentObject(library)
        }
    }
}
