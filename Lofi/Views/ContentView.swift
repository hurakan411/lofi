import SwiftUI
import StoreKit
import UIKit

enum MainTab: String, CaseIterable {
    case work = "作業", collection = "コレクション", settings = "設定"
    var icon: String {
        switch self { case .work: "laptopcomputer"; case .collection: "square.stack"; case .settings: "gearshape" }
    }
}
private enum ActiveSheet: String, Identifiable {
    case sounds, review, result, checkIn, collection, pomodoro, countdown
    var id: String { rawValue }
}

struct ContentView: View {
    @ObservedObject var store: FocusStore
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.requestReview) private var requestReview
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var tab: MainTab
    @State private var controlsVisible = true
    @State private var sheet: ActiveSheet?
    @State private var selectedCollection: CollectionEntry?
    @State private var collectionDetailGuide: GuidePresentation?
    @State private var isShowingModeAnimation = false
    @ObservedObject var timerNotifications: FocusTimerNotifications
    @State private var startMenuExpanded = false
    @State private var resultSheetHeight: CGFloat = 440
    @State private var activeGuide: GuidePresentation?
    @State private var sessionPausedForGuide: UUID?

    private var compact: Bool { verticalSizeClass == .compact }
    private var workChromeVisible: Bool {
        controlsVisible && sheet != .result && sheet != .pomodoro && sheet != .countdown
    }
    private var chromeVisible: Bool { tab != .work || workChromeVisible }
    private var showsWorkGuide: Bool {
        tab == .work && sheet == nil && activeGuide?.id == GuideReplayPage.work.rawValue
    }
    private var showsSessionControls: Bool {
        showsWorkGuide ? activeGuide?.showsWorkSession == true : store.hasSession
    }
    private var showsSampleSession: Bool { showsWorkGuide && showsSessionControls }
    private var keepsScreenAwake: Bool {
        scenePhase == .active && store.keepScreenAwake && store.isRunning && !store.isOnBreak && !showsWorkGuide
    }
    private var displayedSessionMode: FocusMode { showsSampleSession ? .normal : store.sessionMode }
    private var showsPausedSession: Bool { !showsSampleSession && store.isPaused }
    private var displayedProgress: Double { store.displayedRank != store.rank ? 1 : store.evolutionProgress }
    private var showsStorageError: Binding<Bool> {
        Binding(
            get: { store.storageError != nil && store.data.pendingWorkCompletion == nil },
            set: { isPresented in
                if !isPresented && store.data.pendingWorkCompletion == nil {
                    store.storageError = nil
                }
            }
        )
    }
    private var eligibleReviewMilestone: AppStoreReviewMilestone? {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--ui-testing") { return nil }
        #endif
        guard scenePhase == .active, sheet == nil, activeGuide == nil, !startMenuExpanded,
              !store.hasSession, store.result == nil, store.storageError == nil, store.audioError == nil else { return nil }
        return store.pendingAppStoreReview
    }
    private var sceneInk: Color { store.activeWorld.usesLightCanvas ? Color.black.opacity(0.78) : Palette.text }
    private var sceneAccent: Color { store.activeWorld.usesLightCanvas ? Color(red: 0.38, green: 0.31, blue: 0.23) : Palette.accent }
    var body: some View {
        ZStack(alignment: .bottom) {
            Palette.background.ignoresSafeArea()
            if tab == .work {
                workPage
            } else {
                Group {
                    switch tab {
                    case .collection:
                        CollectionPage(store: store, onOpen: { openCollection($0) })
                    case .settings:
                        SettingsPage(store: store, onReplayGuide: replayGuide, onDeleteAllData: deleteAllData)
                    case .work: EmptyView()
                    }
                }
                .safeAreaPadding(.bottom, 95)
            }
            navigation
                    .padding(.horizontal, compact ? 90 : 18)
                    .padding(.bottom, 8)
                    .allowsHitTesting(chromeVisible)
        }
        .screenGuide(sheet == nil ? activeGuide : nil, isShowingAnimation: isShowingModeAnimation,
                     onAdvance: advanceGuide, onSkip: finishGuide)
        .task(id: isShowingModeAnimation) {
            guard isShowingModeAnimation else { return }
            if !reduceMotion {
                do { try await Task.sleep(for: StartModeControl.revealPlaybackDuration) }
                catch { return }
            }
            guard !Task.isCancelled, activeGuide?.current.target == .workStart else { return }
            isShowingModeAnimation = false
            showFollowingGuideStep()
        }
        .task(id: eligibleGuideID) {
            let id = eligibleGuideID
            if id == GuideReplayPage.work.rawValue, activeGuide == nil {
                do { try await Task.sleep(for: .milliseconds(900)) }
                catch { return }
                guard !Task.isCancelled, eligibleGuideID == id, activeGuide == nil else { return }
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.55)) {
                    showGuide(id)
                }
            } else {
                showGuide(id)
            }
        }
        .task(id: eligibleReviewMilestone) {
            guard let milestone = eligibleReviewMilestone else { return }
            do { try await Task.sleep(for: .seconds(2)) }
            catch { return }
            guard !Task.isCancelled, eligibleReviewMilestone == milestone,
                  store.consumeAppStoreReview(milestone) else { return }
            requestReview()
        }
        .onChange(of: showsWorkGuide, initial: true) { _, showing in
            if showing { pauseSessionForGuide() }
            else { resumeSessionAfterGuide() }
        }
        .onChange(of: keepsScreenAwake) { _, enabled in
            UIApplication.shared.isIdleTimerDisabled = enabled
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            resumeSessionAfterGuide()
        }
        .sheet(item: $sheet, onDismiss: {
            store.endCollectionAudioPreview()
            controlsVisible = true
            refreshSheet()
        }) { active in
            Group {
                switch active {
                case .sounds: SoundsSheet(store: store) { sheet = nil }
                case .review: ReviewSheet(store: store)
                case .result: ResultSheet(store: store, onHeightChange: { resultSheetHeight = $0 }, close: {
                    store.result = nil
                    sheet = nil
                }, openCollection: {
                    store.result = nil
                    selectTab(.collection)
                    controlsVisible = true
                    sheet = nil
                })
                case .checkIn: CheckInSheet(store: store)
                case .pomodoro, .countdown:
                    TimerSetupSheet(mode: active == .pomodoro ? .pomodoro:.countdown,
                                    settings: store.timerSettings, close: { sheet=nil }) { settings in
                        store.start(mode: active == .pomodoro ? .pomodoro:.countdown, settings: settings)
                        timerNotifications.update(session: store.data.session, requestPermission: true)
                        sheet=nil
                    }
                case .collection:
                    if let selectedCollection {
                        CollectionDetailSheet(store: store, entry: selectedCollection,
                                              guide: collectionDetailGuide) {
                            collectionDetailGuide = nil
                            selectTab(.work)
                            sheet = nil
                            controlsVisible = true
                        }
                    }
                }
            }
            .presentationDetents(active == .sounds ? SoundsSheet.detents : active == .collection || active == .pomodoro || active == .countdown ? [.large] : active == .result ? [.height(resultSheetHeight), .large] : [.medium, .large])
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(active == .sounds || active == .result || active == .pomodoro || active == .countdown ? 32 : 30)
            .presentationBackground {
                if active == .sounds || active == .result || active == .pomodoro || active == .countdown {
                    SoundSheetBackground(lightBackdrop: store.audioWorld.usesLightCanvas)
                }
                else { Palette.surface }
            }
            .preferredColorScheme(.dark)
        }
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = keepsScreenAwake
            store.setCollectionListVisible(tab == .collection)
            store.tick()
            store.syncAudio()
            timerNotifications.update(session: store.data.session)
            refreshSheet()
        }
        .onChange(of: store.timerBoundaryID) { _, id in
            if id != nil, store.isForeground {
                timerNotifications.playBoundaryCue(vibrate: store.sessionMode == .pomodoro, audio: store.audio)
            }
        }
        .onChange(of: store.needsReview) { _, _ in refreshSheet() }
        .onChange(of: store.result?.id) { _, _ in refreshSheet() }
        .onChange(of: store.checkInRequested) { _, _ in refreshSheet() }
        .onChange(of: store.data.session) { _, session in
            timerNotifications.update(session: session)
        }
        .onChange(of: tab) { _, _ in
            controlsVisible = true
            startMenuExpanded=false
        }
        .onChange(of: sheet) { _, active in
            if active != nil { startMenuExpanded=false }
        }
        .onChange(of: scenePhase) { _, phase in
            store.isForeground = phase == .active
            store.setAppInBackground(phase == .background)
            if phase == .active {
                store.tick(); store.syncAudio()
                timerNotifications.update(session: store.data.session)
            } else {
                if !isShowingModeAnimation && activeGuide?.showsModes != true {
                    startMenuExpanded = false
                }
                store.persist()
                timerNotifications.update(session: store.data.session)
            }
        }
        .alert(L10n.text("保存について"), isPresented: showsStorageError) {
            Button(L10n.text("閉じる")) { store.storageError = nil }
        } message: { Text(store.storageError.map { L10n.text($0) } ?? "") }
        .alert(L10n.text("音の再生について"), isPresented: Binding(get: { store.audioError != nil }, set: { if !$0 { store.audioError = nil } })) {
            Button(L10n.text("閉じる")) { store.audioError = nil }
        } message: { Text(store.audioError.map { L10n.text($0) } ?? "") }
        .preferredColorScheme(tab == .work && store.activeWorld.usesLightCanvas ? .light : .dark)
    }

    private var workPage: some View {
        GeometryReader { geometry in
            ZStack {
                SceneViewport(world: store.activeWorld, rank: store.displayedRank, isPlaying: scenePhase == .active,
                    onBackgroundTap: toggleControls,
                    onPresentedTime: { resource, time in
                        guard store.collectionAudioRank == nil, store.activeWorld == .rooftop,
                              resource == FocusWorld.rooftop.resource(for: store.audioRank) else { return }
                        store.audio.updateRooftopTime(time)
                    })
                    .ignoresSafeArea()
                LinearGradient(colors: [.black.opacity(0.32), .clear, .clear, .black.opacity(0.42)],
                               startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea().allowsHitTesting(false)
                    .opacity(workChromeVisible && !store.activeWorld.usesLightCanvas ? 1 : 0)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: workChromeVisible)
                VStack {
                    header
                        .frame(maxWidth: compact ? geometry.size.width * 0.52 : .infinity, alignment: .leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Spacer(minLength: 0)
                    workControls
                        .modifier(ChromeFade(visible: workChromeVisible, order: 5))
                        .frame(maxWidth: compact ? 430 : 520)
                        .padding(.horizontal, 22)
                        .padding(.bottom, compact ? 64 : 84)
                }
                if showsSessionControls {
                    sessionTime
                        .frame(width: compact ? min(geometry.size.width * 0.38, 300) : min(geometry.size.width - 56, 420))
                        .position(x: compact ? geometry.size.width * 0.72 : geometry.size.width / 2,
                                  y: compact ? geometry.size.height * 0.25 + 10 : max(176, geometry.size.height * 0.23) + 18 + (displayedSessionMode == .normal ? 0 : 12))
                }
                HStack {
                    Spacer(minLength: 0)
                    NowPlayingPanel(audio: store.audio, isActive: scenePhase == .active && workChromeVisible && sheet == nil,
                                    darkOnLight: store.activeWorld.usesLightCanvas) { sheet = .sounds }
                        .modifier(ChromeFade(visible: workChromeVisible, order: 4))
                }
                .ignoresSafeArea(.container, edges: .horizontal)
                .offset(y: compact ? -12 : -18)
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(store.worldName)
                .font(.system(size: compact ? 20 : 26, weight: .medium, design: .serif))
                .tracking(0.8)
                .lineLimit(2)
                .padding(.bottom, 12)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(sceneAccent.opacity(0.90)).frame(height: 1.4)
                }
                .guideAnchor(.workTitle)
                .modifier(ChromeFade(visible: workChromeVisible, order: 0))
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 14) {
                    Text("\(store.displayedRank)/5")
                        .font(.system(size: 15, weight: .semibold))
                        .monospacedDigit()
                        .tracking(0.6)
                        .foregroundStyle(sceneInk)
                    WorkGrowthLights(rank: store.displayedRank, progress: displayedProgress,
                                     completed: store.isComplete || store.displayedRank != store.rank,
                                     ink: sceneInk, accent: sceneAccent)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(L10n.text("レベル{0}、全5段階", store.displayedRank))
                .accessibilityValue(store.displayedRank != store.rank ? L10n.text("完了したレベル") : store.isComplete ? store.evolutionLabel : L10n.text("次のレベルまで{0}パーセント、{1}", Int(displayedProgress * 100), store.evolutionLabel))
                .modifier(ChromeFade(visible: workChromeVisible, order: 1))
                if !store.isComplete && store.displayedRank == store.rank {
                    Text(store.remaining <= 0 ? L10n.text("進化まで到達 · 終了後に反映") : L10n.text("進化まであと{0}分", Int(ceil(store.remaining / 60))))
                        .font(.system(size: 10))
                        .foregroundStyle(sceneInk.opacity(0.70))
                        .modifier(ChromeFade(visible: workChromeVisible, order: 2))
                }
            }.guideAnchor(.workProgress)
        }
        .foregroundStyle(sceneInk)
        .shadow(color: .black.opacity(store.activeWorld.usesLightCanvas ? 0 : 0.90), radius: 2, y: 1)
        .shadow(color: .black.opacity(store.activeWorld.usesLightCanvas ? 0 : 0.5), radius: 12, y: 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 28)
        .padding(.top, compact ? 16 : 28)
    }

    private var sessionTime: some View {
        VStack(spacing: 0) {
            Text(showsSampleSession ? L10n.text("作業中") : store.sessionStatus)
                .accessibilityIdentifier("sessionStatus")
                .font(.system(size: 12, weight: .medium)).tracking(1.2)
                .foregroundStyle(Palette.text)
                .padding(.horizontal, 13)
                .padding(.vertical, 6)
                .background { WorkLegibilityBackground(shape: Capsule()) }
            Text(TimeText.clock(showsSampleSession ? 12 * 60 + 34 : store.clockSeconds))
                .foregroundStyle(sceneInk)
                .font(.system(size: compact ? 40 : 58, weight: .regular, design: .serif))
                .monospacedDigit().tracking(compact ? 2 : 3)
                .lineLimit(1).minimumScaleFactor(0.7)
                .accessibilityIdentifier("elapsedTime")
                .accessibilityLabel(displayedSessionMode == .normal ? L10n.text("経過時間"):L10n.text("残り時間"))
            if displayedSessionMode != .normal {
                Text(displayedSessionMode == .pomodoro
                     ? L10n.text("ポモドーロ · {0}回目 · 作業 {1}", store.timerReading?.round ?? 1, TimeText.duration(store.elapsed))
                     : FocusMode.countdown.title)
                    .font(.system(size: 10, weight: .medium))
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background { WorkLegibilityBackground(shape: Capsule()) }
                    .accessibilityIdentifier("sessionMode")
            }
        }
        .guideAnchor(.workTime)
        .foregroundStyle(Palette.text)
        .shadow(color: .black.opacity(store.activeWorld.usesLightCanvas ? 0 : 0.65), radius: 12, y: 2)
        .allowsHitTesting(false)
    }

    @ViewBuilder private var workControls: some View {
        if showsSessionControls {
            HStack(alignment: .top, spacing: compact ? 38 : 54) {
                Button {
                    guard !showsSampleSession else { return }
                    if store.isPaused { store.resume() } else { store.pause() }
                } label: {
                    VStack(spacing: 8) {
                        Image(systemName: showsPausedSession ? "play.fill" : "pause.fill")
                            .font(.system(size: 19, weight: .medium))
                            .foregroundStyle(Palette.onAccent)
                            .frame(width: 56, height: 56)
                            .background(Palette.accent, in: Circle())
                            .overlay { Circle().strokeBorder(.black.opacity(0.22), lineWidth: 1) }
                        Text(showsPausedSession ? L10n.text("再開") : L10n.text("一時停止"))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Palette.text)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 5)
                            .background { WorkLegibilityBackground(shape: Capsule()) }
                    }
                    .frame(width: 84)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(showsPausedSession ? L10n.text("作業を再開") : L10n.text("作業を一時停止"))
                .accessibilityIdentifier("pauseResume")
                .guideAnchor(.workPause)
                finishButton
            }
            .shadow(color: .black.opacity(0.55), radius: 8, y: 2)
        } else {
            StartModeControl(isExpanded: $startMenuExpanded, compact: compact) { mode in
                guard !showsWorkGuide else { return }
                switch mode {
                case .normal: store.start()
                case .pomodoro: sheet = .pomodoro
                case .countdown: sheet = .countdown
                }
            }
        }
    }

    private var finishButton: some View {
        Button {
            guard !showsSampleSession else { return }
            store.requestFinish()
            refreshSheet()
        } label: {
            VStack(spacing: 8) {
                Image(systemName: "stop.fill")
                    .font(.system(size: 17, weight: .regular))
                    .foregroundStyle(Palette.accent)
                    .frame(width: 56, height: 56)
                    .background { WorkLegibilityBackground(shape: Circle()) }
                    .overlay { Circle().strokeBorder(Palette.accent, lineWidth: 1.4) }
                Text(L10n.text("終了"))
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(Palette.text)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 5)
                    .background { WorkLegibilityBackground(shape: Capsule()) }
            }
            .frame(width: 84)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L10n.text("作業を終える"))
        .accessibilityIdentifier("finishWork")
        .guideAnchor(.workFinish)
    }
    private var navigation: some View {
        HStack(spacing: 2) {
            ForEach(MainTab.allCases, id: \.self) { item in
                Button {
                    selectTab(item)
                    UISelectionFeedbackGenerator().selectionChanged()
                } label: {
                    VStack(spacing: 6) {
                        Image(systemName: item.icon).font(.system(size: 17, weight: .regular))
                        Text(L10n.text(item.rawValue)).font(.system(size: 10, weight: .medium))
                    }
                    .foregroundStyle(tab == .work ? (tab == item ? Palette.accent : Palette.text.opacity(0.48)) : (tab == item ? Palette.text : Palette.muted))
                    .frame(maxWidth: .infinity).frame(height: 55)
                    .background {
                        if tab != .work && tab == item {
                            RoundedRectangle(cornerRadius: 17).fill(Palette.elevated)
                        }
                    }
                    .overlay(alignment: .bottom) {
                        if tab == .work && tab == item {
                            Capsule().fill(Palette.accent).frame(width: 38, height: 2)
                        }
                    }
                    .overlay(alignment: .topTrailing) {
                        if item == .collection && store.hasNewWorlds {
                            Circle().fill(Palette.accent).frame(width: 7, height: 7).offset(x: -19, y: 4)
                        }
                    }
                }
                .accessibilityAddTraits(tab == item ? .isSelected : [])
                .accessibilityIdentifier("tab_\(item.rawValue)")
                .background {
                    if item == .collection { GuideAnchorWriter(target: .collectionTab) }
                }
                .modifier(ChromeFade(visible: chromeVisible, order: 6 + (MainTab.allCases.firstIndex(of: item) ?? 0), animated: tab == .work))
            }
        }
        .padding(5)
        .background {
            if tab == .work {
                WorkLegibilityBackground(shape: RoundedRectangle(cornerRadius: 23))
                    .modifier(ChromeFade(visible: chromeVisible, order: 6))
            } else {
                RoundedRectangle(cornerRadius: 23).fill(Palette.surface.opacity(0.97))
                    .overlay(RoundedRectangle(cornerRadius: 23).strokeBorder(Palette.line))
            }
        }
        .frame(maxWidth: 520)
    }
    private func toggleControls() {
        if startMenuExpanded { startMenuExpanded=false }
        else { controlsVisible.toggle() }
    }
    private func selectTab(_ item: MainTab) {
        store.setCollectionListVisible(item == .collection)
        tab = item
    }
    private func deleteAllData() {
        guard store.deleteAllData() else { return }
        timerNotifications.clearTimerNotifications()
        UserDefaults.standard.removeObject(forKey: AppLanguage.preferenceKey)
        selectTab(.work)
    }
    private func refreshSheet() {
        if store.needsReview { sheet = .review }
        else if store.result != nil { sheet = .result }
        else if store.checkInRequested, sheet == nil { sheet = .checkIn }
        else if sheet == .review || sheet == .checkIn || sheet == .result { sheet = nil }
    }

    private var eligibleGuideID: String? {
        guard sheet == nil, !store.needsReview, store.result == nil else { return nil }
        switch tab {
        case .work:
            let id = GuideReplayPage.work.rawValue
            if activeGuide?.id != id,
               scenePhase != .active || store.hasSession || startMenuExpanded { return nil }
            return id
        case .collection: return GuideReplayPage.collection.rawValue
        case .settings: return nil
        }
    }

    private func showGuide(_ id: String?) {
        guard let id else {
            activeGuide = nil
            isShowingModeAnimation = false
            return
        }
        if activeGuide?.isReplay == true || activeGuide?.id == id { return }
        if id == GuideReplayPage.collection.rawValue, collectionDetailGuide != nil {
            collectionDetailGuide = nil
            return
        }
        let isWorkGuide = id == GuideReplayPage.work.rawValue
        let steps = isWorkGuide ? GuideCatalog.work : collectionGuideSteps
        let guide = GuidePresentation(id: id, steps: steps)
        let completedFormerWorkGuides = isWorkGuide
            && store.hasCompletedGuide("v3/work-start") && store.hasCompletedGuide("v2/work-active")
        let completedFormerCollectionGuides = !isWorkGuide
            && store.hasCompletedGuide("v3/collection-list") && store.hasCompletedGuide("v3/collection-detail")
        let hasCompletedGuide = store.hasCompletedGuide(guide.storageKey)
            || completedFormerWorkGuides || completedFormerCollectionGuides
        guard !hasCompletedGuide else {
            activeGuide = nil
            return
        }
        if tab == .work {
            controlsVisible = true
            startMenuExpanded = false
        }
        activeGuide = guide
    }

    private func advanceGuide() {
        guard let flow = activeGuide, !isShowingModeAnimation else { return }
        if flow.current.target == .workStart {
            isShowingModeAnimation = true
            startMenuExpanded = true
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        } else if flow.index == flow.steps.count - 1 {
            finishGuide()
        } else if flow.current.target == .collectionFirstWorld,
                  let firstWorld = firstCollectionWorld {
            var continuation = flow
            continuation.index += 1
            activeGuide = nil
            openCollection(firstWorld, guide: continuation)
        } else {
            showFollowingGuideStep()
        }
    }

    private func showFollowingGuideStep() {
        guard var flow = activeGuide, flow.steps.indices.contains(flow.index + 1) else { return }
        flow.index += 1
        if flow.current.target == .workTime { startMenuExpanded = false }
        activeGuide = flow
    }

    private func finishGuide() {
        guard let flow = activeGuide else { return }
        if !flow.isReplay {
            store.completeGuide(flow.storageKey)
        }
        activeGuide = nil
        isShowingModeAnimation = false
        if flow.id == GuideReplayPage.work.rawValue { startMenuExpanded = false }
    }

    private func pauseSessionForGuide() {
        guard sessionPausedForGuide == nil, let session = store.data.session,
              session.phase == .running else { return }
        sessionPausedForGuide = session.id
        store.pause()
    }

    private func resumeSessionAfterGuide() {
        guard let id = sessionPausedForGuide else { return }
        sessionPausedForGuide = nil
        guard let session = store.data.session, session.id == id,
              session.phase == .paused else { return }
        store.resume()
    }

    private func openCollection(_ entry: CollectionEntry, guide: GuidePresentation? = nil) {
        selectedCollection = entry
        collectionDetailGuide = guide
        if let world = entry.world {
            if guide?.isReplay != true { store.markWorldSeen(world) }
        }
        sheet = .collection
    }

    private var firstCollectionWorld: CollectionEntry? {
        store.collectionEntries.first { !$0.isSample }
    }

    private var collectionGuideSteps: [GuideStep] {
        guard let entry = firstCollectionWorld, let world = entry.world else {
            return GuideCatalog.collection
        }
        let rank = store.displayedRank(for: world)
        let hasStory = entry.story?.chapter(at: rank, unlockedRank: entry.rank) != nil
        return GuideCatalog.collection + GuideCatalog.detail(hasStory: hasStory)
    }

    private func replayGuide(_ page: GuideReplayPage) {
        let steps: [GuideStep]
        switch page {
        case .work: steps = GuideCatalog.work
        case .collection: steps = collectionGuideSteps
        }
        controlsVisible = true
        startMenuExpanded = false
        activeGuide = GuidePresentation(id: page.rawValue, steps: steps, isReplay: true)
        selectTab(page == .collection ? .collection : .work)
    }
}

