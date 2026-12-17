import AppKit
import ServiceManagement
import SwiftUI

/// Painel que abre ao clicar no ícone da barra: os gráficos e os processos. A engrenagem troca o
/// conteúdo pela tela de ajustes.
struct PanelView: View {
    @ObservedObject var monitor: Monitor
    @ObservedObject var processes: ProcessList
    @ObservedObject var preferences: PreferencesStore
    @State private var showingSettings: Bool

    /// Até 2 gráficos: uma coluna. Mais que isso: duas colunas, para nenhum gráfico encolher.
    static let columnWidth: CGFloat = 328
    static let columnSpacing: CGFloat = 24

    init(monitor: Monitor, processes: ProcessList, preferences: PreferencesStore, showingSettings: Bool = false) {
        self.monitor = monitor
        self.processes = processes
        self.preferences = preferences
        _showingSettings = State(initialValue: showingSettings)
    }

    var body: some View {
        Group {
            if showingSettings {
                SettingsScreen(preferences: preferences) { showingSettings = false }
                    .frame(width: Self.columnWidth)
            } else {
                main
            }
        }
        .padding(16)
    }

    private var main: some View {
        let columns = monitor.metrics.count > 2 ? 2 : 1
        let width = CGFloat(columns) * Self.columnWidth + CGFloat(columns - 1) * Self.columnSpacing
        return VStack(alignment: .leading, spacing: 14) {
            LazyVGrid(
                columns: Array(repeating: GridItem(.fixed(Self.columnWidth), spacing: Self.columnSpacing, alignment: .top), count: columns),
                alignment: .leading,
                spacing: 14
            ) {
                ForEach(monitor.metrics) { metric in
                    MetricSection(
                        metric: metric,
                        title: metric.name,
                        value: MetricSummary.value(of: metric, monitor: monitor),
                        detail: MetricSummary.detail(of: metric, monitor: monitor),
                        monitor: monitor,
                        paint: preferences.current.graphPaint(for: metric, pressure: monitor.memory?.pressure ?? .normal)
                    )
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                Picker(L("Ordenar"), selection: $processes.sort) {
                    Text(L("Detalhes CPU")).tag(ProcessSort.cpu)
                    Text(L("Detalhes memória")).tag(ProcessSort.memory)
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                ForEach(processes.top) { row in
                    HStack {
                        Text(row.name).lineLimit(1).truncationMode(.middle)
                        Spacer()
                        Text(processes.sort == .cpu
                             ? "\(row.cpuPercent.formatted(.number.precision(.fractionLength(1))))%"
                             : Format.megabytes(row.memoryBytes))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    .font(.callout)
                }
            }

            Divider()

            ProblemList(problems: preferences.problems)

            HStack {
                Button { showingSettings = true } label: {
                    Image(systemName: "gearshape")
                }
                .help(L("Ajustes"))
                Spacer()
                Button(L("Monitor de Atividade")) {
                    NSWorkspace.shared.openApplication(
                        at: URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app"),
                        configuration: .init()
                    )
                }
                Button(L("Sair")) { NSApp.terminate(nil) }
            }
            .controlSize(.small)
        }
        .frame(width: width)
    }
}

/// Avisos do preferences.json (cor inválida, JSON quebrado).
private struct ProblemList: View {
    let problems: [String]

    var body: some View {
        ForEach(problems, id: \.self) { problem in
            Label(problem, systemImage: "exclamationmark.triangle.fill")
                .font(.caption)
                .foregroundStyle(.orange)
        }
    }
}

/// Tela de ajustes: gráficos e cores da barra, rótulo, intervalo e abrir ao iniciar sessão.
private struct SettingsScreen: View {
    @ObservedObject var preferences: PreferencesStore
    let back: () -> Void
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Button(action: back) {
                    Image(systemName: "chevron.left").font(.body.weight(.semibold))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(L("Voltar"))
                Text(L("Ajustes")).font(.title3.weight(.semibold))
                Spacer()
            }

            Divider()

            ColorSettings(preferences: preferences)

            Divider()

            Toggle(L("Abrir ao iniciar sessão"), isOn: $opensAtLogin)
                .toggleStyle(.checkbox)
                .onChange(of: opensAtLogin) { enabled in
                    do {
                        if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                    } catch {
                        opensAtLogin = SMAppService.mainApp.status == .enabled
                    }
                }
                .font(.callout)

            ProblemList(problems: preferences.problems)
        }
    }
}

/// Valor e detalhes de cada gráfico, usados no painel e na dica da barra.
@MainActor
enum MetricSummary {
    /// Dica da barra: "Disco: 1,2 MB/s" e, na linha de baixo, os detalhes.
    static func tooltip(of metric: Metric, monitor: Monitor) -> String {
        let detail = detail(of: metric, monitor: monitor).trimmingCharacters(in: .whitespaces)
        let title = "\(metric.name): \(value(of: metric, monitor: monitor))"
        return detail.isEmpty ? title : "\(title)\n\(detail)"
    }

