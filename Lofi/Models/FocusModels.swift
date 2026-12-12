import Foundation
import CoreGraphics

enum AppLanguage: String, Identifiable {
    case system
    case japanese = "ja"
    case english = "en"

    static let preferenceKey = "lofi.language"
    static let selectable: [AppLanguage] = [.japanese, .english]
    var id: String { rawValue }

    var resolved: AppLanguage {
        guard self == .system else { return self }
        let primary = Locale.preferredLanguages.first ?? "en"
        let code = Locale(identifier: primary).language.languageCode?.identifier
        return code == "ja" ? .japanese : .english
    }

    var displayName: String {
        switch self {
        case .system: resolved.displayName
        case .japanese: "日本語"
        case .english: "English"
        }
    }
}

enum L10n {
    private static let englishBundle = Bundle.main.url(forResource: "en", withExtension: "lproj")
        .flatMap { Bundle(url: $0) }

    static var language: AppLanguage {
        let stored = UserDefaults.standard.string(forKey: AppLanguage.preferenceKey)
        return (AppLanguage(rawValue: stored ?? "") ?? .system).resolved
    }

    static func text(_ key: String, _ arguments: Any..., fallback: String? = nil) -> String {
        let source = fallback ?? key
        let template = language == .english
            ? englishBundle?.localizedString(forKey: key, value: source, table: nil) ?? source
            : source
        return arguments.enumerated().reduce(template) { result, argument in
            result.replacingOccurrences(of: "{\(argument.offset)}", with: String(describing: argument.element))
        }
    }
}

enum ConfirmationMode: String, Codable, CaseIterable, Identifiable {
    case none, light, everySession, frequent
    var id: String { rawValue }
    var title: String {
        switch self {
        case .none: L10n.text("なし")
        case .light: L10n.text("軽め")
        case .everySession: L10n.text("毎回")
        case .frequent: L10n.text("こまめ")
        }
    }
    var detail: String {
        switch self {
        case .none: L10n.text("計測した時間を、そのまま反映します。")
        case .light: L10n.text("60分以上の作業を終えたときに確認します。")
        case .everySession: L10n.text("作業を終えるたびに、実際に作業した時間を確認します。")
        case .frequent: L10n.text("終了時と、作業中にも定期的に確認します。")
        }
    }
    func needsReview(seconds: TimeInterval) -> Bool {
        self == .everySession || self == .frequent || (self == .light && seconds >= 3_600)
    }
}

enum FocusMode: String, Codable, CaseIterable, Identifiable {
    case normal, pomodoro, countdown
    var id: String { rawValue }
    var title: String {
        switch self { case .normal: L10n.text("計測"); case .pomodoro: L10n.text("ポモドーロ"); case .countdown: L10n.text("タイマー") }
    }
    var icon: String {
        switch self { case .normal: "infinity"; case .pomodoro: "arrow.triangle.2.circlepath"; case .countdown: "hourglass" }
    }
}

struct FocusTimerSettings: Codable, Equatable {
    var focusMinutes = 25
    var shortBreakMinutes = 5
    var longBreakMinutes = 15
    var countdownMinutes = 25
    var bounded: Self {
        Self(focusMinutes: min(120, max(1, focusMinutes)),
             shortBreakMinutes: min(30, max(1, shortBreakMinutes)),
             longBreakMinutes: min(60, max(1, longBreakMinutes)),
             countdownMinutes: min(719, max(1, countdownMinutes)))
    }
}

enum TimerPeriod: String { case focus, shortBreak, longBreak, finished
    var isBreak: Bool { self == .shortBreak || self == .longBreak }
}
struct FocusTimerReading {
    let focusSeconds: TimeInterval
    let remaining: TimeInterval?
    let period: TimerPeriod
    let round: Int
}
struct FocusTimerEvent {
    let after: TimeInterval
    let title: String
    let body: String
}

/// Shared drawing/hit-test geometry for both tap and press-drag-release selection.
struct StartModeLayout {
    let width: CGFloat
    var compact = false
    var height: CGFloat { compact ? 204 : 250 }
    var origin: CGPoint { CGPoint(x: width/2, y: height-64) }
    func center(for mode: FocusMode) -> CGPoint {
        let span = min(compact ? 100.0 : 94.0, max(60, (width-104)/2))
        switch mode {
        case .normal: return CGPoint(x: origin.x-span, y: origin.y-(compact ? 58 : 74))
        case .pomodoro: return CGPoint(x: origin.x, y: origin.y-(compact ? 87 : 114))
        case .countdown: return CGPoint(x: origin.x+span, y: origin.y-(compact ? 58 : 74))
        }
    }
    func hitTest(_ point: CGPoint) -> FocusMode? {
        FocusMode.allCases.filter { mode in
            let c = center(for: mode)
            return pow((point.x-c.x)/49, 2)+pow((point.y-c.y)/46, 2) <= 1
        }.min { a,b in
            let ca=center(for:a), cb=center(for:b)
            return hypot(point.x-ca.x,point.y-ca.y) < hypot(point.x-cb.x,point.y-cb.y)
        }
    }
}

enum SessionPhase: String, Codable { case running, paused, review }

struct FocusSession: Codable, Equatable {
    var id = UUID()
    var worldID: String?
    var mode: FocusMode?
    var timerSettings: FocusTimerSettings?
    var startedAt: Date
    var resumedAt: Date?
    var accumulated: TimeInterval = 0
    var phase: SessionPhase = .running
    var nextCheckAt: TimeInterval

    init(now: Date, interval: TimeInterval) {
        startedAt = now
        resumedAt = now
        nextCheckAt = interval
    }

