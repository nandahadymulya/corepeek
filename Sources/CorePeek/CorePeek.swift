import AppKit
import Combine
import Darwin
import ServiceManagement
import SwiftUI

enum LoadLevel {
    case normal, high, critical

    init(_ percent: Double) {
        switch percent {
        case 95...: self = .critical
        case 85...: self = .high
        default: self = .normal
        }
    }
}

private func fraction(_ percent: Double) -> Double { min(max(percent / 100, 0), 1) }

struct MenuBarGauge {
    let title: String
    let symbol: String
    let value: Double
    private let tickCount = 18

    private var nsLoadColor: NSColor {
        switch LoadLevel(value) {
        case .normal: .labelColor
        case .high: .systemOrange
        case .critical: .systemRed
        }
    }

    struct Look: Equatable {
        let activeTicks: Int
        let level: LoadLevel
    }

    var look: Look {
        Look(activeTicks: Int((fraction(value) * Double(tickCount)).rounded(.up)), level: LoadLevel(value))
    }

    static func all(_ stats: SystemStats) -> [MenuBarGauge] {
        [
            MenuBarGauge(title: "CPU", symbol: "cpu", value: stats.cpuPercent),
            MenuBarGauge(title: "Memory", symbol: "memorychip", value: stats.ramPercent),
            MenuBarGauge(title: "Storage", symbol: "internaldrive", value: stats.storagePercent),
        ]
    }

    static func strip(_ gauges: [MenuBarGauge]) -> NSImage {
        let image = NSImage(size: NSSize(width: 74, height: 18), flipped: false) { _ in
            for (index, gauge) in gauges.enumerated() {
                gauge.draw(at: CGPoint(x: 11 + index * 26, y: 8))
            }
            return true
        }
        image.isTemplate = gauges.allSatisfy { $0.look.level == .normal }
        return image
    }

    private func draw(at center: CGPoint) {
        let innerRadius: CGFloat = 6.2
        let outerRadius: CGFloat = 8.8
        let activeTicks = look.activeTicks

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
            (index < activeTicks ? nsLoadColor : NSColor.labelColor.withAlphaComponent(0.38)).setStroke()
            tick.stroke()
        }

        let symbolConfig = NSImage.SymbolConfiguration(paletteColors: [NSColor.labelColor])
            .applying(NSImage.SymbolConfiguration(pointSize: 8, weight: .medium, scale: .small))
        if let glyph = NSImage(systemSymbolName: symbol, accessibilityDescription: title)?.withSymbolConfiguration(symbolConfig) {
            glyph.draw(in: NSRect(x: center.x - 4.5, y: center.y - 4.5, width: 9, height: 9))
        }
    }
}

struct LoadRing: View {
    let symbol: String
    let percent: Double

    var body: some View {
        ZStack {
            Circle().stroke(.primary.opacity(0.14), lineWidth: 4)
            Circle()
                .trim(from: 0, to: fraction(percent))
                .stroke(loadColor(percent), style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .medium))
        }
        .frame(width: 44, height: 44)
        .accessibilityHidden(true)
    }
}

private func loadColor(_ percent: Double) -> Color {
    switch LoadLevel(percent) {
    case .normal: .accentColor
    case .high: .orange
    case .critical: .red
    }
}

// macOS counts memory in 1024s and storage in 1000s.
private let memoryGB: Double = 1_073_741_824
private let storageGB: Double = 1_000_000_000

func gigabytes(_ bytes: UInt64, unit: Double, locale: Locale = .current) -> String {
    (Double(bytes) / unit).formatted(.number.precision(.fractionLength(0...1)).locale(locale)) + " GB"
}

func memoryUsed(_ vm: vm_statistics64, pageSize: UInt64, total: UInt64) -> UInt64 {
    let anonymous = UInt64(vm.internal_page_count)
    let appPages = anonymous - min(anonymous, UInt64(vm.purgeable_count))
    return min(total, (appPages + UInt64(vm.wire_count) + UInt64(vm.compressor_page_count)) * pageSize)
}

