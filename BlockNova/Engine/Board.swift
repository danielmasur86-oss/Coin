import Foundation

enum Cell: Equatable {
    case empty
    case block(Int)   // kolor z palety motywu
    case garbage      // „śmieci” z poziomów kampanii
    case gem          // diament do zebrania (ukryty w śmieciach)

    var isFilled: Bool { self != .empty }
}

/// Plansza gry. Dwa górne wiersze są ukryte – tam pojawiają się nowe klocki.
struct Board {
    static let hiddenRows = 2

    let width: Int
    let height: Int          // razem z ukrytymi wierszami
    private(set) var cells: [Cell]

    var visibleHeight: Int { height - Self.hiddenRows }

    init(width: Int, visibleHeight: Int) {
        self.width = width
        self.height = visibleHeight + Self.hiddenRows
        cells = Array(repeating: .empty, count: width * height)
    }

    subscript(x: Int, y: Int) -> Cell {
        get { cells[y * width + x] }
        set { cells[y * width + x] = newValue }
    }

    func isInside(_ p: GridPoint) -> Bool {
        p.x >= 0 && p.x < width && p.y >= 0 && p.y < height
    }

    func isFree(_ p: GridPoint) -> Bool {
        isInside(p) && self[p.x, p.y] == .empty
    }

    func fits(_ points: [GridPoint]) -> Bool {
        points.allSatisfy(isFree)
    }

    mutating func place(_ points: [GridPoint], color: Int) {
        for p in points where isInside(p) {
            self[p.x, p.y] = .block(color)
        }
    }

    // MARK: - Czyszczenie

    struct ClearResult {
        var rows: [Int] = []
        var gems = 0
    }

    /// Usuwa pełne wiersze i zsuwa resztę w dół.
    mutating func clearFullRows() -> ClearResult {
        var result = ClearResult()
        for y in 0..<height where (0..<width).allSatisfy({ self[$0, y].isFilled }) {
            result.rows.append(y)
        }
        for y in result.rows {
            result.gems += (0..<width).filter { self[$0, y] == .gem }.count
        }
        removeRows(result.rows)
        return result
    }

    /// Usuwa podane wiersze (niezależnie od tego, czy są pełne).
    mutating func removeRows(_ rows: [Int]) {
        guard !rows.isEmpty else { return }
        let removed = Set(rows)
        var kept: [Cell] = []
        kept.reserveCapacity(cells.count)
        for y in 0..<height where !removed.contains(y) {
            kept.append(contentsOf: cells[(y * width)..<((y + 1) * width)])
        }
        cells = Array(repeating: .empty, count: removed.count * width) + kept
    }

    /// Laser: zdejmuje `count` dolnych wierszy. Zwraca liczbę zebranych diamentów.
    mutating func laser(rows count: Int) -> Int {
        let rows = Array(max(0, height - count)..<height)
        let gems = rows.reduce(0) { sum, y in sum + (0..<width).filter { self[$0, y] == .gem }.count }
        removeRows(rows)
        return gems
    }

    /// Wybuch bomby – czyści kwadrat wokół punktu. Zwraca liczbę zebranych diamentów.
    mutating func explode(at center: GridPoint, radius: Int) -> (cleared: Int, gems: Int) {
        var cleared = 0
        var gems = 0
        for y in (center.y - radius)...(center.y + radius) {
            for x in (center.x - radius)...(center.x + radius) {
                let p = GridPoint(x: x, y: y)
                guard isInside(p), self[x, y].isFilled else { continue }
                if self[x, y] == .gem { gems += 1 }
                self[x, y] = .empty
                cleared += 1
            }
        }
        return (cleared, gems)
    }

    /// Czyści górną część planszy (kontynuacja po przegranej / tryb Zen).
    mutating func clearTop(rows count: Int) {
        for y in 0..<min(count, height) {
            for x in 0..<width { self[x, y] = .empty }
        }
    }

    // MARK: - Przygotowanie poziomu

    /// Dodaje na dole wiersze śmieci z jedną dziurą każdy, opcjonalnie z diamentami.
    mutating func addGarbage<R: RandomNumberGenerator>(rows: Int, gems: Int, using rng: inout R) {
        guard rows > 0 else { return }
        var positions: [GridPoint] = []
        for i in 0..<rows {
            let y = height - 1 - i
            let hole = Int.random(in: 0..<width, using: &rng)
            for x in 0..<width where x != hole {
                self[x, y] = .garbage
                positions.append(GridPoint(x: x, y: y))
            }
        }
        positions.shuffle(using: &rng)
        for p in positions.prefix(gems) {
            self[p.x, p.y] = .gem
        }
    }

    var garbageCount: Int { cells.filter { $0 == .garbage || $0 == .gem }.count }
    var isEmpty: Bool { cells.allSatisfy { $0 == .empty } }

    /// Najwyższy zajęty wiersz (do oceny zagrożenia).
    var stackTop: Int {
        for y in 0..<height where (0..<width).contains(where: { self[$0, y].isFilled }) {
            return y
        }
        return height
    }
}
