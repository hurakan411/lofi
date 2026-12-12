import Combine
import DeviceActivity
import FamilyControls
import Foundation
import ManagedSettings
import OSLog

@MainActor
final class FocusAppLock: ObservableObject {
    private let center = DeviceActivityCenter()
    private let logger = Logger(subsystem: "com.hashinokuchi.lofi", category: "FocusAppLock")
    private var lastSession: FocusSession?
    private var lastSelection: Data?
    private var lastPeriod: TimerPeriod?
    private var refreshAt: Date?
    private var applications: Set<ApplicationToken> = []

    func update(session: FocusSession?, selection: Data?, force: Bool = false, at date: Date = Date()) {
        let authorized = AuthorizationCenter.shared.authorizationStatus == .approved
        let selection = authorized ? selection : nil
        let session = session?.phase == .running && selection != nil ? session : nil
        let reading = session?.reading(at: date)
        let period = reading?.period
        let refreshSchedule = lastSession != session || lastSelection != selection
            || refreshAt.map { date >= $0 } == true
        let phaseChanged = lastPeriod != period
        guard force || refreshSchedule || phaseChanged else { return }

        if force || lastSelection != selection {
            applications = Self.selection(from: selection).applicationTokens
            if let bundleID = Bundle.main.bundleIdentifier, let ownToken = Application(bundleIdentifier: bundleID).token {
                applications.remove(ownToken)
            }
        }
        lastSession = session
        lastSelection = selection
        lastPeriod = period

        guard let session, let period, period != .finished, !applications.isEmpty else {
            refreshAt = nil
            FocusAppLockPlan.replace(nil)
            stopMonitoring()
            return
        }
        guard refreshSchedule else {
            FocusAppLockPlan.apply(period == .focus ? applications : nil)
            return
        }

        let transitions = Self.transitions(for: session, at: date)
        refreshAt = session.selectedMode == .pomodoro ? transitions.last?.addingTimeInterval(-15) : nil
        FocusAppLockPlan.replace(FocusAppLockPlan(applications: applications,
                                                  initiallyLocked: period == .focus,
                                                  transitions: transitions))
        stopMonitoring()
        for transition in transitions {
            scheduleMonitor(endingAt: transition)
        }
    }

    static func selection(from bytes: Data?) -> FamilyActivitySelection {
        bytes.flatMap { try? JSONDecoder().decode(FamilyActivitySelection.self, from: $0) } ?? FamilyActivitySelection()
    }

    static func transitions(for session: FocusSession, at date: Date) -> [Date] {
        // End the scheduled Pomodoro transitions on a break so the final callback clears the shield.
        let limit = session.reading(at: date).period.isBreak ? 12 : 11
        return session.timerEvents(at: date, limit: limit).map { date.addingTimeInterval($0.after) }
    }

    private func stopMonitoring() {
        let activities = center.activities.filter { $0.rawValue.hasPrefix(FocusAppLockPlan.activityPrefix) }
        if !activities.isEmpty { center.stopMonitoring(activities) }
    }

    private func scheduleMonitor(endingAt deadline: Date) {
        let name = DeviceActivityName(FocusAppLockPlan.activityPrefix + UUID().uuidString)
        do {
            try center.startMonitoring(name, during: Self.monitoringSchedule(endingAt: deadline))
        } catch {
            logger.error("Could not schedule app lock transition: \(error.localizedDescription, privacy: .public)")
        }
    }

    static func monitoringSchedule(endingAt deadline: Date, calendar: Calendar = .current) -> DeviceActivitySchedule {
        let end = Date(timeIntervalSince1970: ceil(deadline.timeIntervalSince1970))
        // The minimum applies to the monitoring window. Move its start back to preserve short deadlines.
        let start = end.addingTimeInterval(-16 * 60)
        let fields: Set<Calendar.Component> = [.calendar, .timeZone, .year, .month, .day, .hour, .minute, .second]
        return DeviceActivitySchedule(intervalStart: calendar.dateComponents(fields, from: start),
                                      intervalEnd: calendar.dateComponents(fields, from: end),
                                      repeats: false)
    }
}
