import SwiftUI

/// Plansza rysowana w `Canvas` – szybko i bez setek widoków.
struct BoardView: View {
    let controller: GameController
    @ObservedObject private var clock: FrameClock

    init(controller: GameController) {
        self.controller = controller
        _clock = ObservedObject(wrappedValue: controller.clock)
    }

    var body: some View {
        let frame = clock.frame
        Canvas { context, size in
            _ = frame
            draw(in: &context, size: size)
        }
        .accessibilityElement()
        .accessibilityLabel(tr("a11y.board"))
    }

    private func draw(in context: inout GraphicsContext, size: CGSize) {
        let engine = controller.engine
        let board = engine.board
        let theme = controller.theme
        let cols = board.width
        let rows = board.visibleHeight
        let cell = min(size.width / CGFloat(cols), size.height / CGFloat(rows))
        let origin = CGPoint(x: (size.width - cell * CGFloat(cols)) / 2,
                             y: (size.height - cell * CGFloat(rows)) / 2)
        let boardRect = CGRect(x: origin.x, y: origin.y, width: cell * CGFloat(cols), height: cell * CGFloat(rows))

        func rect(_ x: Int, _ y: Int) -> CGRect {
            CGRect(x: origin.x + CGFloat(x) * cell,
                   y: origin.y + CGFloat(y - Board.hiddenRows) * cell,
                   width: cell, height: cell)
        }

        // Tło planszy i siatka.
        let panel = Path(roundedRect: boardRect.insetBy(dx: -4, dy: -4), cornerRadius: 10)
        context.fill(panel, with: .color(theme.boardColor.opacity(0.92)))
        context.stroke(panel, with: .color(.white.opacity(0.12)), lineWidth: 1.5)

        var grid = Path()
        for x in 1..<cols {
            let px = origin.x + CGFloat(x) * cell
            grid.move(to: CGPoint(x: px, y: boardRect.minY))
            grid.addLine(to: CGPoint(x: px, y: boardRect.maxY))
        }
        for y in 1..<rows {
            let py = origin.y + CGFloat(y) * cell
            grid.move(to: CGPoint(x: boardRect.minX, y: py))
            grid.addLine(to: CGPoint(x: boardRect.maxX, y: py))
        }
        context.stroke(grid, with: .color(.white.opacity(0.05)), lineWidth: 1)

        var clipped = context
        clipped.clip(to: Path(boardRect))

        // Zablokowane klocki.
        for y in Board.hiddenRows..<board.height {
            for x in 0..<cols {
                switch board[x, y] {
                case .empty: break
                case .block(let c): BlockPainter.block(in: &clipped, rect: rect(x, y), color: theme.color(c), style: theme.style)
                case .garbage: BlockPainter.garbage(in: &clipped, rect: rect(x, y))
                case .gem: BlockPainter.gem(in: &clipped, rect: rect(x, y))
                }
            }
        }

        // Cień miejsca lądowania.
        if controller.showGhost, let ghost = engine.ghost, let current = engine.current, ghost.y != current.y {
            let color = ghost.shape.isBomb ? Color.orange : theme.color(ghost.shape.colorIndex)
            for p in ghost.cells {
                let r = rect(p.x, p.y).insetBy(dx: 2, dy: 2)
                clipped.stroke(Path(roundedRect: r, cornerRadius: cell * 0.18), with: .color(color.opacity(0.55)), lineWidth: 1.5)
                clipped.fill(Path(roundedRect: r, cornerRadius: cell * 0.18), with: .color(color.opacity(0.1)))
            }
        }

        // Spadający klocek.
        if let piece = engine.current {
            for p in piece.cells {
                if piece.shape.isBomb {
                    BlockPainter.bomb(in: &clipped, rect: rect(p.x, p.y))
                } else {
                    BlockPainter.block(in: &clipped, rect: rect(p.x, p.y), color: theme.color(piece.shape.colorIndex), style: theme.style)
                }
            }
        }

        // Błysk usuwanych linii.
        let now = Date.now
        for flash in controller.flashes {
            let t = now.timeIntervalSince(flash.start) / 0.4
            guard t < 1 else { continue }
            for y in flash.rows {
                let r = CGRect(x: boardRect.minX, y: rect(0, y).minY, width: boardRect.width, height: cell)
                    .insetBy(dx: 0, dy: -cell * 0.3 * t)
                clipped.fill(Path(r), with: .color(.white.opacity(0.85 * (1 - t))))
            }
        }

        // Wybuchy bomb.
        for blast in controller.blasts {
            let t = now.timeIntervalSince(blast.start) / 0.5
            guard t < 1 else { continue }
            let c = rect(blast.center.x, blast.center.y)
            let radius = cell * (0.5 + 3 * t)
            let circle = Path(ellipseIn: CGRect(x: c.midX - radius, y: c.midY - radius, width: radius * 2, height: radius * 2))
            clipped.fill(circle, with: .color(.orange.opacity(0.6 * (1 - t))))
            clipped.stroke(circle, with: .color(.yellow.opacity(1 - t)), lineWidth: 3)
        }
    }
}

