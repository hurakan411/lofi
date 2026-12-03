import XCTest
import ImageIO
import AVFoundation
@testable import Lofi

final class FestivalTests: XCTestCase {
    func testApprovedAssetsPreserveSizesTimingAndLoop() throws {
        let bundle = Bundle(for: FocusStore.self)
        let cases = [(1,512,768,400,16.0),(2,640,960,400,16.0),
                     (3,640,960,400,16.0),(4,640,960,400,16.0),(5,640,960,800,32.0)]
        for (rank, width, height, count, duration) in cases {
            let url = try XCTUnwrap(bundle.url(forResource: FocusWorld.festival.resource(for: rank), withExtension: "gif"))
            let source = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary))
            XCTAssertEqual(CGImageSourceGetCount(source), count)
            let properties = try XCTUnwrap(CGImageSourceCopyProperties(source, nil) as? [CFString: Any])
            XCTAssertEqual((properties[kCGImagePropertyGIFDictionary] as? [CFString: Any])?[kCGImagePropertyGIFLoopCount] as? Int, 0)
            var seconds = 0.0
            for index in 0..<count {
                let props = try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any])
                XCTAssertEqual(props[kCGImagePropertyPixelWidth] as? Int, width)
                XCTAssertEqual(props[kCGImagePropertyPixelHeight] as? Int, height)
                let gif = try XCTUnwrap(props[kCGImagePropertyGIFDictionary] as? [CFString: Any])
                seconds += try XCTUnwrap((gif[kCGImagePropertyGIFUnclampedDelayTime] ?? gif[kCGImagePropertyGIFDelayTime]) as? Double)
            }
            XCTAssertEqual(seconds, duration, accuracy: 0.001)
            XCTAssertEqual(FocusWorld.festival.artworkSize(for: rank), CGSize(width: width, height: height))
            XCTAssertNotNil(CGImageSourceCreateImageAtIndex(source, count-1, nil))
        }
    }

    @MainActor func testIndependentGrowthAudioGatingAndPersistence() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathComponent("state.json")
        let store = FocusStore(persistenceURL: url, startTimer: false, debugUnlockAllRanks: true)
        XCTAssertTrue(store.useWorld(.festival))
        store.setConfirmation(.everySession)
        let start = Date(timeIntervalSince1970: 1000)
        let sequence: [SoundKind] = [.distantFestival, .festivalDrum, .festivalFlute, .festivalKettle, .festivalCrowd]
        for rank in 1...5 {
            for (index, sound) in sequence.enumerated() {
                XCTAssertEqual(store.isSoundUnlocked(sound), index < rank)
            }
            guard rank < 5 else { break }
            let schedule = WorldGrowthSchedule.laterWorld
            let duration = schedule.threshold(for: rank + 1) - schedule.threshold(for: rank)
            store.start(at: start)
            XCTAssertFalse(store.useWorld(.shellHarbor))
            store.requestFinish(at: start.addingTimeInterval(duration))
            store.commit(deducting: 0, at: start.addingTimeInterval(duration))
            XCTAssertEqual(store.result?.world, .festival)
            XCTAssertNil(store.result?.world.story)
        }
        XCTAssertNil(store.collectionEntries.first { $0.world == .festival }?.story)
        for world in [FocusWorld.rooftop, .shrine, .shellHarbor, .emberWorkshop] {
            XCTAssertEqual(store.data.rank(for: world), 1)
        }
        store.setVolume(0.27, for: .festivalCrowd)
        store.showRank(3)
        let restored = FocusStore(persistenceURL: url, startTimer: false)
        XCTAssertEqual(restored.activeWorld, .festival)
        XCTAssertEqual(restored.rank, 5)
        XCTAssertEqual(restored.displayedRank, 3)
        restored.showRank(5)
        XCTAssertEqual(restored.soundVolume(.festivalCrowd), 0.27)
        XCTAssertEqual(restored.data.records.count, 4)
    }

    @MainActor func testFestivalAudioResourcesPlaybackAndRankGating() throws {
        let bundle = Bundle(for: FocusStore.self)
        for sound in FocusWorld.festival.sounds {
            let url = try XCTUnwrap(bundle.url(forResource: sound.rawValue, withExtension: "wav"))
            let player = try AVAudioPlayer(contentsOf: url)
            XCTAssertGreaterThan(player.duration, 4)
        }
        let audio = SoundscapePlayer()
        for rank in 1...5 {
            XCTAssertNoThrow(try audio.update(mix: SoundMix(), rank: rank, world: .festival))
            let expected = Set(FocusWorld.festival.sounds.filter { rank >= FocusWorld.festival.unlockRank(for: $0) })
            XCTAssertEqual(audio.playingSounds, expected)
        }
        try audio.update(mix: SoundMix(), rank: 1, world: .rooftop)
        XCTAssertFalse(audio.playingSounds.contains(.festivalFlute))
        XCTAssertFalse(audio.playingSounds.contains(.festivalKettle))
        var silent = SoundMix()
        for sound in SoundKind.allCases { silent.enabled[sound.rawValue] = false }
        try audio.update(mix: silent, rank: 5, world: .festival)
        XCTAssertFalse(audio.isAudioPlaying)
    }
}
