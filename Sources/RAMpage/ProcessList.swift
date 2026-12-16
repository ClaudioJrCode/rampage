import Foundation

struct ProcessRow: Identifiable {
    let id: Int32
    let name: String
    let cpuPercent: Double
    let memoryBytes: UInt64
}

enum ProcessSort: String, CaseIterable, Identifiable {
    case cpu, memory
    var id: String { rawValue }
}

/// Os processos que mais consomem, lidos com `ps` só enquanto o painel está aberto.
@MainActor
final class ProcessList: ObservableObject {
    @Published var sort: ProcessSort = .cpu { didSet { refresh() } }
    @Published private(set) var top: [ProcessRow] = []

    private var timer: Timer?

    func start() {
        refresh()
        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    func refresh() {
        let sort = self.sort
        Task {
            let rows = await Task.detached(priority: .utility) { Self.read(sort: sort, limit: 6) }.value
            if sort == self.sort { self.top = rows }
        }
    }

    nonisolated static func read(sort: ProcessSort, limit: Int) -> [ProcessRow] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/ps")
        // -c: só o nome do executável; -r ordena por CPU, -m por memória.
        process.arguments = ["-Aceo", "pid=,pcpu=,rss=,comm=", sort == .cpu ? "-r" : "-m"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return [] }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        let output = String(decoding: data, as: UTF8.self)
        var rows: [ProcessRow] = []
        for line in output.split(separator: "\n") {
            let fields = line.split(whereSeparator: \.isWhitespace)
            guard fields.count >= 4,
                  let pid = Int32(fields[0]),
                  let cpu = Double(fields[1]),
                  let rssKB = UInt64(fields[2]) else { continue }
            let name = fields[3...].joined(separator: " ")
            rows.append(ProcessRow(id: pid, name: name, cpuPercent: cpu, memoryBytes: rssKB * 1024))
            if rows.count == limit { break }
        }
        return rows
    }
}
