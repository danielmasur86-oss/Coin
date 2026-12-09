import Foundation

/// Wszystko, co zapisujemy o graczu (lokalnie, w UserDefaults jako JSON).
struct SaveState: Codable {
    var gems = 150
    var xp = 0
    var ownedThemes: Set<String> = ["neon"]
    var selectedTheme = "neon"
    var boosters: [String: Int] = ["bomb": 1, "laser": 1, "slow": 1, "line": 2]
    var campaignStars: [String: Int] = [:]     // numer poziomu -> gwiazdki
    var bests: [String: Int] = [:]             // tryb -> rekord (sprint: czas w ms)
    var unlockedModes: Set<String> = []
    var dailyStreak = 0
    var lastDailyClaim: Date?
    var lastPassClaim: Date?
    var lastDailyChallenge: String?
    var processedTransactions: Set<String> = []
    var hasVIP = false
    var hasPass = false
    var hasStarter = false
    var haptics = true
    var sound = true
    var showButtons = true
    var showGhost = true

    init() {}

    /// Odczyt odporny na nowe pola: brakujący klucz = wartość domyślna (stare zapisy nadal działają).
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = SaveState()
        gems = try c.decodeIfPresent(Int.self, forKey: .gems) ?? d.gems
        xp = try c.decodeIfPresent(Int.self, forKey: .xp) ?? d.xp
        ownedThemes = try c.decodeIfPresent(Set<String>.self, forKey: .ownedThemes) ?? d.ownedThemes
        selectedTheme = try c.decodeIfPresent(String.self, forKey: .selectedTheme) ?? d.selectedTheme
        boosters = try c.decodeIfPresent([String: Int].self, forKey: .boosters) ?? d.boosters
        campaignStars = try c.decodeIfPresent([String: Int].self, forKey: .campaignStars) ?? d.campaignStars
        bests = try c.decodeIfPresent([String: Int].self, forKey: .bests) ?? d.bests
        unlockedModes = try c.decodeIfPresent(Set<String>.self, forKey: .unlockedModes) ?? d.unlockedModes
        dailyStreak = try c.decodeIfPresent(Int.self, forKey: .dailyStreak) ?? d.dailyStreak
        lastDailyClaim = try c.decodeIfPresent(Date.self, forKey: .lastDailyClaim)
        lastPassClaim = try c.decodeIfPresent(Date.self, forKey: .lastPassClaim)
        lastDailyChallenge = try c.decodeIfPresent(String.self, forKey: .lastDailyChallenge)
        processedTransactions = try c.decodeIfPresent(Set<String>.self, forKey: .processedTransactions) ?? d.processedTransactions
        hasVIP = try c.decodeIfPresent(Bool.self, forKey: .hasVIP) ?? d.hasVIP
        hasPass = try c.decodeIfPresent(Bool.self, forKey: .hasPass) ?? d.hasPass
        hasStarter = try c.decodeIfPresent(Bool.self, forKey: .hasStarter) ?? d.hasStarter
        haptics = try c.decodeIfPresent(Bool.self, forKey: .haptics) ?? d.haptics
        sound = try c.decodeIfPresent(Bool.self, forKey: .sound) ?? d.sound
        showButtons = try c.decodeIfPresent(Bool.self, forKey: .showButtons) ?? d.showButtons
        showGhost = try c.decodeIfPresent(Bool.self, forKey: .showGhost) ?? d.showGhost
    }
}

/// Stan gracza dostępny w całej aplikacji.
@MainActor
final class PlayerData: ObservableObject {
    static let shared = PlayerData()

    private static let key = "blocknova.save.v1"
    private let defaults: UserDefaults

    @Published private(set) var state: SaveState {
        didSet { save() }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.key),
           let decoded = try? JSONDecoder().decode(SaveState.self, from: data) {
            state = decoded
        } else {
            state = SaveState()
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(state) {
            defaults.set(data, forKey: Self.key)
        }
    }

    // MARK: - Diamenty

    var gems: Int { state.gems }
    var gemMultiplier: Int { state.hasVIP ? 2 : 1 }

    func addGems(_ amount: Int) {
        guard amount > 0 else { return }
        state.gems += amount
    }

    @discardableResult
    func spendGems(_ amount: Int) -> Bool {
        guard amount >= 0, state.gems >= amount else { return false }
        state.gems -= amount
        return true
    }

