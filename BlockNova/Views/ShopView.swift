import StoreKit
import SwiftUI

struct ShopView: View {
    @EnvironmentObject private var player: PlayerData
    @EnvironmentObject private var store: StoreManager
    @Environment(\.dismiss) private var dismiss
    @State private var showPass = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        Text(tr("shop.yourGems"))
                        Spacer()
                        GemBadge(amount: player.gems)
                    }
                }

                specialOffers

                Section {
                    if store.gemPacks.isEmpty {
                        storeUnavailableRow
                    } else {
                        ForEach(Array(store.gemPacks.enumerated()), id: \.element.id) { index, product in
                            productRow(product, icon: gemIcon(index), tag: gemTag(index))
                        }
                    }
                } header: {
                    Text(tr("shop.gems"))
                } footer: {
                    Text(tr("shop.gemsFooter"))
                }

                Section(tr("shop.boosters")) {
                    ForEach(Booster.allCases) { boosterRow($0) }
                }

                Section(tr("shop.themes")) {
                    ForEach(BlockTheme.all) { themeRow($0) }
                }

                Section {
                    Button(tr("shop.restore")) {
                        Task { await store.restorePurchases() }
                    }
                    Link(tr("shop.terms"), destination: LegalLinks.terms)
                    Link(tr("shop.privacy"), destination: LegalLinks.privacy)
                }
            }
            .navigationTitle(tr("home.shop"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("common.done")) { dismiss() }
                }
            }
            .sheet(isPresented: $showPass) { PassPaywallView() }
            .alert(tr("common.error"), isPresented: errorBinding) {
                Button(tr("common.ok"), role: .cancel) {}
            } message: {
                Text(store.errorMessage ?? "")
            }
            .alert(tr("common.success"), isPresented: successBinding) {
                Button(tr("common.great"), role: .cancel) {}
            } message: {
                Text(store.successMessage ?? "")
            }
        }
    }

    // MARK: - Oferty specjalne

    @ViewBuilder
    private var specialOffers: some View {
        Section {
            if let starter = store.starterPack, !store.isOwned(starter) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("🚀").font(.largeTitle)
                        VStack(alignment: .leading) {
                            HStack {
                                Text(tr("shop.starter")).font(.headline)
                                Text("−70%")
                                    .font(.caption2.weight(.heavy))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 6).padding(.vertical, 2)
                                    .background(.red, in: Capsule())
                            }
                            Text(tr("shop.starterDesc", ["n": StoreManager.ProductID.starterGems]))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    buyButton(starter, full: true)
                }
                .padding(.vertical, 4)
            }

            if let vip = store.vip {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("👑").font(.largeTitle)
                        VStack(alignment: .leading) {
                            Text(tr("shop.vipTitle")).font(.headline)
                            Text(tr("shop.vipDesc"))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    if store.isOwned(vip) {
                        Label(tr("shop.haveVIP"), systemImage: "checkmark.seal.fill").foregroundStyle(.green)
                    } else {
                        buyButton(vip, full: true)
                    }
                }
                .padding(.vertical, 4)
            }

            Button {
                showPass = true
            } label: {
                HStack {
                    Text("✨").font(.largeTitle)
                    VStack(alignment: .leading) {
                        Text("Nova Pass").font(.headline).foregroundStyle(.primary)
                        Text(player.state.hasPass
                             ? tr("shop.passActive")
                             : tr("shop.passDesc", ["n": PlayerData.passDailyGems]))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(.secondary)
                }
            }
        } header: {
            Text(tr("shop.special"))
        }
    }

    // MARK: - Wiersze

    private func productRow(_ product: Product, icon: String, tag: String?) -> some View {
        HStack(spacing: 14) {
            Text(icon).font(.largeTitle)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(store.gemAmount(for: product).map { tr("shop.gemPack", ["n": $0]) } ?? product.displayName)
                        .font(.headline)
                    if let tag {
                        Text(tag)
                            .font(.caption2.weight(.heavy))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Color.gold, in: Capsule())
                    }
                }
            }
            Spacer()
            buyButton(product, full: false)
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private func buyButton(_ product: Product, full: Bool) -> some View {
        if store.purchasingID == product.id {
            ProgressView().frame(maxWidth: full ? .infinity : nil)
        } else {
            Button {
                Task { await store.purchase(product) }
            } label: {
                Text(product.displayPrice)
                    .font(.headline)
                    .frame(maxWidth: full ? .infinity : nil)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color.gem)
            .foregroundStyle(.black)
            .disabled(store.purchasingID != nil)
        }
    }

    private func boosterRow(_ booster: Booster) -> some View {
        HStack(spacing: 14) {
            Text(booster.emoji).font(.largeTitle)
            VStack(alignment: .leading, spacing: 2) {
                Text(tr("shop.boosterHave", ["name": booster.name, "n": player.boosterCount(booster)])).font(.headline)
                Text(booster.info).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button("\(booster.price) 💎") {
                if player.buyBooster(booster) { SoundFX.shared.play(.coin) }
            }
                .buttonStyle(.bordered)
                .disabled(player.gems < booster.price)
        }
    }

    private func themeRow(_ theme: BlockTheme) -> some View {
        let owned = player.owns(theme)
        let selected = player.state.selectedTheme == theme.id
        return HStack(spacing: 12) {
            HStack(spacing: 3) {
                ForEach(0..<4, id: \.self) { i in
                    RoundedRectangle(cornerRadius: theme.style == .pixel ? 1 : 4)
                        .fill(theme.color(i))
                        .frame(width: 14, height: 14)
                }
            }
            .padding(6)
            .background(theme.boardColor, in: RoundedRectangle(cornerRadius: 8))
            .accessibilityHidden(true)

            Text(theme.name).font(.headline)
            Spacer()
            if selected {
                Text(tr("shop.selected")).font(.subheadline.weight(.semibold)).foregroundStyle(.green)
            } else if owned {
                Button(tr("shop.select")) { player.select(theme) }.buttonStyle(.bordered)
            } else {
                switch theme.requirement {
                case .gems(let price):
                    Button("\(price) 💎") { player.buyTheme(theme) }
                        .buttonStyle(.bordered)
                        .disabled(player.gems < price)
                case .vip: Text("VIP 👑").font(.subheadline.weight(.bold)).foregroundStyle(Color.vip)
                case .pass: Text("Nova Pass ✨").font(.subheadline.weight(.bold)).foregroundStyle(Color.gold)
                case .starter: Text(tr("shop.starter")).font(.caption.weight(.bold)).foregroundStyle(.secondary)
                case .free: EmptyView()
                }
            }
        }
    }

    private var storeUnavailableRow: some View {
        HStack {
            if store.isLoading {
                ProgressView()
                Text(tr("shop.loading")).foregroundStyle(.secondary)
            } else {
                Text(tr("shop.unavailable")).foregroundStyle(.secondary)
                Spacer()
                Button(tr("shop.retry")) { Task { await store.loadProducts() } }
            }
        }
    }

    private func gemIcon(_ index: Int) -> String { ["💎", "💰", "🏆", "🏦"][min(index, 3)] }

    private func gemTag(_ index: Int) -> String? {
        switch index {
        case 1: return tr("shop.popular")
        case 3: return tr("shop.bestValue")
        default: return nil
        }
    }

    // MARK: - Alerty

    private var errorBinding: Binding<Bool> {
        Binding(get: { store.errorMessage != nil }, set: { if !$0 { store.errorMessage = nil } })
    }

    private var successBinding: Binding<Bool> {
        Binding(get: { store.successMessage != nil }, set: { if !$0 { store.successMessage = nil } })
    }
}
