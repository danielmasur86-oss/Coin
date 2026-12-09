import SwiftUI

@main
struct BlockNovaApp: App {
    @StateObject private var player = PlayerData.shared
    @StateObject private var store = StoreManager(player: PlayerData.shared)

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(player)
                .environmentObject(store)
                .preferredColorScheme(.dark)
                .tint(Color.gem)
        }
    }
}
