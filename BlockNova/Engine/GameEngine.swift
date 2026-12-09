import Foundation

enum Booster: String, CaseIterable, Codable, Identifiable {
    case bomb, laser, slow, line

    var id: String { rawValue }

    var name: String {
        switch self {
        case .bomb: return tr("booster.bomb")
        case .laser: return tr("booster.laser")
        case .slow: return tr("booster.slow")
        case .line: return tr("booster.line")
        }
    }

    var emoji: String {
        switch self {
        case .bomb: return "💣"
        case .laser: return "⚡️"
        case .slow: return "⏳"
        case .line: return "📏"
        }
    }

    var info: String {
        switch self {
        case .bomb: return tr("booster.bomb.info")
        case .laser: return tr("booster.laser.info")
        case .slow: return tr("booster.slow.info")
        case .line: return tr("booster.line.info")
        }
    }

    /// Cena w diamentach w sklepie.
    var price: Int {
        switch self {
        case .bomb: return 40
        case .laser: return 60
        case .slow: return 30
        case .line: return 25
        }
    }
}

enum GameEvent {
    case locked
    case hardDrop(distance: Int)
    case linesCleared(rows: [Int], label: String?)
    case levelUp(Int)
    case gemsCollected(Int)
    case explosion(GridPoint)
    case perfectClear
}

enum EndReason: Equatable {
    case toppedOut, outOfPieces, outOfTime
}

enum GameStatus: Equatable {
    case playing
    case lost(EndReason)
    case finished      // cel osiągnięty albo koniec czasu w Blitzu
}

/// Cała logika gry – bez UI. Sterowana przez `GameController`.
final class GameEngine {
    let config: GameConfig
    private(set) var board: Board
    private(set) var current: ActivePiece?
    private(set) var hold: PieceShape?
    private(set) var canHold = true
    private(set) var queue: [PieceShape] = []
    private(set) var status: GameStatus = .playing

    private(set) var score = 0
    private(set) var lines = 0
    private(set) var level: Int
    private(set) var combo = -1
    private(set) var maxCombo = 0
    private(set) var backToBack = false
    private(set) var piecesPlaced = 0
    private(set) var gemsCollected = 0
    private(set) var elapsed: Double = 0
    private(set) var slowRemaining: Double = 0
    private(set) var extraPieces = 0
    private(set) var extraTime: Double = 0

    private var rng: SeededGenerator
    private var bag: [PieceShape] = []
    private var gravityTimer: Double = 0
    private var lockTimer: Double = 0
    private var lockResets = 0
    private var pendingEvents: [GameEvent] = []

    static let lockDelay = 0.5
    static let maxLockResets = 15

    init(config: GameConfig) {
        self.config = config
        level = config.startLevel
        board = Board(width: config.boardWidth, visibleHeight: config.visibleHeight)
        rng = SeededGenerator(seed: config.seed ?? UInt64.random(in: 1...UInt64.max))
        board.addGarbage(rows: config.garbageRows, gems: config.gems, using: &rng)
        refillQueue()
        spawnNext()
    }

    // MARK: - Stan pomocniczy

    var pieceLimit: Int? { config.pieceLimit.map { $0 + extraPieces } }
    var timeLimit: Double? { config.timeLimit.map { $0 + extraTime } }
    var piecesLeft: Int? { pieceLimit.map { max(0, $0 - piecesPlaced) } }
    var timeLeft: Double? { timeLimit.map { max(0, $0 - elapsed) } }

    /// Sekundy na jeden wiersz opadania. Krzywa przyspieszenia rośnie wykładniczo z poziomem.
    var gravityInterval: Double {
        let l = Double(min(level, 20) - 1)
        let base = pow(0.8 - l * 0.007, l)
        let slow = slowRemaining > 0 ? 2.5 : 1
        return max(0.02, base * config.gravityScale * slow)
    }

    var ghost: ActivePiece? {
        guard var piece = current else { return nil }
        while board.fits(piece.cells.map { GridPoint(x: $0.x, y: $0.y + 1) }) {
            piece.y += 1
        }
        return piece
    }

    func drainEvents() -> [GameEvent] {
        defer { pendingEvents.removeAll() }
        return pendingEvents
    }

    var goalProgress: (current: Int, target: Int)? {
        switch config.goal {
        case .lines(let n): return (min(lines, n), n)
        case .score(let n): return (min(score, n), n)
        case .collectGems(let n): return (min(gemsCollected, n), n)
        case .clearGarbage: return (board.garbageCount, 0)
        case nil: return nil
        }
    }

