import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var player: PlayerData
    @EnvironmentObject private var store: StoreManager
    let onPlay: (GameSetup) -> Void

    @State private var showShop = false
    @State private var showPremium = false
    @State private var showDaily = false
    @State private var showSettings = false
    @State private var modeToUnlock: GameMode?

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(spacing: 16) {
                    header
                    logo
                    rewardsRow
                    campaignCard
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(GameMode.allCases.filter { $0 != .campaign }) { mode in
                            modeCard(mode)
                        }
                    }
                    if !player.state.hasVIP || !player.state.hasPass { premiumCard }
                    bottomButtons
                }
                .padding(16)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showShop) { ShopView() }
        .sheet(isPresented: $showPremium) { PassPaywallView() }
        .sheet(isPresented: $showDaily) { DailyRewardView() }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .confirmationDialog(unlockTitle, isPresented: unlockBinding, titleVisibility: .visible) {
            if let mode = modeToUnlock, let price = mode.unlockPrice {
                Button("Odblokuj za \(price) 💎") {
                    if !player.unlock(mode) { showShop = true }
                }
                Button("Odblokuj wszystko z VIP 👑") { showShop = true }
            }
            Button("Anuluj", role: .cancel) {}
        } message: {
            Text("Masz \(player.gems) 💎. VIP i Nova Pass odblokowują wszystkie tryby.")
        }
        .onAppear {
            if player.isDailyRewardAvailable() { showDaily = true }
        }
    }

    // MARK: - Nagłówek

    private var header: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().stroke(.white.opacity(0.15), lineWidth: 5)
                Circle()
                    .trim(from: 0, to: player.levelProgress)
                    .stroke(Color.gem, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(player.playerLevel)")
                    .font(.headline.weight(.black))
                    .foregroundStyle(.white)
            }
            .frame(width: 46, height: 46)
            .accessibilityElement()
            .accessibilityLabel("Poziom gracza \(player.playerLevel)")

            VStack(alignment: .leading, spacing: 2) {
                Text("Poziom \(player.playerLevel)").font(.subheadline.weight(.bold)).foregroundStyle(.white)
                HStack(spacing: 4) {
                    if player.state.hasVIP { badge("VIP", color: .vip) }
                    if player.state.hasPass { badge("PASS", color: .gold) }
                }
            }
            Spacer()
            GemBadge(amount: player.gems) { showShop = true }
        }
    }

    private func badge(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.caption2.weight(.heavy))
            .foregroundStyle(.black)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color, in: Capsule())
    }

    private var logo: some View {
        VStack(spacing: 0) {
            Text("BLOCK")
                .font(.system(size: 44, weight: .black, design: .rounded))
            Text("NOVA")
                .font(.system(size: 56, weight: .black, design: .rounded))
                .offset(y: -10)
        }
        .foregroundStyle(LinearGradient(colors: [.white, Color.gem, Color.hex(0xC77DFF)], startPoint: .top, endPoint: .bottom))
        .shadow(color: Color.gem.opacity(0.6), radius: 18)
        .padding(.top, 4)
        .accessibilityElement()
        .accessibilityLabel("Block Nova")
    }

    @ViewBuilder
    private var rewardsRow: some View {
        if player.isDailyRewardAvailable() {
            Button { showDaily = true } label: {
                rewardButton("🎁", "Nagroda dnia czeka!", "Dzień \(player.nextStreakDay()) z 7")
            }
            .buttonStyle(PressableStyle())
        }
        if player.isPassClaimAvailable() {
            Button { player.claimPassGems() } label: {
                rewardButton("👑", "Nova Pass: odbierz \(PlayerData.passDailyGems) 💎", "Codzienny przydział")
            }
            .buttonStyle(PressableStyle())
        }
    }

    private func rewardButton(_ icon: String, _ title: String, _ subtitle: String) -> some View {
        Card(tint: .gold) {
            HStack {
                Text(icon).font(.largeTitle)
                VStack(alignment: .leading) {
                    Text(title).font(.headline).foregroundStyle(.white)
                    Text(subtitle).font(.caption).foregroundStyle(.white.opacity(0.7))
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(.white.opacity(0.6))
            }
        }
    }

    // MARK: - Tryby

    private var campaignCard: some View {
        NavigationLink {
            CampaignView(onPlay: onPlay)
        } label: {
            Card(tint: .gem) {
                HStack(spacing: 14) {
                    Image(systemName: GameMode.campaign.icon)
                        .font(.system(size: 34))
                        .foregroundStyle(Color.gem)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Kampania").font(.title2.weight(.black)).foregroundStyle(.white)
                        Text(GameMode.campaign.subtitle).font(.subheadline).foregroundStyle(.white.opacity(0.7))
                        Label("\(player.totalStars) / \(CampaignLevel.all.count * 3)", systemImage: "star.fill")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Color.gold)
                    }
                    Spacer()
                    Image(systemName: "play.circle.fill")
                        .font(.system(size: 40))
                        .foregroundStyle(Color.gem)
                }
            }
        }
        .buttonStyle(PressableStyle())
    }

    private func modeCard(_ mode: GameMode) -> some View {
        let unlocked = player.isUnlocked(mode)
        return Button {
            if unlocked {
                onPlay(GameSetup(mode: mode))
            } else {
                modeToUnlock = mode
            }
        } label: {
            Card(tint: unlocked ? .white : .vip) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Image(systemName: mode.icon).font(.title2).foregroundStyle(unlocked ? Color.gem : Color.vip)
                        Spacer()
                        if !unlocked {
                            Image(systemName: "lock.fill").foregroundStyle(Color.vip)
                        } else if mode == .daily && player.isDailyChallengeRewardAvailable {
                            Text("+30 💎").font(.caption2.weight(.heavy)).foregroundStyle(Color.gem)
                        }
                    }
                    Text(mode.title).font(.headline).foregroundStyle(.white)
                    Text(mode.subtitle)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.65))
                        .lineLimit(2, reservesSpace: true)
                    Text(bestText(mode))
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .foregroundStyle(Color.gold)
                }
            }
        }
        .buttonStyle(PressableStyle())
    }

    private func bestText(_ mode: GameMode) -> String {
        if !player.isUnlocked(mode), let price = mode.unlockPrice { return "🔒 \(price) 💎 lub VIP" }
        guard let best = player.best(mode) else { return "Brak rekordu" }
        if mode.bestIsTime { return "Rekord: " + GameController.preciseTime(Double(best) / 1_000) }
        return "Rekord: \(best.formatted())"
    }

    private var unlockTitle: String {
        modeToUnlock.map { "Tryb \($0.title)" } ?? ""
    }

    private var unlockBinding: Binding<Bool> {
        Binding(get: { modeToUnlock != nil }, set: { if !$0 { modeToUnlock = nil } })
    }

    // MARK: - Premium i dół

    private var premiumCard: some View {
        Button { showPremium = true } label: {
            Card(tint: .vip) {
                HStack(spacing: 14) {
                    Text("👑").font(.system(size: 40))
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Nova Pass").font(.title3.weight(.black)).foregroundStyle(.white)
                        Text("\(PlayerData.passDailyGems) 💎 codziennie, ×2 XP, złoty motyw, darmowa kontynuacja")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.8))
                        if store.passIsEligibleForTrial {
                            Text("Wypróbuj za darmo")
                                .font(.caption.weight(.heavy))
                                .foregroundStyle(Color.gold)
                        }
                    }
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(.white.opacity(0.6))
                }
            }
        }
        .buttonStyle(PressableStyle())
    }

    private var bottomButtons: some View {
        HStack(spacing: 12) {
            bottomButton("Sklep", icon: "bag.fill") { showShop = true }
            bottomButton("Nagrody", icon: "gift.fill") { showDaily = true }
            bottomButton("Ustawienia", icon: "gearshape.fill") { showSettings = true }
        }
    }

    private func bottomButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon).font(.title3)
                Text(title).font(.caption.weight(.bold))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 64)
            .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(PressableStyle())
    }
}
