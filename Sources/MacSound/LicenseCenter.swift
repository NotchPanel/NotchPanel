import Foundation

/// Hook for a later store build. This copy does not check a license.
///
/// When you sell MacSound, verify a key from your store (Paddle, Lemon Squeezy,
/// or a license file you generate) inside `isUnlocked` before the mixer starts
/// changing volume. Keep the check local and offline-friendly so a bought copy
/// still works on a plane.
enum LicenseState: Equatable {
    case development
    case licensed
    case unlicensed
}

enum LicenseCenter {
    static func state() -> LicenseState { .development }

    static var isUnlocked: Bool { true }
}
