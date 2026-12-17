import AppKit

/// Desenha um gráfico de histórico (área + linha curva) com Core Graphics. Usado na barra e no
/// painel: é um único traço por quadro, bem mais leve que o Swift Charts.
enum GraphDrawing {
    /// - Parameters:
    ///   - context: contexto com y para cima (0% embaixo).
    ///   - frame: área do gráfico; 0% em `minY`, 100% em `maxY`.
    ///   - samplesShown: quantas amostras cabem na largura.
    ///   - usageTop: no `.usage`, a altura (fração do quadro) em que o degradê chega ao vermelho.
    ///     1 nas porcentagens; nas taxas, onde fica o valor de referência na escala atual.
    ///   - phase: 0...1, quanto da próxima amostra já passou. A amostra mais nova começa logo
    ///     depois da borda direita e entra deslizando; quando chega a próxima, ela está exatamente
    ///     na borda, então a rolagem é contínua, sem pulos.
    static func draw(
        in context: CGContext, frame: CGRect, values: [Double], samplesShown: Int,
        phase: Double, paint: GraphPaint, lineWidth: CGFloat, fillAlpha: CGFloat, usageTop: Double = 1
    ) {
        let recent = Array(values.suffix(samplesShown + 1))
        guard recent.count > 1 else { return }

        let inset = lineWidth / 2
        let step = frame.width / CGFloat(samplesShown - 1)
        let newestX = frame.maxX + step * CGFloat(1 - phase)
        let points = recent.enumerated().map { index, value in
            CGPoint(
                x: newestX - step * CGFloat(recent.count - 1 - index),
                y: frame.minY + inset + CGFloat(min(max(value, 0), 1)) * (frame.height - 2 * inset)
            )
        }
        let line = smoothPath(through: points)
        let area = line.mutableCopy()!
        area.addLine(to: CGPoint(x: points[points.count - 1].x, y: frame.minY))
        area.addLine(to: CGPoint(x: points[0].x, y: frame.minY))
        area.closeSubpath()

        context.saveGState()
        context.clip(to: frame)
        context.setLineWidth(lineWidth)
        context.setLineJoin(.round)
        context.setLineCap(.round)

        switch paint {
        case .solid(let color):
            context.addPath(area)
            context.setFillColor(color.withAlphaComponent(fillAlpha).cgColor)
            context.fillPath()
            context.addPath(line)
            context.setStrokeColor(color.cgColor)
            context.strokePath()

        case .usage:
            // Degradê fixo de 0% (embaixo) a 100% (em cima), recortado pela área e pela linha:
            // cada pedaço do gráfico fica com a cor da sua altura.
            let bottom = CGPoint(x: frame.minX, y: frame.minY)
            let top = CGPoint(x: frame.minX, y: frame.minY + frame.height * CGFloat(usageTop))
            if let fill = UsageColors.cgGradient(alpha: fillAlpha) {
                context.saveGState()
                context.addPath(area)
                context.clip()
                context.drawLinearGradient(fill, start: bottom, end: top, options: [.drawsAfterEndLocation])
                context.restoreGState()
            }
            if let stroke = UsageColors.cgGradient(alpha: 1) {
                context.saveGState()
                context.addPath(line)
                context.replacePathWithStrokedPath()
                context.clip()
                context.drawLinearGradient(stroke, start: bottom, end: top, options: [.drawsAfterEndLocation])
                context.restoreGState()
            }
        }
        context.restoreGState()
    }

    /// Gráfico espelhado: zero na linha do meio, `up` sobe até o topo e `down` desce até a base,
    /// ambos na mesma escala (valores já divididos por ela, 0...1). Cada metade é o mesmo desenho
    /// do `draw`, então a cor "Por uso" também fica mais quente quanto mais longe do meio.
    static func drawMirrored(
        in context: CGContext, frame: CGRect, up: [Double], down: [Double], samplesShown: Int,
        phase: Double, paint: GraphPaint, lineWidth: CGFloat, fillAlpha: CGFloat, usageTop: Double = 1,
        centerLine: CGColor? = nil
    ) {
        let half = frame.height / 2
        let upper = CGRect(x: frame.minX, y: frame.midY, width: frame.width, height: half)
        draw(in: context, frame: upper, values: up, samplesShown: samplesShown, phase: phase,
             paint: paint, lineWidth: lineWidth, fillAlpha: fillAlpha, usageTop: usageTop)

        // Metade de baixo: espelha o contexto em torno do meio e desenha como se fosse a de cima.
        context.saveGState()
        context.translateBy(x: 0, y: 2 * frame.midY)
        context.scaleBy(x: 1, y: -1)
        draw(in: context, frame: upper, values: down, samplesShown: samplesShown, phase: phase,
             paint: paint, lineWidth: lineWidth, fillAlpha: fillAlpha, usageTop: usageTop)
        context.restoreGState()

        if let centerLine {
            context.saveGState()
            context.setStrokeColor(centerLine)
            context.setLineWidth(0.5)
            context.move(to: CGPoint(x: frame.minX, y: frame.midY))
            context.addLine(to: CGPoint(x: frame.maxX, y: frame.midY))
            context.strokePath()
            context.restoreGState()
        }
    }

    /// Curva suave (Catmull-Rom) passando por todos os pontos, em vez de segmentos retos.
    private static func smoothPath(through points: [CGPoint]) -> CGMutablePath {
        let path = CGMutablePath()
        path.move(to: points[0])
        for i in 0..<(points.count - 1) {
            let p0 = points[max(i - 1, 0)], p1 = points[i], p2 = points[i + 1], p3 = points[min(i + 2, points.count - 1)]
            path.addCurve(
                to: p2,
                control1: CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6),
                control2: CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6)
            )
        }
        return path
    }
}
