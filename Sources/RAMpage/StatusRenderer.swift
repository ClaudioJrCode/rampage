import AppKit

/// Um gráfico da barra, pronto para desenhar.
struct BarItem {
    let metric: Metric
    /// Histórico bruto: frações, bytes/s ou watts.
    let values: [Double]
    /// Disco e rede: as duas direções, para o gráfico espelhado. nil nos outros.
    var split: SplitHistory? = nil
    let text: ColorChoice
    let paint: GraphPaint
}

/// Desenha o ícone da barra: para cada gráfico escolhido, rótulo (texto ou ícone) + valor + mini gráfico.
enum StatusRenderer {
    private static let height: CGFloat = 18
    private static let textWidth: CGFloat = 25
    private static let graphWidth: CGFloat = 34
    private static let samplesShown = 30
    private static let gap: CGFloat = 8

    private static var block: CGFloat { textWidth + 3 + graphWidth }

    static func size(count: Int) -> NSSize {
        let count = CGFloat(max(count, 1))
        return NSSize(width: block * count + gap * (count - 1), height: height)
    }

    /// Área do gráfico `index` (rótulo, valor e mini gráfico), a partir de (0, 0).
    static func blockFrame(index: Int) -> NSRect {
        NSRect(x: CGFloat(index) * (block + gap), y: 0, width: block, height: height)
    }

    static var blockGap: CGFloat { gap }

    /// Versão em imagem (usada nos snapshots). No app, a barra usa StatusGraphView, que desenha direto.
    static func image(items: [BarItem], useIcons: Bool, phase: Double) -> NSImage {
        NSImage(size: size(count: items.count), flipped: false) { _ in
            draw(items: items, useIcons: useIcons, phase: phase)
            return true
        }
    }

    /// Desenha a partir de (0, 0) no contexto atual. As cores "auto" seguem o tema de quem desenha.
    static func draw(items: [BarItem], useIcons: Bool, phase: Double) {
        for (index, item) in items.enumerated() {
            drawBlock(item, useIcon: useIcons, phase: phase, x: CGFloat(index) * (block + gap))
        }
    }

    private static func drawBlock(_ item: BarItem, useIcon: Bool, phase: Double, x: CGFloat) {
        let metric = item.metric
        let latest = item.values.last
        // nil = automático: rótulo em cinza e valor na cor do texto do sistema.
        let textColor: NSColor? = switch item.text {
        case .automatic: nil
        case .byUsage: UsageColors.color(for: (latest ?? 0) / metric.reference)
        case .custom(let color): color
        }

        // Rótulo centralizado acima do valor.
        let labelColor = textColor ?? .secondaryLabelColor
        if useIcon,
           let icon = NSImage(systemSymbolName: metric.symbol, accessibilityDescription: metric.shortTitle)?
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
            let title = metric.shortTitle as NSString
            let titleWidth = title.size(withAttributes: titleAttributes).width
            title.draw(at: NSPoint(x: x + (textWidth - titleWidth) / 2, y: 9), withAttributes: titleAttributes)
        }

        // Valores que não cabem (ex.: "1,2G") encolhem a fonte em vez de invadir o gráfico.
        let valueText = (latest.map(metric.compactValue) ?? "–") as NSString
        var valueAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .semibold),
            .foregroundColor: textColor ?? .labelColor,
        ]
        var valueWidth = valueText.size(withAttributes: valueAttributes).width
        if valueWidth > textWidth + 2 {
            valueAttributes[.font] = NSFont.monospacedDigitSystemFont(ofSize: 10 * (textWidth + 2) / valueWidth, weight: .semibold)
            valueWidth = valueText.size(withAttributes: valueAttributes).width
        }
        valueText.draw(at: NSPoint(x: x + (textWidth - valueWidth) / 2, y: -1.5), withAttributes: valueAttributes)

        let frame = NSRect(x: x + textWidth + 3, y: 1, width: graphWidth, height: height - 2)
        let background = NSBezierPath(roundedRect: frame, xRadius: 2.5, yRadius: 2.5)
        NSColor.labelColor.withAlphaComponent(0.1).setFill()
        background.fill()

        guard let context = NSGraphicsContext.current?.cgContext else { return }
        NSGraphicsContext.saveGraphicsState()
        background.addClip()
        if let split = item.split?.suffix(samplesShown + 1) {
            let scale = split.scale(for: metric)
            GraphDrawing.drawMirrored(
                in: context, frame: frame, up: split.up.map { $0 / scale }, down: split.down.map { $0 / scale },
                samplesShown: samplesShown, phase: phase, paint: item.paint, lineWidth: 1, fillAlpha: 0.35,
                usageTop: metric.reference / scale, centerLine: NSColor.labelColor.withAlphaComponent(0.25).cgColor
            )
        } else {
            let window = item.values.suffix(samplesShown + 1)
            let scale = metric.scale(for: window)
            GraphDrawing.draw(
                in: context, frame: frame, values: window.map { $0 / scale }, samplesShown: samplesShown,
                phase: phase, paint: item.paint, lineWidth: 1, fillAlpha: 0.35, usageTop: metric.reference / scale
            )
        }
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
