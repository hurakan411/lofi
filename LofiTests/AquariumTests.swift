import XCTest
import ImageIO
import AVFoundation
@testable import Lofi

final class AquariumTests: XCTestCase {
    func testApprovedMasterAndAllRevealStagesAreBundled() throws {
        let bundle = Bundle(for: FocusStore.self)
        for rank in 1...5 {
            let url = try XCTUnwrap(bundle.url(forResource: FocusWorld.aquarium.resource(for: rank), withExtension: "gif"))
            let source = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary))
            XCTAssertEqual(CGImageSourceGetCount(source), 800)
            let properties = try XCTUnwrap(CGImageSourceCopyProperties(source, nil) as? [CFString: Any])
            XCTAssertEqual((properties[kCGImagePropertyGIFDictionary] as? [CFString: Any])?[kCGImagePropertyGIFLoopCount] as? Int, 0)
            var duration = 0.0
            for frame in 0..<800 {
                let properties = try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(source, frame, nil) as? [CFString: Any])
                let gif = try XCTUnwrap(properties[kCGImagePropertyGIFDictionary] as? [CFString: Any])
                duration += try XCTUnwrap((gif[kCGImagePropertyGIFUnclampedDelayTime] ?? gif[kCGImagePropertyGIFDelayTime]) as? Double)
            }
            XCTAssertEqual(duration, 40, accuracy: 0.001)
            for index in [0, 79, 215, 599, 799] {
                let frame = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, index, nil))
                XCTAssertEqual(frame.width, 576)
                XCTAssertEqual(frame.height, 1120)
            }
            XCTAssertEqual(FocusWorld.aquarium.artworkSize(for: rank), CGSize(width: 576, height: 1120))
        }
    }

    @MainActor func testIndependentGrowthPreviewAudioAndPersistence() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathComponent("state.json")
        let store = FocusStore(persistenceURL: url, startTimer: false, debugUnlockAllRanks: true)
        XCTAssertTrue(store.useWorld(.aquarium))
        store.setConfirmation(.everySession)
        let sounds: [SoundKind] = [.aquariumWriting, .aquariumPump, .aquariumSmallTank, .aquariumBubbles, .aquariumDeep]
        let start = Date(timeIntervalSince1970: 1000)
        for rank in 1...5 {
            XCTAssertEqual(store.rank, rank)
            for (index, sound) in sounds.enumerated() { XCTAssertEqual(store.isSoundUnlocked(sound), index < rank) }
            if rank < 5 {
                let duration = WorldGrowthSchedule.laterWorld.threshold(for: rank + 1) - WorldGrowthSchedule.laterWorld.threshold(for: rank)
                store.start(at: start)
                XCTAssertFalse(store.useWorld(.rooftop))
                store.requestFinish(at: start.addingTimeInterval(duration))
                store.commit(deducting: 0, at: start.addingTimeInterval(duration))
                XCTAssertEqual(store.result?.world, .aquarium)
                XCTAssertNotNil(store.result?.world.story?.chapter(at: rank + 1, unlockedRank: store.rank))
            }
        }
        for world in FocusWorld.allCases where world != .aquarium { XCTAssertEqual(store.data.progress(for: world).growthSeconds, 0) }
        store.previewCollectionAudio(rank: 2, world: .aquarium)
        XCTAssertTrue(store.isSoundUnlocked(.aquariumPump))
        XCTAssertFalse(store.isSoundUnlocked(.aquariumSmallTank))
        XCTAssertFalse(store.isSoundUnlocked(.aquariumBubbles))
        store.endCollectionAudioPreview()
        store.setVolume(0.23, for: .aquariumDeep)
        store.showRank(4)
        let restored = FocusStore(persistenceURL: url, startTimer: false)
        XCTAssertEqual(restored.activeWorld, .aquarium)
        XCTAssertEqual(restored.rank, 5)
        XCTAssertEqual(restored.displayedRank, 4)
        restored.showRank(5)
        XCTAssertEqual(restored.soundVolume(.aquariumDeep), 0.23)
        XCTAssertEqual(restored.data.records.count, 4)
    }

    func testStoryTitlesAndTextUnlockWithTheirOwnRank() throws {
        let story = try XCTUnwrap(FocusWorld.aquarium.story)
        XCTAssertEqual(story.world, .aquarium)
        XCTAssertEqual(story.title, "夜勤のもうひとり")
        let titles = ["終わるまで、そこにいるの？", "ポンプの返事", "小さな見落とし", "空いたままの欄", "担当者、二名"]
        for unlocked in 1...5 {
            for rank in 1...5 {
                let chapter = story.chapter(at: rank, unlockedRank: unlocked)
                if rank <= unlocked {
                    XCTAssertEqual(chapter?.title, titles[rank - 1])
                    XCTAssertFalse(chapter?.text.isEmpty ?? true)
                } else { XCTAssertNil(chapter) }
            }
        }
        XCTAssertNil(story.chapter(at: 0, unlockedRank: 5))
        XCTAssertNil(story.chapter(at: 6, unlockedRank: 5))
        XCTAssertNil(story.chapter(at: 1, unlockedRank: 0))
        XCTAssertTrue(story.chapter(at: 5, unlockedRank: 5)?.text.contains("もう一名、明日も出勤の予定。") == true)
        let entry = CollectionEntry(id: FocusWorld.aquarium.id, title: FocusWorld.aquarium.title, rank: 1, artwork: .aquarium)
        XCTAssertEqual(entry.story, story)
    }

    func testEachAmbientLayerHasItsOwnPlayableLoop() throws {
        let bundle = Bundle(for: FocusStore.self)
        for sound in FocusWorld.aquarium.sounds {
            let url = try XCTUnwrap(bundle.url(forResource: sound.rawValue, withExtension: "wav"))
            let player = try AVAudioPlayer(contentsOf: url)
            XCTAssertGreaterThan(player.duration, 4)
        }
    }
}