    static func value(of metric: Metric, monitor: Monitor) -> String {
        switch metric {
        case .cpu: return Format.percent(monitor.cpu.total)
        case .memory: return monitor.memory.map { Format.gigabytes($0.used) } ?? "–"
        case .disk: return monitor.disk.map { metric.fullValue($0.total) } ?? "–"
        case .energy: return monitor.energy.map { metric.fullValue($0.watts) } ?? "–"
        case .network: return monitor.network.map { metric.fullValue($0.total) } ?? "–"
        }
    }

    static func detail(of metric: Metric, monitor: Monitor) -> String {
        switch metric {
        case .cpu:
            return L("Usuário %@ · Sistema %@", Format.percent(monitor.cpu.user), Format.percent(monitor.cpu.system))
        case .memory:
            guard let memory = monitor.memory else { return " " }
            return L("de %@ · Swap %@ · Pressão %@", Format.gigabytes(memory.total), Format.gigabytes(memory.swapUsed), memory.pressure.label)
        case .disk:
            guard let disk = monitor.disk else { return " " }
            return L("Leitura %@ · Gravação %@ · %@ livres",
                     Format.rate(disk.readRate), Format.rate(disk.writeRate), Format.gigabytes(disk.freeBytes))
        case .energy:
            guard let energy = monitor.energy else { return " " }
            let battery = energy.batteryFraction.map(Format.percent) ?? "–"
            if energy.isCharging { return L("Bateria %@ · carregando", battery) }
            if energy.onPower { return L("Bateria %@ · na tomada", battery) }
            if let minutes = energy.minutesLeft {
                return L("Bateria %@ · %@ restantes", battery, String(format: "%d:%02d", minutes / 60, minutes % 60))
            }
            return L("Bateria %@ · descarregando", battery)
        case .network:
            guard let network = monitor.network else { return " " }
            return L("Recebendo %@ · Enviando %@", Format.rate(network.downloadRate), Format.rate(network.uploadRate))
        }
    }
}

private struct MetricSection: View {
    let metric: Metric
    let title: String
    let value: String
    let detail: String
    let monitor: Monitor
    let paint: GraphPaint

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.headline)
                Spacer()
                Text(value).font(.title3.weight(.semibold)).monospacedDigit()
            }
            Text(detail).font(.caption).foregroundStyle(.secondary)

            // O respiro em cima evita que o rótulo do topo encoste no texto de detalhes.
            HistoryGraph(metric: metric, history: monitor.history(metric), monitor: monitor, paint: paint)
                .frame(height: 64)
                .padding(.top, 4)
        }
    }
}

