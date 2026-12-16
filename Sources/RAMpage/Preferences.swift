import AppKit

/// Uma cor configurável: automática, pelo uso (verde → amarelo → vermelho) ou uma cor fixa.
enum ColorChoice: Equatable {
    case automatic
    case byUsage
    case custom(NSColor)

    var customColor: NSColor? {
        if case .custom(let color) = self { return color }
        return nil
    }

    /// Valor gravado no JSON. `automatic` é a palavra do automático daquela chave ("auto" ou "pressure").
    func jsonValue(automatic: String) -> String {
        switch self {
        case .automatic: return automatic
        case .byUsage: return "usage"
        case .custom(let color): return color.hexString
        }
    }
}

/// Como pintar um gráfico.
enum GraphPaint {
    case solid(NSColor)
    /// Degradê pela altura: cada ponto fica com a cor do seu nível de uso.
    case usage
}

/// Barra, cores e estilo escolhidos pelo usuário em preferences.json.
struct Preferences: Equatable {
    /// Gráficos na barra, na ordem de `Metric.allCases`. Nunca fica vazio.
    var bar: [Metric] = [.cpu, .memory]
    /// Rótulo e valor de cada gráfico. Sem entrada = automático (segue o tema da barra).
    private(set) var textColors: [Metric: ColorChoice] = [:]
    /// Gráficos. Sem entrada = automático: cor própria de cada um, pressão na memória.
    private(set) var graphColors: [Metric: ColorChoice] = [:]
    /// true = ícones no lugar dos textos "CPU", "MEM"...
    var useIcons = false
    /// Segundos entre leituras (1, 2 ou 3). Mais tempo = menos quadros de animação = menos CPU.
    var interval = 1

    static let intervals = [1, 2, 3]

    static let standard = Preferences()

    func color(_ kind: ColorKind, of metric: Metric) -> ColorChoice {
        (kind == .text ? textColors[metric] : graphColors[metric]) ?? .automatic
    }

    /// O automático não é guardado, assim "tudo automático" é igual ao padrão.
    mutating func setColor(_ choice: ColorChoice, _ kind: ColorKind, of metric: Metric) {
        let value = choice == .automatic ? nil : choice
        if kind == .text { textColors[metric] = value } else { graphColors[metric] = value }
    }

    func graphPaint(for metric: Metric, pressure: MemoryPressure) -> GraphPaint {
        switch color(.graph, of: metric) {
        case .automatic: return .solid(metric == .memory ? pressure.color : metric.automaticGraphColor)
        case .byUsage: return .usage
        case .custom(let color): return .solid(color)
        }
    }

    /// Palavra do automático no JSON: "pressure" no gráfico da memória, "auto" no resto.
    static func automaticWord(_ kind: ColorKind, of metric: Metric) -> String {
        kind == .graph && metric == .memory ? "pressure" : "auto"
    }

    static func jsonKey(_ kind: ColorKind, of metric: Metric) -> String {
        kind == .text ? "\(metric.jsonID)_color" : "graphic_\(metric.jsonID)_color"
    }

    /// Conteúdo do preferences.json, sempre na mesma ordem de chaves.
    var json: String {
        var lines = ["  \"bar\": [\(bar.map { "\"\($0.jsonID)\"" }.joined(separator: ", "))]"]
        for metric in Metric.allCases {
            for kind in [ColorKind.text, .graph] {
                let value = color(kind, of: metric).jsonValue(automatic: Self.automaticWord(kind, of: metric))
                lines.append("  \"\(Self.jsonKey(kind, of: metric))\": \"\(value)\"")
            }
        }
        lines.append("  \"label\": \"\(useIcons ? "icon" : "text")\"")
        lines.append("  \"interval\": \(interval)")
        return "{\n" + lines.joined(separator: ",\n") + "\n}\n"
    }
}

enum ColorKind: Sendable {
    case text, graph
}

/// Escala de cores pelo uso: verde até 50%, amarelo perto de 70%, vermelho a partir de 90%.
enum UsageColors {
    static let stops: [(location: Double, color: NSColor)] = [
        (0.0, .systemGreen), (0.5, .systemGreen), (0.7, .systemYellow), (0.9, .systemRed), (1.0, .systemRed),
    ]

    /// Cor de um percentual (0...1), misturando as cores vizinhas para não mudar em degraus.
    static func color(for value: Double) -> NSColor {
        let v = min(max(value, 0), 1)
        for (a, b) in zip(stops, stops.dropFirst()) where v <= b.location {
            let t = b.location > a.location ? (v - a.location) / (b.location - a.location) : 0
            return a.color.blended(withFraction: CGFloat(t), of: b.color) ?? a.color
        }
        return stops[stops.count - 1].color
    }

    /// Degradê de baixo (0%) para cima (100%). Criado na hora de desenhar, para seguir o tema.
    static func cgGradient(alpha: CGFloat) -> CGGradient? {
        let colors = stops.map { $0.color.withAlphaComponent(alpha).cgColor } as CFArray
        var locations = stops.map { CGFloat($0.location) }
        return CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors, locations: &locations)
    }
}

/// Lê ~/Library/Application Support/RAMpage/preferences.json, recarrega quando o arquivo
/// muda por fora e grava as escolhas feitas na paleta do painel.
@MainActor
final class PreferencesStore: ObservableObject {
    @Published private(set) var current = Preferences.standard
    /// Erros de leitura (cor inválida, JSON quebrado), mostrados no painel.
    @Published private(set) var problems: [String] = []

