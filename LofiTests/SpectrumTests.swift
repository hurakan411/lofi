import XCTest
@testable import Lofi

final class SpectrumTests: XCTestCase {
    private func tone(_ frequency: Double, rate: Double = 24_000) -> SpectrumAudioSource {
        SpectrumAudioSource(samples: (0..<Int(rate / 5)).map {
            Float(sin(2 * Double.pi * frequency * Double($0) / rate)) * 0.2
        }, sampleRate: rate)
    }

    func testSpectrumAnalyzesTheCombinedWaveformAndAppliesEachVolume() throws {
        let first = tone(187.5), second = tone(1_500)
        let mixed = try XCTUnwrap(MusicSpectrum()).bands(inputs: [
            .init(source: first, time: 0, volume: 0.3),
            .init(source: second, time: 0, volume: 0.7)
        ])
        let combined = SpectrumAudioSource(samples: zip(first.samples, second.samples).map { $0 * 0.3 + $1 * 0.7 }, sampleRate: 24_000)
        let expected = try XCTUnwrap(MusicSpectrum()).bands(inputs: [.init(source: combined, time: 0, volume: 1)])
        for (actual, reference) in zip(mixed, expected) { XCTAssertEqual(actual, reference, accuracy: 0.00001) }
        let quiet = try XCTUnwrap(MusicSpectrum()).bands(inputs: [.init(source: first, time: 0, volume: 0.03)])
        let loud = try XCTUnwrap(MusicSpectrum()).bands(inputs: [.init(source: first, time: 0, volume: 0.8)])
        XCTAssertGreaterThan(loud.reduce(0,+), quiet.reduce(0,+))
        let analyzer = try XCTUnwrap(MusicSpectrum())
        XCTAssertEqual(analyzer.bands(inputs: [.init(source: first, time: 0, volume: 0)]), [Float](repeating: 0, count: 48))
        _ = analyzer.bands(inputs: [.init(source: first, time: 0, volume: 1)])
        XCTAssertEqual(analyzer.bands(inputs: []), [Float](repeating: 0, count: 48))
    }

    func testOneShotDoesNotWrapAfterItsEndAndDifferentSampleRatesWork() throws {
        let source = tone(1_500, rate: 48_000)
        let stopped = try XCTUnwrap(MusicSpectrum()).bands(inputs: [.init(source: source, time: 1, volume: 1, loops: false)])
        XCTAssertTrue(stopped.allSatisfy { $0 == 0 })
        let looping = try XCTUnwrap(MusicSpectrum()).bands(inputs: [.init(source: source, time: 1, volume: 1)])
        XCTAssertTrue(looping.contains { $0 > 0 })
        XCTAssertTrue(looping.allSatisfy { $0.isFinite && (0...1).contains($0) })
    }

    func testAllAppSoundAssetsCanParticipateInTheSpectrum() throws {
        let bundle = Bundle(for: FocusStore.self)
        let sounds = try SoundKind.allCases.map { try XCTUnwrap($0.resourceURL(in: bundle), $0.rawValue) }
        let chime = try XCTUnwrap(bundle.url(forResource: "timer-chime", withExtension: "wav"))
        for url in sounds + [chime] {
            let source = try XCTUnwrap(SpectrumAudioSource(url: url), url.lastPathComponent)
            XCTAssertFalse(source.samples.isEmpty, url.lastPathComponent)
            XCTAssertGreaterThan(source.sampleRate, 0, url.lastPathComponent)
        }
    }