func cpuPercent(from old: host_cpu_load_info_data_t, to new: host_cpu_load_info_data_t) -> Double? {
    let (old, new) = (old.cpu_ticks, new.cpu_ticks)
    let busy = Double(new.0 &- old.0) + Double(new.1 &- old.1) + Double(new.3 &- old.3)
    let total = busy + Double(new.2 &- old.2)
    return total > 0 ? 100 * busy / total : nil
}

struct SystemStats {
    var cpuPercent: Double = 0
    var ramUsed: UInt64 = 0
    var ramTotal: UInt64 = 1
    var swapUsed: UInt64 = 0
    var storageUsed: UInt64 = 0
    var storageTotal: UInt64 = 1

    var storageAvailable: UInt64 { storageTotal - min(storageUsed, storageTotal) }

    func cpuText(cores: Int = ProcessInfo.processInfo.activeProcessorCount, locale: Locale = .current) -> String {
        let busy = cpuPercent / 100 * Double(cores)
        return "\(busy.formatted(.number.precision(.fractionLength(0...1)).locale(locale))) of \(cores) cores"
    }

    var ramPercent: Double {
        Double(ramUsed) / Double(ramTotal) * 100
    }

    var ramUsedText: String {
        gigabytes(ramUsed, unit: memoryGB)
    }

    var ramTotalText: String {
        gigabytes(ramTotal, unit: memoryGB)
    }

    var swapUsedText: String {
        gigabytes(swapUsed, unit: memoryGB)
    }

    var storageUsedText: String {
        gigabytes(storageUsed, unit: storageGB)
    }

    var storageTotalText: String {
        gigabytes(storageTotal, unit: storageGB)
    }

    var storageAvailableText: String {
        gigabytes(storageAvailable, unit: storageGB)
    }

    var storagePercent: Double {
        Double(storageUsed) / Double(max(storageTotal, 1)) * 100
    }
}

struct AppUsage: Equatable, Identifiable {
    let name: String
    let value: String
    var id: String { name }
}

struct TopApps {
    var cpu: [AppUsage] = []
    var memory: [AppUsage] = []
}

struct ProcessSnapshot: Sendable {
    private struct Entry {
        let app: String
        let cpuSeconds: Double
        let memory: UInt64
    }

    private var entries: [pid_t: Entry] = [:]
    private let time: TimeInterval

    private typealias ResponsiblePID = @convention(c) (pid_t) -> pid_t
    // Private API: without it, helpers show under their own names.
    private static let responsiblePID = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid")
        .map { unsafeBitCast($0, to: ResponsiblePID.self) }

    // An app can't read the CPU time of system processes itself.
    init?() {
        let ps = Process()
        let output = Pipe()
        ps.executableURL = URL(fileURLWithPath: "/bin/ps")
        ps.arguments = ["-axo", "pid=,time=,rss=,comm="]
        ps.environment = ["LC_ALL": "C"]
        ps.standardOutput = output
        guard (try? ps.run()) != nil else { return nil }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        ps.waitUntilExit()

        self.init(
            psOutput: String(decoding: data, as: UTF8.self), time: ProcessInfo.processInfo.systemUptime,
            owner: { Self.responsiblePID?($0) ?? $0 }, footprint: Self.footprint)
    }

    init(psOutput: String, time: TimeInterval, owner: (pid_t) -> pid_t, footprint: (pid_t) -> UInt64?) {
        self.time = time
        let rows = psOutput.split(separator: "\n").compactMap { line -> (pid: pid_t, fields: [Substring])? in
            let fields = line.split(separator: " ", maxSplits: 3, omittingEmptySubsequences: true)
            guard fields.count == 4, let pid = pid_t(fields[0]) else { return nil }
            return (pid, fields)
        }
        let paths = Dictionary(rows.map { ($0.pid, $0.fields[3]) }, uniquingKeysWith: { first, _ in first })
        for (pid, fields) in rows {
            let seconds = fields[1].split(separator: ":").reduce(0) { $0 * 60 + (Double($1) ?? 0) }
            entries[pid] = Entry(
                app: Self.appName(paths[owner(pid)] ?? fields[3]), cpuSeconds: seconds,
                memory: footprint(pid) ?? (UInt64(fields[2]) ?? 0) * 1024)
        }
    }

