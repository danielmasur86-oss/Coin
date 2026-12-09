import Foundation

/// Cel do osiągnięcia (kampania, sprint).
enum GameGoal: Equatable {
    case lines(Int)
    case score(Int)
    case clearGarbage
    case collectGems(Int)

    var description: String {
        switch self {
        case .lines(let n): return tr("goal.lines", ["n": n])
        case .score(let n): return tr("goal.score", ["n": n])
        case .clearGarbage: return tr("goal.garbage")
        case .collectGems(let n): return tr("goal.gems", ["n": n])
        }
    }
}

/// Pełna konfiguracja jednej rozgrywki.
struct GameConfig {
    var boardWidth = 10
    var visibleHeight = 20
    var pieceSet: PieceSet = .classic
    var startLevel = 1
    var levelsUp = true                // czy co 10 linii rośnie poziom (prędkość)
    var goal: GameGoal?
    var timeLimit: Double?             // sekundy
    var pieceLimit: Int?
    var garbageRows = 0
    var gems = 0
    var seed: UInt64?
    var noGameOver = false             // Zen
    var gravityScale = 1.0
    var timeEndsAsWin = false          // Blitz / Wyzwanie dnia: koniec czasu = koniec gry, nie porażka
}

/// Tryby dostępne w menu.
enum GameMode: String, CaseIterable, Identifiable, Codable {
    case campaign, marathon, sprint, blitz, daily, chaos, zen

    var id: String { rawValue }

    var title: String {
        tr("mode.\(rawValue)")
    }

    var subtitle: String {
        tr("mode.\(rawValue).sub")
    }

    var icon: String {
        switch self {
        case .campaign: return "map.fill"
        case .marathon: return "infinity"
        case .sprint: return "stopwatch.fill"
        case .blitz: return "bolt.fill"
        case .daily: return "calendar"
        case .chaos: return "tornado"
        case .zen: return "leaf.fill"
        }
    }

    /// Tryby premium – odblokowane przez VIP, Nova Pass lub za diamenty.
    var unlockPrice: Int? {
        switch self {
        case .chaos: return 600
        case .zen: return 400
        default: return nil
        }
    }

    /// Klucz do zapisu rekordu. Dla sprintu zapisywany jest najlepszy czas (mniej = lepiej).
    var bestKey: String { rawValue }
    var bestIsTime: Bool { self == .sprint }

    func config(dailySeed: UInt64 = 0) -> GameConfig {
        var c = GameConfig()
        switch self {
        case .campaign:
            break
        case .marathon:
            break
        case .sprint:
            c.goal = .lines(40)
            c.levelsUp = false
        case .blitz:
            c.timeLimit = 120
            c.timeEndsAsWin = true
            c.startLevel = 3
        case .daily:
            c.seed = dailySeed
            c.timeLimit = 180
            c.timeEndsAsWin = true
            c.garbageRows = 5
            c.gems = 4
            c.startLevel = 4
        case .chaos:
            c.pieceSet = .extended
            c.boardWidth = 12
            c.visibleHeight = 22
        case .zen:
            c.noGameOver = true
            c.levelsUp = false
            c.gravityScale = 1.6
        }
        return c
    }
}

/// Poziom kampanii.
struct CampaignLevel: Identifiable, Hashable {
    let id: Int              // 0…44
    let world: Int           // 0…2
    let goal: GameGoal
    let pieceLimit: Int?
    let timeLimit: Double?
    let garbageRows: Int
    let gems: Int
    let speed: Int
    let pieceSet: PieceSet
    let starScores: [Int]    // progi punktowe na 2★ i 3★

    var number: Int { id + 1 }

    static func == (lhs: CampaignLevel, rhs: CampaignLevel) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }

    var config: GameConfig {
        var c = GameConfig()
        c.goal = goal
        c.pieceLimit = pieceLimit
        c.timeLimit = timeLimit
        c.garbageRows = garbageRows
        c.gems = gems
        c.startLevel = speed
        c.levelsUp = false
        c.pieceSet = pieceSet
        c.seed = UInt64(1_000 + id)
        return c
    }

    var limitsDescription: String? {
        var parts: [String] = []
        if let pieceLimit { parts.append(tr("limit.pieces", ["n": pieceLimit])) }
        if let timeLimit { parts.append(tr("limit.time", ["t": Self.formatTime(timeLimit)])) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    static func formatTime(_ seconds: Double) -> String {
        let s = Int(seconds.rounded(.up))
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    // MARK: - Lista poziomów

    static let worlds: [World] = [
        World(index: 0, icon: "building.2.fill", starsRequired: 0),
        World(index: 1, icon: "sparkles", starsRequired: 25),
        World(index: 2, icon: "flame.fill", starsRequired: 60)
    ]

    static let perWorld = 15
    static let all: [CampaignLevel] = (0..<(perWorld * 3)).map(make)

    /// Poziomy są generowane według wzoru, żeby trudność rosła płynnie.
    private static func make(_ i: Int) -> CampaignLevel {
        let world = i / perWorld
        let step = i / 5                       // 0…8
        let speed = 1 + i / 4 + world          // prędkość opadania
        let pieceSet: PieceSet = (world == 2 && i % 3 == 2) ? .extended : .classic
        let base = 1_500 + i * 450

        switch i % 5 {
        case 0:
            let lines = 8 + step * 2
            return CampaignLevel(id: i, world: world, goal: .lines(lines), pieceLimit: nil, timeLimit: nil,
                                 garbageRows: world, gems: 0, speed: speed, pieceSet: pieceSet,
                                 starScores: [base, base * 8 / 5])
        case 1:
            let target = 2_500 + i * 700
            return CampaignLevel(id: i, world: world, goal: .score(target), pieceLimit: 45 + step * 3, timeLimit: nil,
                                 garbageRows: 0, gems: 0, speed: speed, pieceSet: pieceSet,
                                 starScores: [target * 13 / 10, target * 17 / 10])
        case 2:
            let rows = min(3 + step, 11)
            return CampaignLevel(id: i, world: world, goal: .clearGarbage, pieceLimit: 30 + rows * 6, timeLimit: nil,
                                 garbageRows: rows, gems: 0, speed: speed, pieceSet: pieceSet,
                                 starScores: [base, base * 8 / 5])
        case 3:
            let gems = 3 + step / 2
            let rows = min(4 + step, 11)
            return CampaignLevel(id: i, world: world, goal: .collectGems(gems), pieceLimit: 35 + rows * 5, timeLimit: nil,
                                 garbageRows: rows, gems: gems, speed: speed, pieceSet: pieceSet,
                                 starScores: [base, base * 8 / 5])
        default:
            let lines = 10 + step * 2
            return CampaignLevel(id: i, world: world, goal: .lines(lines), pieceLimit: nil,
                                 timeLimit: Double(max(70, 150 - step * 6)),
                                 garbageRows: world * 2, gems: 0, speed: speed + 1, pieceSet: pieceSet,
                                 starScores: [base, base * 8 / 5])
        }
    }
}

struct World: Identifiable {
    let index: Int
    let icon: String
    let starsRequired: Int
    var id: Int { index }
    var name: String { tr("world.\(index)") }

    var levels: ArraySlice<CampaignLevel> {
        CampaignLevel.all[(index * CampaignLevel.perWorld)..<((index + 1) * CampaignLevel.perWorld)]
    }
}
