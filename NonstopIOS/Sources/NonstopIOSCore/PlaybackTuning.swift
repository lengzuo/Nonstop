import Foundation

public enum PlaybackTuning {
    /// How long AVPlayer may take to make a first item ready before the router reopens
    /// the video in TOS (ADR-0010).
    public static let avPlayerStartBudget: Duration = .seconds(10)
    /// How long the player gets to recover by itself after its rate drops to 0.
    public static let stallRecoveryDelay: Duration = .seconds(2)
}
