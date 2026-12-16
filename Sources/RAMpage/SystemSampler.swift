import Darwin

/// Fatia de tempo da CPU desde a leitura anterior (0...1).
struct CPUSample {
    var user: Double
    var system: Double
    var total: Double { user + system }
}

enum MemoryPressure: Int32 {
    case normal = 1, warning = 2, critical = 4

    var label: String {
        switch self {
        case .normal: return L("normal")
        case .warning: return L("alta")
        case .critical: return L("crítica")
        }
    }
}

struct MemorySample {
    /// Mesmo critério do Monitor de Atividade: memória de apps + wired + comprimida.
    var used: UInt64
    var total: UInt64
    var swapUsed: UInt64
    var pressure: MemoryPressure
    var fraction: Double { total == 0 ? 0 : Double(used) / Double(total) }
}

/// Lê CPU e memória direto do kernel (Mach + sysctl), sem processos externos.
final class SystemSampler {
    private let host = mach_host_self()
    private var previousTicks: (UInt32, UInt32, UInt32, UInt32)?

    /// Retorna nil na primeira chamada: o uso é a diferença entre duas leituras.
    func readCPU() -> CPUSample? {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }

        // cpu_ticks = (user, system, idle, nice); contadores de 32 bits que podem dar a volta.
        let now = info.cpu_ticks
        defer { previousTicks = now }
        guard let prev = previousTicks else { return nil }

        let user = Double(now.0 &- prev.0)
        let system = Double(now.1 &- prev.1)
        let idle = Double(now.2 &- prev.2)
        let nice = Double(now.3 &- prev.3)
        let total = user + system + idle + nice
        guard total > 0 else { return CPUSample(user: 0, system: 0) }
        return CPUSample(user: (user + nice) / total, system: system / total)
    }

    func readMemory() -> MemorySample? {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }

        let page = UInt64(vm_kernel_page_size)
        let appPages = stats.internal_page_count > stats.purgeable_count
            ? UInt64(stats.internal_page_count - stats.purgeable_count) : 0
        let used = (appPages + UInt64(stats.wire_count) + UInt64(stats.compressor_page_count)) * page

        return MemorySample(
            used: used,
            total: PhysicalMemory.bytes,
            swapUsed: Self.swapUsed(),
            pressure: Self.pressure()
        )
    }

    private static func swapUsed() -> UInt64 {
        var swap = xsw_usage()
        var size = MemoryLayout<xsw_usage>.size
        guard sysctlbyname("vm.swapusage", &swap, &size, nil, 0) == 0 else { return 0 }
        return swap.xsu_used
    }

    private static func pressure() -> MemoryPressure {
        var level: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0 else { return .normal }
        return MemoryPressure(rawValue: level) ?? .normal
    }
}

private enum PhysicalMemory {
    static let bytes: UInt64 = {
        var bytes: UInt64 = 0
        var size = MemoryLayout<UInt64>.size
        sysctlbyname("hw.memsize", &bytes, &size, nil, 0)
        return bytes
    }()
}