    func top(
        since previous: ProcessSnapshot?, cores: Int = ProcessInfo.processInfo.activeProcessorCount,
        locale: Locale = .current
    ) -> TopApps {
        var memory: [String: UInt64] = [:]
        var cpu: [String: Double] = [:]
        for (pid, entry) in entries {
            memory[entry.app, default: 0] += entry.memory
            if let previous {
                cpu[entry.app, default: 0] += max(entry.cpuSeconds - (previous.entries[pid]?.cpuSeconds ?? 0), 0)
            }
        }
        let available = (time - (previous?.time ?? 0)) * Double(cores)
        return TopApps(
            cpu: cpu.sorted { $0.value > $1.value }.prefix(3).map {
                AppUsage(name: $0.key, value: "\(Int((100 * $0.value / available).rounded()))%")
            },
            memory: memory.sorted { $0.value > $1.value }.prefix(3).map {
                AppUsage(name: $0.key, value: gigabytes($0.value, unit: memoryGB, locale: locale))
            }
        )
    }

    private static func appName(_ path: Substring) -> String {
        let parts = path.split(separator: "/")
        if let app = parts.first(where: { $0.hasSuffix(".app") }) { return String(app.dropLast(4)) }
        return String(parts.last ?? path).trimmingCharacters(in: .whitespaces)
    }

    private static func footprint(of pid: pid_t) -> UInt64? {
        var usage = rusage_info_v4()
        let result = withUnsafeMutablePointer(to: &usage) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) }
        }
        return result == 0 ? usage.ri_phys_footprint : nil
    }
}

struct ClaudeStorage: Codable, Equatable {
    var total: UInt64 = 0
    var cache: UInt64 = 0

    var other: UInt64 { total - min(cache, total) }
    var cachePercent: Double { Double(cache) / Double(max(total, 1)) * 100 }

    private static let caches = [
        "Library/Application Support/Claude/Cache.noindex",
        "Library/Caches/com.anthropic.claudefordesktop",
        "Library/Caches/com.anthropic.claudefordesktop.ShipIt",
        "Library/Caches/claude-cli-nodejs",
        ".cache/claude",
    ]
    private static let folders =
        [".claude", ".local/share/claude", "Library/Application Support/Claude", "Library/Logs/Claude"] + caches.dropFirst()

    static func measure(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> ClaudeStorage? {
        var storage = ClaudeStorage()
        var found = false
        let paths = folders.map { home.appending(path: $0).resolvingSymlinksInPath().path }
        for (index, folder) in folders.enumerated() {
            let path = paths[index]
            let isInsideAnother = paths.contains { path.hasPrefix($0 + "/") }
            guard !isInsideAnother, !paths[..<index].contains(path) else { continue }
            let descriptor = open(path, O_RDONLY | O_DIRECTORY)
            guard descriptor >= 0 else { continue }
            found = true
            storage.add(folder, descriptor)
        }
        return found ? storage : nil
    }

    // One file at a time: a folder here can hold 90,000 files.
    private mutating func add(_ folder: String, _ descriptor: Int32, insideCache: Bool = false) {
        let isCache = insideCache || Self.caches.contains(folder)
        guard let directory = fdopendir(descriptor) else {
            close(descriptor)
            return
        }
        defer { closedir(directory) }
        while let entry = readdir(directory) {
            let name = UnsafeRawPointer(entry).advanced(by: MemoryLayout<dirent>.offset(of: \.d_name)!).assumingMemoryBound(to: CChar.self)
            guard strcmp(name, ".") != 0, strcmp(name, "..") != 0 else { continue }
            var info = stat()
            guard fstatat(descriptor, name, &info, AT_SYMLINK_NOFOLLOW) == 0 else { continue }
            switch info.st_mode & S_IFMT {
            case S_IFREG:
                let size = UInt64(info.st_blocks) * 512
                total += size
                if isCache { cache += size }
            case S_IFDIR:
                let child = openat(descriptor, name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
                guard child >= 0 else { continue }
                add(folder + "/" + String(cString: name), child, insideCache: isCache)
            default: break
            }
        }
    }
}

// Kept in a file, because the panel's process ends when the panel closes.
struct ClaudeReading: Codable, Equatable {
    let storage: ClaudeStorage?
    let date: Date

    static let defaultFolder = URL.cachesDirectory.appending(path: Bundle.main.bundleIdentifier ?? "CorePeek")

    var isFresh: Bool { (0..<600).contains(Date().timeIntervalSince(date)) }

    static func load(from folder: URL) -> ClaudeReading? {
        (try? Data(contentsOf: file(in: folder))).flatMap { try? JSONDecoder().decode(ClaudeReading.self, from: $0) }
    }

    func save(to folder: URL) throws {
        try JSONEncoder().encode(self).write(to: Self.file(in: folder), options: .atomic)
    }

    static func update(in folder: URL = defaultFolder, home: URL = FileManager.default.homeDirectoryForCurrentUser) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let lock = open(folder.path, O_RDONLY)
        guard lock >= 0 else { return }
        defer { close(lock) }
        guard flock(lock, LOCK_EX | LOCK_NB) == 0 else { return }
        try? ClaudeReading(storage: .measure(home: home), date: Date()).save(to: folder)
    }

    private static func file(in folder: URL) -> URL { folder.appending(path: "claude-storage.json") }
}

@MainActor
final class LoginItem: ObservableObject {
    @Published private(set) var isOn = SMAppService.mainApp.status == .enabled

