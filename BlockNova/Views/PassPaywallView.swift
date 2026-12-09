import StoreKit
import SwiftUI

/// Ekran subskrypcji Nova Pass. Zawiera wszystko, czego Apple wymaga przy subskrypcjach:
/// cenę i okres, informację o automatycznym odnawianiu, linki do warunków i prywatności, przywracanie.
struct PassPaywallView: View {
    @EnvironmentObject private var player: PlayerData
    @EnvironmentObject private var store: StoreManager
    @Environment(\.dismiss) private var dismiss
    @State private var showManage = false

    private var benefits: [(String, String)] {
        [
            ("💎", tr("pass.b1", ["n": PlayerData.passDailyGems])),
            ("⚡️", tr("pass.b2")),
            ("🎁", tr("pass.b3")),
            ("❤️", tr("pass.b4")),
            ("🔓", tr("pass.b5")),
            ("✨", tr("pass.b6"))
        ]
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground(colors: BlockTheme.gold.background)
                ScrollView {
                    VStack(spacing: 18) {
                        Text("👑").font(.system(size: 72))
                        Text("Nova Pass")
                            .font(.system(size: 40, weight: .black, design: .rounded))
                            .foregroundStyle(Color.gold)

                        VStack(alignment: .leading, spacing: 12) {
                            ForEach(benefits, id: \.1) { item in
                                HStack(spacing: 12) {
                                    Text(item.0).font(.title2)
                                    Text(item.1).font(.headline).foregroundStyle(.white)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(20)
                        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 20))

                        purchaseSection
                        legalSection
                    }
                    .padding(20)
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("common.close")) { dismiss() }
                }
            }
            .manageSubscriptionsSheet(isPresented: $showManage)
            .alert(tr("common.error"), isPresented: errorBinding) {
                Button(tr("common.ok"), role: .cancel) {}
            } message: {
                Text(store.errorMessage ?? "")
            }
            .alert(tr("common.success"), isPresented: successBinding) {
                Button(tr("common.great"), role: .cancel) { dismiss() }
            } message: {
                Text(store.successMessage ?? "")
            }
        }
    }

    @ViewBuilder
    private var purchaseSection: some View {
        if player.state.hasPass {
            Label(tr("pass.active"), systemImage: "checkmark.seal.fill")
                .font(.headline)
                .foregroundStyle(.green)
            Button(tr("pass.manage")) { showManage = true }
                .buttonStyle(BigButtonStyle(color: .white.opacity(0.15), textColor: .white))
        } else if let pass = store.novaPass {
            VStack(spacing: 8) {
                if store.passIsEligibleForTrial, let offer = pass.subscription?.introductoryOffer, offer.paymentMode == .freeTrial {
                    Text(tr("pass.trialThen", ["trial": periodText(offer.period), "price": pass.displayPrice, "period": periodText(pass.subscription?.subscriptionPeriod)]))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                } else {
                    Text("\(pass.displayPrice) / \(periodText(pass.subscription?.subscriptionPeriod))")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.white)
                }

                if store.purchasingID == pass.id {
                    ProgressView().frame(height: 54)
                } else {
                    Button(store.passIsEligibleForTrial ? tr("home.tryFree") : tr("pass.subscribe")) {
                        Task { await store.purchase(pass) }
                    }
                    .buttonStyle(BigButtonStyle(color: .gold))
                }
            }
        } else {
            ProgressView(tr("common.loading")).tint(.white).foregroundStyle(.white)
        }
    }

    private var legalSection: some View {
        VStack(spacing: 10) {
            Text(tr("pass.legal"))
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.6))
                .multilineTextAlignment(.center)
            HStack(spacing: 16) {
                Link(tr("pass.terms"), destination: LegalLinks.terms)
                Link(tr("pass.privacy"), destination: LegalLinks.privacy)
                Button(tr("pass.restore")) { Task { await store.restorePurchases() } }
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.white.opacity(0.85))
        }
    }

    private func periodText(_ period: Product.SubscriptionPeriod?) -> String {
        guard let period else { return "" }
        let n = period.value
        switch period.unit {
        case .day: return n == 7 ? tr("period.week") : tr("period.days", ["n": n])
        case .week: return n == 1 ? tr("period.week") : tr("period.weeks", ["n": n])
        case .month: return n == 1 ? tr("period.month") : tr("period.months", ["n": n])
        case .year: return n == 1 ? tr("period.year") : tr("period.years", ["n": n])
        @unknown default: return ""
        }
    }

    private var errorBinding: Binding<Bool> {
        Binding(get: { store.errorMessage != nil }, set: { if !$0 { store.errorMessage = nil } })
    }

    private var successBinding: Binding<Bool> {
        Binding(get: { store.successMessage != nil }, set: { if !$0 { store.successMessage = nil } })
    }
}
