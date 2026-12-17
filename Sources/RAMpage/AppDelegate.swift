import AppKit
import Combine
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate, NSViewToolTipOwner {
    private let monitor = Monitor()
    private let processes = ProcessList()
    private let preferences = PreferencesStore()
    private let popover = NSPopover()
    private var statusItem: NSStatusItem!
    private var outsideClickMonitor: Any?
    private var animationTimer: Timer?
    private var intervalSubscription: AnyCancellable?
    private var barSubscription: AnyCancellable?
    private let padding: CGFloat = 4
    /// Qual gráfico cada área de dica da barra representa.
    private var tooltipMetrics: [NSView.ToolTipTag: Metric] = [:]
    private let graphView = StatusGraphView()

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.target = self
            button.action = #selector(togglePanel(_:))
            graphView.autoresizingMask = [.minYMargin, .maxYMargin]
            graphView.render = { [weak self] in self?.drawStatusItem() }
            button.addSubview(graphView)
        }

        // Quem fecha o painel é o próprio app (clique fora, ou no ícone). Com .transient ele
        // fecharia ao clicar na janela de cores do sistema, que é do próprio app.
        popover.behavior = .applicationDefined
        popover.delegate = self

        monitor.onUpdate = { [weak self] in self?.sampleArrived() }
        monitor.setInterval(TimeInterval(preferences.current.interval))
        applyBar(preferences.current.bar)
        // Ligou ou desligou um gráfico na paleta (ou no JSON): muda a barra e o que é lido.
        barSubscription = preferences.$current
            .map(\.bar)
            .removeDuplicates()
            .dropFirst()
            .sink { [weak self] bar in
                MainActor.assumeIsolated { self?.applyBar(bar) }
            }
        monitor.start()
        scheduleAnimation()

        // Mudou o intervalo na paleta (ou no JSON): aplica na hora.
        intervalSubscription = preferences.$current
            .map(\.interval)
            .removeDuplicates()
            .dropFirst()
            .sink { [weak self] seconds in
                MainActor.assumeIsolated {
                    self?.monitor.setInterval(TimeInterval(seconds))
                    self?.scheduleAnimation()
                }
            }

        // Só para medir custo em testes: abre o painel sozinho ao iniciar.
        if Foundation.ProcessInfo.processInfo.environment["RAMPAGE_OPEN_PANEL"] == "1" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [self] in
                if let button = statusItem.button { togglePanel(button) }
            }
        }

        // Modo de verificação: ./RAMpage --snapshot <pasta> grava PNGs da barra e do painel e sai.
        let args = CommandLine.arguments
        if let flag = args.firstIndex(of: "--snapshot") {
            let dir = URL(fileURLWithPath: args.indices.contains(flag + 1) ? args[flag + 1] : "snapshots")
            processes.refresh()
            DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [self] in
                Snapshot.write(monitor: monitor, processes: processes, preferences: preferences, to: dir)
                NSApp.terminate(nil)
            }
        }
    }

    /// Redesenha a barra para o gráfico deslizar. Com leitura a cada 1 s ele anda ~1 ponto por
    /// segundo e 4 quadros/s já ficam contínuos (cada um move menos de meio pixel). Com 3 s ele anda
    /// 3x mais devagar, então bastam 4/3 quadros/s para a mesma suavidade.
    /// Medido com 1 s: ~0,6% de CPU sem animação, ~1,4% a 4 quadros/s, ~3,9% a 10.
    private func scheduleAnimation() {
        animationTimer?.invalidate()
        animationTimer = nil
        // RAMPAGE_FPS: só para medir custo em testes (0 desliga a animação).
        let baseFPS = Double(Foundation.ProcessInfo.processInfo.environment["RAMPAGE_FPS"] ?? "") ?? 4
        guard baseFPS > 0 else { return }
        let animation = Timer(timeInterval: monitor.interval / baseFPS, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.redrawStatusItem() }
        }
        RunLoop.main.add(animation, forMode: .common)
        animationTimer = animation
    }

    /// Gráficos da barra que este Mac tem (sem bateria, a energia fica de fora).
    private static func shown(_ bar: [Metric]) -> [Metric] {
        let shown = bar.filter(Metric.available.contains)
        return shown.isEmpty ? [.cpu] : shown
    }

    private func applyBar(_ bar: [Metric]) {
        let metrics = Self.shown(bar)
        monitor.setMetrics(metrics)
        let size = StatusRenderer.size(count: metrics.count)
        statusItem.length = size.width + padding * 2
        if let button = statusItem.button {
            graphView.frame = NSRect(
                x: padding,
                y: ((button.bounds.height - size.height) / 2).rounded(),
                width: size.width,
                height: size.height
            )
            // Uma dica por gráfico: parar o mouse sobre o disco mostra só o resumo do disco.
            button.toolTip = nil
            button.removeAllToolTips()
            tooltipMetrics = [:]
            let gap = StatusRenderer.blockGap
            for (index, metric) in metrics.enumerated() {
                let block = StatusRenderer.blockFrame(index: index)
                // A área vai até o meio do espaço entre gráficos (e até a borda nos das pontas).
                let minX = index == 0 ? 0 : graphView.frame.minX + block.minX - gap / 2
                let maxX = index == metrics.count - 1 ? statusItem.length : graphView.frame.minX + block.maxX + gap / 2
                let rect = NSRect(x: minX, y: 0, width: maxX - minX, height: NSStatusBar.system.thickness)
                tooltipMetrics[button.addToolTip(rect, owner: self, userData: nil)] = metric
            }
        }
        redrawStatusItem()
    }

    /// Os gráficos da barra com seus históricos e cores.
    static func barItems(monitor: Monitor, preferences: Preferences) -> [BarItem] {
        monitor.metrics.map { metric in
            BarItem(
                metric: metric,
                values: monitor.history(metric),
                split: metric.isSplit ? monitor.splitHistory(metric) : nil,
                text: preferences.color(.text, of: metric),
                paint: preferences.graphPaint(for: metric, pressure: monitor.memory?.pressure ?? .normal)
            )
        }
    }

    private func sampleArrived() {
        preferences.reloadIfChanged()
        redrawStatusItem()
    }

    private func redrawStatusItem() {
        graphView.needsDisplay = true
    }

    private func drawStatusItem() {
        StatusRenderer.draw(
            items: Self.barItems(monitor: monitor, preferences: preferences.current),
            useIcons: preferences.current.useIcons,
            phase: monitor.phase()
        )
    }

    @objc private func togglePanel(_ sender: NSStatusBarButton) {
        if popover.isShown {
            popover.performClose(sender)
        } else {
            // O painel é criado a cada abertura e destruído ao fechar: fechado, não gasta nada.
            let host = NSHostingController(rootView: PanelView(monitor: monitor, processes: processes, preferences: preferences))
            host.sizingOptions = .preferredContentSize
            popover.contentViewController = host
            popover.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
            if #available(macOS 14, *) { NSApp.activate() } else { NSApp.activate(ignoringOtherApps: true) }
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    /// Texto da dica, montado na hora com os valores atuais.
    func view(_ view: NSView, stringForToolTip tag: NSView.ToolTipTag, point: NSPoint, userData data: UnsafeMutableRawPointer?) -> String {
        guard let metric = tooltipMetrics[tag] else { return "" }
        return MetricSummary.tooltip(of: metric, monitor: monitor)
    }

    func popoverWillShow(_ notification: Notification) {
        processes.start()
        // O macOS nem sempre deixa um app de barra ficar ativo, e aí o .transient não percebe
        // cliques em outros apps. Este monitor vê esses cliques (sem pedir permissão) e fecha o painel.
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.popover.performClose(nil) }
        }
    }

    func popoverDidClose(_ notification: Notification) {
        processes.stop()
        ColorPanelBridge.shared.close()
        popover.contentViewController = nil
        if let monitor = outsideClickMonitor {
            NSEvent.removeMonitor(monitor)
            outsideClickMonitor = nil
        }
    }
}

