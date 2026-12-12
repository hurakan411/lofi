import XCTest
import ImageIO
import AVFoundation
@testable import Lofi

final class FocusTests: XCTestCase {
    @MainActor func testNewWorldPreviewRequiresAllCollections() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let worldIDs = FocusWorld.allCases.map(\.id)
        var data = AppData()
        for count in 1...worldIDs.count {
            data.unlockedWorldIDs = Array(worldIDs.prefix(count))
            try JSONEncoder().encode(data).write(to: url, options: .atomic)
            let store = FocusStore(persistenceURL: url, startTimer: false)
            XCTAssertEqual(store.collectionEntries.map(\.id), data.unlockedWorldIDs)
            XCTAssertEqual(store.showsNewWorldPreview, count == worldIDs.count)
        }
    }

    func testNewWorldsBundleAllRanksAndTemporaryContent() throws {
        let bundle = Bundle(for: FocusStore.self)
        for world in [FocusWorld.rainyTrain, .mathematics, .higurashi, .baysideRecordShop] {
            let story = try XCTUnwrap(world.story)
            let effects = world.sounds.filter { $0 != .music }
            XCTAssertEqual(story.world, world)
            XCTAssertEqual(effects.count, 5)
            XCTAssertEqual(effects.map { world.unlockRank(for: $0) }, Array(1...5))
            XCTAssertEqual(world.unlockRank(for: .music), 5)
            for sound in world.sounds {
                let url = try XCTUnwrap(sound.resourceURL(for: world, in: bundle), world.id)
                XCTAssertGreaterThan(try AVAudioPlayer(contentsOf: url).duration, 0)
            }
            for rank in 1...5 {
                let resource = world.resource(for: rank)
                let url = try XCTUnwrap(bundle.url(forResource: resource, withExtension: "gif"), resource)
                let source = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil))
                XCTAssertGreaterThan(CGImageSourceGetCount(source), 1)
                let frame = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
                XCTAssertEqual(CGSize(width: frame.width, height: frame.height), world.artworkSize(for: rank))
                XCTAssertFalse(try XCTUnwrap(story.chapter(at: rank, unlockedRank: rank)).text.isEmpty)
                XCTAssertNil(story.chapter(at: rank, unlockedRank: rank - 1))
            }
        }
    }

    @MainActor func testMathematicsKeyboardPlaysOutsideRooftopTiming() throws {
        let audio = SoundscapePlayer()
        var mix = SoundMix()
        mix.enabled = Dictionary(uniqueKeysWithValues: SoundKind.allCases.map { ($0.rawValue, $0 == .pages) })
        defer { audio.stopAll() }

        try audio.update(mix: mix, rank: 3, world: .mathematics)
        XCTAssertEqual(audio.playingSounds, [])
        try audio.update(mix: mix, rank: 4, world: .mathematics)
        XCTAssertEqual(audio.playingSounds, [.pages])
        try audio.update(mix: mix, rank: 1, world: .rooftop)
        XCTAssertEqual(audio.playingSounds, [])
    }

    @MainActor func testCompletedOldCatalogCanUnlockNewWorlds() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("state.json")
        let previous: [FocusWorld] = [.rooftop, .shrine, .shellHarbor, .emberWorkshop, .festival, .aquarium]
        let added: [FocusWorld] = [.rainyTrain, .mathematics, .higurashi, .baysideRecordShop]
        var data = AppData()
        data.completedOnboarding = true
        data.unlockedWorldIDs = previous.map(\.id)
        for world in previous {
            let threshold = data.growthSchedule(for: world).threshold(for: 5)
            data.update(world) { $0.growthSeconds = threshold }
        }
        try JSONEncoder().encode(data).write(to: url)

        let store = FocusStore(persistenceURL: url, startTimer: false)
        XCTAssertEqual(store.collectionEntries.count, previous.count + added.count)
        for world in added {
            XCTAssertTrue(store.isWorldUnlocked(world))
            XCTAssertEqual(store.unlockedRank(for: world), 1)
            XCTAssertTrue(store.collectionEntries.first { $0.world == world }?.isNew == true)
        }
        let restored = FocusStore(persistenceURL: url, startTimer: false)
        XCTAssertEqual(restored.data.unlockedWorldIDs, store.data.unlockedWorldIDs)
        XCTAssertEqual(Set(restored.data.newlyUnlockedWorldIDs ?? []), Set(added.map(\.id)))
    }

    @MainActor func testResetAudioSettingsUsesTheCollectionWorldAndRank() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = FocusStore(persistenceURL: url, startTimer: false, debugUnlockAllRanks: true)

        store.setVolume(0.19, for: .rooftopLantern)
        store.previewCollectionAudio(rank: 1, world: .aquarium)
        store.setVolume(0.27, for: .aquariumWriting)
        store.previewCollectionAudio(rank: 5, world: .aquarium)
        store.setVolume(0.63, for: .music)
        store.setVolume(0.48, for: .aquariumWriting)
        store.toggleSound(.aquariumWriting)

        store.resetAudioSettings()
        XCTAssertEqual(store.soundVolume(.music), 0.5026364010321228)
        XCTAssertEqual(store.soundVolume(.aquariumWriting), 1)
        XCTAssertTrue(store.soundEnabled(.aquariumWriting))
        store.previewCollectionAudio(rank: 1, world: .aquarium)
        XCTAssertEqual(store.soundVolume(.aquariumWriting), 0.27)
        store.endCollectionAudioPreview()
        XCTAssertEqual(store.soundVolume(.rooftopLantern), 0.19)
    }

    func testWorldVolumeDefaultsUseRankFiveBGMAndPreserveSavedVolumes() throws {
        var data = AppData()
        let world = FocusWorld.aquarium
        let writing = SoundKind.aquariumWriting
        let key = writing.rawValue
        XCTAssertEqual(data.soundMix(for: world, rank: 1).volumes[key], 1)
        let music = SoundKind.music.rawValue
        XCTAssertEqual(data.soundMix(for: world, rank: 1).volumes[music], 0.5026364010321228)
        let smallTank = SoundKind.aquariumSmallTank.rawValue
        XCTAssertEqual(data.soundMix(for: world, rank: 3).volumes[smallTank], 0.30724896019013653)
        XCTAssertEqual(data.soundMix(for: world, rank: 5).volumes[smallTank], 0.20103980986333927)
        for world in FocusWorld.allCases where world.musicTitle != nil {
            let rankFive = data.soundMix(for: world, rank: 5)
            for rank in 1...4 {
                let mix = data.soundMix(for: world, rank: rank)
                XCTAssertEqual(mix.volumes[music], rankFive.volumes[music])
            }
        }

        data.update(world) { $0.mix.volumes[key] = 0.2 }
        data.setSoundVolume(0, for: writing, in: world, rank: 2)
        let restored = try JSONDecoder().decode(AppData.self, from: JSONEncoder().encode(data))
        XCTAssertEqual(restored.soundMix(for: world, rank: 1).volumes[key], 0.2)
        XCTAssertEqual(restored.soundMix(for: world, rank: 2).volumes[key], 0)
    }

    @MainActor func testSoundVolumesPersistByWorldAndRankAcrossScreens() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        var legacy = AppData()
        legacy.completedOnboarding = true
        legacy.unlockedWorldIDs = FocusWorld.allCases.map(\.rawValue)
        for world in FocusWorld.allCases {
            let effect = world.sounds.first { $0 != .music }!
            let growth = legacy.growthSchedule(for: world).threshold(for: 5)
            legacy.update(world) {
                $0.growthSeconds = growth
                $0.mix.volumes[effect.rawValue] = 0.37
            }
        }
        try JSONEncoder().encode(legacy).write(to: url)
        let store = FocusStore(persistenceURL: url, startTimer: false)
        for (index, world) in FocusWorld.allCases.enumerated() {
            let effect = world.sounds.first { $0 != .music }!
            for rank in 1...5 {
                store.previewCollectionAudio(rank: rank, world: world)
                XCTAssertEqual(store.soundVolume(effect), 0.37)
                store.setVolume(Double(index * 5 + rank) / 100, for: effect)
            }
        }

        let restored = FocusStore(persistenceURL: url, startTimer: false)
        for (index, world) in FocusWorld.allCases.enumerated() {
            let effect = world.sounds.first { $0 != .music }!
            XCTAssertTrue(restored.useWorld(world))
            for rank in 1...5 {
                restored.showRank(rank)
                XCTAssertEqual(restored.soundVolume(effect), Double(index * 5 + rank) / 100)
            }
        }
    }

    func testSessionExcludesPausedTimeAndSurvivesEncoding() throws {
        let start = Date(timeIntervalSince1970: 1000)
        var session = FocusSession(now: start, interval: 1800)
        session.pause(at: start.addingTimeInterval(120))
        XCTAssertEqual(session.elapsed(at: start.addingTimeInterval(900)), 120)
        session = try JSONDecoder().decode(FocusSession.self, from: JSONEncoder().encode(session))
        session.resume(at: start.addingTimeInterval(1000))
        XCTAssertEqual(session.elapsed(at: start.addingTimeInterval(1060)), 180)
    }
    func testRankThresholdsAndPreviewAreBounded() {
        XCTAssertEqual(WorldGrowthSchedule.firstWorld.rank(for: -10), 1)
        XCTAssertEqual(WorldGrowthSchedule.firstWorld.rank(for: 1499), 1)
        XCTAssertEqual(WorldGrowthSchedule.firstWorld.rank(for: 1500), 2)
        XCTAssertEqual(WorldGrowthSchedule.firstWorld.rank(for: 14_400), 5)
        XCTAssertEqual(WorldGrowthSchedule.firstWorld.rank(for: 100000), 5)
        XCTAssertEqual(WorldGrowthSchedule.firstWorld.progress(for: 9000, rank: 2), 1)
        XCTAssertEqual(WorldGrowthSchedule.firstWorld.remaining(for: 1500, rank: 2), 2700)
    }
    func testReviewPolicy() {
        XCTAssertFalse(ConfirmationMode.light.needsReview(seconds: 3599))
        XCTAssertTrue(ConfirmationMode.light.needsReview(seconds: 3600))
        XCTAssertTrue(ConfirmationMode.everySession.needsReview(seconds: 1))
        XCTAssertFalse(ConfirmationMode.none.needsReview(seconds: 100000))
    }
    @MainActor func testCorrectionCreditsSameTimeToRecordAndGrowthExactlyOnce() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathComponent("state.json")
        let store = FocusStore(persistenceURL: url, startTimer: false)
        store.setConfirmation(.everySession)
        let start = Date(timeIntervalSince1970: 1000)
        store.start(at: start)
        store.requestFinish(at: start.addingTimeInterval(1800))
        XCTAssertTrue(store.needsReview)
        store.commit(deducting: 600, at: start.addingTimeInterval(1900))
        XCTAssertEqual(store.data.records.count, 1)
        XCTAssertEqual(store.data.records[0].seconds, 1200)
        XCTAssertEqual(store.data.growthSeconds, 1200)
        XCTAssertEqual(store.rank, 1)
        store.commit(deducting: 0)
        XCTAssertEqual(store.data.records.count, 1)
        let restored = FocusStore(persistenceURL: url, startTimer: false)
        XCTAssertEqual(restored.data.growthSeconds, 1200)
        XCTAssertEqual(restored.data.records.count, 1)
    }
    @MainActor func testDiscardDoesNotGrowScene() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathComponent("state.json")
        let store = FocusStore(persistenceURL: url, startTimer: false)
        store.setConfirmation(.everySession)
        let start = Date(timeIntervalSince1970: 1000)
        store.start(at: start)
        store.requestFinish(at: start.addingTimeInterval(1800))
        store.discardSession()
        XCTAssertNil(store.data.session)
        XCTAssertTrue(store.data.records.isEmpty)
        XCTAssertEqual(store.data.growthSeconds, 0)
    }
    func testApprovedShrineAnimationsAreBundledInEveryRank() throws {
        let bundle = Bundle(for: FocusStore.self)
        for rank in 1...5 {
            let url = try XCTUnwrap(bundle.url(forResource: FocusWorld.shrine.resource(for: rank), withExtension: "gif"))
            let source = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary))
            let count = CGImageSourceGetCount(source)
            XCTAssertEqual(count, rank == 1 ? 240 : 2400)
            for index in [0, count - 1] {
                let properties = try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any])
                XCTAssertEqual(properties[kCGImagePropertyPixelWidth] as? Int, 600)
                XCTAssertEqual(properties[kCGImagePropertyPixelHeight] as? Int, 1300)
            }
        }
    }
    @MainActor func testShrineSoundResourcesAndPlayback() throws {
        let bundle = Bundle(for: FocusStore.self)
        let shrine = FocusWorld.shrine
        for sound in shrine.sounds {
            let url = try XCTUnwrap(sound.resourceURL(for: shrine, in: bundle))
            let player = try AVAudioPlayer(contentsOf: url)
            XCTAssertGreaterThan(player.duration, 0)
            XCTAssertNotNil(SpectrumAudioSource(url: url))
        }
        XCTAssertEqual(SoundKind.wind.resourceURL(for: shrine, in: bundle),
                       SoundKind.rooftopLeaves.resourceURL(in: bundle))
        for sound in [SoundKind.water, .wind, .birds] {
            XCTAssertNotEqual(sound.resourceURL(for: shrine, in: bundle),
                              sound.resourceURL(for: .shellHarbor, in: bundle))
        }
        let audio = SoundscapePlayer()
        defer { audio.stopAll() }
        let sequence: [SoundKind] = [.water, .brush, .wind, .bell, .birds]
        XCTAssertEqual(shrine.sounds, [.music] + sequence)
        for rank in 1...5 {
            try audio.update(mix: SoundMix(), rank: rank, world: shrine)
            let music: [SoundKind] = rank == 5 ? [.music] : []
            XCTAssertEqual(audio.playingSounds, Set(music + sequence.prefix(rank)))
        }
        let harborSoundsByRank: [(Int, Set<SoundKind>)] = [
            (1, [.water]),
            (2, [.water]),
            (3, [.water, .birds]),
            (4, [.water, .birds]),
            (5, [.water, .birds, .harborHorn, .harborWaves]),
        ]
        for (rank, expected) in harborSoundsByRank {
            try audio.update(mix: SoundMix(), rank: rank, world: .shellHarbor)
            XCTAssertEqual(audio.playingSounds, expected)
        }
        for world in [FocusWorld.shellHarbor, .emberWorkshop, .festival] {
            try audio.update(mix: SoundMix(), rank: 5, world: shrine)
            XCTAssertTrue(audio.isMusicPlaying)
            try audio.update(mix: SoundMix(), rank: 1, world: world)
            XCTAssertFalse(audio.isMusicPlaying)
            XCTAssertFalse(audio.playingSounds.isEmpty)
            XCTAssertNil(SoundKind.music.resourceURL(for: world, in: bundle))
        }
        var silent = SoundMix()
        for sound in SoundKind.allCases { silent.enabled[sound.rawValue] = false }
        XCTAssertNoThrow(try audio.update(mix: silent, rank: 1, world: .rooftop))
        XCTAssertFalse(audio.isMusicPlaying)
    }
    @MainActor func testShrineGrowthDoesNotUnlockRooftopOrFutureChapters() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathComponent("state.json")
        let store = FocusStore(persistenceURL: url, startTimer: false, debugUnlockAllRanks: true)
        store.setConfirmation(.everySession)
        XCTAssertTrue(store.useWorld(.shrine))
        let start = Date(timeIntervalSince1970: 1000)
        store.start(at: start)
        XCTAssertFalse(store.useWorld(.rooftop))
        store.requestFinish(at: start.addingTimeInterval(2100))
        store.commit(deducting: 0, at: start.addingTimeInterval(2100))
        XCTAssertEqual(store.rank, 2)
        XCTAssertEqual(store.data.rank(for: .rooftop), 1)
        XCTAssertEqual(store.data.records.last?.worldID, FocusWorld.shrine.id)
        XCTAssertEqual(store.result?.world.story, .shrine)
        XCTAssertNil(CollectionStory.shrine.chapter(at: 3, unlockedRank: store.rank))
        let restored = FocusStore(persistenceURL: url, startTimer: false)
        XCTAssertEqual(restored.activeWorld, .shrine)
        XCTAssertEqual(restored.rank, 2)
    }

    @MainActor func testRapidRankChangesLoadOnlyTheLatestSceneWithoutBlocking() throws {
        let surface = GIFSurface()
        surface.setPlaying(false)
        defer { surface.stop() }
        let began = Date()
        surface.setResource(FocusWorld.shrine.resource(for: 5))
        surface.setResource(FocusWorld.shrine.resource(for: 2))
        surface.setResource(FocusWorld.shrine.resource(for: 1))
        XCTAssertLessThan(Date().timeIntervalSince(began), 0.2, "Long GIF metadata must not block the main thread")
        let loaded = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in surface.layer.contents != nil }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [loaded], timeout: 10), .completed)
        let contents = try XCTUnwrap(surface.layer.contents)
        let actual = contents as! CGImage
        let url = try XCTUnwrap(Bundle(for: FocusStore.self).url(forResource: "shrine-rank-1", withExtension: "gif"))
        let source = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil))
        let expected = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
        let actualBytes = try XCTUnwrap(actual.dataProvider?.data) as Data
        let expectedBytes = try XCTUnwrap(expected.dataProvider?.data) as Data
        XCTAssertEqual(actualBytes, expectedBytes, "Cancelled rank 5/2 loads must never replace the latest rank 1 request")
    }

}