    var selectedMode: FocusMode { mode ?? .normal }
    var settings: FocusTimerSettings { (timerSettings ?? FocusTimerSettings()).bounded }
    func activeElapsed(at now: Date) -> TimeInterval {
        max(0, accumulated + (phase == .running ? max(0, now.timeIntervalSince(resumedAt ?? now)) : 0))
    }
    func elapsed(at now: Date) -> TimeInterval { reading(at: now).focusSeconds }
    func reading(at now: Date) -> FocusTimerReading { reading(activeSeconds: activeElapsed(at: now)) }
    private func reading(activeSeconds time: TimeInterval) -> FocusTimerReading {
        let s=settings
        switch selectedMode {
        case .normal:
            return FocusTimerReading(focusSeconds: time, remaining: nil, period: .focus, round: 1)
        case .countdown:
            let goal=Double(s.countdownMinutes)*60
            return FocusTimerReading(focusSeconds: min(time,goal), remaining: max(0,goal-time),
                                     period: time >= goal ? .finished : .focus, round: 1)
        case .pomodoro:
            let work=Double(s.focusMinutes)*60, short=Double(s.shortBreakMinutes)*60, long=Double(s.longBreakMinutes)*60
            let length=work*4+short*3+long, groups=floor(time/length)
            var rest=time-groups*length
            for round in 1...4 {
                let focus=groups*4*work+Double(round-1)*work
                if rest < work {
                    return FocusTimerReading(focusSeconds: focus+rest, remaining: work-rest, period: .focus, round: Int(groups)*4+round)
                }
                rest-=work
                let pause=round == 4 ? long:short
                if rest < pause {
                    return FocusTimerReading(focusSeconds: focus+work, remaining: pause-rest,
                                             period: round == 4 ? .longBreak:.shortBreak, round: Int(groups)*4+round)
                }
                rest-=pause
            }
            // Only reachable through floating point rounding at a group boundary.
            return FocusTimerReading(focusSeconds: (groups+1)*4*work, remaining: work, period: .focus, round: Int(groups+1)*4+1)
        }
    }
    func timerEvents(at now: Date, limit: Int = 32) -> [FocusTimerEvent] {
        guard phase == .running, selectedMode != .normal, limit > 0 else { return [] }
        let elapsed=activeElapsed(at: now)
        if selectedMode == .countdown {
            let left=Double(settings.countdownMinutes)*60-elapsed
            return left > 0 ? [FocusTimerEvent(after: left, title: L10n.text("作業時間になりました"), body: L10n.text("お疲れ様でした。作業結果を確認できます。"))]:[]
        }
        var events=[FocusTimerEvent](), cursor=elapsed
        for _ in 0..<min(32,limit) {
            let current=reading(activeSeconds: cursor)
            guard let left=current.remaining, left > 0 else { break }
            cursor+=left
            if current.period == .focus {
                let minutes=current.round%4 == 0 ? settings.longBreakMinutes:settings.shortBreakMinutes
                events.append(FocusTimerEvent(after: cursor-elapsed, title: L10n.text("休憩の時間です"), body: L10n.text("{0}分休憩しましょう。休憩時間は育成に含まれません。", minutes)))
            } else {
                events.append(FocusTimerEvent(after: cursor-elapsed, title: L10n.text("休憩が終わりました"), body: L10n.text("次の{0}分の作業をはじめましょう。", settings.focusMinutes)))
            }
        }
        return events
    }
    mutating func pause(at now: Date, forReview: Bool = false) {
        accumulated = activeElapsed(at: now)
        resumedAt = nil
        phase = forReview ? .review : .paused
    }
    mutating func resume(at now: Date) {
        guard phase != .running else { return }
        resumedAt = now
        phase = .running
    }
}

struct WorkRecord: Identifiable, Codable, Equatable {
    let id: UUID
    let startedAt: Date
    let endedAt: Date
    let measuredSeconds: TimeInterval
    let seconds: TimeInterval
    let worldID: String
    var mode: FocusMode? = nil
}

struct SoundMix: Codable, Equatable {
    var enabled: [String: Bool] = ["music": true, "pages": true, "wind": true, "rain": true, "fire": true]
    var volumes: [String: Double] = ["music": 0.32, "pages": 0.80, "wind": 0.30, "rain": 0.45, "fire": 0.40, "embers": 0.25, "bellows": 0.20, "hammer": 0.14, "grinder": 0.13, "clockwork": 0.16, "festival-distant": 0.18, "festival-taiko": 0.25, "festival-flute": 0.20, "festival-kettle": 0.30, "festival-crowd": 0.18, "aquarium-writing": 0.22, "aquarium-pump": 0.18, "aquarium-bubbles": 0.22, "aquarium-vent": 0.12, "aquarium-deep": 0.16, "rooftop-lantern": 0.30, "rooftop-leaves": 0.90, "rooftop-car": 0.30, "rooftop-train": 0.15]

