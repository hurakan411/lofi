import XCTest
import ImageIO
import AVFoundation
@testable import Lofi

final class FocusTests: XCTestCase {
    func testEffectDefaultsPreserveSavedVolumesAndBGM() throws {
        var data = AppData()
        let world = FocusWorld.aquarium
        let writing = SoundKind.aquariumWriting
        let key = writing.rawValue
        XCTAssertEqual(data.soundMix(for: world, rank: 1).volumes[key], 1)
        XCTAssertEqual(data.soundMix(for: world, rank: 1).volumes[SoundKind.music.rawValue], 0.32)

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
            let growth = legacy.growthSchedule(for: world).threshold(for: 5)
            legacy.update(world) {
                $0.growthSeconds = growth
                $0.mix.volumes[SoundKind.music.rawValue] = 0.37
            }
        }
        try JSONEncoder().encode(legacy).write(to: url)
        let store = FocusStore(persistenceURL: url, startTimer: false)
        for (index, world) in FocusWorld.allCases.enumerated() {
            for rank in 1...5 {
                store.previewCollectionAudio(rank: rank, world: world)
                XCTAssertEqual(store.soundVolume(.music), 0.37)
                store.setVolume(Double(index * 5 + rank) / 100, for: .music)
            }
        }

        let restored = FocusStore(persistenceURL: url, startTimer: false)
        for (index, world) in FocusWorld.allCases.enumerated() {
            XCTAssertTrue(restored.useWorld(world))
            for rank in 1...5 {
                restored.showRank(rank)
                XCTAssertEqual(restored.soundVolume(.music), Double(index * 5 + rank) / 100)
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
            XCTAssertEqual(audio.playingSounds, Set([.music] + sequence.prefix(rank)))
        }
        let harborSoundsByRank: [(Int, Set<SoundKind>)] = [
            (1, [.music, .water]),
            (2, [.music, .water]),
            (3, [.music, .water, .birds]),
            (4, [.music, .water, .birds]),
            (5, [.music, .water, .birds, .harborHorn, .harborWaves]),
        ]
        for (rank, expected) in harborSoundsByRank {
            try audio.update(mix: SoundMix(), rank: rank, world: .shellHarbor)
            XCTAssertEqual(audio.playingSounds, expected)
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
