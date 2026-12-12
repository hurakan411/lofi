import FamilyControls
import SwiftUI

private struct AppLockPicker: ViewModifier {
    @Binding var isPresented: Bool
    @Binding var selection: FamilyActivitySelection

    func body(content: Content) -> some View {
        let header = L10n.text("ロックするアプリを個別に選択してください。")
        if #available(iOS 26.2, *) {
            content.familyActivityPicker(
                title: L10n.text("ロックするアプリを選ぶ"),
                headerText: header,
                isPresented: $isPresented,
                selection: $selection
            )
        } else {
            content.familyActivityPicker(headerText: header, isPresented: $isPresented, selection: $selection)
        }
    }
}

private enum SettingsDestination: String, Identifiable {
    case guide, privacy, pomodoroDefaults, countdownDefaults
    #if DEBUG
    case onboarding
    #endif
    var id: String { rawValue }
    var title: String {
        switch self {
        #if DEBUG
        case .onboarding: L10n.text("はじめの案内")
        #endif
        case .guide: L10n.text("画面ガイド")
        case .privacy: L10n.text("プライバシーポリシー")
        case .pomodoroDefaults: FocusMode.pomodoro.title
        case .countdownDefaults: FocusMode.countdown.title
        }
    }
    var icon: String {
        switch self {
        #if DEBUG
        case .onboarding: "book"
        #endif
        case .guide: "hand.tap"
        case .privacy: "doc.text"
        case .pomodoroDefaults: FocusMode.pomodoro.icon
        case .countdownDefaults: FocusMode.countdown.icon
        }
    }

    var timerMode: FocusMode? {
        switch self {
        case .pomodoroDefaults: .pomodoro
        case .countdownDefaults: .countdown
        default: nil
        }
    }
}

struct SettingsPage: View {
    private static let developerThreadsURL = URL(string: "https://www.threads.com/@marketingminamiman")

