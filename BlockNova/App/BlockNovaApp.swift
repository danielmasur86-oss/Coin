import SwiftUI

@main
struct BlockNovaApp: App {
    @StateObject private var player = PlayerData.shared
    @StateObject private var store = StoreManager(player: PlayerData.shared)
    @StateObject private var language = LanguageStore.shared

    init() {
        SoundFX.shared.prepare(enabled: PlayerData.shared.state.sound)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                // Zmiana języka przebudowuje cały interfejs.
                .id(language.code)
                .environment(\.locale, language.locale)
                .environmentObject(player)
                .environmentObject(store)
                .environmentObject(language)
                .preferredColorScheme(.dark)
                .tint(Color.gem)
        }
    }
}
