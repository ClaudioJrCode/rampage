import Foundation

struct ProcessRow: Identifiable {
    let id: Int32
    let name: String
    /// Uso atual em % do Mac inteiro (todos os núcleos), na mesma escala do "CPU" do topo do painel.
    let cpuPercent: Double
    let memoryBytes: UInt64
}

enum ProcessSort: String, CaseIterable, Identifiable {
    case cpu, memory
    var id: String { rawValue }
}

/// Os processos que mais consomem, lidos com `ps` só enquanto o painel está aberto.
///
/// O `%cpu` do `ps` tem dois problemas para esta lista: é relativo a UM núcleo (um processo pode
/// passar de 100%) e é uma média que demora a cair. Por isso a lista usa o tempo de CPU acumulado
/// de cada processo e calcula quanto ele gastou desde a leitura anterior, dividido pelos núcleos.
/// O `ps` continua sendo a fonte porque, sem privilégios, só ele enxerga os processos do sistema.
@MainActor
final class ProcessList: ObservableObject {
    @Published var sort: ProcessSort = .cpu { didSet { refresh() } }
    @Published private(set) var top: [ProcessRow] = []

    private var timer: Timer?
    private var previous: Reading?

    /// Tempo de CPU acumulado (segundos) de cada processo num instante.
    struct Reading: Sendable {
        let date: Date
        let cpuSeconds: [Int32: Double]
    }

    func start() {
        previous = nil
        refresh()
        // A primeira leitura só tem a média do `ps`; uma segunda logo depois já dá o uso atual.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [weak self] in self?.refresh() }
        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        previous = nil
    }

    func refresh() {
        let sort = self.sort
        let previous = self.previous
        Task {
            let (rows, reading) = await Task.detached(priority: .utility) {
                Self.read(sort: sort, previous: previous, limit: 6)
            }.value
            if let reading { self.previous = reading }
            if sort == self.sort { self.top = rows }
        }
    }

    nonisolated static func read(sort: ProcessSort, previous: Reading?, limit: Int) -> ([ProcessRow], Reading?) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/ps")
        // -c: só o nome do executável. time = tempo de CPU acumulado.
        process.arguments = ["-Aceo", "pid=,time=,pcpu=,rss=,comm="]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return ([], nil) }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let now = Date()

        let cores = Double(max(Foundation.ProcessInfo.processInfo.activeProcessorCount, 1))
        let elapsed = previous.map { now.timeIntervalSince($0.date) } ?? 0
        var cpuSeconds: [Int32: Double] = [:]
        var rows: [ProcessRow] = []

        for line in String(decoding: data, as: UTF8.self).split(separator: "\n") {
            let fields = line.split(whereSeparator: \.isWhitespace)
            guard fields.count >= 5,
                  let pid = Int32(fields[0]),
                  let total = parseCPUTime(fields[1]),
                  let averagePercent = Double(fields[2]),
                  let rssKB = UInt64(fields[3]) else { continue }
            cpuSeconds[pid] = total

            let percent: Double
            if let before = previous?.cpuSeconds[pid], elapsed > 0.2 {
                percent = max(total - before, 0) / elapsed * 100 / cores
            } else {
                // Sem leitura anterior (primeira vez ou processo novo): média do `ps`, já por núcleos.
                percent = averagePercent / cores
            }
            rows.append(ProcessRow(
                id: pid,
                name: fields[4...].joined(separator: " "),
                cpuPercent: percent,
                memoryBytes: rssKB * 1024
            ))
        }

        switch sort {
        case .cpu: rows.sort { $0.cpuPercent > $1.cpuPercent }
        case .memory: rows.sort { $0.memoryBytes > $1.memoryBytes }
        }
        return (Array(rows.prefix(limit)), Reading(date: now, cpuSeconds: cpuSeconds))
    }

    /// "[[dias-]horas:]minutos:segundos.centésimos" → segundos. Ex.: "493:56.43", "1-02:03:04.50".
    nonisolated static func parseCPUTime<S: StringProtocol>(_ text: S) -> Double? {
        var days = 0.0
        var clock = Substring(text)
        if let dash = clock.firstIndex(of: "-") {
            guard let d = Double(clock[..<dash]) else { return nil }
            days = d
            clock = clock[clock.index(after: dash)...]
        }
        guard !clock.isEmpty else { return nil }
        var total = 0.0
        for part in clock.split(separator: ":") {
            guard let value = Double(part) else { return nil }
            total = total * 60 + value
        }
        return days * 86_400 + total
    }
}
