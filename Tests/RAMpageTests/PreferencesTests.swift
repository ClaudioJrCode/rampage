import AppKit
import Foundation
import Testing
@testable import RAMpage

/// Cada teste usa um preferences.json próprio numa pasta temporária, apontado por RAMPAGE_PREFS.
/// Em série, porque a variável de ambiente é do processo inteiro.
@Suite("preferences.json", .serialized)
@MainActor
struct PreferencesTests {
    let file = FileManager.default.temporaryDirectory
        .appendingPathComponent("rampage-tests-\(UUID().uuidString)/preferences.json")

    private func store(with json: String? = nil) throws -> PreferencesStore {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let json { try json.write(to: file, atomically: true, encoding: .utf8) }
        setenv("RAMPAGE_PREFS", file.path, 1)
        defer { unsetenv("RAMPAGE_PREFS") }
        return PreferencesStore()
    }

    @Test func createsTheDefaultFile() throws {
        let store = try store()
        #expect(store.current == .standard)
        #expect(store.problems.isEmpty)
        let saved = try String(contentsOf: file, encoding: .utf8)
        #expect(saved.contains(#""bar": ["cpu", "mem"]"#))
        #expect(saved.contains(#""graphic_mem_color": "pressure""#))
    }

    @Test func readsEveryOption() throws {
        let store = try store(with: """
        {
          "bar": ["net", "disk"],
          "disk_color": "#FF0000",
          "graphic_net_color": "usage",
          "graphic_mem_color": "pressure",
          "label": "icon",
          "interval": 3
        }
        """)
        let prefs = store.current
        #expect(store.problems.isEmpty)
        #expect(prefs.bar == [.disk, .network]) // sempre na ordem da barra
        #expect(prefs.color(.text, of: .disk).customColor?.hexString == "#FF0000")
        #expect(prefs.color(.graph, of: .network) == .byUsage)
        #expect(prefs.color(.graph, of: .memory) == .automatic)
        #expect(prefs.color(.text, of: .cpu) == .automatic)
        #expect(prefs.useIcons)
        #expect(prefs.interval == 3)
    }

    @Test func reportsInvalidValuesAndKeepsDefaults() throws {
        let store = try store(with: """
        { "bar": ["gpu"], "cpu_color": "verde", "label": "emoji", "interval": 7 }
        """)
        #expect(store.problems.count == 5) // gpu, bar vazio, cor, label, interval
        #expect(store.current.bar == Preferences.standard.bar)
        #expect(store.current.color(.text, of: .cpu) == .automatic)
        #expect(store.current.interval == 1)
    }

    @Test func brokenJSONKeepsTheCurrentChoices() throws {
        let store = try store(with: #"{ "cpu_color": "usage" "#)
        #expect(store.problems.count == 1)
        #expect(store.current == .standard)
    }

    @Test func savedChoicesComeBackTheSame() throws {
        let first = try store()
        first.update { prefs in
            prefs.bar = [.cpu, .energy, .network]
            prefs.setColor(.custom(NSColor(hex: "#30D158")!), .graph, of: .energy)
            prefs.setColor(.byUsage, .text, of: .network)
            prefs.useIcons = true
            prefs.interval = 2
        }
        let second = try store()
        #expect(second.problems.isEmpty)
        #expect(second.current.json == first.current.json)
        #expect(second.current.bar == [.cpu, .energy, .network])
        #expect(second.current.color(.graph, of: .energy).customColor?.hexString == "#30D158")
    }

    @Test func choosingAutomaticGoesBackToTheDefault() throws {
        let store = try store()
        store.update { $0.setColor(.byUsage, .text, of: .cpu) }
        #expect(store.current != .standard)
        store.update { $0.setColor(.automatic, .text, of: .cpu) }
        #expect(store.current == .standard)
    }
}

@Suite("Cores em hexadecimal")
struct HexColorTests {
    @Test(arguments: [("#FFD60A", "#FFD60A"), ("ffd60a", "#FFD60A"), ("#FFF", "#FFFFFF"), ("#FFFFFF99", "#FFFFFF99")])
    func roundTrips(input: String, expected: String) throws {
        #expect(try #require(NSColor(hex: input)).hexString == expected)
    }

    @Test(arguments: ["", "#12", "#GGGGGG", "azul"])
    func rejectsInvalid(input: String) {
        #expect(NSColor(hex: input) == nil)
    }
}
