import Foundation

/// Amostra CPU e memória a cada segundo e guarda o histórico dos últimos 2 minutos.
@MainActor
final class Monitor: ObservableObject {
    static let historyLength = 120

    @Published private(set) var cpu = CPUSample(user: 0, system: 0)
    @Published private(set) var memory: MemorySample?
    @Published private(set) var cpuHistory: [Double] = []
    @Published private(set) var memoryHistory: [Double] = []

    /// Quando chegou a última amostra; os gráficos usam isso para deslizar suavemente até a próxima.
    private(set) var lastSampleDate = Date()

    /// Chamado depois de cada amostra (usado para redesenhar a barra).
    var onUpdate: (() -> Void)?

    private let sampler = SystemSampler()
    private var timer: Timer?

    func start() {
        tick()
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        // .common: continua atualizando enquanto um menu está aberto.
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// Fração (0...1) do caminho até a próxima amostra. Os gráficos desenham a amostra mais nova
    /// entrando pela direita conforme essa fração cresce, então rolam sem pulos.
    func phase(at date: Date = Date()) -> Double {
        min(max(date.timeIntervalSince(lastSampleDate), 0), 1)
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
