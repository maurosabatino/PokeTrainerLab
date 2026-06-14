import Foundation

protocol UserProfileRepository {
    func load() -> UserProfile
    func save(_ profile: UserProfile)
}