    // Mixer levels captured from the reference iPhone, by world and rank.
    private static let rankedVolumeDefaults: [FocusWorld: [Int: [SoundKind: Double]]] = [
        .rooftop: [
            1: [.rooftopLantern: 0.5022875816993464],
            2: [.rooftopLantern: 0.3, .pages: 0.7031194295900178],
            3: [.rooftopLantern: 0.3, .pages: 0.7031194295900178, .rooftopLeaves: 0.7069815805109922],
            4: [.rooftopLantern: 0.2068330362448009, .pages: 0.7011883541295305, .rooftopLeaves: 0.7050505050505051, .rooftopCar: 0.20297088532382632],
            5: [.music: 0.6059421861560899, .rooftopLantern: 0.2049019607843137, .pages: 0.7031194295900178, .rooftopLeaves: 0.40959595959595957, .rooftopCar: 0.20297088532382632, .rooftopTrain: 0.050415923945335644],
        ],
        .shrine: [
            1: [.water: 0.405733808674985],
            2: [.water: 0.20876411170528794, .brush: 0.9039512774806892],
            3: [.water: 0.10641711229946509, .brush: 0.8035353535353534, .wind: 1],
            4: [.water: 0.050415923945335644, .brush: 0.8035353535353534, .wind: 1, .bell: 0.2068330362448009],
            5: [.music: 0.5026364010321228, .water: 0.05620915032679726, .brush: 0.30918003565062374, .wind: 0.30145573380867474, .bell: 0.10255496137849068, .birds: 0.6007724301841948],
        ],
        .shellHarbor: [
            1: [.water: 0.8054664289958409],
            2: [.water: 0.8054664289958409, .harborSplash: 1],
            3: [.water: 0.8073975044563279, .harborSplash: 0.7011883541295305, .birds: 0.10448603683897788],
            4: [.water: 0.8035353535353534, .harborSplash: 0.7069815805109922, .birds: 0.10834818775995245],
            5: [.water: 0.30145573380867474, .harborSplash: 0.5042186571598334, .birds: 0.10062388591800348, .harborHorn: 0.05620915032679726, .harborWaves: 0.5042186571598334],
        ],
        .emberWorkshop: [
            1: [.embers: 0.902020202020202],
            2: [.embers: 0.7031194295900178, .bellows: 0.30145573380867474],
            3: [.embers: 0.7069815805109922, .bellows: 0.30918003565062374, .hammer: 0.05234699940582285],
            4: [.embers: 0.7089126559714793, .bellows: 0.30724896019013653, .hammer: 0.05234699940582285, .grinder: 0.1566250742721329],
            5: [.embers: 0.5042186571598334, .bellows: 0.3033868092691621, .hammer: 0.05620915032679726, .grinder: 0.05427807486631006, .clockwork: 0.7050505050505051],
        ],
        .festival: [
            1: [.festivalWind: 0.8035353535353534],
            2: [.festivalWind: 0.5042186571598334, .festivalDrum: 0.25],
            3: [.festivalWind: 0.500356506238859, .festivalDrum: 0.2068330362448009, .festivalFlute: 1],
            4: [.festivalWind: 0.30145573380867474, .festivalDrum: 0.1527629233511585, .festivalFlute: 1, .festivalKettle: 0.2531788472964943],
            5: [.festivalWind: 0.2049019607843137, .festivalDrum: 0.20297088532382632, .festivalFlute: 1, .festivalKettle: 0.20876411170528794, .festivalCrowd: 0.30145573380867474],
        ],
        .aquarium: [
            1: [.aquariumWriting: 1],
            2: [.aquariumWriting: 1, .aquariumPump: 0.05234699940582285],
            3: [.aquariumWriting: 1, .aquariumPump: 0.050415923945335644, .aquariumSmallTank: 0.30724896019013653],
            4: [.aquariumWriting: 1, .aquariumPump: 0.05814022578728447, .aquariumSmallTank: 0.2049019607843137, .aquariumBubbles: 0.40187165775401057],
            5: [.music: 0.5026364010321228, .aquariumWriting: 1, .aquariumPump: 0.01951871657754004, .aquariumSmallTank: 0.20103980986333927, .aquariumBubbles: 0.2049019607843137, .aquariumDeep: 0.6046345811051691],
        ],
    ]

    fileprivate static func volumeDefaults(for world: FocusWorld, rank: Int) -> [SoundKind: Double] {
        if let effects = world.provisionalEffects {
            var defaults = Dictionary(uniqueKeysWithValues: effects.map { ($0.sound, $0.volume) })
            defaults[.music] = 0.22
            return defaults
        }
        var defaults = rankedVolumeDefaults[world]?[rank] ?? [:]
        defaults[.music] = rankedVolumeDefaults[world]?[5]?[.music]
        return defaults
    }

    mutating func restoreRooftopSoundDefaults(updatingPreviousDefaults: Bool) {
        let leaves = SoundKind.rooftopLeaves.rawValue
        let wind = SoundKind.wind.rawValue
        enabled[leaves] = enabled[leaves] ?? enabled[wind]
        volumes[leaves] = volumes[leaves] ?? volumes[wind]

        let defaults = SoundMix().volumes
        let previousDefaults: [SoundKind: Double] = [
            .rooftopLantern: 0.18, .pages: 0.25, .rooftopLeaves: 0.30, .rooftopCar: 0.20, .rooftopTrain: 0.20
        ]
        for (sound, previousVolume) in previousDefaults {
            let key = sound.rawValue
            if volumes[key] == nil || (updatingPreviousDefaults && volumes[key] == previousVolume) {
                volumes[key] = defaults[key]
            }
        }
    }
}

