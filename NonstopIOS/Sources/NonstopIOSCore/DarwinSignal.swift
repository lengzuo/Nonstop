import Foundation

/// Signals to another process. The UI tests wait for them instead of for a fixed time.
package enum DarwinSignal {
    /// Fixed, unlike `appSubsystem`, because the UI tests name the signals in full.
    private static let prefix = "com.pehban.nonstop."

    package static func post(_ name: String) {
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(),
            CFNotificationName((prefix + name) as CFString),
            nil, nil, true)
    }
}
