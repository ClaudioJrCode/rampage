import Foundation

/// Amostra CPU e memória a cada `interval` segundos e guarda as últimas 120 leituras.
@MainActor
final class Monitor: ObservableObject {
    static let historyLength = 120

    @Published private(set) var cpu = CPUSample(user: 0, system: 0)
    @Published private(set) var memory: MemorySample?
    @Published private(set) var cpuHistory: [Double] = []
    @Published private(set) var memoryHistory: [Double] = []

    /// Segundos entre leituras (preferência "Atualizar a cada").
    @Published private(set) var interval: TimeInterval = 1

    /// Quando chegou a última amostra; os gráficos usam isso para deslizar suavemente até a próxima.
    private(set) var lastSampleDate = Date()

    /// Chamado depois de cada amostra (usado para redesenhar a barra).
    var onUpdate: (() -> Void)?

    private let sampler = SystemSampler()
    private var timer: Timer?

    func start() {
        tick()
        scheduleTimer()
    }

    /// Troca o intervalo entre leituras. A leitura em si custa ~5 µs; o ganho de um intervalo
    /// maior vem da animação, que precisa de menos quadros (ver AppDelegate).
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
        if let sample = sampler.readCPU() {
            cpu = sample
            Self.append(sample.total, to: &cpuHistory)
        }
        if let sample = sampler.readMemory() {
            memory = sample
            Self.append(sample.fraction, to: &memoryHistory)
        }
        onUpdate?()
    }

    private static func append(_ value: Double, to history: inout [Double]) {
        history.append(min(max(value, 0), 1))
        if history.count > historyLength { history.removeFirst(history.count - historyLength) }
    }
}