enum SoundKind: String, CaseIterable, Identifiable {
    case rooftopLantern = "rooftop-lantern", rooftopLeaves = "rooftop-leaves", rooftopCar = "rooftop-car", rooftopTrain = "rooftop-train"
    // Keep stored sound IDs when replacing a rank’s recording.
    case aquariumWriting = "aquarium-writing", aquariumPump = "aquarium-pump", aquariumSmallTank = "aquarium-bubbles", aquariumBubbles = "aquarium-vent", aquariumDeep = "aquarium-deep"
    case festivalWind = "festival-distant", festivalDrum = "festival-taiko", festivalFlute = "festival-flute", festivalKettle = "festival-kettle", festivalCrowd = "festival-crowd"
    case harborSplash = "harbor-fish-splash", harborHorn = "harbor-boat-horn", harborWaves = "harbor-waves"
    case music, pages, wind, rain, fire, water, brush, bell, birds, embers, bellows, hammer, grinder, clockwork
    var id: String { rawValue }
    func resourceURL(for world: FocusWorld = .rooftop, in bundle: Bundle = .main) -> URL? {
        if self == .music {
            guard let track = world.musicTrack else { return nil }
            return bundle.url(forResource: track.resource, withExtension: "wav")
        }
        if world == .shrine || world == .higurashi {
            switch self {
            case .water:
                if world == .higurashi {
                    return resourceURL(for: .shellHarbor, in: bundle)
                }
                return bundle.url(forResource: "freesound_community-054558_water-dripping-40569", withExtension: "mp3")
            case .brush:
                return bundle.url(forResource: "753283__vrymaa__paintbrush-hairbrush-soft-brush", withExtension: "wav")
            case .wind:
                return SoundKind.rooftopLeaves.resourceURL(in: bundle)
            case .bell:
                return bundle.url(forResource: "shrine-wind-chime", withExtension: "wav")
            case .birds:
                return bundle.url(forResource: "shrine-birds-calm-173695", withExtension: "wav")
            default: break
            }
        }
        if world == .shellHarbor {
            switch self {
            case .water:
                return bundle.url(forResource: "freesound_community-water-stream-looped-74059", withExtension: "mp3")
            case .birds:
                return bundle.url(forResource: "freesound_community-birds-chirping-ambiance-26052", withExtension: "mp3")
            default: break
            }
        }
        let name: String
        switch self {
        case .harborWaves: name = "dragon-studio-ocean-waves-376898"
        case .rooftopLantern: name = "freesound_community-fluorescent-lamp-flickering-17625"
        case .pages: name = "freesound_community-slower-mechanical-keyboard-typing-19960"
        case .rooftopLeaves: return bundle.url(forResource: "rooftop-leaves-loop", withExtension: "wav")
        case .rooftopCar: name = "freesound_community-road-7016"
        case .rooftopTrain: name = "freesound_community-train-pass-by-l-r-60744"
        default: return bundle.url(forResource: rawValue, withExtension: "wav")
        }
        return bundle.url(forResource: name, withExtension: "mp3")
    }
    var fallbackVolume: Double {
        switch self {
        case .harborSplash: 0.25
        case .harborHorn: 0.15
        case .harborWaves: 0.30
        default: 0.40
        }
    }
    var unlockRank: Int {
        switch self { case .harborSplash: 2; case .harborHorn, .harborWaves: 5; case .rooftopLantern: 1; case .rooftopLeaves: 3; case .rooftopCar: 4; case .rooftopTrain: 5; case .aquariumWriting: 1; case .aquariumPump: 2; case .aquariumSmallTank: 3; case .aquariumBubbles: 4; case .aquariumDeep: 5;  case .festivalWind: 1; case .festivalDrum: 2; case .festivalFlute: 3; case .festivalKettle: 4; case .festivalCrowd: 5; case .music: 5; case .pages: 2; case .wind: 3; case .rain: 4; case .fire, .birds: 5; case .water: 1; case .brush: 2; case .bell: 4; case .embers: 1; case .bellows: 2; case .hammer: 3; case .grinder: 4; case .clockwork: 5 }
    }
    var title: String {
        switch self { case .harborSplash: L10n.text("水しぶき"); case .harborHorn: L10n.text("汽笛"); case .harborWaves: L10n.text("波音"); case .rooftopLantern: L10n.text("ランタン"); case .rooftopLeaves: L10n.text("葉"); case .rooftopCar: L10n.text("車"); case .rooftopTrain: L10n.text("電車"); case .aquariumWriting: L10n.text("筆記音"); case .aquariumPump: L10n.text("機械音"); case .aquariumSmallTank: L10n.text("小水槽"); case .aquariumBubbles: L10n.text("気泡"); case .aquariumDeep: L10n.text("大水槽の環境音");  case .festivalWind: L10n.text("風"); case .festivalDrum: L10n.text("太鼓"); case .festivalFlute: L10n.text("笛"); case .festivalKettle: L10n.text("やかん"); case .festivalCrowd: L10n.text("人の気配"); case .music: L10n.text("BGM"); case .pages: L10n.text("キーボード"); case .wind: L10n.text("葉擦れ"); case .rain: L10n.text("雨"); case .fire: L10n.text("暖炉"); case .water: L10n.text("水音"); case .brush: L10n.text("筆音"); case .bell: L10n.text("風鈴"); case .birds: L10n.text("鳥の声"); case .embers: L10n.text("炉の火"); case .bellows: L10n.text("ふいご"); case .hammer: L10n.text("打鉄"); case .grinder: L10n.text("研磨輪"); case .clockwork: L10n.text("時計仕掛け") }
    }
    var icon: String {
        switch self { case .harborSplash: "drop"; case .harborHorn: "ferry"; case .harborWaves: "water.waves"; case .rooftopLantern: "lamp.table"; case .rooftopLeaves: "leaf"; case .rooftopCar: "car"; case .rooftopTrain: "tram"; case .aquariumWriting: "pencil"; case .aquariumPump: "engine.combustion"; case .aquariumSmallTank: "fish"; case .aquariumBubbles: "bubbles.and.sparkles"; case .aquariumDeep: "water.waves";  case .festivalWind: "wind"; case .festivalDrum: "waveform"; case .festivalFlute: "music.note"; case .festivalKettle: "mug"; case .festivalCrowd: "person.2"; case .music: "music.note"; case .pages: "keyboard"; case .wind: "wind"; case .rain: "cloud.rain"; case .fire: "flame"; case .water: "water.waves"; case .brush: "pencil.tip"; case .bell: "bell"; case .birds: "bird"; case .embers: "flame"; case .bellows: "wind"; case .hammer: "hammer"; case .grinder: "gearshape"; case .clockwork: "clock" }
    }
}

enum AppStoreReviewMilestone: String, Codable {
    case firstWorldRankTwo, firstWorldRankFive, secondWorldRankTwo
}

struct PendingWorkCompletion: Codable, Equatable {
    let sessionID: UUID
    let endedAt: Date
    let measuredSeconds: TimeInterval
    let creditedSeconds: TimeInterval
}

struct AppData: Codable {
    var version = 3
    var growthSeconds: TimeInterval = 0
    var records: [WorkRecord] = []
    var session: FocusSession?
    var pendingWorkCompletion: PendingWorkCompletion?
    var confirmation: ConfirmationMode = .none
    var checkIntervalMinutes = 30
    var mix = SoundMix()
    // Optional so saves created before rank-specific audio remain decodable.
    private var soundVolumesByWorldAndRank: [String: [Int: [String: Double]]]?
    private var didAlignBGMWithRankFive: Bool? = true
    var rooftopSoundDefaultsVersion: Int? = 1
    var displayRank: Int?
    // Optional additions keep version-1 saves decodable without resetting rooftop progress.
    var activeWorldID: String?
    var worlds: [String: WorldProgress]?
    var timerPreferences: FocusTimerSettings?
    var appLockSelection: Data?
    var keepScreenAwake: Bool?
    var backgroundPlayback: Bool?
    // Missing values in older saves preserve the worlds already in use.
    var unlockedWorldIDs: [String]? = [FocusWorld.rooftop.rawValue]
    var completedOnboarding: Bool? = false
    var pendingAppStoreReview: AppStoreReviewMilestone?
    var newlyUnlockedWorldIDs: [String]? = []
    var debugWorldPreviewEnabled: Bool?
    // Persist first-visit screen guides while keeping older version-1 saves decodable.
    var completedGuideIDs: [String]? = []

