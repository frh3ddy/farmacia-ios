import Foundation
import Testing
@testable import FarmaciaKit

struct PaletteTests {
    // MARK: Parsing

    @Test("given #eff0f2, should parse to (239, 240, 242) opaque")
    func parsesHex() throws {
        let color = try #require(RGBA(css: "#eff0f2"))
        #expect(color == RGBA(239, 240, 242))
        #expect(color.alpha == 1)
    }

    @Test("given rgba(239, 240, 242, 0.78), should parse the channels and the alpha")
    func parsesRGBA() throws {
        #expect(try #require(RGBA(css: "rgba(239, 240, 242, 0.78)")) == RGBA(239, 240, 242, alpha: 0.78))
    }

    @Test("given text that isn't a color, should return nil", arguments: ["", "eff0f2", "#eff0f", "#gggggg", "rgba(1, 2)"])
    func rejectsGarbage(text: String) {
        #expect(RGBA(css: text) == nil)
    }

    // MARK: Drift against the canvas

    @Test("given docs/design/tokens.json, every Piedra and Noche color token should equal the Palette value",
          arguments: ["piedra", "noche"])
    func matchesTokensFile(theme: String) throws {
        let palette = theme == "piedra" ? Palette.piedra : Palette.noche
        let tokens = try Self.canvasTokens()
        // Every token in the file is in the palette, and every palette token is in the file.
        #expect(Set(tokens.map(\.name)) == Set(Palette.tokenNames))
        for token in tokens {
            let css = try #require(token.value[theme], "token \(token.name) has no \(theme) value")
            let expected = try #require(RGBA(css: css), "token \(token.name) \(theme) = \(css) doesn't parse")
            #expect(palette[token.name] == expected, "token \(token.name) in \(theme)")
        }
    }

    // MARK: Contrast

    @Test("given black on white, should be 21:1; given white on white, 1:1")
    func contrastExtremes() {
        let black = RGBA(0, 0, 0), white = RGBA(255, 255, 255)
        #expect(abs(Contrast.ratio(black, white) - 21) < 0.001)
        #expect(abs(Contrast.ratio(white, black) - 21) < 0.001)
        #expect(Contrast.ratio(white, white) == 1)
    }

    @Test("given ink, ink2, muted, ok, low and out on card, should be at least 4.5:1",
          arguments: [("piedra", Palette.piedra), ("noche", Palette.noche)])
    func textOnCard(theme: String, palette: Palette) throws {
        for name in ["ink", "ink2", "muted", "ok", "low", "out"] {
            let text = try #require(palette[name], "no token \(name)")
            #expect(Contrast.ratio(text, palette.card) >= 4.5, "\(name) on card in \(theme)")
        }
    }

    @Test("given selInk on sel, should be at least 4.5:1",
          arguments: [("piedra", Palette.piedra), ("noche", Palette.noche)])
    func selectionLabel(theme: String, palette: Palette) {
        #expect(Contrast.ratio(palette.selInk, palette.sel) >= 4.5, "selInk on sel in \(theme)")
    }

    // Documented, not asserted: `faint` misses 4.5:1 on `card` (2.65:1 in Piedra), so it is only for small
    // uppercase labels and metadata, never body text (tokens.json, `faint.usage`).

    // MARK: Tones (D3)

    @Test("given each tone, should map to its canvas state token",
          arguments: [(Tone.positive, "ok"), (.caution, "low"), (.critical, "out"), (.info, "sel"), (.neutral, "muted")])
    func toneTokens(tone: Tone, name: String) {
        #expect(Palette.piedra[tone] == Palette.piedra[name])
        #expect(Palette.noche[tone] == Palette.noche[name])
    }

    // MARK: Helpers

    struct Token: Decodable {
        let name: String
        let value: [String: String]
    }

    /// FarmaciaKit/Tests/FarmaciaKitTests/PaletteTests.swift → repo root → docs/design/tokens.json
    static func canvasTokens() throws -> [Token] {
        struct File: Decodable {
            struct Colors: Decodable { let tokens: [Token] }
            let color: Colors
        }
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("docs/design/tokens.json")
        return try JSONDecoder().decode(File.self, from: Data(contentsOf: url)).color.tokens
    }
}