    let fileURL: URL
    private var lastModified: Date?

    init() {
        if let custom = Foundation.ProcessInfo.processInfo.environment["RAMPAGE_PREFS"] {
            fileURL = URL(fileURLWithPath: custom) // usado em testes
        } else {
            let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            fileURL = support.appendingPathComponent("RAMpage/preferences.json")
        }
        if !FileManager.default.fileExists(atPath: fileURL.path) { save(.standard) }
        reloadIfChanged()
    }

    /// Aplica uma mudança feita no painel: atualiza na hora e grava no arquivo.
    func update(_ change: (inout Preferences) -> Void) {
        var prefs = current
        change(&prefs)
        guard prefs != current else { return }
        current = prefs
        problems = []
        save(prefs)
    }

    func resetToDefaults() {
        update { $0 = .standard }
    }

    /// Barato (só olha a data de modificação); chamado a cada segundo.
    func reloadIfChanged() {
        guard modificationDate() != lastModified else { return }
        lastModified = modificationDate()
        load()
    }

    private func save(_ prefs: Preferences) {
        try? FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? prefs.json.write(to: fileURL, atomically: true, encoding: .utf8)
        lastModified = modificationDate() // não recarregar o que acabou de ser gravado
    }

    private func modificationDate() -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: fileURL.path))?[.modificationDate] as? Date
    }

    private func load() {
        var problems: [String] = []
        guard let data = try? Data(contentsOf: fileURL) else {
            current = .standard
            self.problems = []
            return
        }
        guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            // JSON inválido no meio da edição: mantém as cores atuais.
            self.problems = [L("preferences.json não é um JSON válido")]
            return
        }

        func color(_ key: String, special: String) -> ColorChoice {
            guard let raw = json[key] else { return .automatic }
            guard let text = raw as? String else {
                problems.append(L("%@: use um texto, ex. \"#FFCC00\"", key))
                return .automatic
            }
            let value = text.trimmingCharacters(in: .whitespaces).lowercased()
            if value.isEmpty || value == special || value == "auto" { return .automatic }
            if value == "usage" || value == "uso" { return .byUsage }
            if let parsed = NSColor(hex: value) { return .custom(parsed) }
            problems.append(L("%@: cor inválida \"%@\" (use #RRGGBB, \"auto\" ou \"usage\")", key, text))
            return .automatic
        }

        var prefs = Preferences.standard
        for metric in Metric.allCases {
            for kind in [ColorKind.text, .graph] {
                let key = Preferences.jsonKey(kind, of: metric)
                prefs.setColor(color(key, special: Preferences.automaticWord(kind, of: metric)), kind, of: metric)
            }
        }

        if let raw = json["bar"] {
            let names = (raw as? [Any])?.compactMap { $0 as? String } ?? []
            var chosen: [Metric] = []
            for name in names {
                if let metric = Metric.allCases.first(where: { $0.jsonID == name.lowercased() }) {
                    chosen.append(metric)
                } else {
                    problems.append(L("bar: \"%@\" não existe (use cpu, mem, disk, power, net)", name))
                }
            }
            let ordered = Metric.allCases.filter { chosen.contains($0) }
            if ordered.isEmpty {
                problems.append(L("bar: escolha pelo menos um gráfico"))
            } else {
                prefs.bar = ordered
            }
        }

        switch (json["label"] as? String)?.lowercased() {
        case nil, "text", "texto": prefs.useIcons = false
        case "icon", "icone", "ícone": prefs.useIcons = true
        case let other?:
            problems.append(L("label: \"%@\" não existe (use \"text\" ou \"icon\")", other))
        }

        if let raw = json["interval"] {
            if let seconds = (raw as? NSNumber)?.intValue, Preferences.intervals.contains(seconds) {
                prefs.interval = seconds
            } else {
                problems.append(L("interval: use 1, 2 ou 3"))
            }
        }

        current = prefs
        self.problems = problems
    }
}

extension NSColor {
    /// Aceita "#RRGGBB", "#RRGGBBAA", "#RGB" (com ou sem #).
    convenience init?(hex: String) {
        var digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        if digits.count == 3 { digits = digits.map { "\($0)\($0)" }.joined() }
        if digits.count == 6 { digits += "ff" }
        guard digits.count == 8, let value = UInt64(digits, radix: 16) else { return nil }
        self.init(
            srgbRed: CGFloat((value >> 24) & 0xff) / 255,
            green: CGFloat((value >> 16) & 0xff) / 255,
            blue: CGFloat((value >> 8) & 0xff) / 255,
            alpha: CGFloat(value & 0xff) / 255
        )
    }

    /// "#RRGGBB", ou "#RRGGBBAA" quando tem transparência.
    var hexString: String {
        guard let rgb = usingColorSpace(.sRGB) else { return "#FFFFFF" }
        func byte(_ component: CGFloat) -> Int { Int((min(max(component, 0), 1) * 255).rounded()) }
        let base = String(format: "#%02X%02X%02X", byte(rgb.redComponent), byte(rgb.greenComponent), byte(rgb.blueComponent))
        return byte(rgb.alphaComponent) < 255 ? base + String(format: "%02X", byte(rgb.alphaComponent)) : base
    }
}