    var activeWorld: FocusWorld { FocusWorld(rawValue: activeWorldID ?? "") ?? .rooftop }
    var startingWorld: FocusWorld {
        unlockedWorldIDs?.first.flatMap(FocusWorld.init(rawValue:)) ?? .rooftop
    }
    func growthSchedule(for world: FocusWorld) -> WorldGrowthSchedule {
        world == startingWorld ? .firstWorld : .laterWorld
    }
    func rank(for world: FocusWorld) -> Int {
        growthSchedule(for: world).rank(for: progress(for: world).growthSeconds)
    }
    mutating func migrateGrowthSchedule() {
        guard version < 3 else { return }
        if version == 2 {
            let world = startingWorld
            update(world) { progress in
                progress.growthSeconds = WorldGrowthSchedule.firstWorldTime(fromVersionTwo: progress.growthSeconds)
            }
            version = 3
            return
        }
        let existingWorlds = FocusWorld.allCases.filter { $0 == .rooftop || worlds?[$0.rawValue] != nil }
        for world in existingWorlds {
            let schedule = growthSchedule(for: world)
            update(world) { progress in
                let previousStage: TimeInterval = 25 * 60
                let elapsed = max(0, progress.growthSeconds)
                let completedStages = (1...4).filter { elapsed >= Double($0) * previousStage }.count
                let timeInRank = elapsed - Double(completedStages) * previousStage
                progress.growthSeconds = schedule.threshold(for: completedStages + 1) + timeInRank
            }
        }
        version = 3
    }
    func progress(for world: FocusWorld) -> WorldProgress {
        world == .rooftop ? WorldProgress(growthSeconds: growthSeconds, displayRank: displayRank, mix: mix)
            : worlds?[world.rawValue] ?? WorldProgress()
    }
    func soundMix(for world: FocusWorld, rank: Int) -> SoundMix {
        var soundMix = progress(for: world).mix
        let previousDefaults = SoundMix().volumes
        for (sound, volume) in SoundMix.volumeDefaults(for: world, rank: rank) {
            let key = sound.rawValue
            // Legacy saves also contain untouched defaults. Preserve customized world-wide levels.
            if soundMix.volumes[key] == nil || soundMix.volumes[key] == (previousDefaults[key] ?? sound.fallbackVolume) {
                soundMix.volumes[key] = volume
            }
        }
        if let rankVolumes = soundVolumesByWorldAndRank?[world.rawValue]?[rank] {
            soundMix.volumes.merge(rankVolumes) { _, rankVolume in rankVolume }
        }
        return soundMix
    }
    mutating func setSoundVolume(_ volume: Double, for sound: SoundKind, in world: FocusWorld, rank: Int) {
        if soundVolumesByWorldAndRank == nil { soundVolumesByWorldAndRank = [:] }
        soundVolumesByWorldAndRank?[world.rawValue, default: [:]][rank, default: [:]][sound.rawValue] = volume
    }

    mutating func alignSavedBGMWithRankFiveIfNeeded() {
        guard didAlignBGMWithRankFive != true else { return }
        let key = SoundKind.music.rawValue
        for world in FocusWorld.allCases where world.musicTitle != nil {
            guard var ranks = soundVolumesByWorldAndRank?[world.rawValue] else { continue }
            let rankFiveVolume = ranks[5]?[key]
            for rank in 1...4 {
                if let rankFiveVolume {
                    ranks[rank, default: [:]][key] = rankFiveVolume
                } else {
                    ranks[rank]?.removeValue(forKey: key)
                }
            }
            soundVolumesByWorldAndRank?[world.rawValue] = ranks
        }
        didAlignBGMWithRankFive = true
    }

    mutating func resetSoundSettings(for world: FocusWorld, rank: Int) {
        let defaults = SoundMix()
        let volumes = SoundMix.volumeDefaults(for: world, rank: rank)
        let unlocked = world.sounds.filter { world.unlockRank(for: $0) <= rank }
        update(world) { progress in
            for sound in unlocked {
                progress.mix.enabled[sound.rawValue] = defaults.enabled[sound.rawValue]
            }
        }
        for sound in unlocked {
            let volume = volumes[sound] ?? defaults.volumes[sound.rawValue] ?? sound.fallbackVolume
            setSoundVolume(volume, for: sound, in: world, rank: rank)
        }
    }
    mutating func update(_ world: FocusWorld, _ change: (inout WorldProgress) -> Void) {
        var progress = progress(for: world)
        change(&progress)
        if world == .rooftop {
            growthSeconds = progress.growthSeconds
            displayRank = progress.displayRank
            mix = progress.mix
        } else {
            if worlds == nil { worlds = [:] }
            worlds?[world.rawValue] = progress
        }
    }
}

struct WorldProgress: Codable, Equatable {
    var growthSeconds: TimeInterval = 0
    var displayRank: Int?
    var mix = SoundMix()
}

enum WorldGrowthSchedule {
    case firstWorld, laterWorld

    private static let firstThresholds: [TimeInterval] = [0, 25, 70, 140, 240].map { $0 * 60 }
    private static let laterThresholds: [TimeInterval] = [0, 35, 115, 235, 395].map { $0 * 60 }

