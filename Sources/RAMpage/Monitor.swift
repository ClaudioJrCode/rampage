import Foundation

/// Lê os gráficos escolhidos a cada `interval` segundos e guarda as últimas 120 leituras de cada um.
/// Só lê o que está na barra: um gráfico desligado não custa nada.
@MainActor
final class Monitor: ObservableObject {
    static let historyLength = 120

    @Published private(set) var cpu = CPUSample(user: 0, system: 0)
    @Published private(set) var memory: MemorySample?
    @Published private(set) var disk: DiskSample?
    @Published private(set) var energy: EnergySample?
    @Published private(set) var network: NetworkSample?
    /// Histórico de cada gráfico: frações (CPU, memória), bytes/s (disco, rede) ou watts (energia).
    @Published private(set) var histories: [Metric: [Double]] = [:]
    /// Gráficos lidos agora, na ordem da barra.
    @Published private(set) var metrics: [Metric] = [.cpu, .memory]

    /// Segundos entre leituras (preferência "Atualizar a cada").
    @Published private(set) var interval: TimeInterval = 1

    /// Quando chegou a última amostra; os gráficos usam isso para deslizar suavemente até a próxima.
    private(set) var lastSampleDate = Date()

    /// Chamado depois de cada amostra (usado para redesenhar a barra).
    var onUpdate: (() -> Void)?

    private let sampler = SystemSampler()
    private let diskReader = DiskReader()
    private let networkReader = NetworkReader()
    private lazy var energyReader = EnergyReader()
    private var timer: Timer?

    func start() {
        tick()
        scheduleTimer()
    }

    func history(_ metric: Metric) -> [Double] { histories[metric] ?? [] }

    /// Troca os gráficos lidos. Um gráfico que sai perde o histórico; ao voltar, começa do zero.
    func setMetrics(_ newMetrics: [Metric]) {
        guard newMetrics != metrics else { return }
        for removed in metrics where !newMetrics.contains(removed) {
            histories[removed] = nil
            switch removed {
            case .cpu, .memory: break
            case .disk: disk = nil; diskReader.reset()
            case .energy: energy = nil
            case .network: network = nil; networkReader.reset()
            }
        }
        let added = newMetrics.filter { !metrics.contains($0) }
        metrics = newMetrics
        // Disco e rede precisam de duas leituras para virar taxa: a primeira já fica guardada.
        if added.contains(.disk) { _ = diskReader.read() }
        if added.contains(.network) { _ = networkReader.read() }
    }

    /// Troca o intervalo entre leituras. A leitura em si custa microssegundos; o ganho de um
    /// intervalo maior vem da animação, que precisa de menos quadros (ver AppDelegate).
    func setInterval(_ seconds: TimeInterval) {
        guard seconds != interval else { return }
        interval = seconds
        if timer != nil { scheduleTimer() }
    }

    private func scheduleTimer() {
        timer?.invalidate()
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        // .common: continua atualizando enquanto um menu está aberto.
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// Fração (0...1) do caminho até a próxima amostra. Os gráficos desenham a amostra mais nova
    /// entrando pela direita conforme essa fração cresce, então rolam sem pulos.
    func phase(at date: Date = Date()) -> Double {
        min(max(date.timeIntervalSince(lastSampleDate) / interval, 0), 1)
    }

    private func tick() {
        lastSampleDate = Date()
        var histories = self.histories
        func append(_ value: Double, to metric: Metric) {
            var history = histories[metric] ?? []
            history.append(metric.isPercent ? min(max(value, 0), 1) : max(value, 0))
            if history.count > Self.historyLength { history.removeFirst(history.count - Self.historyLength) }
            histories[metric] = history
        }

        for metric in metrics {
            switch metric {
            case .cpu:
                if let sample = sampler.readCPU() { cpu = sample; append(sample.total, to: .cpu) }
            case .memory:
                if let sample = sampler.readMemory() { memory = sample; append(sample.fraction, to: .memory) }
            case .disk:
                if let sample = diskReader.read() { disk = sample; append(sample.total, to: .disk) }
            case .energy:
                if let sample = energyReader.read() { energy = sample; append(sample.watts, to: .energy) }
            case .network:
                if let sample = networkReader.read() { network = sample; append(sample.total, to: .network) }
            }
        }
        self.histories = histories
        onUpdate?()
    }
}
