import SwiftUI
import UIKit

/// Co gracz wybrał w menu.
struct GameSetup: Identifiable {
    let id = UUID()
    let mode: GameMode
    var level: CampaignLevel?

    var title: String {
        if let level { return tr("game.level", ["n": level.number]) }
        return mode.title
    }

    func makeConfig() -> GameConfig {
        level?.config ?? mode.config(dailySeed: PlayerData.dailySeed())
    }
}

/// Licznik klatek – obserwuje go tylko plansza, żeby reszta ekranu nie odświeżała się 60× na sekundę.
final class FrameClock: ObservableObject {
    @Published var frame = 0
}

/// Pętla gry zsynchronizowana z odświeżaniem ekranu.
@MainActor
final class DisplayLinkDriver: NSObject {
    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0
    private let onFrame: @MainActor (Double) -> Void

    init(onFrame: @escaping @MainActor (Double) -> Void) {
        self.onFrame = onFrame
    }

    func start() {
        stop()
        last = 0
        let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    func stop() {
        link?.invalidate()
        link = nil
    }

    @objc private func tick(_ link: CADisplayLink) {
        let now = link.timestamp
        let dt = last == 0 ? 0 : min(now - last, 0.1)
        last = now
        onFrame(dt)
    }
}

@MainActor
enum Haptics {
    static var enabled = true
    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let medium = UIImpactFeedbackGenerator(style: .medium)
    private static let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private static let notify = UINotificationFeedbackGenerator()

    static func tap() { if enabled { light.impactOccurred(intensity: 0.6) } }
    static func drop() { if enabled { medium.impactOccurred() } }
    static func clear() { if enabled { heavy.impactOccurred() } }
    static func success() { if enabled { notify.notificationOccurred(.success) } }
    static func failure() { if enabled { notify.notificationOccurred(.error) } }
}

@MainActor
final class GameController: ObservableObject {

    enum Phase: Equatable {
        case intro, playing, paused, gameOver(EndReason), result
    }

    struct HUD: Equatable {
        var score = 0
        var lines = 0
        var level = 1
        var timeText = "0:00"
        var timeIsLow = false
        var goalText: String?
        var piecesLeft: Int?
        var hold: PieceShape?
        var canHold = true
        var next: [PieceShape] = []
        var slowActive = false
    }

    struct Banner: Identifiable, Equatable {
        let id = UUID()
        let text: String
        let big: Bool
    }

    struct ResultInfo {
        let success: Bool
        let title: String
        let score: Int
        let lines: Int
        let time: Double
        let reward: PlayerData.Reward
        let nextLevel: CampaignLevel?
    }

    /// Efekty rysowane przez planszę.
    struct Flash { let rows: [Int]; let start: Date }
    struct Blast { let center: GridPoint; let start: Date }

    let setup: GameSetup
    let clock = FrameClock()
    private(set) var engine: GameEngine
    private(set) var flashes: [Flash] = []
    private(set) var blasts: [Blast] = []

    @Published private(set) var phase: Phase = .intro
    @Published private(set) var hud = HUD()
    @Published private(set) var banner: Banner?
    @Published private(set) var result: ResultInfo?
    @Published private(set) var revives = 0

    private let player: PlayerData
    private var driver: DisplayLinkDriver?

    init(setup: GameSetup, player: PlayerData) {
        self.setup = setup
        self.player = player
        engine = GameEngine(config: setup.makeConfig())
        Haptics.enabled = player.state.haptics
        SoundFX.shared.enabled = player.state.sound
        syncHUD()
        driver = DisplayLinkDriver { [weak self] dt in self?.step(dt) }
    }

    var theme: BlockTheme { player.theme }
    var showGhost: Bool { player.state.showGhost }

    // MARK: - Cykl życia

    func start() {
        guard phase == .intro else { return }
        phase = .playing
        driver?.start()
    }

    func pause() {
        guard phase == .playing else { return }
        phase = .paused
        driver?.stop()
    }

    func resume() {
        guard phase == .paused else { return }
        phase = .playing
        driver?.start()
    }

    func restart() {
        driver?.stop()
        engine = GameEngine(config: setup.makeConfig())
        flashes.removeAll()
        blasts.removeAll()
        revives = 0
        result = nil
        banner = nil
        phase = .intro
        syncHUD()
        clock.frame += 1
    }

    func shutdown() {
        driver?.stop()
        driver = nil
    }

    /// Gracz sam kończy grę (menu pauzy).
    func quit() {
        finish(success: false)
    }

    // MARK: - Sterowanie

    enum Action { case left, right, rotateCW, rotateCCW, softDrop, hardDrop, hold }

    func perform(_ action: Action) {
        guard phase == .playing else { return }
        switch action {
        case .left: if engine.moveLeft() { Haptics.tap(); SoundFX.shared.play(.move) }
        case .right: if engine.moveRight() { Haptics.tap(); SoundFX.shared.play(.move) }
        case .rotateCW: if engine.rotate(clockwise: true) { Haptics.tap(); SoundFX.shared.play(.rotate) }
        case .rotateCCW: if engine.rotate(clockwise: false) { Haptics.tap(); SoundFX.shared.play(.rotate) }
        case .softDrop: engine.softDrop()
        case .hardDrop: engine.hardDrop()
        case .hold: if engine.holdPiece() { Haptics.tap(); SoundFX.shared.play(.rotate) }
        }
        afterUpdate()
    }

    /// Zwraca false, gdy gracz nie ma boostera (widok proponuje wtedy zakup).
    @discardableResult
    func use(_ booster: Booster) -> Bool {
        guard phase == .playing, player.consumeBooster(booster) else { return false }
        if engine.use(booster) {
            Haptics.drop()
            SoundFX.shared.play(.power)
            showBanner("\(booster.emoji) \(booster.name.uppercased())", big: false)
            afterUpdate()
        } else {
            player.addBooster(booster)   // nie dało się użyć – zwracamy
        }
        return true
    }

