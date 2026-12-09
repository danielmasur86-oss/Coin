import SwiftUI

struct GameScreen: View {
    @EnvironmentObject private var player: PlayerData
    @EnvironmentObject private var store: StoreManager
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var controller: GameController

    let onExit: () -> Void
    let onPlayLevel: (CampaignLevel) -> Void

    @State private var showShop = false
    @State private var boosterToBuy: Booster?
    @State private var dragMovedX = 0
    @State private var dragMovedY = 0
    @State private var dragStart: Date?
    @State private var cellSize: CGFloat = 30

    init(setup: GameSetup, player: PlayerData, onExit: @escaping () -> Void, onPlayLevel: @escaping (CampaignLevel) -> Void) {
        _controller = StateObject(wrappedValue: GameController(setup: setup, player: player))
        self.onExit = onExit
        self.onPlayLevel = onPlayLevel
    }

    private var hud: GameController.HUD { controller.hud }

    var body: some View {
        ZStack {
            AppBackground(colors: controller.theme.background)

            VStack(spacing: 10) {
                topBar
                infoRow
                playfield
                boosterBar
                if player.state.showButtons { controls }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)

            if let banner = controller.banner {
                BannerView(banner: banner)
                    .id(banner.id)
                    .transition(.scale(scale: 0.5).combined(with: .opacity))
                    .allowsHitTesting(false)
            }

            phaseOverlay
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: controller.banner)
        .animation(.easeInOut(duration: 0.2), value: controller.phase)
        .statusBarHidden()
        .onChange(of: scenePhase) { phase in
            if phase != .active { controller.pause() }
        }
        .onDisappear { controller.shutdown() }
        .sheet(isPresented: $showShop) { ShopView() }
        .alert(item: $boosterToBuy) { booster in
            Alert(
                title: Text("\(booster.emoji) \(booster.name)"),
                message: Text("\(booster.info).\n\nKupić za \(booster.price) 💎? Masz \(player.gems) 💎."),
                primaryButton: .default(Text("Kup i użyj")) {
                    if player.buyBooster(booster) {
                        controller.resume()
                        controller.use(booster)
                    } else {
                        showShop = true
                    }
                },
                secondaryButton: .cancel(Text("Anuluj")) { controller.resume() }
            )
        }
    }

    // MARK: - Górny pasek

    private var topBar: some View {
        HStack {
            Button {
                controller.pause()
            } label: {
                Image(systemName: "pause.fill")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(.ultraThinMaterial, in: Circle())
            }
            .accessibilityLabel("Pauza")

            Spacer()

            VStack(spacing: 0) {
                Text(controller.setup.title.uppercased())
                    .font(.caption2.weight(.heavy))
                    .foregroundStyle(.white.opacity(0.6))
                Text(hud.score, format: .number)
                    .font(.system(size: 30, weight: .black, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white)
                    .contentTransition(.numericText())
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Wynik \(hud.score)")

            Spacer()

            Text(hud.timeText)
                .font(.headline.monospacedDigit())
                .foregroundStyle(hud.timeIsLow ? .red : .white)
                .frame(minWidth: 64)
                .padding(.vertical, 10)
                .padding(.horizontal, 8)
                .background(.ultraThinMaterial, in: Capsule())
                .accessibilityLabel("Czas \(hud.timeText)")
        }
    }

    private var infoRow: some View {
        HStack(spacing: 8) {
            if let goal = hud.goalText { chip(goal, icon: "target") }
            if let left = hud.piecesLeft { chip("\(left)", icon: "square.stack.3d.up.fill", warn: left <= 5) }
            if hud.slowActive { chip("Wolniej", icon: "tortoise.fill") }
            Spacer(minLength: 0)
        }
        .frame(height: 26)
    }

    private func chip(_ text: String, icon: String, warn: Bool = false) -> some View {
        Label(text, systemImage: icon)
            .font(.caption.weight(.bold).monospacedDigit())
            .foregroundStyle(warn ? .red : .white)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(.white.opacity(0.1), in: Capsule())
    }

    // MARK: - Plansza z panelami bocznymi

    private var playfield: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(spacing: 12) {
                sidePanel(title: "SCHOWEK") {
                    PiecePreview(shape: hud.hold, theme: controller.theme, dimmed: !hud.canHold)
                        .frame(height: 40)
                }
                .onTapGesture { controller.perform(.hold) }
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel("Schowek")

                stat("POZIOM", "\(hud.level)")
                stat("LINIE", "\(hud.lines)")
            }
            .frame(width: 62)

            board

            VStack(spacing: 8) {
                sidePanel(title: "NASTĘPNE") {
                    VStack(spacing: 10) {
                        ForEach(Array(hud.next.enumerated()), id: \.offset) { index, shape in
                            PiecePreview(shape: shape, theme: controller.theme)
                                .frame(height: index == 0 ? 40 : 28)
                        }
                    }
                }
            }
            .frame(width: 62)
        }
        .frame(maxHeight: .infinity)
    }

