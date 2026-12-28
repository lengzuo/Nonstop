import Foundation
import NonstopIOSCore
import os

/// Writes to the unified system log only. Nothing leaves the device.
struct AppLogger: Sendable {
    private let logger: Logger

    init(subsystem: String = appSubsystem, category: String) {
        logger = Logger(subsystem: subsystem, category: category)
    }

    func notice(_ message: @autoclosure () -> String) {
        let msg = message()
        logger.notice("\(msg, privacy: .public)")
    }

    func error(_ message: @autoclosure () -> String) {
        let msg = message()
        logger.error("\(msg, privacy: .public)")
    }

    func debug(_ message: @autoclosure () -> String) {
        let msg = message()
        logger.debug("\(msg, privacy: .public)")
    }

    /// Logs an error the user sees, with extra key-value context. The context is
    /// private because it can hold signed stream URLs.
    func recordFailure(_ error: Error, userInfo: [String: String] = [:]) {
        let nsError = error as NSError
        let msg = "\(nsError.domain)(\(nsError.code)): \(nsError.localizedDescription)"
        let context = userInfo.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: " ")
        logger.error("\(msg, privacy: .public) \(context, privacy: .private)")
    }

    /// Logs a video whose time-to-first-frame exceeded 4 seconds.
    static func recordSlowVideoLoad(
        videoId: String,
        elapsedMs: Int,
        streamType: String,
        hasError: Bool,
        errorDescription: String? = nil
    ) {
        AppLogger(category: "SlowLoad").notice(
            "[SlowLoad] videoId=\(videoId) ttff=\(elapsedMs)ms stream=\(streamType) hasError=\(hasError) error=\(errorDescription ?? "none")"
        )
    }
}
