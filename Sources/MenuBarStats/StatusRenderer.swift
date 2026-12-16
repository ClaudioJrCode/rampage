import AppKit

/// Desenha o ícone da barra: rótulo (texto ou ícone) + percentual + mini gráfico, para CPU e memória.
enum StatusRenderer {
    private static let height: CGFloat = 18
    private static let textWidth: CGFloat = 25
    private static let graphWidth: CGFloat = 34
    private static let samplesShown = 30
    private static let gap: CGFloat = 8

    private static var block: CGFloat { textWidth + 3 + graphWidth }
    static var size: NSSize { NSSize(width: block * 2 + gap, height: height) }

    /// Versão em imagem (usada nos snapshots). No app, a barra usa StatusGraphView, que desenha direto.
    static func image(cpu: [Double], memory: [Double], pressure: MemoryPressure, preferences: Preferences, phase: Double) -> NSImage {
        NSImage(size: size, flipped: false) { _ in
            draw(cpu: cpu, memory: memory, pressure: pressure, preferences: preferences, phase: phase)
            return true
        }
    }

    /// Desenha a partir de (0, 0) no contexto atual. As cores "auto" seguem o tema de quem desenha.
    static func draw(cpu: [Double], memory: [Double], pressure: MemoryPressure, preferences: Preferences, phase: Double) {
        drawBlock(
            title: "CPU", symbol: "cpu", values: cpu,
            text: preferences.cpuColor, graph: preferences.cpuGraphPaint,
            useIcon: preferences.useIcons, phase: phase, x: 0
        )
        drawBlock(
            title: "MEM", symbol: "memorychip", values: memory,
            text: preferences.memColor, graph: preferences.memoryGraphPaint(for: pressure),
            useIcon: preferences.useIcons, phase: phase, x: block + gap
        )
    }

    private static func drawBlock(
        title: String, symbol: String, values: [Double],
        text: ColorChoice, graph: GraphPaint, useIcon: Bool, phase: Double, x: CGFloat
    ) {
        let latest = values.last ?? 0
        // nil = automático: rótulo em cinza e percentual na cor do texto do sistema.
        let textColor: NSColor? = switch text {
        case .automatic: nil
        case .byUsage: UsageColors.color(for: latest)
        case .custom(let color): color
        }

        // Rótulo centralizado acima do percentual.
        let labelColor = textColor ?? .secondaryLabelColor
        if useIcon,
           let icon = NSImage(systemSymbolName: symbol, accessibilityDescription: title)?
            .withSymbolConfiguration(
                NSImage.SymbolConfiguration(pointSize: 7.5, weight: .bold)
                    .applying(NSImage.SymbolConfiguration(paletteColors: [labelColor]))
            ) {
            icon.draw(in: NSRect(
                x: x + (textWidth - icon.size.width) / 2,
                y: height - icon.size.height - 0.5,
                width: icon.size.width,
                height: icon.size.height
            ))
        } else {
            let titleAttributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 7.5, weight: .semibold),
                .foregroundColor: labelColor,
            ]
            let titleWidth = (title as NSString).size(withAttributes: titleAttributes).width
            (title as NSString).draw(at: NSPoint(x: x + (textWidth - titleWidth) / 2, y: 9), withAttributes: titleAttributes)
        }

        let valueAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .semibold),
            .foregroundColor: textColor ?? .labelColor,
        ]
        let percent = "\(Int((latest * 100).rounded()))%" as NSString
        let valueWidth = percent.size(withAttributes: valueAttributes).width
        percent.draw(at: NSPoint(x: x + (textWidth - valueWidth) / 2, y: -1.5), withAttributes: valueAttributes)

        let frame = NSRect(x: x + textWidth + 3, y: 1, width: graphWidth, height: height - 2)
        let background = NSBezierPath(roundedRect: frame, xRadius: 2.5, yRadius: 2.5)
        NSColor.labelColor.withAlphaComponent(0.1).setFill()
        background.fill()

        guard let context = NSGraphicsContext.current?.cgContext else { return }
        NSGraphicsContext.saveGraphicsState()
        background.addClip()
        GraphDrawing.draw(
            in: context, frame: frame, values: values, samplesShown: samplesShown,
            phase: phase, paint: graph, lineWidth: 1, fillAlpha: 0.35
        )
        NSGraphicsContext.restoreGraphicsState()
    }
}

/// View fixa dentro do item da barra. Redesenhar só marca a view como suja: bem mais barato
/// que trocar a imagem do botão a cada quadro (o que faz o macOS recalcular o item inteiro).
final class StatusGraphView: NSView {
    var render: (() -> Void)?

    override func draw(_ dirtyRect: NSRect) {
        render?()
    }

    /// Cliques passam para o botão da barra.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

extension MemoryPressure {
    var color: NSColor {
        switch self {
        case .normal: return .systemGreen
        case .warning: return .systemOrange
        case .critical: return .systemRed
        }
    }
}