    @ObservedObject var store: FocusStore
    @AppStorage(AppLanguage.preferenceKey) private var language: AppLanguage = .system
    @State private var destination: SettingsDestination?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let onReplayGuide: (GuideReplayPage) -> Void
    let onDeleteAllData: () -> Void
    @State private var showResetConfirmation = false
    @State private var appLockSelection = FamilyActivitySelection()
    @State private var showsAppLockPicker = false
    @State private var requestingAppLockPermission = false
    @State private var showsAppLockPermissionError = false
    @State private var appLockAuthorized = false
    #if DEBUG
    @State private var showsOnboarding = false
    @State private var developerExpanded = false
    #endif

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PageLayout.sectionSpacing) {
                heading
                HStack(spacing: 12) {
                    Label(L10n.text("言語"), systemImage: "globe")
                        .font(.system(size: 16, weight: .semibold))
                    Spacer(minLength: 0)
                    Picker(L10n.text("言語"), selection: Binding(get: { language.resolved },
                                                                set: { language = $0 })) {
                        ForEach(AppLanguage.selectable) { option in
                            Text(option.displayName).tag(option)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .tint(Palette.accent)
                    .accessibilityIdentifier("appLanguage")
                }
                .padding(.horizontal, 18)
                .frame(minHeight: 54)
                .modifier(SettingsCard())
                VStack(alignment: .leading, spacing: 12) {
                    sectionTitle(L10n.text("タイマーの初期値"))
                    VStack(spacing: 0) {
                        destinationRow(.pomodoroDefaults, detail: L10n.text("{0}分", store.timerSettings.focusMinutes))
                        separator
                        destinationRow(.countdownDefaults, detail: L10n.text("{0}分", store.timerSettings.countdownMinutes))
                    }
                    .modifier(SettingsCard())
                }
                appLockSettings
                VStack(alignment: .leading, spacing: 12) {
                    sectionTitle(L10n.text("画面"))
                    Toggle(isOn: Binding(get: { store.keepScreenAwake }, set: { store.setKeepScreenAwake($0) })) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(L10n.text("画面をつけたままにする"))
                                .font(.system(size: 16, weight: .semibold))
                            Text(L10n.text("作業時間を計測している間、画面の自動ロックを止めます。"))
                                .font(.system(size: 13))
                                .foregroundStyle(Palette.text.opacity(0.72))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .tint(Palette.accent)
                    .padding(18)
                    .modifier(SettingsCard())
                    .accessibilityIdentifier("keepScreenAwakeToggle")
                }
                VStack(alignment: .leading, spacing: 12) {
                    sectionTitle(L10n.text("音の再生"))
                    Toggle(isOn: Binding(get: { store.backgroundPlaybackEnabled },
                                         set: { store.setBackgroundPlaybackEnabled($0) })) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(L10n.text("バックグラウンド再生"))
                                .font(.system(size: 16, weight: .semibold))
                            Text(L10n.text("他のアプリを使っているときや、画面をロックしたときも音を流す"))
                                .font(.system(size: 13))
                                .foregroundStyle(Palette.text.opacity(0.72))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .tint(Palette.accent)
                    .padding(18)
                    .modifier(SettingsCard())
                    .accessibilityIdentifier("backgroundPlaybackToggle")
                }
                VStack(alignment: .leading, spacing: 12) {
                    sectionTitle(L10n.text("はじめかたとガイド"))
                    VStack(spacing: 0) {
                        #if DEBUG
                        destinationRow(.onboarding)
                        separator
                        #endif
                        guideReplayMenu
                    }
                    .modifier(SettingsCard())
                }
                VStack(alignment: .leading, spacing: 12) {
                    sectionTitle(L10n.text("アプリについて"))
                    VStack(spacing: 0) {
                        if let url = Self.developerThreadsURL {
                            threadsContactLink(to: url)
                            separator
                        }
                        destinationRow(.privacy)
                    }
                    .modifier(SettingsCard())
                }
                #if DEBUG
                developerControls
                #endif
                dataManagement
                Text("lo-fi scape timer  /  \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.0")")
                    .font(.system(size: 11, weight: .medium)).tracking(1.5)
                    .foregroundStyle(Palette.text.opacity(0.50))
                    .frame(maxWidth: .infinity).padding(.vertical, 10)
            }
            .frame(maxWidth: PageLayout.contentWidth)
            .padding(.horizontal, PageLayout.horizontalPadding).padding(.bottom, 28)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .onReceive(AuthorizationCenter.shared.$authorizationStatus) { status in
            appLockAuthorized = status == .approved
        }
        .modifier(AppLockPicker(isPresented: $showsAppLockPicker, selection: $appLockSelection))
        .onChange(of: showsAppLockPicker) { wasShowing, isShowing in
            if wasShowing && !isShowing { saveAppLockSelection() }
        }
        .alert(L10n.text("スクリーンタイムを許可できませんでした"), isPresented: $showsAppLockPermissionError) {
            Button(L10n.text("閉じる"), role: .cancel) {}
        } message: {
            Text(L10n.text("iPhoneまたはiPadの設定で、Lofiのスクリーンタイムへのアクセスを確認してください。"))
        }
        .foregroundStyle(Palette.text)
        .blur(radius: destination == nil ? 0 : 10)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: destination)
        .sheet(item: $destination) { target in
            Group {
                if let mode = target.timerMode {
                    TimerSetupSheet(mode: mode, settings: store.timerSettings, editingDefaults: true,
                                    close: { destination = nil }) { settings in
                        store.setTimerDefaults(settings, for: mode)
                        destination = nil
                    }
                } else {
                    SettingsInformationSheet(destination: target)
                }
            }
                .presentationDetents(target == .privacy || target.timerMode != nil ? [.large] : [.height(310), .large])
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(32)
                .presentationBackground { SoundSheetBackground() }
                .preferredColorScheme(.dark)
        }
        #if DEBUG
        .fullScreenCover(isPresented: $showsOnboarding, onDismiss: {
            store.setOnboardingReplayVisible(false)
        }) {
            OnboardingView(isReplay: true) { _ in showsOnboarding = false }
        }
        #endif
        .alert(L10n.text("データをすべて削除しますか？"), isPresented: $showResetConfirmation) {
            Button(L10n.text("キャンセル"), role: .cancel) { }
            Button(L10n.text("削除して最初から"), role: .destructive, action: onDeleteAllData)
        } message: {
            Text(L10n.text("作業記録、世界の進捗、設定、進行中の作業、アプリ内のバックアップを削除します。この操作は取り消せません。"))
        }
    }

    private var appLockSettings: some View {
        let count = FocusAppLock.selection(from: store.data.appLockSelection).applicationTokens.count
        return VStack(alignment: .leading, spacing: 12) {
            sectionTitle(L10n.text("作業中のアプリロック"))
            VStack(spacing: 0) {
                Button(action: showAppLockPicker) {
                    HStack {
                        Label(L10n.text("ロックするアプリを選ぶ"), systemImage: "lock")
                            .font(.system(size: 16, weight: .semibold))
                        Spacer(minLength: 8)
                        if appLockAuthorized && count > 0 {
                            Text(L10n.text("{0}個", count)).foregroundStyle(Palette.muted)
                        }
                        Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Palette.muted)
                    }
                    .padding(.horizontal, 18)
                    .frame(minHeight: 54)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(requestingAppLockPermission)
                .accessibilityIdentifier("settings_appLockPicker")

                if count > 0 {
                    separator
                    Button {
                        appLockSelection = FamilyActivitySelection()
                        store.setAppLockSelection(nil)
                    } label: {
                        Text(L10n.text("アプリロックをオフにする"))
                            .foregroundStyle(Palette.accent)
                            .padding(.horizontal, 18)
                            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .modifier(SettingsCard())
            Text(L10n.text("3つのタイマーで共通です。一時停止・休憩・終了で解除します。解除されない場合はLofiを開いてください。"))
                .font(.footnote)
                .foregroundStyle(Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func showAppLockPicker() {
        requestingAppLockPermission = true
        Task { @MainActor in
            defer { requestingAppLockPermission = false }
            let wasAuthorized = AuthorizationCenter.shared.authorizationStatus == .approved
            do {
                if !wasAuthorized {
                    try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
                }
                appLockSelection = wasAuthorized
                    ? FocusAppLock.selection(from: store.data.appLockSelection) : FamilyActivitySelection()
                showsAppLockPicker = true
            } catch {
                showsAppLockPermissionError = true
            }
        }
    }

    private func saveAppLockSelection() {
        guard AuthorizationCenter.shared.authorizationStatus == .approved else { return }
        appLockSelection.categoryTokens.removeAll()
        appLockSelection.webDomainTokens.removeAll()
        if appLockSelection.applicationTokens.isEmpty {
            store.setAppLockSelection(nil)
        } else if let bytes = try? JSONEncoder().encode(appLockSelection) {
            store.setAppLockSelection(bytes)
        }
    }

    private var heading: some View {
        PageHeading(title: L10n.text("設定"))
            .background(alignment: .trailing) {
                Image("SettingsLamp")
                    .resizable().scaledToFit()
                    .frame(width: 220, height: 146)
                    .mask {
                        LinearGradient(stops: [
                            .init(color: .clear, location: 0),
                            .init(color: .white, location: 0.30),
                            .init(color: .white, location: 1)
                        ], startPoint: .leading, endPoint: .trailing)
                    }
                    .offset(x: 22, y: -3)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
            }
    }

    private var dataManagement: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle(L10n.text("データ管理"))
            Button(role: .destructive) {
                showResetConfirmation = true
            } label: {
                Label(L10n.text("データをすべて削除"), systemImage: "trash")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.red)
                    .padding(.horizontal, 18)
                    .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .modifier(SettingsCard())
            .accessibilityIdentifier("deleteAllData")
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title).font(.system(size: 16, weight: .semibold))
            .accessibilityAddTraits(.isHeader)
    }

    private var separator: some View {
        Rectangle().fill(Palette.text.opacity(0.10)).frame(height: 0.5).padding(.horizontal, 18)
    }

    private func threadsContactLink(to url: URL) -> some View {
        Link(destination: url) {
            HStack(spacing: 14) {
                Image(systemName: "bubble.left")
                    .font(.system(size: 20))
                    .foregroundStyle(Palette.accent)
                    .frame(width: 26)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(L10n.text("お問い合わせ・ご要望"))
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Palette.text)
                    Text(L10n.text("開発者のThreadsを開く"))
                        .font(.footnote)
                        .foregroundStyle(Palette.muted)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Palette.text.opacity(0.45))
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 18).padding(.vertical, 15)
            .frame(maxWidth: .infinity, minHeight: 54)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("settings_threadsContact")
    }

    private func destinationRow(_ target: SettingsDestination, detail: String? = nil) -> some View {
        Button {
            #if DEBUG
            if target == .onboarding {
                store.setOnboardingReplayVisible(true)
                showsOnboarding = true
                return
            }
            #endif
            destination = target
        } label: {
            HStack(spacing: 14) {
                Image(systemName: target.icon)
                    .font(.system(size: 20, weight: .regular))
                    .foregroundStyle(Palette.accent)
                    .frame(width: 26)
                Text(target.title).font(.system(size: 15, weight: .medium))
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if let detail {
                    Text(detail).font(.subheadline.monospacedDigit())
                        .foregroundStyle(Palette.muted)
                }
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Palette.text.opacity(0.45))
            }
            .padding(.horizontal, 18).padding(.vertical, 15)
            .frame(maxWidth: .infinity, minHeight: 54)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("settings_\(target.rawValue)")
    }

    private var guideReplayMenu: some View {
        Menu {
            ForEach(GuideReplayPage.allCases) { page in
                Button(page.title) { onReplayGuide(page) }
            }
        } label: {
            HStack(spacing: 14) {
                Image(systemName: SettingsDestination.guide.icon)
                    .font(.system(size: 20))
                    .foregroundStyle(Palette.accent)
                    .frame(width: 26)
                Text(SettingsDestination.guide.title)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Palette.text)
                Spacer(minLength: 0)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Palette.muted)
            }
            .padding(.horizontal, 18).padding(.vertical, 15)
            .frame(maxWidth: .infinity, minHeight: 54)
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier("replayGuide")
    }

    #if DEBUG
    private var developerControls: some View {
        DisclosureGroup(isExpanded: $developerExpanded) {
            VStack(alignment: .leading, spacing: 14) {
                Toggle(isOn: Binding(get: { store.debugUnlockAllRanks },
                                     set: { store.setDebugUnlockAllRanks($0) })) {
                    Text(L10n.text("全世界・全ランクをプレビュー"))
                        .font(.system(size: 14))
                }
                .tint(Palette.accent)
                .accessibilityIdentifier("debugWorldPreview")
                Text(L10n.text("オフにすると、実際の解禁進行を確認できます。"))
                    .font(.system(size: 12)).foregroundStyle(Palette.text.opacity(0.65)).lineSpacing(4)
            }
            .padding(.top, 16)
        } label: {
            Text(L10n.text("開発者向け")).font(.system(size: 15, weight: .medium)).frame(minHeight: 24)
        }
        .tint(Palette.text.opacity(0.65))
        .padding(18).modifier(SettingsCard())
        .accessibilityIdentifier("developerSettings")
    }
    #endif
}

private struct SettingsCard: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: 20)
                    .fill(Color(red: 0.10, green: 0.09, blue: 0.085))
                    .overlay {
                        RoundedRectangle(cornerRadius: 20)
                            .fill(LinearGradient(colors: [.white.opacity(0.025), .clear], startPoint: .topLeading, endPoint: .bottomTrailing))
                    }
            }
            .overlay { RoundedRectangle(cornerRadius: 20).strokeBorder(.white.opacity(0.07), lineWidth: 0.5) }
    }
}