    static func firstWorldTime(fromVersionTwo seconds: TimeInterval) -> TimeInterval {
        let oldThresholds: [TimeInterval] = [0, 25, 85, 175, 295].map { $0 * 60 }
        let stage = oldThresholds.lastIndex(where: { seconds >= $0 }) ?? 0
        let timeInStage = max(0, seconds - oldThresholds[stage])
        let start = firstThresholds[stage]
        guard stage < oldThresholds.count - 1 else { return start + timeInStage }
        let oldDuration = oldThresholds[stage + 1] - oldThresholds[stage]
        let duration = firstThresholds[stage + 1] - start
        return start + floor((timeInStage / oldDuration) * duration)
    }

    private var thresholds: [TimeInterval] {
        switch self {
        case .firstWorld: Self.firstThresholds
        case .laterWorld: Self.laterThresholds
        }
    }

    func threshold(for rank: Int) -> TimeInterval {
        thresholds[min(5, max(1, rank)) - 1]
    }

    func rank(for seconds: TimeInterval) -> Int {
        (thresholds.lastIndex(where: { seconds >= $0 }) ?? 0) + 1
    }

    func progress(for seconds: TimeInterval, rank: Int) -> Double {
        guard rank < 5 else { return 1 }
        let start = threshold(for: rank)
        let duration = threshold(for: rank + 1) - start
        guard duration > 0 else { return 0 }
        return min(1, max(0, (seconds - start) / duration))
    }

    func remaining(for seconds: TimeInterval, rank: Int) -> TimeInterval {
        guard rank < 5 else { return 0 }
        return max(0, threshold(for: rank + 1) - seconds)
    }
}

