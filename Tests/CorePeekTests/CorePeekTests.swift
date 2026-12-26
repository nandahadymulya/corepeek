import Darwin
import Foundation
import Testing

@testable import CorePeek

private let gib: UInt64 = 1_073_741_824
private let english = Locale(identifier: "en_US")

@Suite struct MemoryTests {
    @Test func countsAppWiredAndCompressedMemoryButNotTheFileCache() {
        var vm = vm_statistics64()
        vm.internal_page_count = 100
        vm.purgeable_count = 10
        vm.wire_count = 20
        vm.compressor_page_count = 30
        vm.external_page_count = 500
        vm.inactive_count = 400
        #expect(memoryUsed(vm, pageSize: 1000, total: 1_000_000) == 140_000)
    }

    @Test func neverReportsMoreThanTheMacHas() {
        var vm = vm_statistics64()
        vm.wire_count = 50
        #expect(memoryUsed(vm, pageSize: 1000, total: 20_000) == 20_000)
    }

    @Test func survivesMorePurgeableThanAppMemory() {
        var vm = vm_statistics64()
        vm.internal_page_count = 5
        vm.purgeable_count = 9
        vm.wire_count = 1
        #expect(memoryUsed(vm, pageSize: 1000, total: 1_000_000) == 1000)
    }
}

@Suite struct CPUTests {
    private func ticks(user: UInt32, system: UInt32, idle: UInt32, nice: UInt32) -> host_cpu_load_info_data_t {
        host_cpu_load_info_data_t(cpu_ticks: (user, system, idle, nice))
    }

    @Test func countsUserSystemAndNiceAsBusy() {
        let old = ticks(user: 100, system: 100, idle: 100, nice: 100)
        let new = ticks(user: 110, system: 120, idle: 160, nice: 110)
        #expect(cpuPercent(from: old, to: new) == 40)
    }

    @Test func isUnknownWhenNoTimePassed() {
        let same = ticks(user: 1, system: 2, idle: 3, nice: 4)
        #expect(cpuPercent(from: same, to: same) == nil)
    }

    @Test func survivesTheTickCounterStartingOver() {
        let old = ticks(user: .max, system: 0, idle: 0, nice: 0)
        let new = ticks(user: 49, system: 0, idle: 50, nice: 0)
        #expect(cpuPercent(from: old, to: new) == 50)
    }
}

@Suite struct WarningTests {
    @Test(arguments: [(0, LoadLevel.normal), (84.9, .normal), (85, .high), (94.9, .high), (95, .critical), (100, .critical)])
    func turnsOrangeAt85AndRedAt95(percent: Double, level: LoadLevel) {
        #expect(LoadLevel(percent) == level)
    }
}

@Suite struct TextTests {
    @Test func showsGigabytesWithAtMostOneDecimal() {
        #expect(gigabytes(8 * gib, unit: Double(gib), locale: english) == "8 GB")
        #expect(gigabytes(gib * 3 / 2, unit: Double(gib), locale: english) == "1.5 GB")
        #expect(gigabytes(0, unit: Double(gib), locale: english) == "0 GB")
    }

    @Test func showsCPUAsBusyCoresOfAllCores() {
        #expect(SystemStats(cpuPercent: 17.5).cpuText(cores: 8, locale: english) == "1.4 of 8 cores")
        #expect(SystemStats(cpuPercent: 100).cpuText(cores: 8, locale: english) == "8 of 8 cores")
    }

    @Test func freeStorageNeverGoesBelowZero() {
        #expect(SystemStats(storageUsed: 12, storageTotal: 10).storageAvailable == 0)
    }

    @Test func percentagesFollowUsedAndTotal() {
        let stats = SystemStats(ramUsed: 6, ramTotal: 8, storageUsed: 1, storageTotal: 4)
        #expect(stats.ramPercent == 75)
        #expect(stats.storagePercent == 25)
    }
}

@Suite struct TopAppsTests {
    private func snapshot(
        _ ps: String, time: TimeInterval = 0, owners: [pid_t: pid_t] = [:],
        footprints: [pid_t: UInt64] = [:]
    ) -> ProcessSnapshot {
        ProcessSnapshot(psOutput: ps, time: time, owner: { owners[$0] ?? $0 }, footprint: { footprints[$0] })
    }