private struct SettingsInformationSheet: View {
    let destination: SettingsDestination
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Text(destination.title).font(.system(size: 21, weight: .medium))
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.system(size: 13))
                        .frame(width: 32, height: 32)
                        .background(.white.opacity(0.06), in: Circle())
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain).accessibilityLabel(L10n.text("閉じる"))
            }
            .padding(.horizontal, 24).padding(.top, 16).padding(.bottom, 12)
            if destination == .privacy {
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        Text(L10n.text("最終更新：2026年11月24日"))
                            .font(.system(size: 12)).foregroundStyle(Palette.text.opacity(0.65))
                        Text(L10n.text("lo-fi scape timerでは、作業の記録と世界の成長をアプリ内で管理します。現在のバージョンでのデータの取り扱いは、以下のとおりです。"))
                            .font(.system(size: 14)).lineSpacing(6)
                        ForEach(Array(SettingsPrivacyPolicy.sections.enumerated()), id: \.offset) { _, section in
                            VStack(alignment: .leading, spacing: 10) {
                                Text(section.title).font(.system(size: 16, weight: .semibold))
                                    .accessibilityAddTraits(.isHeader)
                                Text(section.body).font(.system(size: 14))
                                    .foregroundStyle(Palette.text.opacity(0.82))
                                    .lineSpacing(6).textSelection(.enabled)
                            }
                        }
                    }
                    .frame(maxWidth: 560, alignment: .leading)
                    .padding(24).frame(maxWidth: .infinity)
                }
                .accessibilityIdentifier("privacyPolicyContent")
            } else {
                VStack(spacing: 16) {
                    Image(systemName: destination.icon).font(.system(size: 32, weight: .light))
                        .foregroundStyle(Palette.accent).padding(.top, 12)
                    Text(L10n.text("この案内は準備中です。"))
                        .font(.system(size: 15)).foregroundStyle(Palette.text.opacity(0.76))
                    Spacer(minLength: 12)
                    Button(L10n.text("閉じる")) { dismiss() }.buttonStyle(PrimaryButtonStyle(height: 50))
                }
                .padding(24)
                .accessibilityIdentifier("settingsPlaceholder_\(destination.rawValue)")
            }
        }
        .foregroundStyle(Palette.text)
        .background(.black.opacity(0.48))
    }
}