    func set(_ on: Bool) {
        let service = SMAppService.mainApp
        do {
            if on { try service.register() } else { try service.unregister() }
        } catch {
            NSLog("CorePeek could not change its login item: \(error)")
        }
        isOn = service.status == .enabled
        // macOS keeps an item off that was once turned off in System Settings.
        if on && !isOn { SMAppService.openSystemSettingsLoginItems() }
    }
}

@MainActor
final class StatsModel: ObservableObject {
    @Published private(set) var stats = SystemStats()
    @Published private(set) var topApps = TopApps()
    @Published private(set) var claudeReading: ClaudeReading?
    @Published var showsTopApps: Bool {
        didSet {
            defaults.set(showsTopApps, forKey: "showsTopApps")
            updateTopAppsTask()
        }
    }
    @Published var showsClaudeStorage: Bool {
        didSet {
            defaults.set(showsClaudeStorage, forKey: "showsClaudeStorage")
            updateClaude()
        }
    }
    @Published var isPanelOpen = false {
        didSet {
            updateTopAppsTask()
            updateClaude()
        }
    }
    private let defaults: UserDefaults
    private let claudeFolder: URL
    private let measureClaude: () -> Void
    private var topAppsTask: Task<Void, Never>?
    private var timer: Timer?
    private var previousCPU: host_cpu_load_info_data_t?
    private let ramTotal = ProcessInfo.processInfo.physicalMemory
    private var lastStorageRead = -Double.infinity
    private var cachedStrip: NSImage?
    private var cachedLooks: [MenuBarGauge.Look] = []

    var strip: NSImage {
        let gauges = MenuBarGauge.all(stats)
        let looks = gauges.map(\.look)
        if looks == cachedLooks, let cachedStrip { return cachedStrip }
        let image = MenuBarGauge.strip(gauges)
        cachedLooks = looks
        cachedStrip = image
        return image
    }

