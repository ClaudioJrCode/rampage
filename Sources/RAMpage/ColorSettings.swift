import AppKit
import SwiftUI

/// Cada cor configurável da barra.
enum ColorSlot: CaseIterable, Identifiable {
    case cpuText, cpuGraph, memText, memGraph

    var id: Self { self }

    var title: String {
        switch self {
        case .cpuText: return L("Texto da CPU")
        case .cpuGraph: return L("Gráfico da CPU")
        case .memText: return L("Texto da memória")
        case .memGraph: return L("Gráfico da memória")
        }
    }

    /// Nome do valor automático, mostrado quando nenhuma cor foi escolhida.
    var automatic: String {
        switch self {
        case .cpuText, .memText: return L("Automático")
        case .cpuGraph: return L("Azul")
        case .memGraph: return L("Pela pressão")
        }
    }

    var keyPath: WritableKeyPath<Preferences, ColorChoice> {
        switch self {
        case .cpuText: return \.cpuColor
        case .cpuGraph: return \.graphicCPUColor
        case .memText: return \.memColor
        case .memGraph: return \.graphicMemColor
        }
    }

    /// Como desenhar a bolinha do valor automático.
    var automaticStyle: AnyShapeStyle {
        switch self {
        case .cpuText, .memText:
            // Metade clara, metade escura: segue o tema da barra.
            return AnyShapeStyle(LinearGradient(
                stops: [.init(color: .white, location: 0.5), .init(color: .black, location: 0.5)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            ))
        case .cpuGraph:
            return AnyShapeStyle(Color(nsColor: .systemBlue))
        case .memGraph:
            return AnyShapeStyle(LinearGradient(
                colors: [Color(nsColor: .systemGreen), Color(nsColor: .systemOrange), Color(nsColor: .systemRed)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            ))
        }
    }

    /// Texto ao lado da cor quando não é uma cor fixa.
    func caption(for choice: ColorChoice) -> String? {
        switch choice {
        case .automatic: return automatic
        case .byUsage: return L("Por uso")
        case .custom: return nil
        }
    }

    func swatchStyle(for choice: ColorChoice) -> AnyShapeStyle {
        switch choice {
        case .automatic: return automaticStyle
        case .byUsage: return usageStyle
        case .custom(let color): return AnyShapeStyle(Color(nsColor: color))
        }
    }

    /// Bolinha da opção "Por uso": verde embaixo, vermelho em cima, como nos gráficos.
    var usageStyle: AnyShapeStyle { AnyShapeStyle(UsageColors.verticalGradient) }

    /// Cor inicial da janela "Outra cor…" quando o valor é automático.
    var automaticColor: NSColor {
        switch self {
        case .cpuText, .memText: return .white
        case .cpuGraph: return .systemBlue
        case .memGraph: return .systemGreen
        }
    }
}

private struct Preset: Identifiable {
    let name: String
    let hex: String
    var id: String { hex }
    var color: NSColor { NSColor(hex: hex)! }
}

private let presets: [Preset] = [
    Preset(name: L("Branco"), hex: "#FFFFFF"),
    Preset(name: L("Cinza claro"), hex: "#D1D1D6"),
    Preset(name: L("Cinza"), hex: "#8E8E93"),
    Preset(name: L("Preto"), hex: "#000000"),
    Preset(name: L("Vermelho"), hex: "#FF453A"),
    Preset(name: L("Laranja"), hex: "#FF9F0A"),
    Preset(name: L("Amarelo"), hex: "#FFD60A"),
    Preset(name: L("Verde"), hex: "#30D158"),
    Preset(name: L("Menta"), hex: "#63E6BE"),
    Preset(name: L("Ciano"), hex: "#64D2FF"),
    Preset(name: L("Azul"), hex: "#0A84FF"),
    Preset(name: L("Índigo"), hex: "#5E5CE6"),
    Preset(name: L("Roxo"), hex: "#BF5AF2"),
    Preset(name: L("Rosa"), hex: "#FF375F"),
]

/// Paleta do painel: toque numa cor e escolha entre as cores prontas, o automático ou outra cor.
/// Cada mudança vale na hora e é guardada no preferences.json.
struct ColorSettings: View {
    @ObservedObject var preferences: PreferencesStore
    @State private var expanded: ColorSlot?

    var body: some View {
        let prefs = preferences.current
        VStack(alignment: .leading, spacing: 8) {
            Text(L("Cores da barra")).font(.headline)

            ForEach(ColorSlot.allCases) { slot in
                let value = prefs[keyPath: slot.keyPath]
                VStack(alignment: .leading, spacing: 8) {
                    Button {
                        withAnimation(.easeInOut(duration: 0.15)) { expanded = expanded == slot ? nil : slot }
                    } label: {
                        HStack {
                            Text(slot.title)
                            Spacer()
                            if let caption = slot.caption(for: value) {
                                Text(caption).font(.caption).foregroundStyle(.secondary)
                            }
                            Swatch(style: slot.swatchStyle(for: value), size: 18, selected: false)
                            Image(systemName: "chevron.down")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .rotationEffect(.degrees(expanded == slot ? 180 : 0))
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if expanded == slot {
                        SwatchGrid(slot: slot, current: value) { choice in
                            preferences.update { $0[keyPath: slot.keyPath] = choice }
                        }
                    }
                }
                .font(.callout)
            }

            HStack {
                Text(L("Rótulo"))
                Spacer()
                Picker(L("Rótulo"), selection: Binding(
                    get: { prefs.useIcons },
                    set: { useIcons in preferences.update { $0.useIcons = useIcons } }
                )) {
                    Text(L("CPU / MEM")).tag(false)
                    Text(L("Ícones")).tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            .font(.callout)

            HStack {
                Text(L("Atualizar a cada"))
                Spacer()
                Picker(L("Atualizar a cada"), selection: Binding(
                    get: { prefs.interval },
                    set: { seconds in preferences.update { $0.interval = seconds } }
                )) {
                    ForEach(Preferences.intervals, id: \.self) { seconds in
                        Text(verbatim: "\(seconds) s").tag(seconds)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            .font(.callout)
            .help(L("Intervalos maiores gastam menos CPU; a animação continua suave."))

            Button(L("Restaurar cores padrão")) {
                expanded = nil
                preferences.resetToDefaults()
            }
            .controlSize(.small)
            .disabled(prefs == .standard)
            .padding(.top, 2)
        }
    }
}

/// Grade de cores de uma linha: automático, por uso, cores prontas e "outra cor" no fim.
private struct SwatchGrid: View {
    let slot: ColorSlot
    let current: ColorChoice
    let pick: (ColorChoice) -> Void

    var body: some View {
        let currentHex = current.customColor?.hexString
        let isPreset = presets.contains { $0.hex == currentHex }
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(24), spacing: 8), count: 9), alignment: .leading, spacing: 10) {
            Button { pick(.automatic) } label: {
                Swatch(style: slot.automaticStyle, size: 22, selected: current == .automatic)
            }
            .help(slot.automatic)

            Button { pick(.byUsage) } label: {
                Swatch(style: slot.usageStyle, size: 22, selected: current == .byUsage)
            }
            .help(L("Por uso: verde até 50%, amarelo perto de 70%, vermelho a partir de 90%"))

            ForEach(presets) { preset in
                Button { pick(.custom(preset.color)) } label: {
                    Swatch(style: AnyShapeStyle(Color(nsColor: preset.color)), size: 22, selected: preset.hex == currentHex)
                }
                .help(preset.name)
            }

            Button {
                ColorPanelBridge.shared.open(initial: current.customColor ?? slot.automaticColor) { pick(.custom($0)) }
            } label: {
                ZStack {
                    Swatch(
                        style: AnyShapeStyle(AngularGradient(colors: [.red, .yellow, .green, .cyan, .blue, .purple, .red], center: .center)),
                        size: 22,
                        selected: currentHex != nil && !isPreset
                    )
                    Image(systemName: "plus").font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
                        .shadow(radius: 1)
                }
            }
            .help(L("Outra cor…"))
        }
        .buttonStyle(.plain)
        .padding(.leading, 2)
        .padding(.bottom, 4)
    }
}

private struct Swatch: View {
    let style: AnyShapeStyle
    let size: CGFloat
    let selected: Bool

    var body: some View {
        Circle()
            .fill(style)
            .overlay(Circle().strokeBorder(Color.primary.opacity(0.25), lineWidth: 1))
            .frame(width: size, height: size)
            .overlay(
                Circle()
                    .stroke(Color.accentColor, lineWidth: 2)
                    .padding(-3)
                    .opacity(selected ? 1 : 0)
            )
            .contentShape(Circle())
    }
}

/// Abre a janela de cores do macOS para "Outra cor…".
/// Um app de barra quase nunca fica "ativo", e por padrão essa janela se esconde quando o app
/// não está ativo; por isso ela é configurada para ficar visível e acima do painel.
@MainActor
final class ColorPanelBridge: NSObject {
    static let shared = ColorPanelBridge()
    private var onChange: ((NSColor) -> Void)?

    func open(initial: NSColor, onChange: @escaping (NSColor) -> Void) {
        let panel = NSColorPanel.shared
        self.onChange = nil
        panel.showsAlpha = true
        panel.isContinuous = true
        panel.color = initial
        self.onChange = onChange
        panel.setTarget(self)
        panel.setAction(#selector(colorChanged(_:)))
        panel.hidesOnDeactivate = false
        panel.level = .popUpMenu
        panel.orderFrontRegardless()
        panel.makeKey()
    }

    @objc private func colorChanged(_ sender: NSColorPanel) {
        onChange?(sender.color)
    }

    func close() {
        onChange = nil
        if NSColorPanel.sharedColorPanelExists { NSColorPanel.shared.close() }
    }
}
