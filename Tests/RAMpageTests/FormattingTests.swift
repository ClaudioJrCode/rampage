import Testing
@testable import RAMpage

/// Os números usam o separador decimal do idioma do sistema ("1,2" ou "1.2"); os testes comparam
/// sempre com ponto, para rodar igual aqui e no CI.
private func dot(_ text: String) -> String { text.replacingOccurrences(of: ",", with: ".") }

@Suite("Tempo de CPU do ps")
struct CPUTimeTests {
    @Test(arguments: [
        ("0:00.00", 0.0), ("1:00.50", 60.5), ("7:43.02", 463.02),
        ("493:56.43", 29_636.43), ("1-02:03:04.50", 93_784.5),
    ])
    func parses(text: String, seconds: Double) throws {
        let parsed = try #require(ProcessList.parseCPUTime(text))
        #expect(abs(parsed - seconds) < 0.001)
    }

    @Test(arguments: ["", "abc", "1:xx.00", "x-01:00.00"])
    func rejectsGarbage(text: String) {
        #expect(ProcessList.parseCPUTime(text) == nil)
    }
}

@Suite("Valores na barra")
struct CompactValueTests {
    @Test func percentages() {
        #expect(Metric.cpu.compactValue(0.256) == "26%")
        #expect(Metric.memory.compactValue(1) == "100%")
    }

    @Test(arguments: [
        (0.0, "0K"), (340_000.0, "340K"), (999_000.0, "999K"), (999_600.0, "1.0M"),
        (1_234_000.0, "1.2M"), (12_400_000.0, "12M"), (1_500_000_000.0, "1.5G"),
    ])
    func rates(bytesPerSecond: Double, expected: String) {
        #expect(dot(Metric.network.compactValue(bytesPerSecond)) == expected)
        #expect(dot(Metric.disk.compactValue(bytesPerSecond)) == expected)
    }

    @Test func watts() {
        #expect(dot(Metric.energy.compactValue(3.84)) == "3.8W")
        #expect(Metric.energy.compactValue(12.4) == "12W")
    }

    /// Tudo precisa caber no espaço de 4 caracteres da barra.
    @Test(arguments: [0.0, 999.0, 50_000.0, 999_499.0, 9_940_000.0, 999_000_000.0, 98_000_000_000.0])
    func fitsInFourCharacters(value: Double) {
        #expect(Metric.network.compactValue(value).count <= 4)
    }
}

@Suite("Valores do painel")
struct FullValueTests {
    @Test func rates() {
        #expect(Format.rate(340_000) == "340 KB/s")
        #expect(dot(Format.rate(1_230_000)) == "1.2 MB/s")
        #expect(dot(Format.rate(2_500_000_000)) == "2.5 GB/s")
    }

    @Test func axisDropsTrailingZero() {
        #expect(Metric.energy.axisValue(10) == "10 W")
        #expect(Metric.network.axisValue(50_000_000) == "50 MB/s")
        #expect(dot(Metric.energy.axisValue(2.5)) == "2.5 W")
    }

    @Test func percent() {
        #expect(Format.percent(0) == "0%")
        #expect(Format.percent(0.874) == "87%")
    }
}

@Suite("Escala dos gráficos")
struct ScaleTests {
    @Test func percentagesAlwaysUseHundred() {
        #expect(Metric.cpu.scale(for: [0.1, 0.3][...]) == 1)
        #expect(Metric.memory.scale(for: [][...]) == 1)
    }

    @Test(arguments: [
        (Metric.network, [Double](), 100_000.0),
        (.network, [130_000], 200_000),
        (.network, [3_000_000, 10], 5_000_000),
        (.disk, [1_000_001], 2_000_000),
        (.disk, [7_000_000], 10_000_000),
        (.energy, [4], 10),
        (.energy, [12], 20),
    ])
    func roundsUpToNiceNumbers(metric: Metric, values: [Double], expected: Double) {
        #expect(metric.scale(for: values[...]) == expected)
    }

    @Test func splitHistoryUsesTheLargestDirection() {
        var split = SplitHistory()
        split.append(up: 300_000, down: 1_200_000, limit: 120)
        split.append(up: 10, down: 20, limit: 120)
        #expect(split.scale(for: .network) == 2_000_000)
    }

    @Test func splitHistoryKeepsTheLimit() {
        var split = SplitHistory()
        for i in 0..<10 { split.append(up: Double(i), down: Double(-i), limit: 4) }
        #expect(split.up == [6, 7, 8, 9])
        #expect(split.down == [0, 0, 0, 0]) // negativos viram zero
        #expect(split.suffix(2).up == [8, 9])
    }
}