    /// Nalicza zakup tylko raz na transakcję – ochrona przed podwójnym dodaniem.
    @discardableResult
    func creditOnce(transactionID: UInt64, _ grant: (inout SaveState) -> Void) -> Bool {
        let id = String(transactionID)
        guard !state.processedTransactions.contains(id) else { return false }
        var copy = state
        copy.processedTransactions.insert(id)
        grant(&copy)
        state = copy
        return true
    }

    // MARK: - Doświadczenie i poziom gracza

    var playerLevel: Int { Self.level(forXP: state.xp) }

    static func level(forXP xp: Int) -> Int { Int((Double(xp) / 150).squareRoot()) + 1 }
    static func xpNeeded(forLevel level: Int) -> Int { (level - 1) * (level - 1) * 150 }

    var levelProgress: Double {
        let lvl = playerLevel
        let start = Self.xpNeeded(forLevel: lvl)
        let end = Self.xpNeeded(forLevel: lvl + 1)
        return Double(state.xp - start) / Double(max(1, end - start))
    }

    /// Dodaje XP; zwraca liczbę zdobytych poziomów (każdy nagradzany diamentami).
    @discardableResult
    func addXP(_ amount: Int) -> Int {
        let before = playerLevel
        state.xp += amount * (state.hasPass ? 2 : 1)
        let gained = playerLevel - before
        if gained > 0 { addGems(gained * 25) }
        return gained
    }

    // MARK: - Boostery

    func boosterCount(_ booster: Booster) -> Int { state.boosters[booster.rawValue] ?? 0 }

    func addBooster(_ booster: Booster, count: Int = 1) {
        state.boosters[booster.rawValue, default: 0] += count
    }

    @discardableResult
    func consumeBooster(_ booster: Booster) -> Bool {
        guard boosterCount(booster) > 0 else { return false }
        state.boosters[booster.rawValue, default: 0] -= 1
        return true
    }

    @discardableResult
    func buyBooster(_ booster: Booster) -> Bool {
        guard spendGems(booster.price) else { return false }
        addBooster(booster)
        return true
    }

    // MARK: - Motywy

    var theme: BlockTheme { BlockTheme.theme(id: state.selectedTheme) }

    func owns(_ theme: BlockTheme) -> Bool {
        switch theme.requirement {
        case .free: return true
        case .vip: return state.hasVIP
        case .pass: return state.hasPass
        case .starter: return state.hasStarter || state.ownedThemes.contains(theme.id)
        case .gems: return state.ownedThemes.contains(theme.id)
        }
    }

    @discardableResult
    func buyTheme(_ theme: BlockTheme) -> Bool {
        guard case .gems(let price) = theme.requirement, !owns(theme), spendGems(price) else { return false }
        state.ownedThemes.insert(theme.id)
        state.selectedTheme = theme.id
        return true
    }

    func select(_ theme: BlockTheme) {
        guard owns(theme) else { return }
        state.selectedTheme = theme.id
    }

    /// Jeśli subskrypcja wygasła, wracamy do darmowego motywu.
    private func validateSelectedTheme() {
        if !owns(theme) { state.selectedTheme = BlockTheme.neon.id }
    }

    // MARK: - Tryby

    func isUnlocked(_ mode: GameMode) -> Bool {
        guard mode.unlockPrice != nil else { return true }
        return state.hasVIP || state.hasPass || state.unlockedModes.contains(mode.rawValue)
    }

    @discardableResult
    func unlock(_ mode: GameMode) -> Bool {
        guard let price = mode.unlockPrice, !isUnlocked(mode), spendGems(price) else { return false }
        state.unlockedModes.insert(mode.rawValue)
        return true
    }

    // MARK: - Kampania

    var totalStars: Int { state.campaignStars.values.reduce(0, +) }

    func stars(for level: CampaignLevel) -> Int { state.campaignStars[String(level.id)] ?? 0 }

    func isWorldUnlocked(_ world: World) -> Bool {
        state.hasVIP || totalStars >= world.starsRequired
    }

    func isLevelUnlocked(_ level: CampaignLevel) -> Bool {
        let world = CampaignLevel.worlds[level.world]
        guard isWorldUnlocked(world) else { return false }
        if level.id == 0 { return true }
        // Pierwszy poziom świata otwiera się razem ze światem (VIP może przeskoczyć).
        if level.id % CampaignLevel.perWorld == 0 && state.hasVIP { return true }
        return stars(for: CampaignLevel.all[level.id - 1]) > 0
    }

    // MARK: - Rekordy

    func best(_ mode: GameMode) -> Int? { state.bests[mode.bestKey] }