    @Test func helpersCountTowardTheAppTheyWorkFor() {
        let top = snapshot(
            """
              10   0:01.00  1048576 /System/Volumes/Preboot/Cryptexes/App/System/Applications/Safari.app/Contents/MacOS/Safari
              11   0:01.00  2097152 /System/Library/Frameworks/WebKit.framework/XPCServices/com.apple.WebKit.WebContent
            """, owners: [11: 10]
        ).top(since: nil, cores: 8, locale: english)
        #expect(top.memory == [AppUsage(name: "Safari", value: "3 GB")])
    }

    @Test func aHelperInsideAnAppShowsTheOuterAppName() {
        let top = snapshot(
            "10 0:01.00 1048576 /Applications/Claude.app/Contents/Frameworks/Claude Helper (Renderer).app/Contents/MacOS/Claude Helper (Renderer)"
        )
        .top(since: nil, cores: 8, locale: english)
        #expect(top.memory.map(\.name) == ["Claude"])
    }

    @Test func prefersTheFootprintAndFallsBackToResidentMemory() {
        let top = snapshot("10 0:01.00 1048576 /bin/a\n11 0:01.00 1048576 /bin/b", footprints: [10: 5 * gib])
            .top(since: nil, cores: 8, locale: english)
        #expect(top.memory == [AppUsage(name: "a", value: "5 GB"), AppUsage(name: "b", value: "1 GB")])
    }

    @Test func cpuIsAShareOfAllCoresSinceThePreviousReading() {
        let before = snapshot("10 0:10.00 1 /usr/libexec/mds\n11 1:00:00.00 1 /bin/idle", time: 100)
        let after = snapshot("10 0:14.00 1 /usr/libexec/mds\n11 1:00:00.00 1 /bin/idle", time: 102)
        let top = after.top(since: before, cores: 8, locale: english)
        #expect(top.cpu.first == AppUsage(name: "mds", value: "25%"))
        #expect(top.cpu.last == AppUsage(name: "idle", value: "0%"))
    }

    @Test func aReusedProcessNumberNeverGivesNegativeCPU() {
        let before = snapshot("10 5:00.00 1 /bin/old", time: 0)
        let after = snapshot("10 0:00.10 1 /bin/new", time: 2)
        #expect(after.top(since: before, cores: 8, locale: english).cpu == [AppUsage(name: "new", value: "0%")])
    }

    @Test func theFirstReadingHasNoCPUYet() {
        #expect(snapshot("10 0:10.00 1 /bin/a").top(since: nil, cores: 8, locale: english).cpu.isEmpty)
    }

    @Test func listsOnlyThreeApps() {
        let ps = (1...5).map { "\($0) 0:01.00 \($0 * 1_048_576) /bin/app\($0)" }.joined(separator: "\n")
        #expect(snapshot(ps).top(since: nil, cores: 8, locale: english).memory.map(\.name) == ["app5", "app4", "app3"])
    }

    @Test func skipsLinesItCannotRead() {
        #expect(snapshot("garbage\n\nx 0:01.00 1 /bin/a").top(since: nil, cores: 8, locale: english).memory.isEmpty)
    }

    @Test func readsTheProcessesOfThisMac() throws {
        let top = try #require(ProcessSnapshot()).top(since: nil)
        #expect(top.memory.count == 3)
    }
}

@Suite struct MenuBarIconTests {
    private func looks(cpu: Double) -> [MenuBarGauge.Look] {
        MenuBarGauge.all(SystemStats(cpuPercent: cpu)).map(\.look)
    }

    @Test func looksTheSameWhenNoTickOrColorChanges() {
        #expect(looks(cpu: 51) == looks(cpu: 55))
    }

    @Test func looksDifferentWhenATickChanges() {
        #expect(looks(cpu: 50) != looks(cpu: 60))
    }

    @Test func looksDifferentWhenTheColorChanges() {
        #expect(looks(cpu: 94.9) != looks(cpu: 95))
    }
}