/// Renderiza a barra e o painel em PNG (claro e escuro), para conferir o visual sem abrir nada.
enum Snapshot {
    @MainActor
    static func write(monitor: Monitor, processes: ProcessList, preferences: PreferencesStore, to dir: URL) {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let themes: [(String, NSAppearance.Name)] = [("claro", .aqua), ("escuro", .darkAqua)]

        for (name, appearanceName) in themes {
            guard let appearance = NSAppearance(named: appearanceName) else { continue }

            appearance.performAsCurrentDrawingAppearance {
                let image = StatusRenderer.image(
                    items: AppDelegate.barItems(monitor: monitor, preferences: preferences.current),
                    useIcons: preferences.current.useIcons,
                    phase: monitor.phase()
                )
                let canvas = NSSize(width: image.size.width + 16, height: 24)
                let rep = bitmap(size: canvas, scale: 4)
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
                NSColor.windowBackgroundColor.setFill()
                NSRect(origin: .zero, size: canvas).fill()
                image.draw(at: NSPoint(x: 8, y: 3), from: .zero, operation: .sourceOver, fraction: 1)
                NSGraphicsContext.restoreGraphicsState()
                save(rep, to: dir.appendingPathComponent("barra-\(name).png"))
            }

            // ImageRenderer desenha texto e gráficos; controles nativos (botões, picker) saem como esboço.
            for (suffix, settings) in [("", false), ("-ajustes", true)] {
                let panel = PanelView(monitor: monitor, processes: processes, preferences: preferences, showingSettings: settings)
                    .background(Color(nsColor: .windowBackgroundColor))
                    .environment(\.colorScheme, appearanceName == .darkAqua ? .dark : .light)
                let renderer = ImageRenderer(content: panel)
                renderer.scale = 2
                if let cgImage = renderer.cgImage {
                    save(NSBitmapImageRep(cgImage: cgImage), to: dir.appendingPathComponent("painel\(suffix)-\(name).png"))
                }
            }
        }
        for metric in monitor.metrics {
            print("--- dica \(metric.rawValue):\n\(MetricSummary.tooltip(of: metric, monitor: monitor))")
        }
        print("Snapshots em \(dir.path)")
    }

    private static func bitmap(size: NSSize, scale: CGFloat) -> NSBitmapImageRep {
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        )!
        rep.size = size
        return rep
    }

    private static func save(_ rep: NSBitmapImageRep, to url: URL) {
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }
}
