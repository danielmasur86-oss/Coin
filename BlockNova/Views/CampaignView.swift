import SwiftUI

struct CampaignView: View {
    @EnvironmentObject private var player: PlayerData
    let onPlay: (GameSetup) -> Void
    @State private var showShop = false

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 5)

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(spacing: 20) {
                    HStack {
                        Label("\(player.totalStars)", systemImage: "star.fill")
                            .font(.headline)
                            .foregroundStyle(Color.gold)
                        Spacer()
                        GemBadge(amount: player.gems) { showShop = true }
                    }
                    ForEach(CampaignLevel.worlds) { world in
                        worldSection(world)
                    }
                }
                .padding(16)
            }
        }
        .navigationTitle(GameMode.campaign.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .sheet(isPresented: $showShop) { ShopView() }
    }

    private func worldSection(_ world: World) -> some View {
        let unlocked = player.isWorldUnlocked(world)
        return Card(tint: unlocked ? .gem : .white) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Image(systemName: world.icon).foregroundStyle(Color.gem)
                    Text(world.name).font(.title3.weight(.black)).foregroundStyle(.white)
                    Spacer()
                    let earned = world.levels.reduce(0) { $0 + player.stars(for: $1) }
                    Label("\(earned)/\(CampaignLevel.perWorld * 3)", systemImage: "star.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.gold)
                }

                if unlocked {
                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(world.levels) { level in
                            levelButton(level)
                        }
                    }
                } else {
                    VStack(alignment: .leading, spacing: 10) {
                        Label(tr("camp.unlockReq", ["n": world.starsRequired, "h": player.totalStars]),
                              systemImage: "lock.fill")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.85))
                        Button(tr("camp.unlockVIP")) { showShop = true }
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(Color.vip)
                    }
                }
            }
        }
    }

    private func levelButton(_ level: CampaignLevel) -> some View {
        let unlocked = player.isLevelUnlocked(level)
        let stars = player.stars(for: level)
        return Button {
            onPlay(GameSetup(mode: .campaign, level: level))
        } label: {
            VStack(spacing: 4) {
                if unlocked {
                    Text("\(level.number)")
                        .font(.headline.weight(.black))
                        .foregroundStyle(.white)
                    StarsView(stars: stars, size: 8)
                } else {
                    Image(systemName: "lock.fill")
                        .foregroundStyle(.white.opacity(0.4))
                }
            }
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(stars > 0 ? Color.gem.opacity(0.25) : .white.opacity(unlocked ? 0.12 : 0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(unlocked && stars == 0 ? Color.gem : .clear, lineWidth: 2)
            )
        }
        .buttonStyle(PressableStyle())
        .disabled(!unlocked)
        .accessibilityLabel(unlocked ? tr("camp.levelA11y", ["n": level.number, "s": stars]) : tr("camp.lockedA11y", ["n": level.number]))
    }
}