/// Gráfico de 120 leituras do painel: mesmo desenho da barra (Core Graphics), com linhas de 0, 50 e
/// 100% da escala. Nas taxas (disco, rede, energia) a escala acompanha o maior valor visível.
/// Disco e rede são espelhados: zero no meio, uma direção para cima e a outra para baixo.
private struct HistoryGraph: View {
    let metric: Metric
    let history: [Double]
    let monitor: Monitor
    let paint: GraphPaint
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let split = metric.isSplit ? monitor.splitHistory(metric) : nil
        let scale = split?.scale(for: metric) ?? metric.scale(for: history[...])
        HStack(spacing: 6) {
            // Só enquanto o painel está aberto: ~15 quadros por leitura de 1 s (o gráfico anda ~3 pt
            // por leitura); com intervalo maior ele anda mais devagar e usa menos quadros.
            TimelineView(.animation(minimumInterval: monitor.interval / 15)) { timeline in
                let phase = monitor.phase(at: timeline.date)
                Canvas { context, size in
                    let rect = CGRect(origin: .zero, size: size)
                    for fraction in [0.0, 0.5, 1.0] {
                        let y = (size.height - 1) * (1 - fraction) + 0.5
                        context.stroke(
                            Path { $0.move(to: CGPoint(x: 0, y: y)); $0.addLine(to: CGPoint(x: size.width, y: y)) },
                            with: .color(.secondary.opacity(0.35)),
                            lineWidth: 1
                        )
                    }
                    context.withCGContext { cg in
                        // Canvas tem y para baixo; o desenho espera 0% embaixo.
                        cg.translateBy(x: 0, y: size.height)
                        cg.scaleBy(x: 1, y: -1)
                        // Cores do sistema (azul, verde…) resolvidas no tema do painel.
                        NSAppearance(named: colorScheme == .dark ? .darkAqua : .aqua)?.performAsCurrentDrawingAppearance {
                            if let split {
                                // Zero na linha do meio: leitura/recebido sobe, gravação/enviado desce.
                                GraphDrawing.drawMirrored(
                                    in: cg, frame: rect, up: split.up.map { $0 / scale }, down: split.down.map { $0 / scale },
                                    samplesShown: Monitor.historyLength - 1, phase: phase, paint: paint,
                                    lineWidth: 1.5, fillAlpha: 0.2, usageTop: metric.reference / scale
                                )
                            } else {
                                GraphDrawing.draw(
                                    in: cg, frame: rect, values: history.map { $0 / scale },
                                    samplesShown: Monitor.historyLength - 1, phase: phase, paint: paint,
                                    lineWidth: 1.5, fillAlpha: 0.2, usageTop: metric.reference / scale
                                )
                            }
                        }
                    }
                }
            }
            // Cada rótulo centralizado na sua linha (o de cima e o de baixo passam um pouco da borda).
            VStack(alignment: .trailing) {
                Text(metric.axisValue(scale)).offset(y: -6)
                Spacer()
                // Espelhado: a escala vale para as duas metades, com o zero no meio.
                Text(split == nil ? metric.axisValue(scale / 2) : "0")
                Spacer()
                Text(split == nil ? (metric.isPercent ? "0%" : "0") : metric.axisValue(scale)).offset(y: 6)
            }
            .font(.caption2)
            .monospacedDigit()
            .foregroundStyle(.secondary)
            .frame(width: 54, alignment: .trailing)
        }
    }
}

extension UsageColors {
    /// Mesmo degradê da barra, de 0% (embaixo) a 100% (em cima).
    static var verticalGradient: LinearGradient {
        LinearGradient(
            stops: stops.map { Gradient.Stop(color: Color(nsColor: $0.color), location: $0.location) },
            startPoint: .bottom,
            endPoint: .top
        )
    }
}

enum Format {
    static func percent(_ fraction: Double) -> String {
        "\(Int((fraction * 100).rounded()))%"
    }

    static func gigabytes(_ bytes: UInt64) -> String {
        "\((Double(bytes) / 1_073_741_824).formatted(.number.precision(.fractionLength(1)))) GB"
    }

    /// Uma casa decimal, no formato do idioma do sistema ("1,2" ou "1.2").
    static func decimal(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(1)))
    }

    /// Bytes por segundo: "340 KB/s", "1,2 MB/s", "1,1 GB/s" (base 1000, como o macOS).
    static func rate(_ bytesPerSecond: Double) -> String {
        let kilo = bytesPerSecond / 1000
        if kilo < 999.5 { return "\(Int(kilo.rounded())) KB/s" }
        let mega = kilo / 1000
        if mega < 999.5 { return "\(decimal(mega)) MB/s" }
        return "\(decimal(mega / 1000)) GB/s"
    }

    static func megabytes(_ bytes: UInt64) -> String {
        let mb = Double(bytes) / 1_048_576
        return mb >= 1024 ? gigabytes(bytes) : "\(Int(mb.rounded())) MB"
    }
}
