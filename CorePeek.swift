import AppKit
import SwiftUI
import Combine
import Darwin

struct MenuBarGauge {
    let title: String
    let symbol: String
    let value: Double
    private let tickCount = 18

    private var fraction: Double { min(max(value / 100, 0), 1) }

    /// One color like the system's own icons, until a value needs attention.
    private var needsAttention: Bool { value >= 85 }

    private var nsLoadColor: NSColor {
        value >= 95 ? .systemRed : needsAttention ? .systemOrange : .labelColor
    }

    static func strip(_ stats: SystemStats) -> NSImage {
        let gauges = [
            MenuBarGauge(title: "CPU", symbol: "cpu", value: stats.cpuPercent),
            MenuBarGauge(title: "Memory", symbol: "memorychip", value: stats.ramPercent),
            MenuBarGauge(title: "Storage", symbol: "internaldrive", value: stats.storagePercent)
        ]
        let image = NSImage(size: NSSize(width: 74, height: 18), flipped: false) { _ in
            for (index, gauge) in gauges.enumerated() {
                gauge.draw(at: CGPoint(x: 11 + index * 26, y: 8))
            }
            return true
        }
        image.isTemplate = !gauges.contains(where: \.needsAttention)
        return image
    }

    private func draw(at center: CGPoint) {
        let innerRadius: CGFloat = 6.2
        let outerRadius: CGFloat = 8.8
        let activeCount = Int((fraction * Double(tickCount)).rounded(.up))

        for index in 0..<tickCount {
            let progress = Double(index) / Double(tickCount - 1)
            let angle = (225 - 270 * progress) * .pi / 180
            let start = CGPoint(
                x: center.x + cos(angle) * innerRadius,
                y: center.y + sin(angle) * innerRadius
            )
            let end = CGPoint(
                x: center.x + cos(angle) * outerRadius,
                y: center.y + sin(angle) * outerRadius
            )
            let tick = NSBezierPath()
            tick.move(to: start)
            tick.line(to: end)
            tick.lineWidth = 1.45
            tick.lineCapStyle = .round
            (index < activeCount ? nsLoadColor : NSColor.labelColor.withAlphaComponent(0.38)).setStroke()
            tick.stroke()
        }

        let symbolConfig = NSImage.SymbolConfiguration(paletteColors: [NSColor.labelColor])
            .applying(NSImage.SymbolConfiguration(pointSize: 8, weight: .medium, scale: .small))
        if let glyph = NSImage(systemSymbolName: symbol, accessibilityDescription: title)?.withSymbolConfiguration(symbolConfig) {
            glyph.draw(in: NSRect(x: center.x - 4.5, y: center.y - 4.5, width: 9, height: 9))
        }
    }
}

/// A round Control Center icon with its load drawn around it.
struct LoadRing: View {
    let symbol: String
    let percent: Double

    var body: some View {
        ZStack {
            Circle().stroke(.primary.opacity(0.14), lineWidth: 4)
            Circle()
                .trim(from: 0, to: min(max(percent / 100, 0), 1))
                .stroke(loadColor(percent), style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .medium))
        }
        .frame(width: 44, height: 44)
        .accessibilityHidden(true)
    }
}

/// Quiet until a value needs attention.
private func loadColor(_ percent: Double) -> Color {
    percent >= 95 ? .red : percent >= 85 ? .orange : .accentColor
}

/// Always GB, so the numbers compare at a glance. Memory counts in 1024s, storage in 1000s, as macOS does.
private func gigabytes(_ bytes: UInt64, unit: Double) -> String {
    (Double(bytes) / unit).formatted(.number.precision(.fractionLength(0...1))) + " GB"
}

struct SystemStats {
    var cpuPercent: Double = 0
    var ramUsed: UInt64 = 0
    var ramTotal: UInt64 = 1
    var swapUsed: UInt64 = 0
    var storageUsed: UInt64 = 0
    var storageTotal: UInt64 = 1

    var storageAvailable: UInt64 { storageTotal - min(storageUsed, storageTotal) }

    var ramPercent: Double {
        Double(ramUsed) / Double(ramTotal) * 100
    }

    var ramUsedText: String {
        gigabytes(ramUsed, unit: 1_073_741_824)
    }

    var ramTotalText: String {
        gigabytes(ramTotal, unit: 1_073_741_824)
    }