    @MainActor func testRooftopSoundEffectsUnlockInRankOrder() throws {
        let sequence: [SoundKind] = [.rooftopLantern, .pages, .rooftopLeaves, .rooftopCar, .rooftopTrain]
        let audio = SoundscapePlayer()
        defer { audio.stopAll() }
        var mix = SoundMix()
        mix.enabled[SoundKind.music.rawValue] = false

        XCTAssertEqual(FocusWorld.rooftop.sounds, [.music] + sequence)
        for rank in 1...5 {
            try audio.update(mix: mix, rank: rank, world: .rooftop)
            let unlocked = Set(sequence.prefix(rank)).subtracting([.rooftopTrain])
            XCTAssertEqual(audio.playingSounds, unlocked)
            if rank >= 2 {
                audio.updateRooftopTime(3.4)
                XCTAssertFalse(audio.playingSounds.contains(.pages))
                audio.updateRooftopTime(6.2)
                XCTAssertTrue(audio.playingSounds.contains(.pages))
            }
        }
        audio.updateRooftopTime(29.9)
        XCTAssertFalse(audio.playingSounds.contains(.rooftopTrain))
        audio.updateRooftopTime(0.5)
        XCTAssertTrue(audio.playingSounds.contains(.rooftopTrain))
        audio.updateRooftopTime(7.4)
        XCTAssertTrue(audio.playingSounds.contains(.rooftopTrain))
        audio.updateRooftopTime(8.4)
        XCTAssertFalse(audio.playingSounds.contains(.rooftopTrain))
        audio.updateRooftopTime(30.5)
        XCTAssertTrue(audio.playingSounds.contains(.rooftopTrain))
        audio.updateRooftopTime(nil)
        XCTAssertFalse(audio.playingSounds.contains(.rooftopTrain))
        try audio.update(mix: mix, rank: 1, world: .rooftop)
        XCTAssertEqual(audio.playingSounds, [.rooftopLantern])
    }

    @MainActor func testCollectionListIsSilentBeforeAndAfterDetail() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = FocusStore(persistenceURL: url, startTimer: false)
        defer { store.audio.stopAll() }

        store.syncAudio()
        XCTAssertTrue(store.audio.playingSounds.contains(.rooftopLantern))
        store.setCollectionListVisible(true)
        store.syncAudio()
        XCTAssertTrue(store.audio.playingSounds.isEmpty)

        store.previewCollectionAudio(rank: 1, world: .shrine)
        XCTAssertTrue(store.audio.playingSounds.contains(.water))
        XCTAssertFalse(store.audio.playingSounds.contains(.rooftopLantern))
        store.endCollectionAudioPreview()
        store.syncAudio()
        XCTAssertTrue(store.audio.playingSounds.isEmpty)

        store.setCollectionListVisible(false)
        XCTAssertTrue(store.audio.playingSounds.contains(.rooftopLantern))
    }

    @MainActor func testAmbienceAndChimeMoveSpectrumWithMusicOffAndSilenceClearsIt() async throws {
        let audio = SoundscapePlayer()
        var silent = SoundMix()
        for kind in SoundKind.allCases { silent.enabled[kind.rawValue] = false }
        defer { audio.setSpectrumActive(false); try? audio.update(mix: silent, rank: 3) }
        audio.setSpectrumActive(true)
        var ambience = silent
        ambience.enabled[SoundKind.rooftopLeaves.rawValue] = true
        ambience.volumes[SoundKind.rooftopLeaves.rawValue] = 0.5
        try audio.update(mix: ambience, rank: 3)
        try await Task.sleep(for: .milliseconds(450))
        audio.refreshSpectrum()
        XCTAssertFalse(audio.isMusicPlaying)
        XCTAssertTrue(audio.isAudioPlaying)
        XCTAssertEqual(audio.playbackTitle, "環境音")
        XCTAssertTrue(audio.spectrum.contains { $0 > 0 })
        try audio.update(mix: silent, rank: 3)
        XCTAssertFalse(audio.isAudioPlaying)
        XCTAssertTrue(audio.spectrum.allSatisfy { $0 == 0 })
        audio.playChime()
        audio.refreshSpectrum()
        XCTAssertFalse(audio.isMusicPlaying)
        XCTAssertTrue(audio.isAudioPlaying)
        XCTAssertEqual(audio.playbackTitle, "お知らせ")
        XCTAssertTrue(audio.spectrum.contains { $0 > 0 })
        try await Task.sleep(for: .milliseconds(1_350))
        audio.refreshSpectrum()
        XCTAssertFalse(audio.isAudioPlaying)
        XCTAssertTrue(audio.spectrum.allSatisfy { $0 == 0 })
    }
}
