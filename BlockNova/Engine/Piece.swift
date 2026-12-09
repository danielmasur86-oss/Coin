import Foundation

/// Punkt na siatce. `y` rośnie w dół (0 = górny, ukryty wiersz planszy).
struct GridPoint: Hashable {
    var x: Int
    var y: Int
}

/// Kształt klocka zapisany w kwadratowym polu `size × size`.
/// Obrót odbywa się wokół środka tego pola, więc klocek nie „skacze” przy obracaniu.
struct PieceShape: Hashable, Identifiable {
    let id: String
    let size: Int
    let baseCells: [GridPoint]
    let colorIndex: Int
    var isBomb = false

    func cells(rotation: Int) -> [GridPoint] {
        var points = baseCells
        let turns = ((rotation % 4) + 4) % 4
        for _ in 0..<turns {
            points = points.map { GridPoint(x: size - 1 - $0.y, y: $0.x) }
        }
        return points
    }

    /// Tworzy kształt z czytelnego rysunku, np. [".#.", "###", "..."].
    static func make(_ id: String, color: Int, _ rows: [String]) -> PieceShape {
        let size = max(rows.count, rows.map(\.count).max() ?? 0)
        var cells: [GridPoint] = []
        for (y, row) in rows.enumerated() {
            for (x, char) in row.enumerated() where char == "#" {
                cells.append(GridPoint(x: x, y: y))
            }
        }
        return PieceShape(id: id, size: size, baseCells: cells, colorIndex: color)
    }
}

/// Zestawy klocków używane w trybach gry.
enum PieceSet: String, Codable {
    case classic    // 7 klocków z 4 kwadratów
    case extended   // klocki z 4 i 5 kwadratów (tryb Chaos, końcowe poziomy kampanii)

    static let line = PieceShape.make("I", color: 0, ["....", "####", "....", "...."])

    static let tetrominoes: [PieceShape] = [
        line,
        .make("O", color: 1, ["##", "##"]),
        .make("T", color: 2, [".#.", "###", "..."]),
        .make("S", color: 3, [".##", "##.", "..."]),
        .make("Z", color: 4, ["##.", ".##", "..."]),
        .make("J", color: 5, ["#..", "###", "..."]),
        .make("L", color: 6, ["..#", "###", "..."])
    ]

    static let pentominoes: [PieceShape] = [
        .make("P5", color: 0, ["##.", "##.", "#.."]),
        .make("U5", color: 1, ["#.#", "###", "..."]),
        .make("V5", color: 2, ["#..", "#..", "###"]),
        .make("W5", color: 3, ["#..", "##.", ".##"]),
        .make("X5", color: 4, [".#.", "###", ".#."]),
        .make("T5", color: 5, ["###", ".#.", ".#."]),
        .make("F5", color: 6, [".##", "##.", ".#."])
    ]

    static let bomb = PieceShape(id: "bomb", size: 1, baseCells: [GridPoint(x: 0, y: 0)], colorIndex: 0, isBomb: true)

    var shapes: [PieceShape] {
        switch self {
        case .classic: return Self.tetrominoes
        case .extended: return Self.tetrominoes + Self.pentominoes
        }
    }
}

/// Klocek, który aktualnie spada.
struct ActivePiece {
    var shape: PieceShape
    var x: Int
    var y: Int
    var rotation = 0

    var cells: [GridPoint] {
        shape.cells(rotation: rotation).map { GridPoint(x: $0.x + x, y: $0.y + y) }
    }
}

/// Deterministyczny generator liczb losowych – ten sam seed daje te same klocki
/// (potrzebne w „Wyzwaniu dnia”, żeby wszyscy grali na tym samym układzie).
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
