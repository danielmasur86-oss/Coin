import StoreKit

/// Mikropłatności (StoreKit 2).
/// Identyfikatory produktów MUSZĄ być identyczne z tymi w App Store Connect.
@MainActor
final class StoreManager: ObservableObject {

    enum ProductID {
        static let prefix = "com.twojafirma.blocknova."
        static let gems120 = prefix + "gems120"
        static let gems650 = prefix + "gems650"
        static let gems1400 = prefix + "gems1400"
        static let gems4000 = prefix + "gems4000"
        static let starterPack = prefix + "starterpack"
        static let vip = prefix + "vip"
        static let novaPass = prefix + "novapass.monthly"

        /// Ile diamentów daje każdy pakiet konsumowalny.
        static let gemAmounts: [String: Int] = [
            gems120: 120,
            gems650: 650,
            gems1400: 1_400,
            gems4000: 4_000
        ]

        static let starterGems = 500
        static let all = [gems120, gems650, gems1400, gems4000, starterPack, vip, novaPass]
    }

    @Published private(set) var gemPacks: [Product] = []
    @Published private(set) var starterPack: Product?
    @Published private(set) var vip: Product?
    @Published private(set) var novaPass: Product?
    @Published private(set) var isLoading = false
    @Published private(set) var purchasingID: String?
    @Published private(set) var passIsEligibleForTrial = false
    @Published var errorMessage: String?
    @Published var successMessage: String?

    private let player: PlayerData
    private var updatesTask: Task<Void, Never>?

    init(player: PlayerData) {
        self.player = player
        updatesTask = listenForTransactions()
        Task {
            await loadProducts()
            await refreshEntitlements()
        }
    }

    // MARK: - Produkty

    func loadProducts() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let products = try await Product.products(for: ProductID.all)
            gemPacks = products.filter { $0.type == .consumable }.sorted { $0.price < $1.price }
            starterPack = products.first { $0.id == ProductID.starterPack }
            vip = products.first { $0.id == ProductID.vip }
            novaPass = products.first { $0.id == ProductID.novaPass }
            if let subscription = novaPass?.subscription {
                passIsEligibleForTrial = await subscription.isEligibleForIntroOffer
            }
        } catch {
            errorMessage = "Nie udało się wczytać sklepu: \(error.localizedDescription)"
        }
    }

    func gemAmount(for product: Product) -> Int? { ProductID.gemAmounts[product.id] }

    // MARK: - Zakup

    func purchase(_ product: Product) async {
        guard purchasingID == nil else { return }
        purchasingID = product.id
        defer { purchasingID = nil }

        do {
            switch try await product.purchase() {
            case .success(let verification):
                let transaction = try checkVerified(verification)
                apply(transaction)
                await transaction.finish()
                await refreshEntitlements()
                successMessage = message(for: product)
            case .pending:
                successMessage = "Zakup czeka na zatwierdzenie (np. przez rodzica)."
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            errorMessage = "Zakup nie powiódł się: \(error.localizedDescription)"
        }
    }

    private func message(for product: Product) -> String {
        if let gems = gemAmount(for: product) { return "Dodano \(gems) 💎!" }
        switch product.id {
        case ProductID.starterPack: return "Pakiet startowy odebrany: \(ProductID.starterGems) 💎, boostery i motyw Pastele!"
        case ProductID.vip: return "Witaj w VIP! Podwójne diamenty i wszystkie tryby odblokowane. 👑"
        case ProductID.novaPass: return "Nova Pass aktywny! Odbieraj codziennie \(PlayerData.passDailyGems) 💎."
        default: return "Odblokowano: \(product.displayName)"
        }
    }

    /// Wymagane przez Apple dla produktów niekonsumowalnych i subskrypcji.
    func restorePurchases() async {
        do {
            try await AppStore.sync()
            await refreshEntitlements()
            let s = player.state
            successMessage = (s.hasVIP || s.hasPass || s.hasStarter)
                ? "Zakupy zostały przywrócone."
                : "Nie znaleziono zakupów do przywrócenia."
        } catch {
            errorMessage = "Nie udało się przywrócić zakupów: \(error.localizedDescription)"
        }
    }

    func isOwned(_ product: Product) -> Bool {
        switch product.id {
        case ProductID.vip: return player.state.hasVIP
        case ProductID.starterPack: return player.state.hasStarter
        case ProductID.novaPass: return player.state.hasPass
        default: return false
        }
    }

    // MARK: - Uprawnienia

    func refreshEntitlements() async {
        var vip = false
        var pass = false
        var starter = false
        for await result in Transaction.currentEntitlements {
            guard case .verified(let t) = result, t.revocationDate == nil else { continue }
            switch t.productID {
            case ProductID.vip: vip = true
            case ProductID.starterPack: starter = true
            case ProductID.novaPass:
                if let expiration = t.expirationDate, expiration < .now { break }
                pass = true
            default: break
            }
        }
        player.setEntitlements(vip: vip, pass: pass, starter: starter)
    }

    /// Transakcje spoza aplikacji: Ask to Buy, odnowienia subskrypcji, zwroty, inne urządzenia.
    private func listenForTransactions() -> Task<Void, Never> {
        Task { [weak self] in
            for await result in Transaction.updates {
                guard let self else { return }
                if case .verified(let transaction) = result {
                    self.apply(transaction)
                    await transaction.finish()
                    await self.refreshEntitlements()
                }
            }
        }
    }

    private func apply(_ transaction: Transaction) {
        guard transaction.revocationDate == nil else { return }

        if let gems = ProductID.gemAmounts[transaction.productID] {
            player.creditOnce(transactionID: transaction.id) { $0.gems += gems }
        } else if transaction.productID == ProductID.starterPack {
            // Zawartość pakietu naliczana raz (klucz: oryginalna transakcja).
            player.creditOnce(transactionID: transaction.originalID) { state in
                state.gems += ProductID.starterGems
                for booster in Booster.allCases {
                    state.boosters[booster.rawValue, default: 0] += 3
                }
                state.ownedThemes.insert(BlockTheme.pastel.id)
                state.hasStarter = true
            }
        }
    }

    private func checkVerified<T>(_ result: VerificationResult<T>) throws -> T {
        switch result {
        case .unverified(_, let error): throw error
        case .verified(let value): return value
        }
    }
}
