import XCTest
import SwiftUI
@testable import Lofi

final class NowPlayingHitAreaTests: XCTestCase {
    func testOnlySpectrumInteriorOpensMixer() {
        let path = NowPlayingHitArea(isPlaying: true).path(in: CGRect(x: 0, y: 0, width: 190, height: 272))
        for point in [CGPoint(x: 185, y: 136), CGPoint(x: 105, y: 136), CGPoint(x: 165, y: 76), CGPoint(x: 165, y: 196)] {
            XCTAssertTrue(path.contains(point), "Interior should be tappable: \(point)")
        }
        for point in [CGPoint(x: 103, y: 136), CGPoint(x: 60, y: 136), CGPoint(x: 185, y: 40), CGPoint(x: 185, y: 230), CGPoint(x: 195, y: 136)] {
            XCTAssertFalse(path.contains(point), "Decorative bars and margins should not open the mixer: \(point)")
        }
    }

    func testMutedButtonRetainsItsVisibleRoundedBounds() {
        let path = NowPlayingHitArea(isPlaying: false).path(in: CGRect(x: 0, y: 0, width: 160, height: 62))
        XCTAssertTrue(path.contains(CGPoint(x: 80, y: 31)))
        XCTAssertTrue(path.contains(CGPoint(x: 8, y: 31)))
        XCTAssertFalse(path.contains(CGPoint(x: -1, y: 31)))
        XCTAssertFalse(path.contains(CGPoint(x: 80, y: 63)))
        XCTAssertFalse(path.contains(CGPoint(x: 0, y: 0)))
    }
}