@Suite struct ClaudeStorageTests {
    private final class Home {
        let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        deinit { try? FileManager.default.removeItem(at: url) }

        func add(_ path: String, blocks: Int) throws {
            let file = url.appending(path: path)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(repeating: 1, count: blocks * 4096).write(to: file)
        }
    }

    @Test func addsUpEveryClaudeFolderAndShowsTheCacheApart() throws {
        let home = Home()
        try home.add(".claude/projects/a/chat.jsonl", blocks: 1)
        try home.add(".local/share/claude/versions/1", blocks: 2)
        try home.add("Library/Application Support/Claude/vm_bundles/disk", blocks: 4)
        try home.add("Library/Application Support/Claude/Cache.noindex/page", blocks: 8)
        try home.add("Library/Caches/com.anthropic.claudefordesktop/x", blocks: 16)
        #expect(ClaudeStorage.measure(home: home.url) == ClaudeStorage(total: 31 * 4096, cache: 24 * 4096))
    }

    @Test func knowsHowMuchOfItIsCache() {
        #expect(ClaudeStorage(total: 200, cache: 50).cachePercent == 25)
        #expect(ClaudeStorage().cachePercent == 0)
        #expect(ClaudeStorage(total: 200, cache: 50).other == 150)
    }

    @Test func ignoresOtherFolders() throws {
        let home = Home()
        try home.add(".claude/a", blocks: 1)
        try home.add("Documents/big", blocks: 50)
        try home.add("Library/Caches/com.apple.Safari/x", blocks: 50)
        #expect(ClaudeStorage.measure(home: home.url) == ClaudeStorage(total: 4096, cache: 0))
    }

    @Test func doesNotFollowLinksOutOfTheFolder() throws {
        let home = Home()
        try home.add(".claude/a", blocks: 1)
        try home.add("Documents/big", blocks: 50)
        try FileManager.default.createSymbolicLink(
            at: home.url.appending(path: ".claude/link"), withDestinationURL: home.url.appending(path: "Documents"))
        #expect(ClaudeStorage.measure(home: home.url)?.total == 4096)
    }

    @Test func followsAClaudeFolderThatIsItselfALink() throws {
        let home = Home()
        try home.add("dotfiles/claude/a", blocks: 1)
        try FileManager.default.createSymbolicLink(
            at: home.url.appending(path: ".claude"), withDestinationURL: home.url.appending(path: "dotfiles/claude"))
        #expect(ClaudeStorage.measure(home: home.url)?.total == 4096)
    }

    @Test(arguments: [
        (".local/share/claude", ".claude/share"), (".claude", "Library/Application Support/Claude/code"),
        (".claude", ".local/share/claude"),
    ])
    func countsAFolderOnceWhenAnotherOneLinksToIt(link: String, target: String) throws {
        let home = Home()
        try home.add(target + "/a", blocks: 1)
        let linkURL = home.url.appending(path: link)
        try FileManager.default.createDirectory(at: linkURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: linkURL, withDestinationURL: home.url.appending(path: target))
        #expect(ClaudeStorage.measure(home: home.url)?.total == 4096)
    }

    @Test func isMissingOnAMacWithoutClaude() throws {
        let home = Home()
        try home.add("Documents/big", blocks: 1)
        #expect(ClaudeStorage.measure(home: home.url) == nil)
    }
}

@Suite struct ClaudeReadingTests {
    private let folder = Folder()

    @Test func isRememberedInAFile() throws {
        #expect(ClaudeReading.load(from: folder.url) == nil)
        let reading = ClaudeReading(storage: ClaudeStorage(total: 2, cache: 1), date: Date(timeIntervalSince1970: 1000))
        try reading.save(to: folder.url)
        #expect(ClaudeReading.load(from: folder.url) == reading)
    }

    @Test func remembersThatThereIsNoClaudeData() throws {
        try ClaudeReading(storage: nil, date: Date()).save(to: folder.url)
        let reading = try #require(ClaudeReading.load(from: folder.url))
        #expect(reading.storage == nil)
    }

