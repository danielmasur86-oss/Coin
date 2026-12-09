import AVFoundation

/// Efekty dźwiękowe syntetyzowane w kodzie – bez plików audio i bez cudzej muzyki.
/// Kategoria .ambient: gra nie przerywa muzyki gracza i milknie przy wyciszonym telefonie.
@MainActor
final class SoundFX {
    static let shared = SoundFX()

    enum Effect: CaseIterable {
        case move, rotate, lock, drop, clear, nova, gem, levelUp, explode, power, revive, gameOver, win, coin
    }

    var enabled = true

    private let engine = AVAudioEngine()
    private var players: [AVAudioPlayerNode] = []
    private var buffers: [Effect: AVAudioPCMBuffer] = [:]
    private var nextPlayer = 0
    private let sampleRate = 44_100.0
    private var ready = false

    private init() {}

    /// Przygotowanie przy starcie aplikacji (generowanie dźwięków trwa kilka milisekund).
    func prepare(enabled: Bool) {
        self.enabled = enabled
        guard !ready, let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1) else { return }
        try? AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        for _ in 0..<6 {
            let p = AVAudioPlayerNode()
            engine.attach(p)
            engine.connect(p, to: engine.mainMixerNode, format: format)
            players.append(p)
        }
        engine.mainMixerNode.outputVolume = 0.55
        for effect in Effect.allCases {
            buffers[effect] = render(effect, format: format)
        }
        ready = true
    }

    func play(_ effect: Effect) {
        guard enabled, ready, let buffer = buffers[effect] else { return }
        if !engine.isRunning {
            do { try engine.start() } catch { return }
        }
        let p = players[nextPlayer]
        nextPlayer = (nextPlayer + 1) % players.count
        p.scheduleBuffer(buffer, at: nil, options: .interrupts, completionHandler: nil)
        if !p.isPlaying { p.play() }
    }

    // MARK: - Synteza

    private enum Wave { case sine, square, triangle, noise }

    /// Nuta: częstotliwość startowa → końcowa (glissando), czas trwania, głośność.
    private struct Note {
        var from: Double
        var to: Double
        var duration: Double
        var volume: Double = 0.5
        var wave: Wave = .triangle
    }

    private func notes(for effect: Effect) -> [Note] {
        switch effect {
        case .move: return [Note(from: 520, to: 520, duration: 0.025, volume: 0.12, wave: .square)]
        case .rotate: return [Note(from: 640, to: 900, duration: 0.04, volume: 0.14, wave: .triangle)]
        case .lock: return [Note(from: 180, to: 120, duration: 0.06, volume: 0.35, wave: .triangle)]
        case .drop: return [Note(from: 300, to: 70, duration: 0.09, volume: 0.45, wave: .triangle),
                            Note(from: 0, to: 0, duration: 0.03, volume: 0.15, wave: .noise)]
        case .clear: return [Note(from: 523, to: 523, duration: 0.07), Note(from: 659, to: 659, duration: 0.07),
                             Note(from: 784, to: 1046, duration: 0.14)]
        case .nova: return [Note(from: 523, to: 523, duration: 0.07, wave: .square), Note(from: 659, to: 659, duration: 0.07, wave: .square),
                            Note(from: 784, to: 784, duration: 0.07, wave: .square), Note(from: 1046, to: 1568, duration: 0.28, wave: .square)]
        case .gem: return [Note(from: 1318, to: 1318, duration: 0.05, volume: 0.3, wave: .sine),
                           Note(from: 1760, to: 1760, duration: 0.12, volume: 0.3, wave: .sine)]
        case .levelUp: return [Note(from: 392, to: 392, duration: 0.08), Note(from: 523, to: 523, duration: 0.08),
                               Note(from: 659, to: 659, duration: 0.08), Note(from: 784, to: 784, duration: 0.18)]
        case .explode: return [Note(from: 0, to: 0, duration: 0.35, volume: 0.55, wave: .noise),
                               Note(from: 120, to: 40, duration: 0.2, volume: 0.4, wave: .sine)]
        case .power: return [Note(from: 300, to: 1200, duration: 0.22, volume: 0.35, wave: .square)]
        case .revive: return [Note(from: 262, to: 524, duration: 0.18, volume: 0.4, wave: .triangle),
                              Note(from: 524, to: 1048, duration: 0.25, volume: 0.4, wave: .triangle)]
        case .gameOver: return [Note(from: 392, to: 392, duration: 0.15), Note(from: 330, to: 330, duration: 0.15),
                                Note(from: 262, to: 196, duration: 0.45)]
        case .win: return [Note(from: 523, to: 523, duration: 0.1), Note(from: 659, to: 659, duration: 0.1),
                           Note(from: 784, to: 784, duration: 0.1), Note(from: 1046, to: 1046, duration: 0.12),
                           Note(from: 784, to: 784, duration: 0.08), Note(from: 1046, to: 1046, duration: 0.35)]
        case .coin: return [Note(from: 988, to: 988, duration: 0.06, volume: 0.3, wave: .square),
                            Note(from: 1319, to: 1319, duration: 0.18, volume: 0.3, wave: .square)]
        }
    }

    private func render(_ effect: Effect, format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let sequence = notes(for: effect)
        let total = sequence.reduce(0) { $0 + Int($1.duration * sampleRate) }
        guard total > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(total)),
              let data = buffer.floatChannelData?[0] else { return nil }

        var rng = SeededGenerator(seed: 7)
        var index = 0
        var phase = 0.0
        for note in sequence {
            let count = Int(note.duration * sampleRate)
            for i in 0..<count {
                let t = Double(i) / Double(max(count - 1, 1))
                let freq = note.from + (note.to - note.from) * t
                phase += freq / sampleRate
                phase -= phase.rounded(.down)
                let raw: Double
                switch note.wave {
                case .sine: raw = sin(2 * .pi * phase)
                case .square: raw = phase < 0.5 ? 0.6 : -0.6
                case .triangle: raw = 1 - 4 * abs(phase - 0.5)
                case .noise: raw = Double.random(in: -1...1, using: &rng)
                }
                // Krótki atak i wygaszanie – bez trzasków.
                let attack = min(1, Double(i) / (0.004 * sampleRate))
                let release = pow(1 - t, 1.6)
                data[index] = Float(raw * note.volume * attack * release)
                index += 1
            }
        }
        buffer.frameLength = AVAudioFrameCount(total)
        return buffer
    }
}
