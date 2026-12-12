import AVFoundation
import Combine

@MainActor
final class SoundscapePlayer: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published private(set) var trackTitle = FocusWorld.rooftop.musicTitle
    @Published private(set) var spectrum = [Float](repeating: 0, count: MusicSpectrum.bandCount)
    @Published private(set) var isMusicPlaying = false
    @Published private(set) var isAudioPlaying = false
    private let analyzer = MusicSpectrum()
    private var sources: [SoundKind: SpectrumAudioSource] = [:]
    private var spectrumTimer: Timer?
    private var spectrumActive = false
    private var players: [SoundKind: AVAudioPlayer] = [:]
    private var chime: AVAudioPlayer?
    private var chimeSource: SpectrumAudioSource?
    private var configured = false
    private var playbackAllowed = true
    private var rooftopRank: Int?
    private var rooftopTime: TimeInterval?
    private var keyboardVolume: Float = 0
    private var trainVolume: Float = 0
    private var harborRank: Int?
    private var harborTime: TimeInterval?
    private var interruptions: NSObjectProtocol?

    var playbackTitle: String {
        if isMusicPlaying, let trackTitle { return trackTitle }
        return players.values.contains { $0.isPlaying && $0.volume > 0 } ? L10n.text("環境音") : L10n.text("お知らせ")
    }

    override init() {
        super.init()
        interruptions = NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification,
            object: nil, queue: .main) { [weak self] notification in
            let type = (notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt).flatMap(AVAudioSession.InterruptionType.init(rawValue:))
            let options = AVAudioSession.InterruptionOptions(rawValue: notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0)
            Task { @MainActor in
                if type == .ended, options.contains(.shouldResume), self?.playbackAllowed == true {
                    try? AVAudioSession.sharedInstance().setActive(true)
                    self?.players.filter { $0.key != .harborSplash && $0.value.volume > 0 }
                        .forEach { $0.value.play() }
                }
                self?.refreshSpectrum()
            }
        }
    }
    deinit {
        spectrumTimer?.invalidate()
        if let interruptions { NotificationCenter.default.removeObserver(interruptions) }
    }

    private func configureIfNeeded() throws {
        guard !configured else { return }
        try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try AVAudioSession.sharedInstance().setActive(true)
        configured = true
    }

    func update(mix: SoundMix, rank: Int, world: FocusWorld = .rooftop) throws {
        guard playbackAllowed else { return }
        try configureIfNeeded()
        if trackTitle != world.musicTitle { trackTitle = world.musicTitle }
        let nextRooftopRank = world == .rooftop ? rank : nil
        if rooftopRank != nextRooftopRank {
            rooftopTime = nil
            players[.rooftopTrain]?.stop()
        }
        rooftopRank = nextRooftopRank
        let nextHarborRank = world == .shellHarbor ? rank : nil
        if harborRank != nextHarborRank { updateHarborTime(nil) }
        harborRank = nextHarborRank
        let sounds = world.sounds
        for sound in SoundKind.allCases {
            let volume = Float(mix.volumes[sound.rawValue] ?? sound.fallbackVolume)
            let shouldPlay = sounds.contains(sound) && rank >= world.unlockRank(for: sound)
                && (mix.enabled[sound.rawValue] ?? true) && (sound != .music || volume > 0)
            if shouldPlay {
                guard let url = sound.resourceURL(for: world) else {
                    throw CocoaError(.fileNoSuchFile)
                }
                if players[sound]?.url != url {
                    players[sound]?.stop()
                    let player = try AVAudioPlayer(contentsOf: url)
                    player.numberOfLoops = sound == .rooftopTrain || sound == .harborSplash ? 0 : -1
                    if sound == .harborSplash { player.delegate = self }
                    player.volume = 0
                    player.prepareToPlay()
                    players[sound] = player
                    sources[sound] = SpectrumAudioSource(url: url)
                }
                let player = players[sound]!
                if world == .rooftop && sound == .pages { keyboardVolume = volume; continue }
                if sound == .rooftopTrain { trainVolume = volume; continue }
                if sound == .harborSplash { player.volume = volume; continue }
                if !player.isPlaying {
                    player.volume = 0
                    player.play()
                }
                player.setVolume(volume, fadeDuration: 0.35)
            } else {
                if sound == .pages { keyboardVolume = 0 }
                if sound == .rooftopTrain { trainVolume = 0 }
                players[sound]?.stop()
                players[sound]?.volume = 0
            }
        }
        applyRooftopTiming()
        updateSpectrumPlayback()
    }

    func updateRooftopTime(_ time: TimeInterval?) {
        guard playbackAllowed, rooftopRank != nil else { return }
        rooftopTime = time
        applyRooftopTiming()
    }

    func updateHarborTime(_ time: TimeInterval?) {
        let previous = harborTime
        harborTime = time
        guard let time else {
            players[.harborSplash]?.stop()
            refreshSpectrum()
            return
        }
        guard playbackAllowed, let rank = harborRank, rank >= 2,
              let previous, time > previous, time - previous <= 0.25,
              let splash = players[.harborSplash], splash.volume > 0 else { return }
        // First visible GIF frames after each fish completes its 1.12 s jump at 25 fps.
        let landings = rank == 2 ? [4.64, 5.24, 11.44] : [4.64, 5.24, 8.32, 11.44]
        guard landings.contains(where: { previous < $0 && $0 <= time }) else { return }
        splash.currentTime = 0
        splash.play()
        updateSpectrumPlayback()
    }

    private func applyRooftopTiming() {
        let milliseconds = rooftopTime.map { Int(($0 * 1_000).rounded()) }
        if rooftopRank != nil, let keyboard = players[.pages] {
            // Ranks 2–5 share the same twenty-second foreground animation.
            let stretch = milliseconds.map { (3_400..<6_200).contains($0 % 20_000) } ?? false
            if keyboardVolume > 0, !stretch {
                if keyboard.volume != keyboardVolume { keyboard.volume = keyboardVolume }
                if !keyboard.isPlaying { keyboard.play() }
            } else {
                if keyboard.isPlaying { keyboard.pause() }
                keyboard.volume = 0
            }
        }
        guard let train = players[.rooftopTrain] else { return }
        // The train is visible from 0.95 to 6.4 seconds. Its sound starts offscreen
        // and fades out for two seconds after the last car disappears.
        let audiblePass = 0..<8_400
        guard rooftopRank == 5, trainVolume > 0,
              let phase = milliseconds.map({ $0 % 30_000 }), audiblePass.contains(phase) else {
            if train.isPlaying { train.stop() }
            train.volume = 0
            return
        }
        let elapsed = Double(phase - audiblePass.lowerBound) / 1_000
        let duration = Double(audiblePass.count) / 1_000
        let fade = max(0, min(1, elapsed / 1.8, (duration - elapsed) / 2.0))
        train.volume = trainVolume * Float(0.5 - 0.5 * cos(.pi * fade))
        if !train.isPlaying {
            // Use the center of the pass-by recording to match the shorter animation.
            train.currentTime = max(0, (train.duration - duration) / 2) + elapsed
            train.play()
        }
    }

    func setPlaybackAllowed(_ allowed: Bool) {
        guard playbackAllowed != allowed else { return }
        playbackAllowed = allowed
        if !allowed { stopAll() }
    }

    /// End the previous screen's playback before another screen takes ownership.
    func stopAll() {
        chime?.stop()
        stopSceneSounds()
    }

    func stopSceneSounds() {
        rooftopRank = nil
        rooftopTime = nil
        harborRank = nil
        harborTime = nil
        for player in players.values {
            player.stop()
            player.volume = 0
        }
        players.removeAll()
        sources.removeAll()
        refreshSpectrum()
    }

    var playingSounds: Set<SoundKind> {
        Set(players.compactMap { $0.value.isPlaying ? $0.key : nil })
    }

    /// The same mixer owns short effects so they participate in the spectrum too.
    func playChime() {
        guard playbackAllowed else { return }
        do {
            try configureIfNeeded()
            if chime == nil {
                guard let url = Bundle.main.url(forResource: "timer-chime", withExtension: "wav") else { return }
                chime = try AVAudioPlayer(contentsOf: url)
                chime?.delegate = self
                chimeSource = SpectrumAudioSource(url: url)
            }
            chime?.currentTime = 0
            chime?.volume = 0.45
            chime?.play()
            updateSpectrumPlayback()
        } catch { return }
    }

    private func updateSpectrumPlayback() {
        refreshSpectrum()
        guard spectrumActive, spectrumTimer == nil else { return }
        let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refreshSpectrum() }
        }
        RunLoop.main.add(timer, forMode: .common)
        spectrumTimer = timer
    }

    func refreshSpectrum() {
        var inputs = [MusicSpectrum.Input]()
        let musicPlaying = players[.music]?.isPlaying == true && (players[.music]?.volume ?? 0) > 0
        var anyPlaying = false
        for (sound, player) in players where player.isPlaying && player.volume > 0 {
            anyPlaying = true
            if spectrumActive, (!musicPlaying || sound == .music), let source = sources[sound] {
                inputs.append(.init(source: source, time: player.currentTime, volume: player.volume,
                                    loops: sound != .rooftopTrain))
            }
        }
        if let chime, chime.isPlaying, chime.volume > 0 {
            anyPlaying = true
            if spectrumActive, !musicPlaying, let source = chimeSource {
                inputs.append(.init(source: source, time: chime.currentTime, volume: chime.volume, loops: false))
            }
        }
        if isMusicPlaying != musicPlaying { isMusicPlaying = musicPlaying }
        if isAudioPlaying != anyPlaying { isAudioPlaying = anyPlaying }
        if spectrumActive {
            spectrum = analyzer?.bands(inputs: inputs) ?? [Float](repeating: 0, count: MusicSpectrum.bandCount)
        } else if !anyPlaying && spectrum.contains(where: { $0 > 0 }) {
            spectrum = [Float](repeating: 0, count: MusicSpectrum.bandCount)
        }
    }

    func setSpectrumActive(_ active: Bool) {
        spectrumActive = active
        if active {
            updateSpectrumPlayback()
        } else {
            spectrumTimer?.invalidate()
            spectrumTimer = nil
        }
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor [weak self] in self?.refreshSpectrum() }
    }
}

