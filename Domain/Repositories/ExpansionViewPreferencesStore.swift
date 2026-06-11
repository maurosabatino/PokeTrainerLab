import Foundation

protocol ExpansionViewPreferencesStore {
    func load() -> ExpansionViewPreferences
    func save(_ preferences: ExpansionViewPreferences)
}
