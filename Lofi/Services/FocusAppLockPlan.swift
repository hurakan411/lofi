import Foundation
import ManagedSettings

struct FocusAppLockPlan: Codable {
    let applications: Set<ApplicationToken>
    let initiallyLocked: Bool
    let transitions: [Date]

    static let activityPrefix = "lofi.appLock."
    private static let group = "group.com.hashinokuchi.lofi.applock"
    private static let settings = ManagedSettingsStore(named: .init("lofi.focusAppLock"))

    func isLocked(at date: Date) -> Bool {
        let passed = transitions.prefix { $0 <= date }.count
        return passed.isMultiple(of: 2) ? initiallyLocked : !initiallyLocked
    }

    private func applicationsToShield(at date: Date) -> Set<ApplicationToken>? {
        isLocked(at: date) ? applications : nil
    }

    // Order changes from the app and the monitor together, including the settings write.
    static func replace(_ plan: Self?) {
        let url = sharedURL
        guard let url else {
            apply(plan?.applicationsToShield(at: Date()))
            return
        }
        var error: NSError?
        var applied = false
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forReplacing, error: &error) { file in
            if let plan {
                do {
                    let bytes = try JSONEncoder().encode(plan)
                    try bytes.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
                } catch {
                    try? FileManager.default.removeItem(at: file)
                }
            } else {
                try? FileManager.default.removeItem(at: file)
            }
            apply(plan?.applicationsToShield(at: Date()))
            applied = true
        }
        if !applied { apply(plan?.applicationsToShield(at: Date())) }
    }

    static func refreshFromMonitor() {
        guard let url = sharedURL else { return }
        var error: NSError?
        NSFileCoordinator().coordinate(readingItemAt: url, options: .withoutChanges, error: &error) { file in
            let bytes = try? Data(contentsOf: file)
            let plan = bytes.flatMap { try? JSONDecoder().decode(Self.self, from: $0) }
            apply(plan?.applicationsToShield(at: Date()))
        }
    }

    static func apply(_ applications: Set<ApplicationToken>?) {
        if settings.shield.applications != applications {
            settings.shield.applications = applications
        }
    }

    private static var sharedURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?
            .appendingPathComponent("focus-app-lock.json")
    }
}