private enum SettingsPrivacyPolicy {
    // Based on the bundled audio, local FocusStore JSON and absence of external SDKs.
    private static var deletionDescription: String {
        L10n.text("データは端末内に保存されます。設定の「データをすべて削除」で、作業記録・育成状況・設定・アプリ内のバックアップを削除できます。アプリを削除しても、端末内のアプリデータは削除されます。")
    }
    static var sections: [(title: String, body: String)] { [
        (L10n.text("保存する情報"), L10n.text("作業の開始・終了日時、計測時間、確認後の作業時間、進行中の作業状態、世界の成長状況、表示するランク、音量や確認頻度などの設定を端末内に保存します。氏名やメールアドレスの入力、アカウント登録は必要ありません。")),
        (L10n.text("情報の利用目的"), L10n.text("保存した情報は、作業時間の計測と確認、世界・音・物語の解禁、前回の作業や設定の復元に使用します。広告配信や利用者の追跡には使用しません。")),
        (L10n.text("外部への送信・第三者への提供"), L10n.text("現在のアプリには、作業記録や設定を開発者のサーバーへ送信する機能、広告・利用状況解析のための外部SDKはありません。アプリがこれらのデータを第三者へ送信・提供することはありません。音声とアニメーションは、アプリに含まれる素材を使用します。")),
        (L10n.text("保存期間と削除"), deletionDescription),
        (L10n.text("端末のバックアップ等"), L10n.text("iOSのバックアップや診断情報の取り扱いは、端末の設定とAppleのサービスに従います。アプリを削除しても、OSのバックアップにデータが残る場合があります。バックアップの管理は、端末の設定をご確認ください。")),
        (L10n.text("権限について"), L10n.text("現在のアプリは、位置情報、連絡先、写真、カメラ、マイクへのアクセスを求めません。音の再生のために、マイクで録音することもありません。")),
        (L10n.text("内容の変更"), L10n.text("機能の追加やデータの取り扱いの変更に伴い、このポリシーを更新することがあります。変更後の内容と最終更新日は、この画面に掲載します。"))
    ] }
}