    @Test func ignoresADamagedFile() throws {
        try ClaudeReading(storage: nil, date: Date()).save(to: folder.url)
        for file in try FileManager.default.contentsOfDirectory(at: folder.url, includingPropertiesForKeys: nil) {
            try Data("{".utf8).write(to: file)
        }
        #expect(ClaudeReading.load(from: folder.url) == nil)
    }

    @Test(arguments: [(0.0, true), (590, true), (610, false), (-60, false)])
    func lastsTenMinutes(age: TimeInterval, isFresh: Bool) {
        #expect(ClaudeReading(storage: nil, date: Date(timeIntervalSinceNow: -age)).isFresh == isFresh)
    }

    @Test func onlyOneProcessMeasuresAtATime() throws {
        let home = Folder()
        try FileManager.default.createDirectory(at: home.url.appending(path: ".claude"), withIntermediateDirectories: true)
        try Data(repeating: 1, count: 4096).write(to: home.url.appending(path: ".claude/a"))

        let other = open(folder.url.path, O_RDONLY)
        #expect(flock(other, LOCK_EX) == 0)
        ClaudeReading.update(in: folder.url, home: home.url)
        #expect(ClaudeReading.load(from: folder.url) == nil)

        close(other)
        ClaudeReading.update(in: folder.url, home: home.url)
        #expect(ClaudeReading.load(from: folder.url)?.storage == ClaudeStorage(total: 4096, cache: 0))
    }
}

private final class Folder {
    let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    init() { try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true) }
    deinit { try? FileManager.default.removeItem(at: url) }
}

@MainActor @Suite final class StatsModelTests {
    private let name = "CorePeekTests.\(UUID().uuidString)"
    private let folder = Folder()
    private var measurements = 0
    private var defaults: UserDefaults { UserDefaults(suiteName: name)! }

    deinit { UserDefaults.standard.removePersistentDomain(forName: name) }

    private func model(cpuPercent: Double = 0) -> StatsModel {
        StatsModel(defaults: defaults, cpuPercent: cpuPercent, claudeFolder: folder.url) {
            self.measurements += 1
        }
    }

    @Test func claudeStorageIsOffUntilSomeoneTurnsItOnAndIsRemembered() {
        let first = model()
        #expect(!first.showsClaudeStorage)
        #expect(first.showsTopApps)
        first.showsClaudeStorage = true
        #expect(model().showsClaudeStorage)
    }

    @Test func startsWithTheCPUOfTheMenuBar() {
        #expect(model(cpuPercent: 42).stats.cpuPercent == 42)
    }

    @Test func aFreshReadingIsShownWithoutMeasuring() throws {
        defaults.set(true, forKey: "showsClaudeStorage")
        let reading = ClaudeReading(storage: ClaudeStorage(total: 2, cache: 1), date: Date())
        try reading.save(to: folder.url)
        let model = model()
        model.isPanelOpen = true
        #expect(model.claudeReading == reading)
        #expect(measurements == 0)
    }

    @Test func anOldReadingIsShownWhileANewOneIsMade() throws {
        defaults.set(true, forKey: "showsClaudeStorage")
        try ClaudeReading(storage: ClaudeStorage(total: 2, cache: 1), date: .distantPast).save(to: folder.url)
        let model = model()
        model.isPanelOpen = true
        #expect(model.claudeReading?.storage?.total == 2)
        #expect(measurements == 1)

        try ClaudeReading(storage: ClaudeStorage(total: 3, cache: 1), date: Date()).save(to: folder.url)
        model.refresh()
        #expect(model.claudeReading?.storage?.total == 3)
        #expect(measurements == 1)
    }

    @Test func measuresOnlyWhenClaudeStorageIsOnAndThePanelIsOpen() {
        let model = model()
        model.showsClaudeStorage = true
        model.isPanelOpen = false
        #expect(measurements == 0)
        model.isPanelOpen = true
        #expect(measurements == 1)
    }
}

@Test func macOSStartsTheAppInItsMemorySavingMode() throws {
    let plist = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../Info.plist")
    let info = try #require(NSDictionary(contentsOf: plist))
    #expect((info["LSEnvironment"] as? [String: String])?["MallocSpaceEfficient"] == "1")
}