    /// Zapisuje wynik; zwraca true, jeśli to nowy rekord.
    @discardableResult
    func submitBest(_ value: Int, for mode: GameMode) -> Bool {
        guard value > 0 else { return false }
        if let old = state.bests[mode.bestKey] {
            let better = mode.bestIsTime ? value < old : value > old
            guard better else { return false }
        }
        state.bests[mode.bestKey] = value
        return true
    }

    // MARK: - Nagroda dzienna (7 dni z rzędu)

    static let dailyRewards = [20, 30, 40, 50, 60, 80, 150]

    func isDailyRewardAvailable(now: Date = .now) -> Bool {
        guard let last = state.lastDailyClaim else { return true }
        return !Calendar.current.isDate(last, inSameDayAs: now)
    }

    /// Dzień serii, który zostanie odebrany teraz (1…7).
    func nextStreakDay(now: Date = .now) -> Int {
        guard let last = state.lastDailyClaim,
              let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: now) else { return 1 }
        if Calendar.current.isDate(last, inSameDayAs: now) { return state.dailyStreak }
        if Calendar.current.isDate(last, inSameDayAs: yesterday) { return state.dailyStreak % 7 + 1 }
        return 1
    }

    @discardableResult
    func claimDailyReward(now: Date = .now) -> Int {
        guard isDailyRewardAvailable(now: now) else { return 0 }
        let day = nextStreakDay(now: now)
        let reward = Self.dailyRewards[day - 1] * (state.hasPass ? 2 : 1)
        state.dailyStreak = day
        state.lastDailyClaim = now
        addGems(reward)
        if day == 7 { Booster.allCases.forEach { addBooster($0) } }
        return reward
    }

    // MARK: - Nova Pass – codzienny przydział

    static let passDailyGems = 60

    func isPassClaimAvailable(now: Date = .now) -> Bool {
        guard state.hasPass else { return false }
        guard let last = state.lastPassClaim else { return true }
        return !Calendar.current.isDate(last, inSameDayAs: now)
    }

    func claimPassGems(now: Date = .now) {
        guard isPassClaimAvailable(now: now) else { return }
        state.lastPassClaim = now
        addGems(Self.passDailyGems)
    }

    // MARK: - Wyzwanie dnia

    nonisolated static func dailyKey(_ date: Date = .now) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d%02d%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    nonisolated static func dailySeed(_ date: Date = .now) -> UInt64 { UInt64(dailyKey(date)) ?? 1 }

    var isDailyChallengeRewardAvailable: Bool { state.lastDailyChallenge != Self.dailyKey() }

    // MARK: - Wynik rozgrywki

    struct Reward {
        var gems = 0
        var xp = 0
        var stars = 0
        var previousStars = 0
        var newBest = false
        var levelsGained = 0
    }

    func recordGame(mode: GameMode, level: CampaignLevel?, success: Bool,
                    score: Int, lines: Int, time: Double) -> Reward {
        var reward = Reward()
        reward.xp = max(5, score / 100 + lines * 2)
        var gems = lines / 4 + score / 4_000

        switch mode {
        case .campaign:
            if let level, success {
                let earned = 1 + level.starScores.filter { score >= $0 }.count
                let old = stars(for: level)
                reward.stars = earned
                reward.previousStars = old
                if earned > old {
                    state.campaignStars[String(level.id)] = earned
                    gems += (earned - old) * 10 + (old == 0 ? 10 : 0)
                }
            }
        case .sprint:
            if success { reward.newBest = submitBest(Int(time * 1_000), for: .sprint) }
        case .daily:
            reward.newBest = submitBest(score, for: .daily)
            if isDailyChallengeRewardAvailable {
                state.lastDailyChallenge = Self.dailyKey()
                gems += 30
            }
        default:
            reward.newBest = submitBest(score, for: mode)
        }

        reward.gems = min(gems, 200) * gemMultiplier
        addGems(reward.gems)
        reward.levelsGained = addXP(reward.xp)
        return reward
    }

    // MARK: - Zakupy premium (ustawiane przez StoreManager)

    func setEntitlements(vip: Bool, pass: Bool, starter: Bool) {
        var copy = state
        copy.hasVIP = vip
        copy.hasPass = pass
        copy.hasStarter = starter
        state = copy
        validateSelectedTheme()
    }

    // MARK: - Ustawienia

    func setHaptics(_ on: Bool) { state.haptics = on }
    func setSound(_ on: Bool) { state.sound = on; SoundFX.shared.enabled = on }
    func setShowButtons(_ on: Bool) { state.showButtons = on }
    func setShowGhost(_ on: Bool) { state.showGhost = on }
}
