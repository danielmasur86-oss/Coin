import SwiftUI

struct AppBackground: View {
    var colors: [Color] = BlockTheme.neon.background

    var body: some View {
        ZStack {
            LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
            // Delikatne „światła” w tle.
            Circle().fill(Color.hex(0x7B2FF7).opacity(0.25)).frame(width: 320).blur(radius: 90).offset(x: -140, y: -260)
            Circle().fill(Color.hex(0x00E5FF).opacity(0.18)).frame(width: 280).blur(radius: 90).offset(x: 150, y: 280)
        }
        .ignoresSafeArea()
    }
}

struct GemBadge: View {
    let amount: Int
    var onTap: (() -> Void)?

    var body: some View {
        Button {
            onTap?()
        } label: {
            HStack(spacing: 6) {
                Text("💎")
                Text(amount, format: .number)
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(.white)
                if onTap != nil {
                    Image(systemName: "plus.circle.fill")
                        .foregroundStyle(Color.gem)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.ultraThinMaterial, in: Capsule())
        }
        .buttonStyle(.plain)
        .disabled(onTap == nil)
        .accessibilityLabel(tr("home.gemsA11y", ["n": amount]))
        .accessibilityHint(onTap == nil ? "" : tr("home.opensShop"))
    }
}

struct BigButtonStyle: ButtonStyle {
    var color: Color = .gem
    var textColor: Color = .black

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.title3.weight(.heavy))
            .foregroundStyle(textColor)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(color, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct Card<Content: View>: View {
    var tint: Color = .white
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(tint.opacity(0.08))
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(tint.opacity(0.25), lineWidth: 1)
            )
    }
}

struct StarsView: View {
    let stars: Int
    var size: CGFloat = 14

    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<3, id: \.self) { i in
                Image(systemName: i < stars ? "star.fill" : "star")
                    .font(.system(size: size, weight: .bold))
                    .foregroundStyle(i < stars ? Color.gold : .white.opacity(0.3))
            }
        }
        .accessibilityElement()
        .accessibilityLabel(tr("stars.a11y", ["n": stars]))
    }
}

/// Przycisk, który powtarza akcję, dopóki jest wciśnięty (ruch w lewo/prawo/w dół).
struct RepeatButton<Label: View>: View {
    let action: @MainActor () -> Void
    let label: () -> Label
    @State private var repeatTask: Task<Void, Never>?

    init(action: @escaping @MainActor () -> Void, @ViewBuilder label: @escaping () -> Label) {
        self.action = action
        self.label = label
    }

    var body: some View {
        label()
            .scaleEffect(repeatTask == nil ? 1 : 0.92)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard repeatTask == nil else { return }
                        action()
                        repeatTask = Task { @MainActor in
                            try? await Task.sleep(nanoseconds: 170_000_000)
                            while !Task.isCancelled {
                                action()
                                try? await Task.sleep(nanoseconds: 50_000_000)
                            }
                        }
                    }
                    .onEnded { _ in
                        repeatTask?.cancel()
                        repeatTask = nil
                    }
            )
    }
}

/// Wspólny wygląd przycisków sterowania.
struct ControlKey: View {
    let systemImage: String
    var wide = false

    var body: some View {
        Image(systemName: systemImage)
            .font(.title2.weight(.bold))
            .foregroundStyle(.white)
            .frame(width: wide ? 72 : 54, height: 54)
            .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(.white.opacity(0.15)))
    }
}

/// Linki wymagane przez Apple przy subskrypcjach. Podmień na własne adresy!
enum LegalLinks {
    static let terms = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    static let privacy = URL(string: "https://example.com/blocknova/privacy")!
}
