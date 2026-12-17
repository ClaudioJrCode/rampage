import AppKit
import Darwin
import IOKit

/// Cada gráfico que pode aparecer na barra e no painel, na ordem em que aparecem.
enum Metric: String, CaseIterable, Identifiable, Sendable {
    case cpu, memory, disk, energy, network

    var id: Self { self }

    /// Nome no preferences.json ("bar" e chaves de cor como "disk_color").
    var jsonID: String {
        switch self {
        case .cpu: return "cpu"
        case .memory: return "mem"
        case .disk: return "disk"
        case .energy: return "power"
        case .network: return "net"
        }
    }

    /// Rótulo curto da barra, igual em todos os idiomas (como "CPU").
    var shortTitle: String {
        switch self {
        case .cpu: return "CPU"
        case .memory: return "MEM"
        case .disk: return "DISK"
        case .energy: return "PWR"
        case .network: return "NET"
        }
    }

    /// Ícone usado quando o rótulo está em "Ícones".
    var symbol: String {
        switch self {
        case .cpu: return "cpu"
        case .memory: return "memorychip"
        case .disk: return "internaldrive"
        case .energy: return "bolt.fill"
        case .network: return "network"
        }
    }

    var name: String {
        switch self {
        case .cpu: return "CPU"
        case .memory: return L("Memória")
        case .disk: return L("Disco")
        case .energy: return L("Energia")
        case .network: return L("Rede")
        }
    }

    /// Disco e rede desenham as duas direções espelhadas: zero no meio, leitura/recebido para cima
    /// e gravação/enviado para baixo. O valor mostrado continua sendo a soma.
    var isSplit: Bool { self == .disk || self == .network }

    /// CPU e memória são frações (0...1). Os outros são taxas: bytes/s ou watts.
    var isPercent: Bool { self == .cpu || self == .memory }

    /// Valor considerado "cheio" para as cores "Por uso": verde até metade, vermelho perto dele.
    var reference: Double {
        switch self {
        case .cpu, .memory: return 1
        case .disk: return 200_000_000 // 200 MB/s
        case .energy: return 20 // W
        case .network: return 10_000_000 // 10 MB/s
        }
    }

    /// Menor escala do gráfico: sem isso, um tráfego mínimo ocuparia o gráfico inteiro.
    private var minimumScale: Double {
        switch self {
        case .cpu, .memory: return 1
        case .disk: return 1_000_000
        case .energy: return 10
        case .network: return 100_000
        }
    }

    /// Topo do gráfico para estes valores: 100% nas frações; nas taxas, o maior valor visível
    /// arredondado para cima (1, 2 ou 5 × 10ⁿ), para os rótulos do painel ficarem redondos.
    func scale(for window: ArraySlice<Double>) -> Double {
        guard !isPercent else { return 1 }
        let peak = max(window.max() ?? 0, minimumScale)
        let power = pow(10, floor(log10(peak)))
        for step in [1.0, 2, 5, 10] where peak <= step * power { return step * power }
        return 10 * power
    }

    /// Valor na barra, curto o bastante para caber em 4 caracteres: "13%", "1,2M", "3,8W".
    func compactValue(_ value: Double) -> String {
        switch self {
        case .cpu, .memory:
            return Format.percent(value)
        case .energy:
            return value < 9.95 ? "\(Format.decimal(value))W" : "\(Int(value.rounded()))W"
        case .disk, .network:
            let kilo = value / 1000
            if kilo < 999.5 { return "\(Int(kilo.rounded()))K" }
            let mega = kilo / 1000
            if mega < 9.95 { return "\(Format.decimal(mega))M" }
            if mega < 999.5 { return "\(Int(mega.rounded()))M" }
            let giga = mega / 1000
            return giga < 9.95 ? "\(Format.decimal(giga))G" : "\(Int(giga.rounded()))G"
        }
    }

    /// Valor completo, para o painel e os rótulos dos gráficos: "1,2 MB/s", "3,8 W".
    func fullValue(_ value: Double) -> String {
        switch self {
        case .cpu, .memory: return Format.percent(value)
        case .energy: return "\(Format.decimal(value)) W"
        case .disk, .network: return Format.rate(value)
        }
    }

    /// Rótulo do eixo do painel: sem ",0" nos números redondos ("10 W", "50 MB/s").
    func axisValue(_ value: Double) -> String {
        let text = fullValue(value)
        for zero in [",0 ", ".0 "] where text.contains(zero) {
            return text.replacingOccurrences(of: zero, with: " ")
        }
        return text
    }

    /// Cor do gráfico no automático (a memória usa a cor da pressão).
    var automaticGraphColor: NSColor {
        switch self {
        case .cpu: return .systemBlue
        case .memory: return .systemGreen
        case .disk: return .systemPurple
        case .energy: return .systemOrange
        case .network: return .systemCyan
        }
    }

    /// Só a energia pode faltar: Macs de mesa não têm bateria nem o medidor de consumo dela.
    static let available: [Metric] = allCases.filter { $0 != .energy || EnergyReader.isAvailable }
}

// MARK: - Disco

struct DiskSample {
    /// Bytes por segundo desde a leitura anterior.
    var readRate: Double
    var writeRate: Double
    var freeBytes: UInt64
    var totalBytes: UInt64
    var total: Double { readRate + writeRate }
}

/// Bytes lidos e gravados de todos os discos (contadores do IOKit, sem permissões especiais).
final class DiskReader {
    private var previous: (read: UInt64, write: UInt64, date: Date)?

    func reset() { previous = nil }

