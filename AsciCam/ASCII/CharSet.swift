import Foundation

struct CharSet: Hashable, Identifiable, Sendable {
    let id: String
    let name: String
    /// Characters ordered from lightest (least dense) to densest. The first
    /// character should typically be the space ' ' (or another low-density mark).
    let characters: [Character]

    init(id: String, name: String, characters: [Character]) {
        self.id = id
        self.name = name
        self.characters = characters
    }

    init(id: String, name: String, string: String) {
        self.init(id: id, name: name, characters: Array(string))
    }
}

extension CharSet {
    static let classic = CharSet(
        id: "classic",
        name: "Classic",
        string: " .'`,:-=+*#%@"
    )

    static let codeSyms = CharSet(
        id: "code",
        name: "Code",
        string: " .,:;|/\\<>()[]{}!?*+=#%@"
    )

    static let mathSyms = CharSet(
        id: "math",
        name: "Math",
        string: " ·∙·:±∓≈≠≤≥πφλσμΩ∂∇∑∏∫"
    )

    static let greekSyms = CharSet(
        id: "greek",
        name: "Greek",
        string: " αβγδεζηθικλμνξοπρστυφχψω"
    )

    /// 64 distinct braille glyphs from U+2800..U+283F, ordered roughly by
    /// raised-dot count so they form a luminance ramp.
    static let braille: CharSet = {
        let base: UInt32 = 0x2800
        let codePoints: [UInt32] = (0..<64).map { idx in
            // Pick a code that has popcount close to `idx % 9` to approximate density.
            // Simplest predictable ordering: sort 0..255 by popcount and take first 64.
            return base + UInt32(idx)
        }
        let sorted = codePoints.sorted { a, b in
            let popA = (a & 0xFF).nonzeroBitCount
            let popB = (b & 0xFF).nonzeroBitCount
            if popA != popB { return popA < popB }
            return a < b
        }
        let chars = sorted.compactMap { UnicodeScalar($0).map(Character.init) }
        return CharSet(id: "braille", name: "Braille", characters: chars)
    }()

    static let katakanaCode = CharSet(
        id: "katakana_code",
        name: "Katakana",
        string: " ｦｧｨｩｪｫｬｭｮｯｰｱｲｳｴｵｶｷｸｹｺｻｼｽｾｿﾀﾁﾂﾃﾄﾅﾆﾇﾈﾉﾊﾋﾌﾍﾎﾏﾐﾑﾒﾓﾔﾕﾖﾗﾘﾙﾚﾛﾜﾝ"
    )

    static let hexDump = CharSet(
        id: "hex",
        name: "Hex",
        string: " .0123456789ABCDEF"
    )

    static let binary = CharSet(
        id: "binary",
        name: "Binary",
        string: " 01"
    )

    /// Dense block + shade ramp. Useful for the Mono Press preset and as a
    /// fallback when very high density is needed.
    static let blockShade = CharSet(
        id: "block_shade",
        name: "Blocks",
        string: " ░▒▓█"
    )

    /// Very dense, high-fidelity ramp inspired by classic image-to-ASCII
    /// conversion. Used by the Edge Dither preset for crisp outlines.
    static let dense = CharSet(
        id: "dense",
        name: "Dense",
        string: " .`'\",:;Il!i><~+_-?][}{1)(|\\/tfjrxnuvczXYUJCLQ0OZmwqpdbkhao*#MW&8%B@"
    )

    static let builtIns: [CharSet] = [
        .classic, .codeSyms, .mathSyms, .greekSyms,
        .braille, .katakanaCode, .hexDump, .binary, .blockShade, .dense
    ]

    static func builtIn(id: String) -> CharSet? {
        builtIns.first { $0.id == id }
    }
}
