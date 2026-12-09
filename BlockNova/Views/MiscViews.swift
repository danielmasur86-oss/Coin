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
                Text(tr("daily.title"))
                    .font(.largeTitle.weight(.black))
                    .foregroundStyle(.white)
                Text(tr("daily.sub"))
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
                    Button(tr("common.great")) { dismiss() }.buttonStyle(BigButtonStyle())
                } else if available {
                    Button(tr("daily.claim")) {
                        withAnimation(.spring()) { claimed = player.claimDailyReward() }
                        Haptics.success()
                        SoundFX.shared.play(.coin)
                    }
                    .buttonStyle(BigButtonStyle(color: .gold))
                    if player.state.hasPass {
                        Text(tr("daily.passX2")).font(.footnote.weight(.bold)).foregroundStyle(Color.gold)
                    }
                } else {
                    Text(tr("daily.tomorrow")).foregroundStyle(.white.opacity(0.8))
                    Button(tr("common.close")) { dismiss() }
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
            Text(tr("daily.day", ["n": day])).font(.caption2.weight(.bold)).foregroundStyle(.white.opacity(0.7))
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
    @EnvironmentObject private var language: LanguageStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(tr("set.language"), selection: Binding(get: { language.preference }, set: { language.choose($0) })) {
                        Text(tr("set.system")).tag("")
                        ForEach(L10n.languages) { lang in
                            Text(lang.name).tag(lang.code)
                        }
                    }
                    .pickerStyle(.menu)
                }

                Section(tr("set.gameplay")) {
                    Toggle(tr("set.buttons"), isOn: Binding(get: { player.state.showButtons }, set: { player.setShowButtons($0) }))
                    Toggle(tr("set.ghost"), isOn: Binding(get: { player.state.showGhost }, set: { player.setShowGhost($0) }))
                    Toggle(tr("set.sound"), isOn: Binding(get: { player.state.sound }, set: { player.setSound($0) }))
                    Toggle(tr("set.haptics"), isOn: Binding(get: { player.state.haptics }, set: { player.setHaptics($0) }))
                }

                Section(tr("set.howTo")) {
                    Text(tr("set.howToText"))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(tr("help.tap"))
                        Text(tr("help.swipe"))
                        Text(tr("help.flick"))
                        Text(tr("help.up"))
                    }
                }
                .font(.footnote)

                Section(tr("set.purchases")) {
                    Button(tr("shop.restore")) { Task { await store.restorePurchases() } }
                    Link(tr("shop.terms"), destination: LegalLinks.terms)
                    Link(tr("shop.privacy"), destination: LegalLinks.privacy)
                }

                Section {
                    HStack {
                        Text(tr("set.version"))
                        Spacer()
                        Text(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle(tr("home.settings"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("common.done")) { dismiss() }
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
