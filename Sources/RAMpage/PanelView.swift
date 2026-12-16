import AppKit
import ServiceManagement
import SwiftUI

/// Painel que abre ao clicar no ícone da barra.
struct PanelView: View {
    @ObservedObject var monitor: Monitor
    @ObservedObject var processes: ProcessList
    @ObservedObject var preferences: PreferencesStore
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled
    @State private var showingColors: Bool

    init(monitor: Monitor, processes: ProcessList, preferences: PreferencesStore, showingColors: Bool = false) {
        self.monitor = monitor
        self.processes = processes
        self.preferences = preferences
        _showingColors = State(initialValue: showingColors)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            MetricSection(
                title: "CPU",
                value: Format.percent(monitor.cpu.total),
                detail: L("Usuário %@ · Sistema %@", Format.percent(monitor.cpu.user), Format.percent(monitor.cpu.system)),
                history: monitor.cpuHistory,
                monitor: monitor,
                paint: preferences.current.cpuGraphPaint
            )

            if let memory = monitor.memory {
                MetricSection(
                    title: L("Memória"),
                    value: Format.gigabytes(memory.used),
                    detail: L("de %@ · Swap %@ · Pressão %@", Format.gigabytes(memory.total), Format.gigabytes(memory.swapUsed), memory.pressure.label),
                    history: monitor.memoryHistory,
                    monitor: monitor,
                    paint: preferences.current.memoryGraphPaint(for: memory.pressure)
                )
            }

            Divider()

            if showingColors {
                ColorSettings(preferences: preferences)
            } else {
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
            }

            Divider()

            ForEach(preferences.problems, id: \.self) { problem in
                Label(problem, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }

            HStack {
                Toggle(L("Abrir ao iniciar sessão"), isOn: $opensAtLogin)
                    .toggleStyle(.checkbox)
                    .fixedSize()
                    .onChange(of: opensAtLogin) { enabled in
                        do {
                            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                        } catch {
                            opensAtLogin = SMAppService.mainApp.status == .enabled
                        }
                    }
                Spacer()
                Button { showingColors.toggle() } label: {
                    Image(systemName: showingColors ? "paintpalette.fill" : "paintpalette")
                }
                .help(showingColors ? L("Voltar para os processos") : L("Escolher as cores da barra"))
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
        .padding(16)
        .frame(width: 360)
    }
}

private struct MetricSection: View {
    let title: String
    let value: String
    let detail: String
    let history: [Double]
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

            // Redesenha ~20x por segundo enquanto o painel está aberto: a amostra mais nova entra
            // pela direita ao longo do segundo, como na barra, então o gráfico rola sem pulos.
            HistoryGraph(history: history, monitor: monitor, paint: paint)
                .frame(height: 64)
        }
    }
}

/// Gráfico de 2 minutos do painel: mesmo desenho da barra (Core Graphics), com linhas de 0, 50 e 100%.
private struct HistoryGraph: View {
    let history: [Double]
    let monitor: Monitor
    let paint: GraphPaint
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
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
                            GraphDrawing.draw(
                                in: cg, frame: rect, values: history, samplesShown: Monitor.historyLength - 1,
                                phase: phase, paint: paint, lineWidth: 1.5, fillAlpha: 0.2
                            )
                        }
                    }
                }
            }
            // Cada rótulo centralizado na sua linha (o de cima e o de baixo passam um pouco da borda).
            VStack(alignment: .trailing) {
                Text("100%").offset(y: -6)
                Spacer()
                Text("50%")
                Spacer()
                Text("0%").offset(y: 6)
            }
            .font(.caption2)
            .monospacedDigit()
            .foregroundStyle(.secondary)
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

    static func megabytes(_ bytes: UInt64) -> String {
        let mb = Double(bytes) / 1_048_576
        return mb >= 1024 ? gigabytes(bytes) : "\(Int(mb.rounded())) MB"
    }
}