    /// nil na primeira chamada: a taxa é a diferença entre duas leituras.
    func read() -> DiskSample? {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOBlockStorageDriver"), &iterator) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(iterator) }

        var read: UInt64 = 0
        var write: UInt64 = 0
        while true {
            let service = IOIteratorNext(iterator)
            guard service != 0 else { break }
            defer { IOObjectRelease(service) }
            guard let stats = IORegistryEntryCreateCFProperty(service, "Statistics" as CFString, kCFAllocatorDefault, 0)?
                .takeRetainedValue() as? [String: Any] else { continue }
            read += (stats["Bytes (Read)"] as? NSNumber)?.uint64Value ?? 0
            write += (stats["Bytes (Write)"] as? NSNumber)?.uint64Value ?? 0
        }

        let now = Date()
        defer { previous = (read, write, now) }
        guard let previous else { return nil }
        let elapsed = now.timeIntervalSince(previous.date)
        guard elapsed > 0.1 else { return nil }
        // Um disco desconectado faz o total cair: aí conta como zero.
        func rate(_ now: UInt64, _ before: UInt64) -> Double { now >= before ? Double(now - before) / elapsed : 0 }

        var fs = statfs()
        let hasSpace = statfs("/", &fs) == 0
        return DiskSample(
            readRate: rate(read, previous.read),
            writeRate: rate(write, previous.write),
            freeBytes: hasSpace ? UInt64(fs.f_bavail) * UInt64(fs.f_bsize) : 0,
            totalBytes: hasSpace ? UInt64(fs.f_blocks) * UInt64(fs.f_bsize) : 0
        )
    }
}

// MARK: - Rede

struct NetworkSample {
    var downloadRate: Double
    var uploadRate: Double
    var total: Double { downloadRate + uploadRate }
}

/// Bytes recebidos e enviados pelas interfaces de Wi-Fi e cabo (en0, en1…).
final class NetworkReader {
    private var previous: (counters: [String: (UInt32, UInt32)], date: Date)?

    func reset() { previous = nil }

    func read() -> NetworkSample? {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return nil }
        defer { freeifaddrs(list) }

        var counters: [String: (UInt32, UInt32)] = [:]
        var cursor = list
        while let entry = cursor {
            cursor = entry.pointee.ifa_next
            let flags = Int32(entry.pointee.ifa_flags)
            guard let address = entry.pointee.ifa_addr, address.pointee.sa_family == UInt8(AF_LINK),
                  flags & IFF_UP != 0, flags & IFF_LOOPBACK == 0,
                  let data = entry.pointee.ifa_data?.assumingMemoryBound(to: if_data.self) else { continue }
            let name = String(cString: entry.pointee.ifa_name)
            // Só "en": túneis de VPN (utun) repetiriam o mesmo tráfego que já passa pelo Wi-Fi.
            guard name.hasPrefix("en") else { continue }
            counters[name] = (data.pointee.ifi_ibytes, data.pointee.ifi_obytes)
        }

        let now = Date()
        defer { previous = (counters, now) }
        guard let previous else { return nil }
        let elapsed = now.timeIntervalSince(previous.date)
        guard elapsed > 0.1 else { return nil }

        var down: UInt64 = 0
        var up: UInt64 = 0
        for (name, current) in counters {
            guard let before = previous.counters[name] else { continue }
            // Contadores de 32 bits: a subtração com &- já trata a volta depois de 4 GB.
            down += UInt64(current.0 &- before.0)
            up += UInt64(current.1 &- before.1)
        }
        return NetworkSample(downloadRate: Double(down) / elapsed, uploadRate: Double(up) / elapsed)
    }
}

// MARK: - Energia

struct EnergySample {
    /// Consumo do Mac inteiro em watts.
    var watts: Double
    var batteryFraction: Double?
    var isCharging: Bool
    var onPower: Bool
    /// Minutos até descarregar; nil quando carregando, na tomada ou ainda calculando.
    var minutesLeft: Int?
}

/// Consumo e bateria lidos do controlador da bateria (IOKit). O consumo vem do próprio medidor da
/// bateria e é atualizado por ele a cada ~3 segundos.
final class EnergyReader {
    static let isAvailable: Bool = {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        defer { if service != 0 { IOObjectRelease(service) } }
        return service != 0
    }()

    private let battery = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))

    deinit { if battery != 0 { IOObjectRelease(battery) } }

    func read() -> EnergySample? {
        guard battery != 0 else { return nil }
        func property(_ key: String) -> Any? {
            IORegistryEntryCreateCFProperty(battery, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
        }
        func number(_ key: String) -> NSNumber? { property(key) as? NSNumber }

        // Apple Silicon: consumo do sistema em mW. Intel: tensão × corrente da bateria.
        var watts: Double?
        if let telemetry = property("PowerTelemetryData") as? [String: Any],
           let load = (telemetry["SystemLoad"] as? NSNumber)?.doubleValue, load > 0 {
            watts = load / 1000
        } else if let volts = number("Voltage")?.doubleValue, let amps = number("InstantAmperage")?.int64Value, amps < 0 {
            watts = volts / 1000 * Double(-amps) / 1000
        }

        let onPower = number("ExternalConnected")?.boolValue ?? false
        let isCharging = number("IsCharging")?.boolValue ?? false
        var fraction: Double?
        if let current = number("CurrentCapacity")?.doubleValue, let max = number("MaxCapacity")?.doubleValue, max > 0 {
            fraction = min(current / max, 1)
        }
        var minutesLeft: Int?
        if !onPower, let minutes = number("AvgTimeToEmpty")?.intValue, minutes > 0, minutes < 65535 {
            minutesLeft = minutes
        }
        return EnergySample(
            watts: watts ?? 0, batteryFraction: fraction,
            isCharging: isCharging, onPower: onPower, minutesLeft: minutesLeft
        )
    }
}
