import SwiftUI

@main
struct LofiApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(AppLanguage.preferenceKey) private var language: AppLanguage = .system
    @State private var tab: MainTab = .work
    @StateObject private var timerNotifications = FocusTimerNotifications()
    @StateObject private var appLock = FocusAppLock()
    #if DEBUG
    @StateObject private var store = FocusStore(debugUnlockAllRanks: true)
    #else
    @StateObject private var store = FocusStore()
    #endif

    var body: some Scene {
        WindowGroup {
            let resolved = language.resolved
            Group {
                if store.needsStorageRecovery {
                    StorageRecoveryView(store: store)
                        .onAppear { timerNotifications.update(session: nil) }
                } else if store.needsOnboarding {
                    OnboardingView(saveFailed: store.storageError != nil) { world in
                        tab = .work
                        store.completeOnboarding(with: world)
                    }
                } else {
                    ContentView(store: store, tab: $tab, timerNotifications: timerNotifications)
                }
            }
                .onChange(of: scenePhase, initial: true) { _, phase in
                    if phase == .active || phase == .background { updateAppLock(force: phase == .active) }
                }
                .onChange(of: store.now) { _, _ in updateAppLock() }
                .onChange(of: store.data.session) { _, _ in updateAppLock() }
                .onChange(of: store.data.appLockSelection) { _, _ in updateAppLock() }
                .onChange(of: store.needsStorageRecovery) { _, _ in updateAppLock() }
                .id(resolved)
                .environment(\.locale, Locale(identifier: resolved.rawValue))
                .tint(Palette.accent)
        }
    }

    private func updateAppLock(force: Bool = false) {
        appLock.update(session: store.needsStorageRecovery ? nil : store.data.session,
                       selection: store.data.appLockSelection, force: force)
    }
}

private struct StorageRecoveryView: View {
    @ObservedObject var store: FocusStore
    @State private var confirmingRestore = false
    @State private var confirmingReset = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Image(systemName: "internaldrive")
                    .font(.system(size: 34, weight: .light))
                    .foregroundStyle(Palette.accent)
                    .accessibilityHidden(true)
                Text(L10n.text("保存データを開けません"))
                    .font(.title.bold())
                    .accessibilityAddTraits(.isHeader)
                Text(L10n.text("元の保存データは保護されています。再試行するか、利用できるバックアップから復元してください。"))
                    .foregroundStyle(Palette.muted)
                if let message = store.storageError {
                    Text(L10n.text(message))
                        .font(.footnote)
                        .foregroundStyle(Palette.accent)
                        .accessibilityAddTraits(.updatesFrequently)
                }
                Button(L10n.text("読み込みを再試行")) { store.retryLoadingSavedData() }
                    .buttonStyle(PrimaryButtonStyle(height: 52))
                if store.hasRecoverableBackup {
                    Button(L10n.text("バックアップから復元")) { confirmingRestore = true }
                        .buttonStyle(.bordered)
                        .frame(maxWidth: .infinity)
                }
                Button(L10n.text("新しいデータで始める"), role: .destructive) { confirmingReset = true }
                    .frame(maxWidth: .infinity)
            }
            .frame(maxWidth: 460)
            .padding(28)
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(Palette.text)
        .background(Palette.background.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .alert(L10n.text("バックアップから復元しますか？"), isPresented: $confirmingRestore) {
            Button(L10n.text("キャンセル"), role: .cancel) {}
            Button(L10n.text("復元")) { store.restoreStorageBackup() }
        } message: {
            Text(L10n.text("バックアップの時点に戻ります。現在の保存ファイルは別に保管します。"))
        }
        .alert(L10n.text("新しいデータで始めますか？"), isPresented: $confirmingReset) {
            Button(L10n.text("キャンセル"), role: .cancel) {}
            Button(L10n.text("新しいデータで始める"), role: .destructive) { store.startFreshAfterStorageError() }
        } message: {
            Text(L10n.text("初回案内から始まります。現在の保存ファイルは別に保管します。"))
        }
    }
}