enum FocusWorld: String, Codable, CaseIterable, Identifiable {
    case rooftop = "quiet-library"
    case shrine = "shrine-of-one-more"
    case shellHarbor = "shell-harbor"
    case emberWorkshop = "ember-workshop"
    case festival = "festival-karakuri"
    case aquarium = "aquarium-night"
    case rainyTrain = "rainy-train"
    case mathematics = "mathematics-lab"
    case higurashi = "higurashi-ramune"
    case baysideRecordShop = "bayside-record-shop"
    var id: String { rawValue }
    var title: String {
        switch self {
        case .rooftop: RooftopWorld.title
        case .shrine: L10n.text("幾重の社")
        case .shellHarbor: L10n.text("貝殻の小さな海")
        case .emberWorkshop: L10n.text("からくり時計塔")
        case .festival: L10n.text("宵祭りの小さな社")
        case .aquarium: L10n.text("閉館後の水族館")
        case .rainyTrain: L10n.text("雨の夜を走る電車")
        case .mathematics: L10n.text("黒板の研究室")
        case .higurashi: L10n.text("ひぐらしの冷やし場")
        case .baysideRecordShop: L10n.text("夕凪のレコード店")
        }
    }
    func name(at rank: Int) -> String {
        let earlierNames: [String]
        switch self {
        case .rooftop: earlierNames = ["闇にともる灯り", "灯りの下のひと仕事", "風が通る屋上", "路地に流れる灯り"]
        case .shrine: earlierNames = ["水面の紅葉", "筆をとるひと", "狐のいる参道", "紅葉舞う社"]
        case .shellHarbor: earlierNames = ["貝殻のしずく", "魚がはねる入り江", "小鳥のいる丘", "釣り舟と桟橋"]
        case .emberWorkshop: earlierNames = ["消えない火種", "レンガの小さな炉", "鉄を打つ音", "歯車の修理場"]
        case .festival: earlierNames = ["台の上の太鼓", "太鼓を叩く狐", "橋の向こうの笛", "湯気と提灯"]
        case .aquarium: earlierNames = ["灯りの下の作業机", "配管のそばの机", "気泡の向こうの魚", "クラゲの光る通路"]
        case .rainyTrain: earlierNames = ["雨が打つ窓", "窓辺の読書", "眠る猫と座席", "揺れる吊り革"]
        case .mathematics: earlierNames = ["最初の数式", "フラスコの実験", "二階の黒板", "解析の机"]
        case .higurashi: earlierNames = ["石の上のラムネ", "木桶の冷やし場", "岩間の冷やし場", "風鈴の橋"]
        case .baysideRecordShop: earlierNames = ["通りのレコード店", "カーブを曲がる車", "電柱のカラス", "波の向こうの灯り"]
        }
        let rank = min(5, max(1, rank))
        if rank <= earlierNames.count { return L10n.text(earlierNames[rank - 1]) }
        return title
    }
    var musicTitle: String? { musicTrack?.title }
    fileprivate var musicTrack: (title: String, resource: String)? {
        switch self {
        case .rooftop: ("Lofi Tech", "rooftop-lofi-tech-loop")
        case .shrine: ("Sakura", "shrine-sakura-loop")
        case .aquarium: ("286 Almost Light", "aquarium-almost-light-loop")
        case .shellHarbor, .emberWorkshop, .festival: nil
        case .rainyTrain: (L10n.text("Lofi Tech（仮）"), "rooftop-lofi-tech-loop")
        case .mathematics: (L10n.text("286 Almost Light（仮）"), "aquarium-almost-light-loop")
        case .higurashi: (L10n.text("Sakura（仮）"), "shrine-sakura-loop")
        case .baysideRecordShop: (L10n.text("Lofi Tech（仮）"), "rooftop-lofi-tech-loop")
        }
    }
    var usesLightCanvas: Bool { self == .shellHarbor || self == .mathematics }
    var artworkSize: CGSize {
        switch self {
        case .rooftop: RooftopWorld.artworkSize
        case .shrine: CGSize(width: 600, height: 1300)
        case .shellHarbor: CGSize(width: 642, height: 882)
        case .emberWorkshop: CGSize(width: 512, height: 768)
        case .festival: CGSize(width: 640, height: 960)
        case .aquarium: CGSize(width: 576, height: 1120)
        case .rainyTrain: CGSize(width: 420, height: 912)
        case .mathematics: CGSize(width: 560, height: 1213)
        case .higurashi: CGSize(width: 706, height: 1254)
        case .baysideRecordShop: CGSize(width: 420, height: 910)
        }
    }
    func artworkSize(for rank: Int) -> CGSize {
        if self == .festival && rank == 1 { return CGSize(width: 512, height: 768) }
        if self == .mathematics && (3...5).contains(rank) {
            return CGSize(width: 560, height: rank == 3 ? 1214 : 1212)
        }
        return self == .emberWorkshop && (3...4).contains(rank) ? CGSize(width: 600, height: 656) : artworkSize
    }
    var artwork: CollectionEntry.Artwork {
        switch self { case .rooftop: .rooftop; case .shrine: .shrine; case .shellHarbor: .shellHarbor; case .emberWorkshop: .emberWorkshop; case .festival: .festival; case .aquarium: .aquarium; case .rainyTrain: .rainyTrain; case .mathematics: .mathematics; case .higurashi: .higurashi; case .baysideRecordShop: .baysideRecordShop }
    }
    var resourcePrefix: String {
        switch self { case .rooftop: "rooftop"; case .shrine: "shrine"; default: rawValue }
    }
    func resource(for rank: Int) -> String {
        "\(resourcePrefix)-rank-\(min(5, max(1, rank)))"
    }
    var sounds: [SoundKind] {
        let effects: [SoundKind] = switch self {
        case .rooftop: [.rooftopLantern, .pages, .rooftopLeaves, .rooftopCar, .rooftopTrain]
        case .shrine: [.water, .brush, .wind, .bell, .birds]
        case .shellHarbor: [.water, .harborSplash, .birds, .harborHorn, .harborWaves]
        case .emberWorkshop: [.embers, .bellows, .hammer, .grinder, .clockwork]
        case .festival: [.festivalWind, .festivalDrum, .festivalFlute, .festivalKettle, .festivalCrowd]
        case .aquarium: [.aquariumWriting, .aquariumPump, .aquariumSmallTank, .aquariumBubbles, .aquariumDeep]
        case .rainyTrain, .mathematics, .higurashi, .baysideRecordShop: provisionalEffects?.map(\.sound) ?? []
        }
        return musicTrack == nil ? effects : [.music] + effects
    }
    func unlockRank(for sound: SoundKind) -> Int {
        if let index = provisionalEffects?.firstIndex(where: { $0.sound == sound }) { return index + 1 }
        return self == .shellHarbor && sound == .birds ? 3 : sound.unlockRank
    }
    func soundTitle(for sound: SoundKind) -> String {
        provisionalEffects?.first(where: { $0.sound == sound }).map { L10n.text($0.title) } ?? sound.title
    }
    func soundIcon(for sound: SoundKind) -> String {
        provisionalEffects?.first(where: { $0.sound == sound })?.icon ?? sound.icon
    }
    fileprivate var provisionalEffects: [(sound: SoundKind, title: String, icon: String, volume: Double)]? {
        // The labels describe the intended sound design. The sound IDs point to temporary recordings.
        switch self {
        case .rainyTrain: [
            (.rain, "窓を打つ雨", "cloud.rain", 0.42),
            (.aquariumPump, "車輪の走行音", "tram", 0.19),
            (.aquariumWriting, "ページをめくる音", "book", 0.16),
            (.wind, "猫の寝息", "cat", 0.10),
            (.aquariumDeep, "車内の響き", "waveform", 0.14),
        ]
        case .mathematics: [
            (.brush, "黒板のチョーク", "pencil.tip", 0.32),
            (.aquariumBubbles, "フラスコの気泡", "bubbles.and.sparkles", 0.22),
            (.wind, "研究室の空気", "wind", 0.12),
            (.pages, "実験用PCのキーボード", "keyboard", 0.18),
            (.clockwork, "試料リフト", "arrow.up.arrow.down", 0.16),
        ]
        case .higurashi: [
            (.birds, "ひぐらし", "leaf", 0.38),
            (.water, "竹筒の水音", "water.waves", 0.24),
            (.hammer, "ラムネ瓶を置く音", "mug", 0.10),
            (.bell, "風鈴", "bell", 0.18),
            (.aquariumPump, "扇風機", "fan", 0.14),
        ]
        case .baysideRecordShop: [
            (.bell, "ドアベル", "bell", 0.16),
            (.rooftopCar, "車が通る音", "car", 0.19),
            (.birds, "カラスの鳴き声", "bird", 0.12),
            (.harborWaves, "打ち寄せる波", "water.waves", 0.24),
            (.aquariumPump, "飛行機の通過音", "airplane", 0.10),
        ]
        default: nil
        }
    }
    var story: CollectionStory? {
        switch self {
        case .rooftop: .rooftop
        case .shrine: .shrine
        case .aquarium: .aquarium
        case .rainyTrain: .rainyTrain
        case .mathematics: .mathematics
        case .higurashi: .higurashi
        case .baysideRecordShop: .baysideRecordShop
        case .shellHarbor, .emberWorkshop, .festival: nil
        }
    }
    func accessibilityDescription(rank: Int) -> String {
        switch self {
        case .rooftop: rank == 1 ? L10n.text("暗闇に小さな灯りが浮かぶ世界") : rank < 4 ? L10n.text("屋上で女の子が作業する世界") : L10n.text("ネオンの街を見下ろす屋上の世界")
        case .shrine: rank == 1 ? L10n.text("水面に紅葉が浮かぶ世界") : rank == 2 ? L10n.text("狐の面をつけた女の子が筆で仕事をする世界") : rank == 3 ? L10n.text("狐がくつろぐ参道と小さな社務所") : rank == 4 ? L10n.text("鳥居と社殿を紅葉が舞う世界") : L10n.text("空へ重なる神秘的な神社の世界")
        case .rainyTrain, .mathematics, .higurashi, .baysideRecordShop: name(at: rank)
        case .aquarium:
            switch min(5, max(1, rank)) {
            case 1: L10n.text("女性がノートに書き、足元のペンギンが見上げる作業机")
            case 2: L10n.text("作業机とペンギンの隣に濾過ポンプと配管が見える水族館")
            case 3: L10n.text("左の小水槽で魚が泳ぎ、気泡が上がる水族館")
            case 4: L10n.text("クラゲの水槽と奥まで続く通路が見える閉館後の水族館")
            default: L10n.text("大水槽いっぱいにエイと魚群が泳ぐ閉館後の水族館")
            }
        case .festival:
            switch min(5, max(1, rank)) {
            case 1: L10n.text("小さな台に太鼓と布が置かれ、風に草が揺れる箱庭")
            case 2: L10n.text("小さな狐のからくりが太鼓を叩く祭りの支度")
            case 3: L10n.text("囃子堂で太鼓と笛を奏でる狐。鳥居と橋が育った箱庭")
            case 4: L10n.text("茶屋から湯気が上がり、提灯の灯る回廊が育った小さな境内")
            default: L10n.text("御神木と社、屋台と提灯が並ぶ宵祭り。狐面の住人が広場を歩き、立ち話する箱庭")
            }
        case .emberWorkshop:
            switch min(5, max(1, rank)) {
            case 1: L10n.text("黒い円台に赤い火種と煙が浮かぶ箱庭")
            case 2: L10n.text("レンガの炉でふいごが動く小さな工房")
            case 3: L10n.text("小さな車輪と鍛造機が鉄を打つ工房")
            case 4: L10n.text("屋根と研磨輪が揃い、機械が動く修理工房")
            default: L10n.text("工房から育ったからくり時計塔。振り子と歯車、鐘が動く箱庭")
            }
        case .shellHarbor:
            switch min(5, max(1, rank)) {
            case 1: L10n.text("白い円台の上で貝殻から小さな水たまりへ水が流れる箱庭")
            case 2: L10n.text("貝殻の入り江が広がり、魚が跳ねる箱庭")
            case 3: L10n.text("貝殻が丘へ育ち、木々と小鳥が暮らす箱庭")
            case 4: L10n.text("家々と桟橋ができ、舟の上で釣りをする小さな港")
            default: L10n.text("灯台と石橋のある港町。人々が暮らし、島を囲む海を船が進む箱庭")
            }
        }
    }
}