/// Rysowanie pojedynczych bloków w różnych stylach motywów.
enum BlockPainter {
    static func block(in context: inout GraphicsContext, rect: CGRect, color: Color, style: BlockTheme.Style) {
        let r = rect.insetBy(dx: 1, dy: 1)
        let size = r.width
        switch style {
        case .glow:
            context.fill(Path(roundedRect: rect.insetBy(dx: -1, dy: -1), cornerRadius: size * 0.3), with: .color(color.opacity(0.25)))
            context.fill(Path(roundedRect: r, cornerRadius: size * 0.22), with: .color(color))
            let shine = CGRect(x: r.minX + size * 0.12, y: r.minY + size * 0.1, width: size * 0.76, height: size * 0.32)
            context.fill(Path(roundedRect: shine, cornerRadius: size * 0.14), with: .color(.white.opacity(0.32)))
        case .glass:
            context.fill(Path(roundedRect: r, cornerRadius: size * 0.2), with: .color(color.opacity(0.55)))
            context.stroke(Path(roundedRect: r.insetBy(dx: 1, dy: 1), cornerRadius: size * 0.18), with: .color(color), lineWidth: 2)
            var shine = Path()
            shine.move(to: CGPoint(x: r.minX + size * 0.2, y: r.maxY - size * 0.25))
            shine.addLine(to: CGPoint(x: r.maxX - size * 0.25, y: r.minY + size * 0.2))
            context.stroke(shine, with: .color(.white.opacity(0.6)), style: StrokeStyle(lineWidth: 2, lineCap: .round))
        case .flat:
            context.fill(Path(roundedRect: r, cornerRadius: size * 0.28), with: .color(color))
            context.fill(Path(ellipseIn: CGRect(x: r.midX - size * 0.12, y: r.midY - size * 0.12, width: size * 0.24, height: size * 0.24)),
                         with: .color(.white.opacity(0.35)))
        case .pixel:
            context.fill(Path(r), with: .color(color))
            let b = max(2, size * 0.14)
            context.fill(Path(CGRect(x: r.minX, y: r.minY, width: r.width, height: b)), with: .color(.white.opacity(0.4)))
            context.fill(Path(CGRect(x: r.minX, y: r.minY, width: b, height: r.height)), with: .color(.white.opacity(0.25)))
            context.fill(Path(CGRect(x: r.minX, y: r.maxY - b, width: r.width, height: b)), with: .color(.black.opacity(0.35)))
            context.fill(Path(CGRect(x: r.maxX - b, y: r.minY, width: b, height: r.height)), with: .color(.black.opacity(0.25)))
        }
    }

    static func garbage(in context: inout GraphicsContext, rect: CGRect) {
        let r = rect.insetBy(dx: 1, dy: 1)
        context.fill(Path(roundedRect: r, cornerRadius: r.width * 0.15), with: .color(.garbage))
        context.fill(Path(roundedRect: r.insetBy(dx: r.width * 0.28, dy: r.width * 0.28), cornerRadius: 2), with: .color(.black.opacity(0.25)))
    }

    static func gem(in context: inout GraphicsContext, rect: CGRect) {
        garbage(in: &context, rect: rect)
        let r = rect.insetBy(dx: rect.width * 0.18, dy: rect.width * 0.14)
        var diamond = Path()
        diamond.move(to: CGPoint(x: r.midX, y: r.minY))
        diamond.addLine(to: CGPoint(x: r.maxX, y: r.midY - r.height * 0.1))
        diamond.addLine(to: CGPoint(x: r.midX, y: r.maxY))
        diamond.addLine(to: CGPoint(x: r.minX, y: r.midY - r.height * 0.1))
        diamond.closeSubpath()
        context.fill(diamond, with: .color(.gem))
        context.stroke(diamond, with: .color(.white.opacity(0.8)), lineWidth: 1)
    }

    static func bomb(in context: inout GraphicsContext, rect: CGRect) {
        let r = rect.insetBy(dx: rect.width * 0.08, dy: rect.width * 0.08)
        context.fill(Path(ellipseIn: r.insetBy(dx: -3, dy: -3)), with: .color(.orange.opacity(0.35)))
        context.fill(Path(ellipseIn: r), with: .color(.black))
        context.stroke(Path(ellipseIn: r), with: .color(.orange), lineWidth: 2)
        let spark = CGRect(x: r.maxX - r.width * 0.3, y: r.minY - r.width * 0.05, width: r.width * 0.3, height: r.width * 0.3)
        context.fill(Path(ellipseIn: spark), with: .color(.yellow))
    }
}

/// Mały podgląd klocka (schowek, kolejka).
struct PiecePreview: View {
    let shape: PieceShape?
    let theme: BlockTheme
    var dimmed = false

    var body: some View {
        Canvas { context, size in
            guard let shape else { return }
            let cells = shape.cells(rotation: 0)
            let minX = cells.map(\.x).min() ?? 0, maxX = cells.map(\.x).max() ?? 0
            let minY = cells.map(\.y).min() ?? 0, maxY = cells.map(\.y).max() ?? 0
            let w = CGFloat(maxX - minX + 1), h = CGFloat(maxY - minY + 1)
            let cell = min(size.width / max(w, 4), size.height / max(h, 3))
            let ox = (size.width - w * cell) / 2, oy = (size.height - h * cell) / 2
            for p in cells {
                let r = CGRect(x: ox + CGFloat(p.x - minX) * cell, y: oy + CGFloat(p.y - minY) * cell, width: cell, height: cell)
                if shape.isBomb {
                    BlockPainter.bomb(in: &context, rect: r)
                } else {
                    BlockPainter.block(in: &context, rect: r, color: theme.color(shape.colorIndex), style: theme.style)
                }
            }
        }
        .opacity(dimmed ? 0.35 : 1)
    }
}