struct GuideAnchorWriter: View {
    let target: GuideTarget
    var body: some View { Color.clear.guideAnchor(target).allowsHitTesting(false) }
}

private struct WorkGrowthLights: View {
    let rank: Int
    let progress: Double
    let completed: Bool
    var ink: Color = Palette.text
    var accent: Color = Palette.accent
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            ForEach(1...5, id: \.self) { level in
                ZStack {
                    if level < rank || (level == rank && completed) {
                        Circle().fill(accent).frame(width: 10, height: 10)
                    } else if level == rank {
                        Circle().strokeBorder(ink.opacity(0.40), lineWidth: 2)
                        Circle().trim(from: 0, to: min(1, max(0, progress)))
                            .stroke(accent, style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .padding(1.2)
                    } else {
                        Circle().strokeBorder(ink.opacity(0.55), lineWidth: 1.3)
                            .frame(width: 10, height: 10)
                    }
                }
                .frame(width: 16, height: 16)
                if level < 5 {
                    Rectangle().fill(accent.opacity(level < rank ? 0.80 : 0.42))
                        .frame(width: 18, height: 1.2)
                }
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: progress)
    }
}

/// A local contrast floor keeps controls readable over every scene and zoom level.
struct WorkLegibilityBackground<S: InsettableShape>: View {
    let shape: S
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if reduceTransparency {
            shape.fill(Palette.surface)
        } else {
            shape.fill(.ultraThinMaterial)
                .environment(\.colorScheme, .dark)
                .opacity(0.75)
                .overlay { shape.fill(.black.opacity(colorScheme == .light ? 0.44 : 0.16)) }
                .overlay { shape.strokeBorder(.white.opacity(0.10), lineWidth: 0.5) }
        }
    }
}

/// Keep views mounted so showing and hiding can both fade in the same order.
private struct ChromeFade: ViewModifier {
    let visible: Bool
    let order: Int
    var animated = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(visible ? 1 : 0)
            .animation(animated && !reduceMotion ? .easeInOut(duration: 0.28).delay(Double(order) * 0.055) : nil, value: visible)
            .allowsHitTesting(visible)
            .accessibilityHidden(!visible)
    }
}