@MainActor
enum OnboardingSoundPreview {
    static func play() async {
        let clips: [(sound: SoundKind, world: FocusWorld, volume: Float)] = [
            (.pages, .rooftop, 0.38),
            (.rooftopCar, .rooftop, 0.30),
            (.water, .shellHarbor, 0.40),
            (.embers, .emberWorkshop, 0.35),
            (.birds, .shrine, 0.38)
        ]
        let players = clips.compactMap { clip -> (player: AVAudioPlayer, volume: Float)? in
            guard let url = clip.sound.resourceURL(for: clip.world),
                  let player = try? AVAudioPlayer(contentsOf: url) else { return nil }
            return (player, clip.volume)
        }
        guard players.count >= 2, !Task.isCancelled else { return }

        let crossfade: TimeInterval = 0.75
        let interval: TimeInterval = 3
        let session = AVAudioSession.sharedInstance()
        defer { players.forEach { $0.player.stop() } }

        do {
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)

            func startClip(at index: Int) {
                let clip = players[index]
                clip.player.currentTime = 0
                clip.player.volume = 0
                clip.player.play()
                clip.player.setVolume(clip.volume, fadeDuration: crossfade)
            }

            var current = 0
            startClip(at: current)
            try await Task.sleep(for: .seconds(interval))
            while true {
                try Task.checkCancellation()
                let outgoing = players[current].player
                let next = (current + 1) % players.count
                outgoing.setVolume(0, fadeDuration: crossfade)
                startClip(at: next)
                current = next

                try await Task.sleep(for: .seconds(crossfade))
                outgoing.stop()
                try await Task.sleep(for: .seconds(interval - crossfade))
            }
        } catch {
            // A preview should never block onboarding if playback is unavailable.
        }
    }
}