    var swapUsedText: String {
        gigabytes(swapUsed, unit: 1_073_741_824)
    }

    var storageUsedText: String {
        gigabytes(storageUsed, unit: 1_000_000_000)
    }

    var storageTotalText: String {
        gigabytes(storageTotal, unit: 1_000_000_000)
    }

    var storageAvailableText: String {
        gigabytes(storageAvailable, unit: 1_000_000_000)
    }

    var storagePercent: Double {
        Double(storageUsed) / Double(max(storageTotal, 1)) * 100
    }
}

@MainActor
final class StatsModel: ObservableObject {
    @Published private(set) var stats = SystemStats()
    private var previousCPU: host_cpu_load_info_data_t?
    private let ramTotal = ProcessInfo.processInfo.physicalMemory
    private var lastStorageRead = -Double.infinity
    private var cachedStrip: NSImage?
    private var stripKey: (Int, Int, Int)?

    var strip: NSImage {
        let key = (Int(stats.cpuPercent), Int(stats.ramPercent), Int(stats.storagePercent))
        if let stripKey, stripKey == key, let cachedStrip { return cachedStrip }
        let image = MenuBarGauge.strip(stats)
        stripKey = key
        cachedStrip = image
        return image
    }
    private var timer: Timer?

    init() {
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    private func refresh() {
        var next = stats
        next.cpuPercent = readCPU()
        next.ramTotal = ramTotal
        next.ramUsed = readRAMUsed()
        next.swapUsed = readSwapUsed()
        let now = ProcessInfo.processInfo.systemUptime
        if now - lastStorageRead >= 30, let storage = readStorage() {
            next.storageTotal = storage.total
            next.storageUsed = storage.total - min(storage.free, storage.total)
            lastStorageRead = now
        }
        stats = next
    }

    private func readCPU() -> Double {
        var sample = host_cpu_load_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: sample) / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &sample) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return stats.cpuPercent }
        defer { previousCPU = sample }
        guard let old = previousCPU?.cpu_ticks else { return 0 }
        let ticks = sample.cpu_ticks
        let busy = Double(ticks.0 &- old.0) + Double(ticks.1 &- old.1) + Double(ticks.3 &- old.3)
        let total = busy + Double(ticks.2 &- old.2)
        return total > 0 ? 100 * busy / total : stats.cpuPercent
    }

    private func readRAMUsed() -> UInt64 {
        var vm = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &vm) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return 0 }
        let pageSize = UInt64(vm_kernel_page_size)
        // Like "Memory Used" in Activity Monitor: app + wired + compressed, without the file cache.
        let anonymous = UInt64(vm.internal_page_count)
        let appPages = anonymous - min(anonymous, UInt64(vm.purgeable_count))
        let usedPages = appPages + UInt64(vm.wire_count) + UInt64(vm.compressor_page_count)
        return min(ramTotal, usedPages * pageSize)
    }

    private func readSwapUsed() -> UInt64 {
        var usage = xsw_usage()
        var size = MemoryLayout<xsw_usage>.size
        guard sysctlbyname("vm.swapusage", &usage, &size, nil, 0) == 0 else { return 0 }
        return usage.xsu_used
    }

    private func readStorage() -> (total: UInt64, free: UInt64)? {
        guard let attributes = try? FileManager.default.attributesOfFileSystem(forPath: NSHomeDirectory()) else {
            return nil
        }
        let total = (attributes[.systemSize] as? NSNumber)?.uint64Value ?? 1
        let free = (attributes[.systemFreeSize] as? NSNumber)?.uint64Value ?? 0
        return (total, free)
    }
}

private final class DashboardPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { close() }
}

