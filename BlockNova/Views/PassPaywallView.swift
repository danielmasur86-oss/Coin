import StoreKit
import SwiftUI

/// Ekran subskrypcji Nova Pass. Zawiera wszystko, czego Apple wymaga przy subskrypcjach:
/// cenę i okres, informację o automatycznym odnawianiu, linki do warunków i prywatności, przywracanie.
struct PassPaywallView: View {
    @EnvironmentObject private var player: PlayerData
    @EnvironmentObject private var store: StoreManager
    @Environment(\.dismiss) private var dismiss
    @State private var showManage = false

    private let benefits: [(String, String)] = [
        ("💎", "\(PlayerData.passDailyGems) diamentów codziennie"),
        ("⚡️", "Podwójne XP – szybsze awanse"),
        ("🎁", "Podwójna nagroda dnia"),
        ("❤️", "Darmowa kontynuacja w każdej grze"),
        ("🔓", "Tryby Chaos i Zen odblokowane"),
        ("✨", "Ekskluzywny motyw Złoto")
    ]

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
                    Button("Zamknij") { dismiss() }
                }
            }
            .manageSubscriptionsSheet(isPresented: $showManage)
            .alert("Błąd", isPresented: errorBinding) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(store.errorMessage ?? "")
            }
            .alert("Gotowe!", isPresented: successBinding) {
                Button("Super!", role: .cancel) { dismiss() }
            } message: {
                Text(store.successMessage ?? "")
            }
        }
    }

    @ViewBuilder
    private var purchaseSection: some View {
        if player.state.hasPass {
            Label("Twój Nova Pass jest aktywny", systemImage: "checkmark.seal.fill")
                .font(.headline)
                .foregroundStyle(.green)
            Button("Zarządzaj subskrypcją") { showManage = true }
                .buttonStyle(BigButtonStyle(color: .white.opacity(0.15), textColor: .white))
        } else if let pass = store.novaPass {
            VStack(spacing: 8) {
                if store.passIsEligibleForTrial, let offer = pass.subscription?.introductoryOffer, offer.paymentMode == .freeTrial {
                    Text("\(periodText(offer.period)) za darmo, potem \(pass.displayPrice) / \(periodText(pass.subscription?.subscriptionPeriod))")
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
                    Button(store.passIsEligibleForTrial ? "Wypróbuj za darmo" : "Subskrybuj") {
                        Task { await store.purchase(pass) }
                    }
                    .buttonStyle(BigButtonStyle(color: .gold))
                }
            }
        } else {
            ProgressView("Wczytywanie…").tint(.white).foregroundStyle(.white)
        }
    }

    private var legalSection: some View {
        VStack(spacing: 10) {
            Text("Subskrypcja odnawia się automatycznie, dopóki nie anulujesz jej co najmniej 24 godziny przed końcem okresu. Opłata jest pobierana z konta Apple ID. Anulujesz w Ustawieniach → Apple ID → Subskrypcje.")
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.6))
                .multilineTextAlignment(.center)
            HStack(spacing: 16) {
                Link("Warunki (EULA)", destination: LegalLinks.terms)
                Link("Prywatność", destination: LegalLinks.privacy)
                Button("Przywróć") { Task { await store.restorePurchases() } }
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.white.opacity(0.85))
        }
    }

    private func periodText(_ period: Product.SubscriptionPeriod?) -> String {
        guard let period else { return "" }
        let n = period.value
        switch period.unit {
        case .day: return n == 7 ? "1 tydzień" : "\(n) dni"
        case .week: return n == 1 ? "1 tydzień" : "\(n) tyg."
        case .month: return n == 1 ? "miesiąc" : "\(n) mies."
        case .year: return n == 1 ? "rok" : "\(n) lat"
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