    // MARK: - Pętla gry

    func tick(_ dt: Double) {
        guard status == .playing, current != nil else { return }
        elapsed += dt
        if slowRemaining > 0 { slowRemaining = max(0, slowRemaining - dt) }

        if let limit = timeLimit, elapsed >= limit {
            elapsed = limit
            if config.timeEndsAsWin || goalReached {
                status = .finished
            } else {
                status = .lost(.outOfTime)
            }
            return
        }

        gravityTimer += dt
        let interval = gravityInterval
        while gravityTimer >= interval {
            gravityTimer -= interval
            if !shift(dx: 0, dy: 1) {
                gravityTimer = 0
                break
            }
        }

        if isGrounded {
            lockTimer += dt
            if lockTimer >= Self.lockDelay { lockPiece() }
        } else {
            lockTimer = 0
        }
    }

    private var isGrounded: Bool {
        guard let piece = current else { return false }
        return !board.fits(piece.cells.map { GridPoint(x: $0.x, y: $0.y + 1) })
    }

    // MARK: - Sterowanie

    @discardableResult
    func moveLeft() -> Bool { userMove(dx: -1) }

    @discardableResult
    func moveRight() -> Bool { userMove(dx: 1) }

    private func userMove(dx: Int) -> Bool {
        guard status == .playing else { return false }
        let moved = shift(dx: dx, dy: 0)
        if moved { resetLockIfGrounded() }
        return moved
    }

    @discardableResult
    func softDrop() -> Bool {
        guard status == .playing else { return false }
        if shift(dx: 0, dy: 1) {
            score += 1
            gravityTimer = 0
            return true
        }
        return false
    }

    func hardDrop() {
        guard status == .playing, let ghost else { return }
        let distance = ghost.y - (current?.y ?? ghost.y)
        current = ghost
        score += distance * 2
        pendingEvents.append(.hardDrop(distance: distance))
        lockPiece()
    }

    @discardableResult
    func rotate(clockwise: Bool = true) -> Bool {
        guard status == .playing, var piece = current, piece.shape.size > 1 else { return false }
        piece.rotation += clockwise ? 1 : -1
        // Próby przesunięcia przy ścianie / podłodze („wall kick”).
        let kicks = [(0, 0), (-1, 0), (1, 0), (0, -1), (-2, 0), (2, 0), (-1, -1), (1, -1), (0, -2)]
        for (kx, ky) in kicks {
            var test = piece
            test.x += kx
            test.y += ky
            if board.fits(test.cells) {
                current = test
                resetLockIfGrounded()
                return true
            }
        }
        return false
    }

    @discardableResult
    func holdPiece() -> Bool {
        guard status == .playing, canHold, let piece = current, !piece.shape.isBomb else { return false }
        canHold = false
        if let held = hold {
            hold = piece.shape
            spawn(held)
        } else {
            hold = piece.shape
            spawnNext()
        }
        return true
    }

    private func resetLockIfGrounded() {
        if lockResets < Self.maxLockResets {
            lockTimer = 0
            lockResets += 1
        }
    }

    @discardableResult
    private func shift(dx: Int, dy: Int) -> Bool {
        guard var piece = current else { return false }
        piece.x += dx
        piece.y += dy
        guard board.fits(piece.cells) else { return false }
        current = piece
        return true
    }

    // MARK: - Boostery

    @discardableResult
    func use(_ booster: Booster) -> Bool {
        guard status == .playing, let piece = current else { return false }
        switch booster {
        case .bomb:
            guard !piece.shape.isBomb else { return false }
            queue.insert(piece.shape, at: 0)
            spawn(PieceSet.bomb)
        case .line:
            guard piece.shape.id != PieceSet.line.id else { return false }
            spawn(PieceSet.line)
        case .laser:
            let gems = board.laser(rows: 2)
            collect(gems: gems)
            // Zsunięte bloki mogły wejść w spadający klocek – wypychamy go w górę.
            var p = piece
            while !board.fits(p.cells) && p.y > 0 { p.y -= 1 }
            if board.fits(p.cells) {
                current = p
            } else {
                queue.insert(piece.shape, at: 0)
                spawnNext()
            }
            checkGoal()
        case .slow:
            slowRemaining = 20
        }
        return true
    }

