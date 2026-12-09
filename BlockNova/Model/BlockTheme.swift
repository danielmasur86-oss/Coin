import SwiftUI

/// Motyw graficzny klocków i planszy – kupowany za diamenty albo dostępny w pakietach premium.
struct BlockTheme: Identifiable {
    enum Style { case glow, glass, flat, pixel }
    enum Requirement { case free, gems(Int), vip, pass, starter }

    let id: String
    let name: String
    let requirement: Requirement
    let style: Style
    let colors: [Color]          // 7 kolorów klocków
    let background: [Color]      // gradient tła
    let boardColor: Color

    func color(_ index: Int) -> Color { colors[((index % colors.count) + colors.count) % colors.count] }

    static let neon = BlockTheme(
        id: "neon", name: "Neon", requirement: .free, style: .glow,
        colors: [.hex(0x00E5FF), .hex(0xFFD60A), .hex(0xC77DFF), .hex(0x39FF88), .hex(0xFF4D6D), .hex(0x4D7CFF), .hex(0xFF9F1C)],
        background: [.hex(0x1A1240), .hex(0x07061A)], boardColor: .hex(0x0E0B2B))

    static let pastel = BlockTheme(
        id: "pastel", name: "Pastele", requirement: .starter, style: .flat,
        colors: [.hex(0x9BF6FF), .hex(0xFDFFB6), .hex(0xBDB2FF), .hex(0xCAFFBF), .hex(0xFFADAD), .hex(0xA0C4FF), .hex(0xFFD6A5)],
        background: [.hex(0x3B3355), .hex(0x1E1B2E)], boardColor: .hex(0x2A2540))

    static let crystal = BlockTheme(
        id: "crystal", name: "Kryształ", requirement: .gems(500), style: .glass,
        colors: [.hex(0x7FDBFF), .hex(0xE0F7FA), .hex(0xB39DDB), .hex(0x80CBC4), .hex(0xF48FB1), .hex(0x90CAF9), .hex(0xFFE082)],
        background: [.hex(0x0D3B66), .hex(0x041C32)], boardColor: .hex(0x06264A))

    static let lava = BlockTheme(
        id: "lava", name: "Lawa", requirement: .gems(800), style: .glow,
        colors: [.hex(0xFF6B00), .hex(0xFFC300), .hex(0xFF0054), .hex(0xFF8E3C), .hex(0xD00000), .hex(0xFFB703), .hex(0xE85D04)],
        background: [.hex(0x3D0000), .hex(0x120000)], boardColor: .hex(0x1F0500))

    static let galaxy = BlockTheme(
        id: "galaxy", name: "Galaktyka", requirement: .gems(1_200), style: .glass,
        colors: [.hex(0x8EC5FC), .hex(0xF9F871), .hex(0xE0C3FC), .hex(0x84FAB0), .hex(0xFF9A9E), .hex(0x6A82FB), .hex(0xFCB69F)],
        background: [.hex(0x2B1055), .hex(0x0B0420)], boardColor: .hex(0x120732))

    static let retro = BlockTheme(
        id: "retro", name: "Retro Pixel", requirement: .vip, style: .pixel,
        colors: [.hex(0x5BC0EB), .hex(0xFDE74C), .hex(0xC3A1FF), .hex(0x9BC53D), .hex(0xE55934), .hex(0x3E7CB1), .hex(0xFA7921)],
        background: [.hex(0x22223B), .hex(0x0F0F1C)], boardColor: .hex(0x14142A))

    static let gold = BlockTheme(
        id: "gold", name: "Złoto", requirement: .pass, style: .glow,
        colors: [.hex(0xFFE66D), .hex(0xFFD700), .hex(0xF4C430), .hex(0xFFF3B0), .hex(0xE6B800), .hex(0xFFCF40), .hex(0xFFB627)],
        background: [.hex(0x2E2300), .hex(0x0F0B00)], boardColor: .hex(0x1C1500))

    static let all: [BlockTheme] = [neon, pastel, crystal, lava, galaxy, retro, gold]

    static func theme(id: String) -> BlockTheme { all.first { $0.id == id } ?? neon }
}

extension Color {
    static func hex(_ value: UInt32) -> Color {
        Color(red: Double((value >> 16) & 0xFF) / 255,
              green: Double((value >> 8) & 0xFF) / 255,
              blue: Double(value & 0xFF) / 255)
    }

    static let gem = Color.hex(0x5EEAD4)
    static let gold = Color.hex(0xFFC94A)
    static let vip = Color.hex(0xFF5CA8)
    static let garbage = Color.hex(0x5A5F73)
}
