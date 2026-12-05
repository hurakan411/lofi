import XCTest
import ImageIO
@testable import Lofi

final class ShellHarborTests: XCTestCase {
    @MainActor func testFishSplashPlaysOnlyAtLandingsForTheDisplayedRank() throws {
        let audio = SoundscapePlayer()
        defer { audio.stopAll() }
        func isSplashPlaying() -> Bool { audio.playingSounds.contains(.harborSplash) }

        try audio.update(mix: SoundMix(), rank: 2, world: .shellHarbor)
        for landing in [4.64, 5.24, 11.44] {
            audio.updateHarborTime(nil)
            audio.updateHarborTime(landing - 0.04)
            XCTAssertFalse(isSplashPlaying())
            audio.updateHarborTime(landing)
            XCTAssertTrue(isSplashPlaying())
        }
        audio.updateHarborTime(nil)
        audio.updateHarborTime(8.28)
        audio.updateHarborTime(8.32)
        XCTAssertFalse(isSplashPlaying())

        for rank in 3...5 {
            try audio.update(mix: SoundMix(), rank: rank, world: .shellHarbor)
            XCTAssertFalse(isSplashPlaying())
            audio.updateHarborTime(8.28)
            audio.updateHarborTime(8.36) // A skipped GIF frame still crosses the landing.
            XCTAssertTrue(isSplashPlaying())
        }
        audio.updateHarborTime(nil)
        audio.updateHarborTime(8.36) // Resuming after a landing does not replay it.
        XCTAssertFalse(isSplashPlaying())
        audio.updateHarborTime(0)
        audio.updateHarborTime(4.60)
        XCTAssertFalse(isSplashPlaying())
        audio.updateHarborTime(4.64)
        XCTAssertTrue(isSplashPlaying())

        var muted = SoundMix()
        muted.enabled[SoundKind.harborSplash.rawValue] = false
        try audio.update(mix: muted, rank: 5, world: .shellHarbor)
        audio.updateHarborTime(5.20)
        audio.updateHarborTime(5.24)
        XCTAssertFalse(isSplashPlaying())
    }

    func testApprovedAnimationsKeepTheirDimensionsDurationAndLoop() throws {
        let bundle = Bundle(for: FocusStore.self)
        for (rank, seconds) in [(1, 12), (2, 16), (3, 16), (4, 16), (5, 24)] {
            let url = try XCTUnwrap(bundle.url(forResource: FocusWorld.shellHarbor.resource(for: rank), withExtension: "gif"))
            let source = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary))
            XCTAssertEqual(CGImageSourceGetCount(source), seconds * 25)
            let metadata = try XCTUnwrap(CGImageSourceCopyProperties(source, nil) as? [CFString: Any])
            let gif = try XCTUnwrap(metadata[kCGImagePropertyGIFDictionary] as? [CFString: Any])
            XCTAssertEqual(gif[kCGImagePropertyGIFLoopCount] as? Int, 0)
            var duration = 0.0
            for index in 0..<CGImageSourceGetCount(source) {
                let properties = try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any])
                XCTAssertEqual(properties[kCGImagePropertyPixelWidth] as? Int, 642)
                XCTAssertEqual(properties[kCGImagePropertyPixelHeight] as? Int, 882)
                let frame = try XCTUnwrap(properties[kCGImagePropertyGIFDictionary] as? [CFString: Any])
                duration += try XCTUnwrap((frame[kCGImagePropertyGIFUnclampedDelayTime] ?? frame[kCGImagePropertyGIFDelayTime]) as? Double)
            }
            XCTAssertEqual(duration, Double(seconds), accuracy: 0.001)
            XCTAssertNotNil(CGImageSourceCreateImageAtIndex(source, CGImageSourceGetCount(source) - 1, nil))
        }
    }

    @MainActor func testGrowthPersistenceAndStorylessResults() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathComponent("state.json")
        let store = FocusStore(persistenceURL: url, startTimer: false, debugUnlockAllRanks: true)
        store.setConfirmation(.everySession)
        XCTAssertTrue(store.useWorld(.shellHarbor))
        let start = Date(timeIntervalSince1970: 1000)
        for rank in 2...5 {
            let schedule = WorldGrowthSchedule.laterWorld
            let duration = schedule.threshold(for: rank) - schedule.threshold(for: rank - 1)
            store.start(at: start)
            XCTAssertFalse(store.useWorld(.rooftop))
            store.requestFinish(at: start.addingTimeInterval(duration))
            store.commit(deducting: 0, at: start.addingTimeInterval(duration))
            XCTAssertEqual(store.rank, rank)
            XCTAssertEqual(store.result?.world, .shellHarbor)
            XCTAssertNil(store.result?.world.story)
        }
        XCTAssertNil(store.collectionEntries.first { $0.world == .shellHarbor }?.story)
        XCTAssertEqual(store.data.rank(for: .rooftop), 1)
        XCTAssertEqual(store.data.rank(for: .shrine), 1)
        store.showRank(2)
        let restored = FocusStore(persistenceURL: url, startTimer: false)
        XCTAssertEqual(restored.activeWorld, .shellHarbor)
        XCTAssertEqual(restored.rank, 5)
        XCTAssertEqual(restored.displayedRank, 2)
        XCTAssertEqual(restored.data.records.count, 4)
    }
}