    // MARK: - Kontynuacja

    /// Daje graczowi drugą szansę po przegranej.
    func revive() {
        guard case .lost(let reason) = status else { return }
        switch reason {
        case .toppedOut:
            board.clearTop(rows: board.height / 2 + 1)
        case .outOfPieces:
            extraPieces += 10
        case .outOfTime:
            extraTime += 30
        }
        status = .playing
        lockTimer = 0
        gravityTimer = 0
        if current == nil || !board.fits(current!.cells) {
            spawnNext()
        }
    }

    // MARK: - Opadanie i blokowanie

    private func lockPiece() {
        guard let piece = current else { return }
        current = nil
        lockTimer = 0
        lockResets = 0
        canHold = true
        piecesPlaced += 1

        if piece.shape.isBomb {
            let center = piece.cells[0]
            let result = board.explode(at: center, radius: 2)
            collect(gems: result.gems)
            score += result.cleared * 15 * level
            pendingEvents.append(.explosion(center))
        } else {
            board.place(piece.cells, color: piece.shape.colorIndex)
        }
        pendingEvents.append(.locked)

        let cleared = board.clearFullRows()
        collect(gems: cleared.gems)
        award(lines: cleared.rows)

        checkGoal()
        guard status == .playing else { return }

        if let left = piecesLeft, left == 0 {
            status = .lost(.outOfPieces)
            return
        }
        spawnNext()
    }

    private func collect(gems: Int) {
        guard gems > 0 else { return }
        gemsCollected += gems
        score += gems * 250
        pendingEvents.append(.gemsCollected(gems))
    }

    private func award(lines count: [Int]) {
        let n = count.count
        guard n > 0 else {
            combo = -1
            return
        }
        combo += 1
        maxCombo = max(maxCombo, combo)

        let base: Int
        let label: String?
        switch n {
        case 1: base = 100; label = nil
        case 2: base = 300; label = tr("label.double")
        case 3: base = 500; label = tr("label.triple")
        case 4: base = 800; label = tr("label.nova")
        default: base = 1_200; label = tr("label.supernova")
        }
        var points = base * level
        let big = n >= 4
        if big && backToBack { points = points * 3 / 2 }
        backToBack = big
        if combo > 0 { points += 50 * combo * level }
        score += points

        var shownLabel = label
        if combo >= 2 { shownLabel = (label.map { $0 + "  " } ?? "") + tr("label.combo", ["n": combo]) }
        pendingEvents.append(.linesCleared(rows: count, label: shownLabel))

        if board.isEmpty {
            score += 2_000 * level
            pendingEvents.append(.perfectClear)
        }

        lines += n
        if config.levelsUp {
            let newLevel = config.startLevel + lines / 10
            if newLevel > level {
                level = newLevel
                pendingEvents.append(.levelUp(level))
            }
        }
    }

    private var goalReached: Bool {
        switch config.goal {
        case .lines(let n): return lines >= n
        case .score(let n): return score >= n
        case .clearGarbage: return board.garbageCount == 0
        case .collectGems(let n): return gemsCollected >= n
        case nil: return false
        }
    }

    private func checkGoal() {
        if goalReached { status = .finished }
    }

    // MARK: - Nowe klocki

    private func refillQueue() {
        while queue.count < 6 {
            if bag.isEmpty {
                bag = config.pieceSet.shapes
                if config.pieceSet == .extended {
                    // W trybie Chaos klocki z 5 kwadratów pojawiają się rzadziej.
                    bag = PieceSet.tetrominoes + PieceSet.tetrominoes + PieceSet.pentominoes
                }
                bag.shuffle(using: &rng)
            }
            queue.append(bag.removeLast())
        }
    }

    private func spawnNext() {
        let next = queue.removeFirst()
        refillQueue()
        spawn(next)
    }

    private func spawn(_ shape: PieceShape) {
        let minY = shape.baseCells.map(\.y).min() ?? 0
        let piece = ActivePiece(shape: shape, x: (board.width - shape.size) / 2, y: -minY)
        gravityTimer = 0
        lockTimer = 0
        lockResets = 0

        if !board.fits(piece.cells) {
            if config.noGameOver {
                board.clearTop(rows: board.height / 2)
                pendingEvents.append(.explosion(GridPoint(x: board.width / 2, y: 4)))
            } else {
                current = nil
                status = .lost(.toppedOut)
                return
            }
        }
        current = piece
    }
}