    init(
        defaults: UserDefaults = .standard, cpuPercent: Double = 0, claudeFolder: URL = ClaudeReading.defaultFolder,
        measureClaude: @escaping () -> Void = { try? CorePeek.process(.measureClaude, quality: .utility).run() }
    ) {
        self.defaults = defaults
        self.claudeFolder = claudeFolder
        self.measureClaude = measureClaude
        showsTopApps = defaults.object(forKey: "showsTopApps") as? Bool ?? true
        showsClaudeStorage = defaults.bool(forKey: "showsClaudeStorage")
        stats.cpuPercent = cpuPercent
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    private func updateTopAppsTask() {
        topAppsTask?.cancel()
        topAppsTask = nil
        topApps = TopApps()
        guard isPanelOpen, showsTopApps else { return }
        topAppsTask = Task { [weak self] in
            var previous: ProcessSnapshot?
            while !Task.isCancelled {
                let snapshot = await Task.detached { ProcessSnapshot() }.value
                guard !Task.isCancelled else { return }
                if let snapshot { self?.topApps = snapshot.top(since: previous) }
                try? await Task.sleep(for: .seconds(previous == nil ? 1 : 2))
                previous = snapshot
            }
        }
    }

    private func updateClaude() {
        guard isPanelOpen, showsClaudeStorage else { return }
        loadClaudeReading()
        if claudeReading?.isFresh != true { measureClaude() }
    }

    private func loadClaudeReading() {
        guard let reading = ClaudeReading.load(from: claudeFolder), reading != claudeReading else { return }
        claudeReading = reading
    }

    func refresh() {
        if isPanelOpen, showsClaudeStorage { loadClaudeReading() }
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
        guard let previousCPU else { return stats.cpuPercent }
        return cpuPercent(from: previousCPU, to: sample) ?? stats.cpuPercent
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
        return memoryUsed(vm, pageSize: UInt64(vm_kernel_page_size), total: ramTotal)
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

// The panel runs in its own process, so its memory is free again as soon as it closes.
@main
@MainActor
enum CorePeek {
    enum Mode: String {
        case panel = "--panel"
        case measureClaude = "--measure-claude"
    }

    static let quitStatus: Int32 = 10
    private static var delegate: NSApplicationDelegate?

    static func main() {
        let arguments = CommandLine.arguments.dropFirst()
        switch arguments.first.flatMap(Mode.init) {
        case .measureClaude:
            alarm(600)
            ClaudeReading.update()
        case .panel:
            run(PanelApp(cpuPercent: arguments.dropFirst().first.flatMap(Double.init) ?? 0))
        case nil:
            if let id = Bundle.main.bundleIdentifier,
                NSRunningApplication.runningApplications(withBundleIdentifier: id).contains(where: { $0 != .current })
            {
                return
            }
            run(MenuBarApp())
        }
    }

    nonisolated static func process(_ mode: Mode, _ arguments: [String] = [], quality: QualityOfService) -> Process {
        let process = Process()
        process.executableURL = Bundle.main.executableURL
        process.arguments = [mode.rawValue] + arguments
        process.qualityOfService = quality
        return process
    }

    private static func run(_ delegate: NSApplicationDelegate) {
        Self.delegate = delegate
        NSApplication.shared.delegate = delegate
        NSApplication.shared.run()
    }
}

// The menu bar's side of the panel process. The panel shows at a position, hides, and says when it is hidden.
@MainActor
final class PanelProcess {
    private let input = Pipe()
    private let output = Pipe()
    private let process: Process
    private(set) var isShown = false

    init?(cpuPercent: Double, onHide: @escaping @MainActor () -> Void, onExit: @escaping @MainActor (PanelProcess, Int32) -> Void) {
        _ = fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        process = CorePeek.process(.panel, ["\(cpuPercent)"], quality: .userInteractive)
        process.standardInput = input
        process.standardOutput = output
        process.terminationHandler = { [weak self] process in
            let status = process.terminationStatus
            Task { @MainActor in
                if let self { onExit(self, status) }
            }
        }
        do { try process.run() } catch { return nil }
        output.fileHandleForReading.readabilityHandler = { [weak self] output in
            guard !output.availableData.isEmpty else {
                output.readabilityHandler = nil
                return
            }
            Task { @MainActor in
                self?.isShown = false
                onHide()
            }
        }
    }

    func show(at anchor: NSPoint) -> Bool {
        isShown = send(NSStringFromPoint(anchor))
        return isShown
    }

    func hide() { _ = send(PanelApp.hideCommand) }

    func end() { try? input.fileHandleForWriting.close() }

    private func send(_ command: String) -> Bool {
        (try? input.fileHandleForWriting.write(contentsOf: Data((command + "\n").utf8))) != nil
    }
}

@MainActor
final class MenuBarApp: NSObject, NSApplicationDelegate {
    private let model = StatsModel()
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var observation: AnyCancellable?
    private var panel: PanelProcess?
    private var panelHidden = -Double.infinity
    private var panelEnd: Task<Void, Never>?

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard let button = item.button else { return }
        button.target = self
        button.action = #selector(toggle)
        button.addTrackingArea(
            NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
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
        let label =
            "CPU \(Int(stats.cpuPercent))% · Memory \(Int(stats.ramPercent))% · Swap \(stats.swapUsedText) · Storage \(Int(stats.storagePercent))%"
        guard button.toolTip != label else { return }
        button.toolTip = label
        button.setAccessibilityLabel(label)
    }

    // Starting the panel takes a moment, so it already starts when the pointer reaches the icon.
    @objc(mouseEntered:) private func mouseEntered(with event: NSEvent) {
        if panel == nil { preparePanel() }
        if panel?.isShown == false { endPanelLater() }
    }

    @objc private func toggle() {
        if let panel, panel.isShown {
            panel.hide()
            return
        }
        // The click that closes the panel must not open it again.
        guard ProcessInfo.processInfo.systemUptime - panelHidden > 0.45 else { return }
        guard let button = item.button, let window = button.window else { return }
        let rect = window.convertToScreen(button.convert(button.bounds, to: nil))
        let anchor = NSPoint(x: rect.midX, y: rect.minY)
        if panel?.show(at: anchor) != true {
            preparePanel()
            guard panel?.show(at: anchor) == true else { return }
        }
        panelEnd?.cancel()
        DispatchQueue.main.async { button.highlight(self.panel?.isShown == true) }
    }

    private func preparePanel() {
        panel = PanelProcess(
            cpuPercent: model.stats.cpuPercent, onHide: { [weak self] in self?.panelDidHide() },
            onExit: { [weak self] in self?.panelDidExit($0, status: $1) })
    }

    // Kept for a moment, so quick clicks reuse one process.
    private func endPanelLater() {
        panelEnd?.cancel()
        panelEnd = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled, let self, panel?.isShown == false else { return }
            panel?.end()
            panel = nil
        }
    }

    private func panelDidHide() {
        panelHidden = ProcessInfo.processInfo.systemUptime
        item.button?.highlight(false)
        endPanelLater()
    }

    private func panelDidExit(_ process: PanelProcess, status: Int32) {
        if status == CorePeek.quitStatus { NSApp.terminate(nil) }
        guard process === panel else { return }
        panel = nil
        item.button?.highlight(false)
    }
}

private final class DashboardPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    var onCancel: () -> Void = {}
    override func cancelOperation(_ sender: Any?) { onCancel() }
}

@MainActor
final class PanelApp: NSObject, NSApplicationDelegate, NSWindowDelegate {
    static let hideCommand = "hide"
    private let model: StatsModel
    private let panel = DashboardPanel(
        contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    private var size = NSSize.zero
    private var isHiding = false

    init(cpuPercent: Double) {
        model = StatsModel(cpuPercent: cpuPercent)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let content = NSHostingController(
            rootView: Dashboard(model: model) { [weak self] in
                self?.resizePanel(to: $0)
            })
        size = content.view.fittingSize
        content.sizingOptions = []
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .popUpMenu
        panel.hidesOnDeactivate = false
        panel.contentViewController = content
        panel.onCancel = { [weak self] in self?.hide() }
        panel.delegate = self
        panel.setContentSize(size)
        listenToMenuBar()
    }

    private func listenToMenuBar() {
        FileHandle.standardInput.readabilityHandler = { [weak self] input in
            let commands = String(decoding: input.availableData, as: UTF8.self)
            guard !commands.isEmpty else { exit(0) }
            DispatchQueue.main.async {
                for command in commands.split(separator: "\n") { self?.receive(String(command)) }
            }
        }
    }

    private func receive(_ command: String) {
        if command == Self.hideCommand { hide() } else { show(at: NSPointFromString(command)) }
    }

    private func show(at anchor: NSPoint) {
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(anchor) }) ?? NSScreen.main else { exit(1) }
        isHiding = false
        let bounds = screen.visibleFrame
        let x = min(
            max(anchor.x - size.width / 2, bounds.minX + 6),
            bounds.maxX - size.width - 6)
        let top = min(anchor.y, bounds.maxY) - 3
        panel.setFrame(NSRect(x: x.rounded(), y: top - size.height, width: size.width, height: size.height), display: false)
        panel.alphaValue = 0
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(nil)
        fade(to: 1)
        model.isPanelOpen = true
    }

