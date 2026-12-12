import DeviceActivity

final class FocusAppLockMonitor: DeviceActivityMonitor {
    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        guard activity.rawValue.hasPrefix(FocusAppLockPlan.activityPrefix) else { return }
        FocusAppLockPlan.refreshFromMonitor()
    }
}