    private var board: some View {
        let cols = controller.engine.board.width
        let rows = controller.engine.board.visibleHeight
        return GeometryReader { geo in
            BoardView(controller: controller)
                .contentShape(Rectangle())
                .gesture(boardGesture)
                .onAppear { cellSize = geo.size.width / CGFloat(cols) }
                .onChange(of: geo.size) { size in cellSize = size.width / CGFloat(cols) }
        }
        .aspectRatio(CGFloat(cols) / CGFloat(rows), contentMode: .fit)
    }

    private func sidePanel<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 6) {
            Text(title)
                .font(.system(size: 9, weight: .heavy))
                .foregroundStyle(.white.opacity(0.6))
            content()
        }
        .padding(6)
        .frame(maxWidth: .infinity)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(title).font(.system(size: 9, weight: .heavy)).foregroundStyle(.white.opacity(0.6))
            Text(value).font(.headline.monospacedDigit()).foregroundStyle(.white)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .combine)
    }

    // MARK: - Gesty na planszy
    // Przesuń w bok = ruch, przeciągnij w dół = szybsze opadanie, szybkie machnięcie w dół = zrzut,
    // machnięcie w górę = schowek, dotknięcie = obrót.

    private var boardGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if dragStart == nil {
                    dragStart = .now
                    dragMovedX = 0
                    dragMovedY = 0
                }
                let step = max(cellSize * 0.9, 12)
                let targetX = Int((value.translation.width / step).rounded(.towardZero))
                while dragMovedX < targetX { controller.perform(.right); dragMovedX += 1 }
                while dragMovedX > targetX { controller.perform(.left); dragMovedX -= 1 }
                if value.translation.height > 0 && abs(value.translation.height) > abs(value.translation.width) {
                    let targetY = Int(value.translation.height / step)
                    while dragMovedY < targetY { controller.perform(.softDrop); dragMovedY += 1 }
                }
            }
            .onEnded { value in
                let t = value.translation
                let duration = Date.now.timeIntervalSince(dragStart ?? .now)
                let flickDown = value.predictedEndTranslation.height - t.height
                if abs(t.width) < 10 && abs(t.height) < 10 && duration < 0.3 {
                    controller.perform(.rotateCW)
                } else if t.height > 0, abs(t.height) > abs(t.width), flickDown > 150 {
                    controller.perform(.hardDrop)
                } else if t.height < -40, abs(t.height) > abs(t.width) {
                    controller.perform(.hold)
                }
                dragStart = nil
            }
    }

    // MARK: - Boostery

    private var boosterBar: some View {
        HStack(spacing: 10) {
            ForEach(Booster.allCases) { booster in
                let count = controller.boosterCount(booster)
                Button {
                    guard controller.phase == .playing else { return }
                    if !controller.use(booster) {
                        controller.pause()
                        boosterToBuy = booster
                    }
                } label: {
                    ZStack(alignment: .topTrailing) {
                        Text(booster.emoji)
                            .font(.title2)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                        Text(count > 0 ? "\(count)" : "+")
                            .font(.caption2.weight(.heavy))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(count > 0 ? Color.gold : Color.gem, in: Capsule())
                            .offset(x: 4, y: -6)
                    }
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("\(booster.name), masz \(count)")
            }
        }
    }

    // MARK: - Przyciski sterowania

    private var controls: some View {
        HStack(spacing: 8) {
            RepeatButton(action: { controller.perform(.left) }) { ControlKey(systemImage: "arrow.left") }
                .accessibilityLabel("W lewo")
            RepeatButton(action: { controller.perform(.right) }) { ControlKey(systemImage: "arrow.right") }
                .accessibilityLabel("W prawo")
            RepeatButton(action: { controller.perform(.softDrop) }) { ControlKey(systemImage: "arrow.down") }
                .accessibilityLabel("W dół")
            Button { controller.perform(.hardDrop) } label: { ControlKey(systemImage: "arrow.down.to.line") }
                .accessibilityLabel("Zrzuć")
            Button { controller.perform(.rotateCCW) } label: { ControlKey(systemImage: "arrow.counterclockwise") }
                .accessibilityLabel("Obróć w lewo")
            Button { controller.perform(.rotateCW) } label: { ControlKey(systemImage: "arrow.clockwise") }
                .accessibilityLabel("Obróć w prawo")
        }
        .buttonStyle(PressableStyle())
    }

    // MARK: - Nakładki

    @ViewBuilder
    private var phaseOverlay: some View {
        switch controller.phase {
        case .intro:
            dimmed { introCard }
        case .paused:
            if boosterToBuy == nil && !showShop { dimmed { pauseCard } }
        case .gameOver(let reason):
            dimmed { gameOverCard(reason) }
        case .result:
            if let result = controller.result { dimmed { resultCard(result) } }
        case .playing:
            EmptyView()
        }
    }

    private func dimmed<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea()
            content()
                .padding(24)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).stroke(.white.opacity(0.15)))
                .padding(28)
        }
        .transition(.opacity)
    }

    private var introCard: some View {
        let setup = controller.setup
        return VStack(spacing: 14) {
            Text(setup.title)
                .font(.largeTitle.weight(.black))
                .foregroundStyle(.white)
            if let level = setup.level {
                Text(CampaignLevel.worlds[level.world].name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.gem)
                Label(level.goal.description, systemImage: "target")
                    .font(.headline)
                    .foregroundStyle(.white)
                if let limits = level.limitsDescription {
                    Text(limits).font(.subheadline).foregroundStyle(.white.opacity(0.8))
                }
                HStack(spacing: 14) {
                    ForEach(Array(level.starScores.enumerated()), id: \.offset) { index, score in
                        Label("\(index + 2)★ \(score.formatted())", systemImage: "star.fill")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Color.gold)
                    }
                }
            } else {
                Text(setup.mode.subtitle)
                    .font(.headline)
                    .foregroundStyle(.white.opacity(0.85))
                    .multilineTextAlignment(.center)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("👆 Dotknij planszy – obrót")
                Text("↔️ Przesuń w bok – ruch")
                Text("⬇️ Machnij w dół – zrzut")
                Text("⬆️ Machnij w górę – schowek")
            }
            .font(.footnote)
            .foregroundStyle(.white.opacity(0.75))

            Button("Graj!") { controller.start() }
                .buttonStyle(BigButtonStyle())
            Button("Wróć") { leave() }
                .foregroundStyle(.white.opacity(0.8))
        }
    }

    private var pauseCard: some View {
        VStack(spacing: 14) {
            Text("Pauza").font(.largeTitle.weight(.black)).foregroundStyle(.white)
            Button("Wznów") { controller.resume() }
                .buttonStyle(BigButtonStyle())
            Button("Zacznij od nowa") { controller.restart() }
                .buttonStyle(BigButtonStyle(color: .white.opacity(0.15), textColor: .white))
            Button("Zakończ grę") { controller.quit() }
                .buttonStyle(BigButtonStyle(color: .white.opacity(0.15), textColor: .white))
        }
    }

    private func gameOverCard(_ reason: EndReason) -> some View {
        let cost = controller.reviveCost
        let title: String
        let reviveText: String
        switch reason {
        case .toppedOut: title = "Plansza pełna!"; reviveText = "Wyczyść górę planszy"
        case .outOfPieces: title = "Koniec klocków!"; reviveText = "+10 klocków"
        case .outOfTime: title = "Koniec czasu!"; reviveText = "+30 sekund"
        }
        return VStack(spacing: 14) {
            Text(title).font(.largeTitle.weight(.black)).foregroundStyle(.white)
            Text("Wynik: \(hud.score.formatted())").font(.title3.weight(.bold)).foregroundStyle(.white)
            if let goal = hud.goalText {
                Text(goal).font(.subheadline).foregroundStyle(.white.opacity(0.8))
            }

            Text("Nie poddawaj się! \(reviveText).")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.85))
                .multilineTextAlignment(.center)

            if controller.canAffordRevive {
                Button(cost == 0 ? "Kontynuuj za darmo 👑" : "Kontynuuj za \(cost) 💎") {
                    controller.revive()
                }
                .buttonStyle(BigButtonStyle())
            } else {
                Button("Kup 💎, aby kontynuować") { showShop = true }
                    .buttonStyle(BigButtonStyle(color: .gold))
                Text("Kontynuacja kosztuje \(cost) 💎, masz \(player.gems) 💎.")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.7))
            }

            Button("Zakończ") { controller.giveUp() }
                .buttonStyle(BigButtonStyle(color: .white.opacity(0.15), textColor: .white))
        }
    }

    private func resultCard(_ r: GameController.ResultInfo) -> some View {
        VStack(spacing: 14) {
            Text(r.title)
                .font(.largeTitle.weight(.black))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)

            if controller.setup.mode == .campaign && r.success {
                StarsView(stars: r.reward.stars, size: 34)
            }
            if r.reward.newBest {
                Text("🏆 Nowy rekord!").font(.headline).foregroundStyle(Color.gold)
            }

            HStack(spacing: 20) {
                resultStat("Wynik", r.score.formatted())
                resultStat("Linie", "\(r.lines)")
                resultStat("Czas", controller.setup.mode == .sprint
                           ? GameController.preciseTime(r.time) : CampaignLevel.formatTime(r.time))
            }

            HStack(spacing: 16) {
                Text("+\(r.reward.gems) 💎").font(.title2.weight(.heavy)).foregroundStyle(Color.gem)
                Text("+\(r.reward.xp) XP").font(.title2.weight(.heavy)).foregroundStyle(.white)
            }
            if r.reward.levelsGained > 0 {
                Text("⬆️ Awans na poziom \(player.playerLevel)! +\(r.reward.levelsGained * 25) 💎")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color.gold)
            }
            if !player.state.hasVIP && r.reward.gems > 0 {
                Button {
                    showShop = true
                } label: {
                    Label("Z VIP zdobyłbyś \(r.reward.gems * 2) 💎", systemImage: "crown.fill")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(Color.vip)
                }
            }

            if let next = r.nextLevel {
                Button("Dalej: poziom \(next.number)") { onPlayLevel(next) }
                    .buttonStyle(BigButtonStyle())
            }
            Button("Zagraj jeszcze raz") { controller.restart() }
                .buttonStyle(BigButtonStyle(color: r.nextLevel == nil ? .gem : .white.opacity(0.15),
                                            textColor: r.nextLevel == nil ? .black : .white))
            Button("Menu") { leave() }
                .buttonStyle(BigButtonStyle(color: .white.opacity(0.15), textColor: .white))
        }
    }

    private func resultStat(_ title: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.white.opacity(0.7))
            Text(value).font(.headline.monospacedDigit()).foregroundStyle(.white)
        }
    }

    private func leave() {
        controller.shutdown()
        onExit()
    }
}

private struct BannerView: View {
    let banner: GameController.Banner

    var body: some View {
        Text(banner.text)
            .font(.system(size: banner.big ? 44 : 28, weight: .black, design: .rounded))
            .foregroundStyle(
                LinearGradient(colors: [.white, Color.gem], startPoint: .top, endPoint: .bottom)
            )
            .shadow(color: Color.gem.opacity(0.8), radius: 12)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 24)
            .offset(y: -60)
    }
}