    private func hide() {
        guard panel.isVisible, !isHiding else { return }
        isHiding = true
        FileHandle.standardOutput.write(Data("hidden\n".utf8))
        fade(to: 0) { [weak self] in
            MainActor.assumeIsolated { self?.didFadeOut() }
        }
    }

    private func didFadeOut() {
        guard isHiding else { return }
        isHiding = false
        panel.orderOut(nil)
        model.isPanelOpen = false
    }

    private func fade(to alpha: CGFloat, then finish: (@Sendable () -> Void)? = nil) {
        NSAnimationContext.runAnimationGroup(
            {
                $0.duration = 0.15
                panel.animator().alphaValue = alpha
            }, completionHandler: finish)
    }

    private func resizePanel(to height: CGFloat) {
        size.height = height
        guard panel.isVisible, abs(panel.frame.height - height) > 0.5 else { return }
        var frame = panel.frame
        frame.origin.y = frame.maxY - height
        frame.size.height = height
        panel.setFrame(frame, display: true)
    }

    func windowDidResignKey(_ notification: Notification) { hide() }
}

// Claude is a trademark of Anthropic.
private let claudeLogo: NSImage = {
    let png = """
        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
        """
    let image = Data(base64Encoded: png).flatMap(NSImage.init(data:)) ?? NSImage()
    image.isTemplate = true
    return image
}()

extension View {
    fileprivate func tileGlass() -> some View {
        glassEffect(.regular, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

struct Dashboard: View {
    @ObservedObject var model: StatsModel
    var onHeightChange: (CGFloat) -> Void = { _ in }
    @State var showsSettings = false
    private let gap: CGFloat = 10

    var body: some View {
        GlassEffectContainer(spacing: 0) {
            VStack(spacing: gap) {
                if showsSettings {
                    SettingsTile(model: model)
                } else {
                    tiles(model.stats)
                }
                HStack(spacing: gap) {
                    capsuleButton(showsSettings ? "Done" : "Settings") { showsSettings.toggle() }
                    capsuleButton("Quit CorePeek") { exit(CorePeek.quitStatus) }
                }
            }
        }
        .padding(gap)
        .frame(width: 310)
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self) {
            $0.size.height
        } action: {
            onHeightChange($0)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .onChange(of: model.isPanelOpen) { showsSettings = false }
    }

    @ViewBuilder private func tiles(_ stats: SystemStats) -> some View {
        HStack(spacing: gap) {
            loadTile("CPU", symbol: "cpu", percent: stats.cpuPercent, detail: stats.cpuText())
            loadTile(
                "Memory", symbol: "memorychip", percent: stats.ramPercent,
                detail: "\(stats.ramUsedText) of \(stats.ramTotalText)", swap: stats.swapUsedText)
        }
        if model.showsTopApps { topAppsTile(model.topApps) }
        storageTile(stats)
        if model.showsClaudeStorage { claudeTile }
    }

    private func capsuleButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .padding(.horizontal, 14)
                .frame(height: 28)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: Capsule())
    }

    private func loadTile(_ title: String, symbol: String, percent: Double, detail: String, swap: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 0) {
                LoadRing(symbol: symbol, percent: percent)
                Spacer(minLength: 0)
                if let swap {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text("Swap").font(.system(size: 11, weight: .semibold))
                        smallText(swap)
                    }
                }
            }
            Spacer(minLength: 0)
            Text("\(Int(percent))%")
                .font(.system(size: 28, weight: .semibold))
                .monospacedDigit()
            tileText(title, detail: detail)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: 152)
        .tileGlass()
        .accessibilityElement(children: .combine)
    }

    private func tileText(_ title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.system(size: 13, weight: .semibold))
            smallText(detail)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }

    private func topAppsTile(_ top: TopApps) -> some View {
        HStack(alignment: .top, spacing: 20) {
            usageList("Top CPU", top.cpu)
            usageList("Top Memory", top.memory)
        }
        .padding(14)
        .tileGlass()
    }

    private func usageList(_ title: String, _ apps: [AppUsage]) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.system(size: 13, weight: .semibold))
            ForEach(0..<3, id: \.self) { row in
                let app = row < apps.count ? apps[row] : nil
                HStack(spacing: 6) {
                    Text(app?.name ?? "–")
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    Text(app?.value ?? "")
                        .monospacedDigit()
                        .fixedSize()
                }
                .font(.system(size: 11))
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func storageTile(_ stats: SystemStats) -> some View {
        let free = Color.primary.opacity(0.2)
        return diskTile(
            "Storage", icon: Image(systemName: "internaldrive"), trailing: "\(stats.storageTotalText) total",
            bar: bar(stats.storagePercent, color: loadColor(stats.storagePercent), rest: free)
        ) {
            legend("Used \(stats.storageUsedText)", color: loadColor(stats.storagePercent))
            Spacer()
            legend("Free \(stats.storageAvailableText)", color: free)
        }
    }

    private var claudeTile: some View {
        let storage = model.claudeReading?.storage
        let other = Color.primary.opacity(storage == nil ? 0.14 : 0.45)
        func size(_ bytes: UInt64?) -> String { bytes.map { gigabytes($0, unit: storageGB) } ?? "–" }
        return diskTile(
            "Claude Storage", icon: Image(nsImage: claudeLogo).resizable().frame(width: 15, height: 15), trailing: claudeText,
            bar: bar(storage?.cachePercent ?? 0, color: .accentColor, rest: other)
        ) {
            legend("Cache \(size(storage?.cache))", color: .accentColor)
            Spacer()
            legend("Other data \(size(storage?.other))", color: other)
        }
    }

    private var claudeText: String {
        guard let reading = model.claudeReading else { return "Measuring…" }
        return reading.storage.map { "\(gigabytes($0.total, unit: storageGB)) total" } ?? "No data found"
    }

    private func diskTile(
        _ title: String, icon: some View, trailing: String, bar: some View, @ViewBuilder legends: () -> some View
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                icon
                    .font(.system(size: 13, weight: .medium))
                    .frame(width: 18, height: 16)
                    .accessibilityHidden(true)
                Text(title).font(.system(size: 13, weight: .semibold))
                Spacer()
                smallText(trailing)
            }
            bar
            HStack { legends() }
        }
        .padding(14)
        .tileGlass()
        .accessibilityElement(children: .combine)
    }

    private func legend(_ text: String, color: Color) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 7, height: 7)
            smallText(text)
        }
    }

    private func smallText(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11))
            .monospacedDigit()
            .foregroundStyle(.secondary)
    }

    private func bar(_ percent: Double, color: Color, rest: Color) -> some View {
        GeometryReader { area in
            ZStack(alignment: .leading) {
                Capsule().fill(rest)
                Capsule().fill(color)
                    .frame(width: area.size.width * fraction(percent))
            }
        }
        .frame(height: 6)
    }
}

struct SettingsTile: View {
    @ObservedObject var model: StatsModel
    @StateObject private var loginItem = LoginItem()

    var body: some View {
        VStack(spacing: 14) {
            row("Open at Login", isOn: Binding(get: { loginItem.isOn }, set: { loginItem.set($0) }))
            row("Show Top Apps", isOn: $model.showsTopApps)
            row("Show Claude Storage", isOn: $model.showsClaudeStorage)
        }
        .toggleStyle(.switch)
        .controlSize(.small)
        .padding(14)
        .tileGlass()
    }

    private func row(_ title: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
