import Foundation

/// Sync API by design — `UserProfile` is small and frequently read by UI on
/// the main actor; an async barrier would just add ceremony.
public protocol UserProfileRepository: Sendable {
    func load() -> UserProfile
    func save(_ profile: UserProfile)
}