@main
@MainActor
final class CorePeekApp: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let model = StatsModel()
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var observation: AnyCancellable?
    private var panel: DashboardPanel?

    static func main() {
        let app = NSApplication.shared
        let delegate = CorePeekApp()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard let button = item.button else { return }
        button.target = self
        button.action = #selector(toggle)
        updateButton()
        observation = model.$stats.dropFirst().receive(on: RunLoop.main).sink { [weak self] _ in
            self?.updateButton()
        }
    }

    private func updateButton() {
        guard let button = item.button else { return }
        let stats = model.stats
        let image = model.strip
        if button.image !== image { button.image = image }
        let label = "CPU \(Int(stats.cpuPercent))% · Memory \(Int(stats.ramPercent))% · Swap \(stats.swapUsedText) · Storage \(Int(stats.storagePercent))%"
        button.toolTip = label
        button.setAccessibilityLabel(label)
    }

    @objc private func toggle() {
        if let panel { panel.close(); return }
        guard let button = item.button, let window = button.window,
              let screen = window.screen else { return }
        let anchor = window.convertToScreen(button.convert(button.bounds, to: nil))
        let content = NSHostingController(rootView: Dashboard(model: model))
        let size = content.view.fittingSize
        let bounds = screen.visibleFrame
        let x = min(max(anchor.midX - size.width / 2, bounds.minX + 6),
                    bounds.maxX - size.width - 6)
        let top = min(anchor.minY, bounds.maxY) - 3
        let rect = NSRect(x: x.rounded(), y: top - size.height, width: size.width, height: size.height)
        let popup = DashboardPanel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel],
                                   backing: .buffered, defer: false)
        popup.isOpaque = false
        popup.backgroundColor = .clear
        popup.hasShadow = true
        popup.level = .popUpMenu
        popup.hidesOnDeactivate = false
        popup.delegate = self
        popup.contentViewController = content
        popup.setFrame(rect, display: false)
        panel = popup
        popup.makeKeyAndOrderFront(nil)
    }

    func windowDidResignKey(_ notification: Notification) {
        panel?.close()
    }

    func windowWillClose(_ notification: Notification) {
        panel = nil
    }

}

struct Dashboard: View {
    @ObservedObject var model: StatsModel
    private let gap: CGFloat = 10
    private let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)

    var body: some View {
        let stats = model.stats
        GlassEffectContainer(spacing: 0) {
            VStack(spacing: gap) {
                HStack(spacing: gap) {
                    loadTile("CPU", symbol: "cpu", percent: stats.cpuPercent, detail: "System load")
                    loadTile("Memory", symbol: "memorychip", percent: stats.ramPercent,
                             detail: "\(stats.ramUsedText) of \(stats.ramTotalText)")
                }
                swapTile(stats)
                storageTile(stats)
                Button { NSApp.terminate(nil) } label: {
                    Text("Quit CorePeek")
                        .font(.system(size: 12, weight: .medium))
                        .padding(.horizontal, 14)
                        .frame(height: 28)
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: Capsule())
            }
        }
        .padding(gap)
        .frame(width: 310)
    }

    private func loadTile(_ title: String, symbol: String, percent: Double, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                LoadRing(symbol: symbol, percent: percent)
                Spacer()
            }
            Spacer(minLength: 0)
            Text("\(Int(percent))%")
                .font(.system(size: 28, weight: .semibold))
                .monospacedDigit()
            Text(title).font(.system(size: 13, weight: .semibold))
            Text(detail)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: 152)
        .glassEffect(.regular, in: shape)
        .accessibilityElement(children: .combine)
    }

    private func swapTile(_ stats: SystemStats) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "arrow.left.arrow.right")
                .font(.system(size: 14, weight: .semibold))
                .frame(width: 36, height: 36)
                .background(.primary.opacity(0.12), in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text("Swap").font(.system(size: 13, weight: .semibold))
                Text("\(stats.swapUsedText) used")
                    .font(.system(size: 11))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .frame(height: 60)
        .glassEffect(.regular, in: shape)
        .accessibilityElement(children: .combine)
    }

    private func storageTile(_ stats: SystemStats) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text("Storage").font(.system(size: 13, weight: .semibold))
                Spacer()
                Text("\(stats.storageAvailableText) free")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 10) {
                Image(systemName: "internaldrive")
                    .font(.system(size: 13, weight: .medium))
                    .accessibilityHidden(true)
                GeometryReader { area in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.primary.opacity(0.14))
                        Capsule().fill(loadColor(stats.storagePercent))
                            .frame(width: area.size.width * min(max(stats.storagePercent / 100, 0), 1))
                    }
                }
                .frame(height: 6)
                Text("\(Int(stats.storagePercent))%")
                    .font(.system(size: 12, weight: .semibold))
                    .monospacedDigit()
            }
        }
        .padding(14)
        .glassEffect(.regular, in: shape)
        .accessibilityElement(children: .combine)
    }
}
