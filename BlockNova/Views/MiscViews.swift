import SwiftUI

/// Nagroda za codzienne logowanie – 7 dni z rzędu.
struct DailyRewardView: View {
    @EnvironmentObject private var player: PlayerData
    @Environment(\.dismiss) private var dismiss
    @State private var claimed: Int?

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 4)

    var body: some View {
        ZStack {
            AppBackground()
            VStack(spacing: 20) {
                Text("🎁 Nagroda dnia")
                    .font(.largeTitle.weight(.black))
                    .foregroundStyle(.white)
                Text("Wracaj codziennie – im dłuższa seria, tym większa nagroda!")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.8))
                    .multilineTextAlignment(.center)

                let today = player.nextStreakDay()
                let available = player.isDailyRewardAvailable()
                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(1...7, id: \.self) { day in
                        dayTile(day, today: today, available: available)
                    }
                }

                if let claimed {
                    Text("+\(claimed) 💎").font(.system(size: 44, weight: .black)).foregroundStyle(Color.gem)
                    Button("Super!") { dismiss() }.buttonStyle(BigButtonStyle())
                } else if available {
                    Button("Odbierz") {
                        withAnimation(.spring()) { claimed = player.claimDailyReward() }
                        Haptics.success()
                    }
                    .buttonStyle(BigButtonStyle(color: .gold))
                    if player.state.hasPass {
                        Text("Nova Pass: nagroda ×2 ✨").font(.footnote.weight(.bold)).foregroundStyle(Color.gold)
                    }
                } else {
                    Text("Wróć jutro po kolejną nagrodę!").foregroundStyle(.white.opacity(0.8))
                    Button("Zamknij") { dismiss() }
                        .buttonStyle(BigButtonStyle(color: .white.opacity(0.15), textColor: .white))
                }
            }
            .padding(24)
        }
        .presentationDetents([.medium, .large])
    }

    private func dayTile(_ day: Int, today: Int, available: Bool) -> some View {
        let done = day < today || (day == today && !available) || (day == today && claimed != nil)
        let current = day == today && available && claimed == nil
        return VStack(spacing: 4) {
            Text("Dzień \(day)").font(.caption2.weight(.bold)).foregroundStyle(.white.opacity(0.7))
            Text(day == 7 ? "🎉" : "💎").font(.title2)
            Text("\(PlayerData.dailyRewards[day - 1])").font(.caption.weight(.heavy)).foregroundStyle(.white)
        }
        .frame(maxWidth: .infinity, minHeight: 78)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(done ? Color.gem.opacity(0.3) : .white.opacity(current ? 0.2 : 0.07))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12).stroke(current ? Color.gold : .clear, lineWidth: 2)
        )
        .overlay(alignment: .topTrailing) {
            if done {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).padding(4)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct SettingsView: View {
    @EnvironmentObject private var player: PlayerData
    @EnvironmentObject private var store: StoreManager
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Rozgrywka") {
                    Toggle("Przyciski sterowania", isOn: Binding(get: { player.state.showButtons }, set: { player.setShowButtons($0) }))
                    Toggle("Cień lądowania klocka", isOn: Binding(get: { player.state.showGhost }, set: { player.setShowGhost($0) }))
                    Toggle("Wibracje", isOn: Binding(get: { player.state.haptics }, set: { player.setHaptics($0) }))
                }

                Section("Jak grać") {
                    Text("Ułóż spadające klocki tak, by wypełnić cały wiersz – wtedy znika. Im więcej wierszy naraz, tym więcej punktów. 4 wiersze naraz to NOVA!")
                    Text("👆 Dotknij – obrót · ↔️ Przesuń – ruch · ⬇️ Przeciągnij – szybciej · Machnij w dół – zrzut · Machnij w górę – schowek")
                }
                .font(.footnote)

                Section("Zakupy") {
                    Button("Przywróć zakupy") { Task { await store.restorePurchases() } }
                    Link("Warunki korzystania (EULA)", destination: LegalLinks.terms)
                    Link("Polityka prywatności", destination: LegalLinks.privacy)
                }

                Section {
                    HStack {
                        Text("Wersja")
                        Spacer()
                        Text(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Ustawienia")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Gotowe") { dismiss() }
                }
            }
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var player: PlayerData
    @EnvironmentObject private var store: StoreManager
    @State private var game: GameSetup?

    var body: some View {
        NavigationStack {
            HomeView(onPlay: { game = $0 })
        }
        .fullScreenCover(item: $game) { setup in
            GameScreen(
                setup: setup,
                player: player,
                onExit: { game = nil },
                onPlayLevel: { level in game = GameSetup(mode: .campaign, level: level) }
            )
            .id(setup.id)
            .environmentObject(player)
            .environmentObject(store)
        }
    }
}