    func boosterCount(_ booster: Booster) -> Int { player.boosterCount(booster) }

    // MARK: - Kontynuacja po przegranej

    /// Pierwsza kontynuacja jest darmowa dla VIP i Nova Pass.
    var reviveCost: Int {
        if revives == 0 && (player.state.hasVIP || player.state.hasPass) { return 0 }
        return 40 * (revives + 1)
    }

    var canAffordRevive: Bool { player.gems >= reviveCost }

    @discardableResult
    func revive() -> Bool {
        guard case .gameOver = phase, player.spendGems(reviveCost) else { return false }
        revives += 1
        engine.revive()
        phase = .playing
        showBanner(tr("banner.revive"), big: true)
        SoundFX.shared.play(.revive)
        syncHUD()
        driver?.start()
        return true
    }

    func giveUp() { finish(success: false) }

    // MARK: - Pętla

    private func step(_ dt: Double) {
        guard phase == .playing else { return }
        engine.tick(dt)
        afterUpdate()
    }

    private func afterUpdate() {
        handleEvents()
        syncHUD()
        pruneEffects()
        clock.frame &+= 1

        switch engine.status {
        case .playing: break
        case .lost(let reason):
            driver?.stop()
            Haptics.failure()
            SoundFX.shared.play(.gameOver)
            phase = .gameOver(reason)
        case .finished:
            finish(success: true)
        }
    }

    private func handleEvents() {
        for event in engine.drainEvents() {
            switch event {
            case .locked:
                Haptics.tap()
                SoundFX.shared.play(.lock)
            case .hardDrop:
                Haptics.drop()
                SoundFX.shared.play(.drop)
            case .linesCleared(let rows, let label):
                flashes.append(Flash(rows: rows, start: .now))
                Haptics.clear()
                SoundFX.shared.play(rows.count >= 4 ? .nova : .clear)
                if let label { showBanner(label, big: rows.count >= 4) }
            case .levelUp(let level):
                showBanner(tr("banner.level", ["n": level]), big: false)
                SoundFX.shared.play(.levelUp)
            case .gemsCollected(let n):
                showBanner("+\(n) 💎", big: false)
                SoundFX.shared.play(.gem)
            case .explosion(let center):
                blasts.append(Blast(center: center, start: .now))
                Haptics.clear()
                SoundFX.shared.play(.explode)
            case .perfectClear:
                showBanner(tr("banner.perfect"), big: true)
                SoundFX.shared.play(.win)
            }
        }
    }

    private func pruneEffects() {
        let now = Date.now
        flashes.removeAll { now.timeIntervalSince($0.start) > 0.4 }
        blasts.removeAll { now.timeIntervalSince($0.start) > 0.5 }
    }

    private func showBanner(_ text: String, big: Bool) {
        let b = Banner(text: text, big: big)
        banner = b
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_300_000_000)
            if self?.banner == b { self?.banner = nil }
        }
    }

    private func syncHUD() {
        var h = HUD()
        h.score = engine.score
        h.lines = engine.lines
        h.level = engine.level
        h.hold = engine.hold
        h.canHold = engine.canHold
        h.next = Array(engine.queue.prefix(engine.config.pieceSet == .extended ? 3 : 4))
        h.piecesLeft = engine.piecesLeft
        h.slowActive = engine.slowRemaining > 0

        if let left = engine.timeLeft {
            h.timeText = CampaignLevel.formatTime(left)
            h.timeIsLow = left <= 10
        } else if setup.mode == .sprint {
            h.timeText = Self.preciseTime(engine.elapsed)
        } else {
            h.timeText = CampaignLevel.formatTime(engine.elapsed)
        }

        if let goal = engine.config.goal {
            switch goal {
            case .lines(let n): h.goalText = tr("hud.goalLines", ["a": engine.lines, "b": n])
            case .score(let n): h.goalText = "\(engine.score.formatted())/\(n.formatted())"
            case .collectGems(let n): h.goalText = "💎 \(engine.gemsCollected)/\(n)"
            case .clearGarbage: h.goalText = tr("hud.garbage", ["n": engine.board.garbageCount])
            }
        }
        if h != hud { hud = h }
    }

    static func preciseTime(_ t: Double) -> String {
        let total = Int(t * 10)
        return String(format: "%d:%02d.%d", total / 600, (total / 10) % 60, total % 10)
    }

    // MARK: - Koniec gry

    private func finish(success: Bool) {
        guard phase != .result else { return }
        driver?.stop()
        if success { Haptics.success(); SoundFX.shared.play(.win) }

        let reward = player.recordGame(mode: setup.mode, level: setup.level, success: success,
                                       score: engine.score, lines: engine.lines, time: engine.elapsed)

        var next: CampaignLevel?
        if success, let level = setup.level, level.id + 1 < CampaignLevel.all.count {
            let candidate = CampaignLevel.all[level.id + 1]
            if player.isLevelUnlocked(candidate) { next = candidate }
        }

        let title: String
        switch (setup.mode, success) {
        case (.campaign, true): title = tr("res.levelDone")
        case (.campaign, false): title = tr("res.notThisTime")
        case (.sprint, true): title = tr("res.finish")
        case (.blitz, _), (.daily, _): title = engine.status == .finished ? tr("over.time") : tr("res.gameOver")
        default: title = tr("res.gameOver")
        }

        result = ResultInfo(success: success, title: title, score: engine.score, lines: engine.lines,
                            time: engine.elapsed, reward: reward, nextLevel: next)
        phase = .result
    }
}