enum RooftopWorld {
    // Keep saved record identity and existing progress when replacing prototype art.
    static let id = "quiet-library"
    static var title: String { L10n.text("ネオンの向こうの屋上") }
    static let artworkSize = CGSize(width: 438, height: 900)
    static let aspectRatio = artworkSize.width / artworkSize.height
    static func resource(for rank: Int) -> String { "rooftop-rank-\(min(5, max(1, rank)))" }
}

struct SessionResult: Identifiable {
    let id = UUID()
    var world: FocusWorld = .rooftop
    let creditedSeconds: TimeInterval
    let previousRank: Int
    let newRank: Int
    let previousGrowthSeconds: TimeInterval
    let growthSeconds: TimeInterval
    var newlyUnlockedWorlds: [FocusWorld] = []
    var growthSchedule: WorldGrowthSchedule = .firstWorld
    var evolved: Bool { newRank > previousRank }
    var completed: Bool { evolved && newRank == 5 }

    struct GrowthStep {
        let rank: Int
        let start: Double
        let end: Double
    }
    /// Each crossed stage is shown separately, including a partially filled final stage.
    var growthSteps: [GrowthStep] {
        (1...4).compactMap { rank in
            let start = growthSchedule.progress(for: previousGrowthSeconds, rank: rank)
            let end = growthSchedule.progress(for: growthSeconds, rank: rank)
            return end > start ? GrowthStep(rank: rank, start: start, end: end) : nil
        }
    }
}

/// Presentation data is separate from saved work records and growth state.
struct CollectionEntry: Identifiable, Equatable {
    enum Artwork: Equatable {
        case rooftop
        case shrine
        case shellHarbor
        case emberWorkshop
        case festival
        case aquarium
        case rainyTrain
        case mathematics
        case higurashi
        case baysideRecordShop

        var size: CGSize {
            switch self {
            case .rooftop: RooftopWorld.artworkSize
            case .shrine: FocusWorld.shrine.artworkSize
            case .shellHarbor: FocusWorld.shellHarbor.artworkSize
            case .emberWorkshop: FocusWorld.emberWorkshop.artworkSize
            case .festival: FocusWorld.festival.artworkSize
            case .aquarium: FocusWorld.aquarium.artworkSize
            case .rainyTrain: FocusWorld.rainyTrain.artworkSize
            case .mathematics: FocusWorld.mathematics.artworkSize
            case .higurashi: FocusWorld.higurashi.artworkSize
            case .baysideRecordShop: FocusWorld.baysideRecordShop.artworkSize
            }
        }
    }
    let id: String
    let title: String
    let rank: Int
    let artwork: Artwork
    var isNew = false
    var world: FocusWorld? { FocusWorld(rawValue: id) }
    func artworkSize(at rank: Int? = nil) -> CGSize {
        world?.artworkSize(for: rank ?? self.rank) ?? artwork.size
    }

}

enum TimeText {
    static func clock(_ interval: TimeInterval) -> String {
        let seconds = max(0, Int(interval))
        if seconds >= 3_600 {
            return String(format: "%02d:%02d:%02d", seconds / 3_600, seconds / 60 % 60, seconds % 60)
        }
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }
    static func duration(_ interval: TimeInterval) -> String {
        let seconds = max(0, Int(interval))
        if seconds < 60 { return L10n.text("{0}秒", seconds) }
        if seconds < 3_600 { return L10n.text("{0}分", seconds / 60) }
        let hours = seconds / 3_600, minutes = seconds / 60 % 60
        return minutes == 0 ? L10n.text("{0}時間", hours) : L10n.text("{0}時間{1}分", hours, minutes)
    }
    static func preciseDuration(_ interval: TimeInterval) -> String {
        let seconds = max(0, Int(interval))
        guard seconds >= 60 else { return L10n.text("{0}秒", seconds) }
        let remainder = seconds % 60
        guard remainder > 0 else { return duration(interval) }
        return L10n.text("{0}{1}", duration(interval), L10n.text("{0}秒", remainder))
    }
}
