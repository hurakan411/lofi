import Foundation
import Combine

@MainActor
final class FocusStore: ObservableObject {
    @Published private(set) var data: AppData
    @Published private(set) var now = Date()
    @Published var result: SessionResult?
    @Published private(set) var timerBoundaryID: UUID?
    @Published var checkInRequested = false
    @Published var storageError: String?
    @Published private(set) var needsStorageRecovery = false
    @Published private(set) var hasRecoverableBackup = false
    @Published var audioError: String?
    @Published private(set) var collectionAudioRank: Int?
    @Published private(set) var collectionAudioWorld: FocusWorld?
    private var collectionAudioMuted = false
    private var onboardingReplayVisible = false
    let audio = SoundscapePlayer()
    private let persistenceURL: URL
    private var lastSavedData: Data?
    private var madeBackupSinceLoad = false
    private var timer: Timer?
    var isForeground = true
    private(set) var isInBackground = false
    #if DEBUG
    @Published private(set) var debugUnlockAllRanks: Bool
    #endif

    init(persistenceURL: URL? = nil, startTimer: Bool = true, debugUnlockAllRanks: Bool = false) {
        #if DEBUG
        self.debugUnlockAllRanks = debugUnlockAllRanks
        #endif
        let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Lofi", isDirectory: true)
        self.persistenceURL = persistenceURL ?? directory.appendingPathComponent("focus-state.json")
        data = AppData()
        loadSavedData()
        if startTimer {
            timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.tick() }
            }
        }
    }

    private var backupURL: URL { persistenceURL.appendingPathExtension("backup") }

    private static func readSave(at url: URL) throws -> (state: AppData, bytes: Data)? {
        let bytes: Data
        do {
            bytes = try Data(contentsOf: url)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            return nil
        }
        let state = try JSONDecoder().decode(AppData.self, from: bytes)
        guard state.version <= AppData().version else { throw CocoaError(.fileReadCorruptFile) }
        return (state, bytes)
    }

    private func loadSavedData() {
        #if DEBUG
        // Debug previews are isolated from the user's saved progress.
        if let argument = ProcessInfo.processInfo.arguments.first(where: { $0.hasPrefix("--preview-rank=") }),
           let rank = Int(argument.split(separator: "=").last ?? "1") {
            var preview = AppData()
            preview.completedOnboarding = true
            if let world = FocusWorld.allCases.first(where: {
                ProcessInfo.processInfo.arguments.contains("--preview-world=\($0.resourcePrefix)")
            }) { preview.activeWorldID = world.rawValue }
            let world = preview.activeWorld
            let previewGrowth = preview.growthSchedule(for: world).threshold(for: rank)
            preview.update(world) { $0.growthSeconds = previewGrowth }
            applyLoadedData(preview, bytes: nil)
            return
        }
        #endif
        do {
            if let saved = try Self.readSave(at: persistenceURL) {
                applyLoadedData(saved.state, bytes: saved.bytes)
            } else if needsStorageRecovery {
                showStorageRecovery()
            } else if try Self.readSave(at: backupURL) != nil {
                showStorageRecovery()
            } else {
                applyLoadedData(AppData(), bytes: nil)
            }
        } catch {
            showStorageRecovery()
        }
    }

    private func showStorageRecovery() {
        needsStorageRecovery = true
        hasRecoverableBackup = (try? Self.readSave(at: backupURL)) != nil
        storageError = nil
        lastSavedData = nil
        audio.stopAll()
    }

    func retryLoadingSavedData() {
        guard needsStorageRecovery else { return }
        loadSavedData()
        if needsStorageRecovery { storageError = "保存データを読み込めませんでした。" }
    }

    func restoreStorageBackup() {
        guard needsStorageRecovery else { return }
        do {
            guard let backup = try Self.readSave(at: backupURL) else {
                hasRecoverableBackup = false
                storageError = "バックアップを読み込めませんでした。"
                return
            }
            try archiveCurrentSave()
            var restored = backup.state
            if let session = restored.session, session.phase == .running {
                // An old backup has no reliable end time for a running session.
                restored.session?.pause(at: session.resumedAt ?? session.startedAt)
            }
            let bytes = try JSONEncoder().encode(restored)
            try bytes.write(to: persistenceURL, options: .atomic)
            applyLoadedData(restored, bytes: bytes)
        } catch {
            hasRecoverableBackup = (try? Self.readSave(at: backupURL)) != nil
            storageError = "バックアップを復元できませんでした。"
        }
    }

    func startFreshAfterStorageError() {
        guard needsStorageRecovery else { return }
        do {
            try archiveCurrentSave()
            let fresh = AppData()
            let bytes = try JSONEncoder().encode(fresh)
            try bytes.write(to: persistenceURL, options: .atomic)
            applyLoadedData(fresh, bytes: bytes)
        } catch {
            storageError = "新しい保存データを作成できませんでした。"
        }
    }

    private func archiveCurrentSave() throws {
        let archive = persistenceURL.appendingPathExtension("recovery-\(UUID().uuidString)")
        do {
            try FileManager.default.copyItem(at: persistenceURL, to: archive)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            // A missing primary file has nothing to preserve.
        }
    }

    private func applyLoadedData(_ loaded: AppData, bytes: Data?) {
        data = loaded
        lastSavedData = bytes
        madeBackupSinceLoad = false
        hasRecoverableBackup = false
        storageError = nil
        // Self-reported work-time confirmation is disabled.
        data.confirmation = .none
        data.checkIntervalMinutes = 30
        if data.unlockedWorldIDs == nil {
            // Preserve worlds the existing user has actually used; new installs only see the rooftop.
            var previouslyUsed = Set(data.records.map(\.worldID))
            if let activeWorldID = data.activeWorldID { previouslyUsed.insert(activeWorldID) }
            for (id, progress) in data.worlds ?? [:] where progress.growthSeconds > 0 {
                previouslyUsed.insert(id)
            }
            data.unlockedWorldIDs = FocusWorld.allCases
                .filter { $0 == .rooftop || previouslyUsed.contains($0.rawValue) }
                .map(\.rawValue)
            data.newlyUnlockedWorldIDs = []
        }
        data.migrateGrowthSchedule()
        data.alignSavedBGMWithRankFiveIfNeeded()
        data.mix.restoreRooftopSoundDefaults(updatingPreviousDefaults: data.rooftopSoundDefaultsVersion == nil)
        data.rooftopSoundDefaultsVersion = 1
        #if DEBUG
        if let savedPreviewSetting = data.debugWorldPreviewEnabled {
            self.debugUnlockAllRanks = savedPreviewSetting
        } else {
            data.debugWorldPreviewEnabled = self.debugUnlockAllRanks
        }
        if ProcessInfo.processInfo.arguments.contains("--ui-testing") {
            data.mix.enabled = Dictionary(uniqueKeysWithValues: SoundKind.allCases.map { ($0.rawValue, false) })
        }
        #endif
        needsStorageRecovery = false
        if bytes != nil {
            unlockWorldsForCompletedCatalog()
        }
        #if !DEBUG
        if data.session?.phase == .review && data.pendingWorkCompletion == nil {
            commit(deducting: 0)
        }
        #endif
    }

    var needsOnboarding: Bool { !needsStorageRecovery && data.completedOnboarding == false }

    func completeOnboarding(with world: FocusWorld) {
        guard needsOnboarding else { return }
        var updated = data
        updated.completedOnboarding = true
        updated.activeWorldID = world.rawValue
        updated.unlockedWorldIDs = [world.rawValue]
        updated.newlyUnlockedWorldIDs = []
        updated.debugWorldPreviewEnabled = false
        guard save(updated) else { return }
        #if DEBUG
        debugUnlockAllRanks = false
        #endif
        data = updated
        syncAudio()
    }

    var activeWorld: FocusWorld { data.activeWorld }
    var pendingAppStoreReview: AppStoreReviewMilestone? { data.pendingAppStoreReview }

    func consumeAppStoreReview(_ milestone: AppStoreReviewMilestone) -> Bool {
        guard data.pendingAppStoreReview == milestone else { return false }
        var updated = data
        updated.pendingAppStoreReview = nil
        guard save(updated) else { return false }
        data = updated
        return true
    }

    var growth: WorldProgress { data.progress(for: activeWorld) }
    var rank: Int { data.rank(for: activeWorld) }
    func unlockedRank(for world: FocusWorld) -> Int {
        #if DEBUG
        if debugUnlockAllRanks { return 5 }
        #endif
        return data.rank(for: world)
    }
    func displayedRank(for world: FocusWorld) -> Int {
        let progress = data.progress(for: world)
        return min(unlockedRank(for: world), max(1, progress.displayRank ?? data.rank(for: world)))
    }
    var displayedRank: Int { displayedRank(for: activeWorld) }
    var audioWorld: FocusWorld { collectionAudioWorld ?? activeWorld }
    var audioRank: Int { min(unlockedRank(for: audioWorld), collectionAudioRank ?? displayedRank) }
    var availableSounds: [SoundKind] { audioWorld.sounds }
    var worldName: String { activeWorld.name(at: displayedRank) }
    var isComplete: Bool { rank == 5 }
    var hasNewWorlds: Bool { !(data.newlyUnlockedWorldIDs ?? []).isEmpty }
    func hasCompletedGuide(_ id: String) -> Bool { data.completedGuideIDs?.contains(id) == true }
    func completeGuide(_ id: String) {
        guard !hasCompletedGuide(id) else { return }
        data.completedGuideIDs = (data.completedGuideIDs ?? []) + [id]
        persist()
    }
    func isWorldUnlocked(_ world: FocusWorld) -> Bool {
        #if DEBUG
        if debugUnlockAllRanks { return true }
        #endif
        return (data.unlockedWorldIDs ?? [FocusWorld.rooftop.rawValue]).contains(world.rawValue)
    }
    var showsNewWorldPreview: Bool { FocusWorld.allCases.allSatisfy(isWorldUnlocked) }
    var collectionEntries: [CollectionEntry] {
        FocusWorld.allCases.filter(isWorldUnlocked).map { world in
            let rank = unlockedRank(for: world)
            return CollectionEntry(id: world.id, title: world.name(at: rank), rank: rank,
                                   artwork: world.artwork,
                                   isNew: (data.newlyUnlockedWorldIDs ?? []).contains(world.rawValue))
        }
    }
    func canUseWorld(_ world: FocusWorld) -> Bool {
        isWorldUnlocked(world) && (!hasSession || world == (FocusWorld(rawValue: data.session?.worldID ?? "") ?? .rooftop))
    }
    @discardableResult
    func useWorld(_ world: FocusWorld, rank: Int? = nil) -> Bool {
        guard isWorldUnlocked(world), canUseWorld(world) else { return false }
        data.activeWorldID = world.rawValue
        #if DEBUG
        if debugUnlockAllRanks, !(data.unlockedWorldIDs ?? []).contains(world.rawValue) {
            data.unlockedWorldIDs?.append(world.rawValue)
        }
        #endif
        data.newlyUnlockedWorldIDs?.removeAll { $0 == world.rawValue }
        let limit = unlockedRank(for: world)
        let earnedRank = data.rank(for: world)
        data.update(world) { progress in
            let chosen = rank.map { min(limit, max(1, $0)) }
            progress.displayRank = chosen == earnedRank ? nil : chosen
        }
        persist()
        syncAudio()
        return true
    }
    func markWorldSeen(_ world: FocusWorld) {
        guard data.newlyUnlockedWorldIDs?.contains(world.rawValue) == true else { return }
        data.newlyUnlockedWorldIDs?.removeAll { $0 == world.rawValue }
        persist()
    }
    var timerSettings: FocusTimerSettings { (data.timerPreferences ?? FocusTimerSettings()).bounded }
    var keepScreenAwake: Bool { data.keepScreenAwake ?? false }

    func setAppLockSelection(_ selection: Data?) {
        guard !needsStorageRecovery else { return }
        data.appLockSelection = selection
        persist()
    }

    func setKeepScreenAwake(_ enabled: Bool) {
        data.keepScreenAwake = enabled
        persist()
    }

    func setTimerDefaults(_ settings: FocusTimerSettings, for mode: FocusMode) {
        var defaults = timerSettings
        switch mode {
        case .normal: return
        case .pomodoro:
            defaults.focusMinutes = settings.focusMinutes
            defaults.shortBreakMinutes = settings.shortBreakMinutes
            defaults.longBreakMinutes = settings.longBreakMinutes
        case .countdown:
            defaults.countdownMinutes = settings.countdownMinutes
        }
        data.timerPreferences = defaults.bounded
        persist()
    }
    var sessionMode: FocusMode { data.session?.selectedMode ?? .normal }
    var timerReading: FocusTimerReading? { data.session?.reading(at: now) }
    var isOnBreak: Bool { timerReading?.period.isBreak == true }
    var clockSeconds: TimeInterval { timerReading?.remaining.map { ceil($0) } ?? elapsed }
    var canResume: Bool { hasSession && timerReading?.period != .finished }
    var sessionStatus: String {
        if needsReview { return L10n.text("時間を確認中") }
        if isPaused { return isOnBreak ? L10n.text("休憩を一時停止中"):L10n.text("一時停止中") }
        if timerReading?.period == .longBreak { return L10n.text("長い休憩中") }
        return isOnBreak ? L10n.text("休憩中"):L10n.text("作業中")
    }
    var elapsed: TimeInterval { data.session?.elapsed(at: now) ?? 0 }
    var isRunning: Bool { data.session?.phase == .running }
    var isPaused: Bool { data.session?.phase == .paused }
    var needsReview: Bool { data.session?.phase == .review }
    var hasSession: Bool { data.session != nil }
    var previewGrowth: TimeInterval { growth.growthSeconds + (hasSession ? elapsed : 0) }
    var evolutionProgress: Double { data.growthSchedule(for: activeWorld).progress(for: previewGrowth, rank: rank) }
    var remaining: TimeInterval { data.growthSchedule(for: activeWorld).remaining(for: previewGrowth, rank: rank) }
    var evolutionLabel: String {
        if isComplete { return L10n.text("この場所は、育ちました") }
        if remaining <= 0 { return L10n.text("進化まで到達 · 終了後に反映") }
        return L10n.text("次の進化まで あと{0}分", Int(ceil(remaining / 60)))
    }

    func tick(at date: Date = Date()) {
        guard !needsStorageRecovery else { return }
        let previousReading=data.session?.reading(at: now)
        now = date
        if isForeground, let session=data.session, session.phase == .running,
           session.selectedMode == .countdown, session.reading(at: date).period == .finished {
            timerBoundaryID=UUID()
            requestFinish(at: date)
            return
        }
        if let session=data.session, session.phase == .running, session.selectedMode == .pomodoro,
           let previousReading, let reading=timerReading,
           previousReading.period != reading.period || previousReading.round != reading.round {
            timerBoundaryID=UUID()
        }
        guard isForeground, !isOnBreak, data.confirmation == .frequent,
              let session = data.session, session.phase == .running,
              session.elapsed(at: now) >= session.nextCheckAt, !checkInRequested else { return }
        checkInRequested = true
    }

    func start(mode: FocusMode = .normal, settings: FocusTimerSettings? = nil, at date: Date = Date()) {
        guard !needsStorageRecovery, data.session == nil else { return }
        now = date
        data.session = FocusSession(now: date, interval: Double(data.checkIntervalMinutes * 60))
        data.session?.worldID = activeWorld.rawValue
        data.session?.mode = mode
        data.session?.timerSettings = (settings ?? timerSettings).bounded
        persist()
        syncAudio()
    }
    func pause(at date: Date = Date()) {
        guard data.session?.phase == .running else { return }
        now = date
        data.session?.pause(at: date)
        persist()
    }
    func resume(at date: Date = Date()) {
        guard let session = data.session, session.phase != .running, canResume,
              data.pendingWorkCompletion == nil else { return }
        now = date
        data.session?.resume(at: date)
        persist()
    }
    func requestFinish(at date: Date = Date()) {
        guard data.session != nil, data.session?.phase != .review else { return }
        now = date
        data.session?.pause(at: date, forReview: true)
        checkInRequested = false
        #if DEBUG
        persist()
        #else
        commit(deducting: 0, at: date)
        #endif
    }
    func commit(deducting seconds: TimeInterval, at date: Date = Date()) {
        guard let session = data.session, session.phase == .review, data.pendingWorkCompletion == nil else { return }
        let measured = session.elapsed(at: date)
        let credited = max(0, floor(measured - max(0, seconds)))
        finishCommit(session: session, measured: measured, credited: credited, at: date)
    }
    func deleteAllData() -> Bool {
        guard !needsStorageRecovery else { return false }
        var fresh = AppData()
        #if DEBUG
        fresh.debugWorldPreviewEnabled = false
        #endif
        guard clearRecoveryCopies(), save(fresh, keepRecoveryCopy: false) else { return false }

        audio.stopAll()
        #if DEBUG
        debugUnlockAllRanks = false
        #endif
        data = fresh
        collectionAudioRank = nil
        collectionAudioWorld = nil
        collectionAudioMuted = false
        result = nil
        timerBoundaryID = nil
        checkInRequested = false
        storageError = nil
        audioError = nil
        now = Date()
        return true
    }

    private func clearRecoveryCopies() -> Bool {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains(where: { $0.hasPrefix("--preview-rank=") }) { return true }
        #endif
        let directory = persistenceURL.deletingLastPathComponent()
        let archivePrefix = persistenceURL.lastPathComponent + ".recovery-"
        do {
            let copies = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            for copy in copies where copy.lastPathComponent == backupURL.lastPathComponent
                || copy.lastPathComponent.hasPrefix(archivePrefix) {
                try FileManager.default.removeItem(at: copy)
            }
            return true
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            return true
        } catch {
            storageError = "復元用データをすべて削除できませんでした。"
            return false
        }
    }
    #if DEBUG
    func setDebugUnlockAllRanks(_ enabled: Bool) {
        debugUnlockAllRanks = enabled
        data.debugWorldPreviewEnabled = enabled
        persist()
    }
    func commitDebugTime(seconds: TimeInterval, at date: Date = Date()) {
        guard let session = data.session, session.phase == .review, data.pendingWorkCompletion == nil,
              seconds.isFinite, seconds >= 0, seconds < Double(Int.max) / 4 else { return }
        finishCommit(session: session, measured: session.elapsed(at: date), credited: floor(seconds), at: date)
    }
    #endif
    private func finishCommit(session: FocusSession, measured: TimeInterval, credited: TimeInterval, at date: Date) {
        saveWorkCompletion(PendingWorkCompletion(sessionID: session.id, endedAt: date,
                                                  measuredSeconds: measured, creditedSeconds: credited))
    }

    func retrySavingWork() {
        guard let pending = data.pendingWorkCompletion else { return }
        saveWorkCompletion(pending)
    }

    private func saveWorkCompletion(_ completion: PendingWorkCompletion) {
        guard let session = data.session, session.phase == .review, session.id == completion.sessionID else { return }
        let world = FocusWorld(rawValue: session.worldID ?? "") ?? .rooftop
        let previous = data.rank(for: world)
        let previousGrowth = data.progress(for: world).growthSeconds
        var updated = data
        if completion.creditedSeconds > 0 {
            updated.records.append(WorkRecord(id: session.id, startedAt: session.startedAt,
                endedAt: completion.endedAt, measuredSeconds: completion.measuredSeconds,
                seconds: completion.creditedSeconds, worldID: world.rawValue, mode: session.selectedMode))
            updated.update(world) {
                $0.growthSeconds += completion.creditedSeconds
                $0.displayRank = nil
            }
        }
        let newRank = updated.rank(for: world)
        if let milestone = reviewMilestone(in: updated, for: world, previousRank: previous, newRank: newRank) {
            updated.pendingAppStoreReview = milestone
        }
        let newlyUnlocked = previous < 5 && newRank == 5 ? unlockNextWorlds(in: &updated) : []
        updated.session = nil
        updated.pendingWorkCompletion = nil

        guard save(updated, backUpPreviousSave: true) else {
            data.pendingWorkCompletion = completion
            // Preserve the frozen session for the next launch if it can be written.
            _ = save(data, clearsError: false)
            return
        }
        data = updated
        result = SessionResult(world: world, creditedSeconds: completion.creditedSeconds, previousRank: previous,
                               newRank: newRank, previousGrowthSeconds: previousGrowth,
                               growthSeconds: updated.progress(for: world).growthSeconds,
                               newlyUnlockedWorlds: newlyUnlocked,
                               growthSchedule: updated.growthSchedule(for: world))
        now = completion.endedAt
        syncAudio()
    }

    private func reviewMilestone(in data: AppData, for world: FocusWorld, previousRank: Int, newRank: Int) -> AppStoreReviewMilestone? {
        guard newRank > previousRank else { return nil }
        // Onboarding stores its starting world first, and older saves start with the rooftop.
        let firstWorld = data.startingWorld
        if world == firstWorld {
            if newRank == 5 { return .firstWorldRankFive }
            return previousRank < 2 ? .firstWorldRankTwo : nil
        }
        guard previousRank < 2, let secondWorld = data.records.lazy
            .filter({ $0.seconds > 0 && $0.worldID != firstWorld.rawValue })
            .compactMap({ FocusWorld(rawValue: $0.worldID) })
            .first, world == secondWorld else { return nil }
        return .secondWorldRankTwo
    }

    private func unlockWorldsForCompletedCatalog() {
        let previousWorlds: [FocusWorld] = [.rooftop, .shrine, .shellHarbor, .emberWorkshop, .festival, .aquarium]
        let unlocked = Set(data.unlockedWorldIDs ?? [])
        guard previousWorlds.allSatisfy({ unlocked.contains($0.rawValue) && data.rank(for: $0) == 5 }) else { return }

        let newWorlds: [FocusWorld] = [.rainyTrain, .mathematics, .higurashi, .baysideRecordShop]
        guard newWorlds.contains(where: { !unlocked.contains($0.rawValue) }) else { return }
        var updated = data
        _ = unlockNextWorlds(in: &updated, from: newWorlds, limit: newWorlds.count)
        if save(updated) { data = updated }
    }

    private func unlockNextWorlds(in data: inout AppData, from candidates: [FocusWorld] = FocusWorld.allCases,
                                  limit: Int = 2) -> [FocusWorld] {
        let unlocked = Set(data.unlockedWorldIDs ?? [FocusWorld.rooftop.rawValue])
        let newlyUnlocked = candidates
            .filter { !unlocked.contains($0.rawValue) }
            .shuffled()
            .prefix(limit)
        let result = Array(newlyUnlocked)
        guard !result.isEmpty else { return [] }
        if data.unlockedWorldIDs == nil { data.unlockedWorldIDs = [FocusWorld.rooftop.rawValue] }
        data.unlockedWorldIDs?.append(contentsOf: result.map(\.rawValue))
        if data.newlyUnlockedWorldIDs == nil { data.newlyUnlockedWorldIDs = [] }
        data.newlyUnlockedWorldIDs?.append(contentsOf: result.map(\.rawValue))
        return result
    }
    func discardSession() {
        guard data.pendingWorkCompletion == nil else { return }
        data.session = nil
        checkInRequested = false
        persist()
    }
    func acknowledgeCheckIn(takeBreak: Bool) {
        if takeBreak { pause() }
        data.session?.nextCheckAt = elapsed + Double(data.checkIntervalMinutes * 60)
        checkInRequested = false
        persist()
    }
    func setConfirmation(_ mode: ConfirmationMode) {
        data.confirmation = mode
        data.session?.nextCheckAt = elapsed + Double(data.checkIntervalMinutes * 60)
        checkInRequested = false
        persist()
    }
    func setCheckInterval(_ minutes: Int) {
        data.checkIntervalMinutes = minutes
        data.session?.nextCheckAt = elapsed + Double(minutes * 60)
        persist()
    }
    func showRank(_ rank: Int) {
        let chosen = min(unlockedRank(for: activeWorld), max(1, rank))
        data.update(activeWorld) { $0.displayRank = chosen }
        persist()
        syncAudio()
    }
    func followGrowingScene() {
        data.update(activeWorld) { $0.displayRank = nil }
        persist()
        syncAudio()
    }
    func soundEnabled(_ sound: SoundKind) -> Bool { data.progress(for: audioWorld).mix.enabled[sound.rawValue] ?? true }
    func isSoundUnlocked(_ sound: SoundKind) -> Bool {
        availableSounds.contains(sound) && audioRank >= audioWorld.unlockRank(for: sound)
    }
    func soundVolume(_ sound: SoundKind) -> Double { data.soundMix(for: audioWorld, rank: audioRank).volumes[sound.rawValue] ?? sound.fallbackVolume }
    func toggleSound(_ sound: SoundKind) {
        guard isSoundUnlocked(sound) else { return }
        let enabled = !soundEnabled(sound)
        data.update(audioWorld) { $0.mix.enabled[sound.rawValue] = enabled }
        persist()
        syncAudio()
    }
    func setVolume(_ value: Double, for sound: SoundKind) {
        guard isSoundUnlocked(sound), value.isFinite else { return }
        let volume = min(1, max(0, value))
        let world = audioWorld
        data.setSoundVolume(volume, for: sound, in: world, rank: audioRank)
        if volume > 0 { data.update(world) { $0.mix.enabled[sound.rawValue] = true } }
        persist()
        syncAudio()
    }
    func resetAudioSettings() {
        let world = audioWorld
        let rank = audioRank
        data.resetSoundSettings(for: world, rank: rank)
        persist()
        syncAudio()
    }
    var backgroundPlaybackEnabled: Bool { data.backgroundPlayback ?? true }
    func setBackgroundPlaybackEnabled(_ enabled: Bool) {
        data.backgroundPlayback = enabled
        persist()
        syncAudio()
    }
    func setAppInBackground(_ background: Bool) {
        isInBackground = background
        syncAudio()
    }
    func setOnboardingReplayVisible(_ visible: Bool) {
        onboardingReplayVisible = visible
        syncAudio()
    }
    func syncAudio() {
        let allowed = !needsStorageRecovery && !onboardingReplayVisible
            && !collectionAudioMuted && (!isInBackground || backgroundPlaybackEnabled)
        audio.setPlaybackAllowed(allowed)
        guard allowed else { return }
        let world = audioWorld
        let rank = audioRank
        do { try audio.update(mix: data.soundMix(for: world, rank: rank), rank: rank, world: world) }
        catch { audioError = "音を再生できませんでした。音声の設定を確認してください。" }
    }
    func updateSceneAudioTime(_ time: TimeInterval?, for resource: String) {
        let world = audioWorld
        guard resource == world.resource(for: audioRank) else { return }
        switch world {
        case .rooftop: audio.updateRooftopTime(time)
        case .shellHarbor: audio.updateHarborTime(time)
        default: break
        }
    }
    func previewCollectionAudio(rank: Int, world: FocusWorld? = nil) {
        let world = world ?? activeWorld
        if collectionAudioWorld != world || collectionAudioMuted { audio.stopAll() }
        collectionAudioMuted = false
        collectionAudioWorld = world
        collectionAudioRank = min(unlockedRank(for: world), max(1, rank))
        syncAudio()
    }
    func silenceCollectionAudio() {
        collectionAudioMuted = true
        audio.stopAll()
    }
    func endCollectionAudioPreview() {
        guard collectionAudioRank != nil || collectionAudioMuted else { return }
        if collectionAudioMuted || collectionAudioWorld != activeWorld || collectionAudioRank != displayedRank {
            audio.stopAll()
        }
        collectionAudioMuted = false
        collectionAudioRank = nil
        collectionAudioWorld = nil
        syncAudio()
    }
    func persist() {
        _ = save(data)
    }

    private func save(_ snapshot: AppData, backUpPreviousSave: Bool = false, clearsError: Bool = true,
                      keepRecoveryCopy: Bool = true) -> Bool {
        guard !needsStorageRecovery else { return false }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains(where: { $0.hasPrefix("--preview-rank=") }) { return true }
        #endif
        do {
            try FileManager.default.createDirectory(at: persistenceURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            let bytes = try JSONEncoder().encode(snapshot)
            if keepRecoveryCopy, (backUpPreviousSave || !madeBackupSinceLoad), let lastSavedData {
                do {
                    try lastSavedData.write(to: backupURL, options: .atomic)
                    madeBackupSinceLoad = true
                } catch {
                    // Keep the existing backup and still try to save the current state.
                }
            }
            try bytes.write(to: persistenceURL, options: .atomic)
            lastSavedData = bytes
            if clearsError { storageError = nil }
            return true
        } catch {
            storageError = "記録を保存できませんでした。端末の空き容量を確認してください。"
            return false
        }
    }
}
