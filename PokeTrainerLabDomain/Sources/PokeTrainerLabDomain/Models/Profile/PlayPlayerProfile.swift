import Foundation

/// Play! Pokémon age division as printed on the official deck list form.
public enum PlayAgeDivision: String, Sendable, Hashable, Codable, CaseIterable {
    case junior
    case senior
    case masters

    public var displayName: String {
        switch self {
        case .junior: "Junior"
        case .senior: "Senior"
        case .masters: "Masters"
        }
    }

    /// Division for a birth year in the season containing `date`.
    ///
    /// Play! Pokémon divisions follow the year of birth relative to the
    /// competitive season (1 September – 31 August), not the player's age
    /// on the day: in the season ending in year Y, Junior players turn at
    /// most 11 during Y, Senior players turn 12–15 and Masters turn 16 or
    /// more. Deriving the boundary from the season keeps this correct as
    /// seasons roll over, with no hard-coded birth years to update.
    public static func computed(
        birthYear: Int,
        on date: Date,
        calendar: Calendar = .current
    ) -> PlayAgeDivision {
        let components = calendar.dateComponents([.year, .month], from: date)
        let year = components.year ?? birthYear
        let month = components.month ?? 1
        // September–December already belong to the season ending next year.
        let seasonEndYear = month >= 9 ? year + 1 : year
        let ageTurnedInSeasonEndYear = seasonEndYear - birthYear
        switch ageTurnedInSeasonEndYear {
        case ...11: return .junior
        case 12...15: return .senior
        default: return .masters
        }
    }
}

/// A calendar date of birth, stored as year/month/day so it never shifts
/// across time zones the way a `Date` instant can when formatted.
public struct PlayerBirthDate: Sendable, Hashable, Codable {
    public var year: Int
    public var month: Int
    public var day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    public init(date: Date, calendar: Calendar = .current) {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(
            year: components.year ?? 1970,
            month: components.month ?? 1,
            day: components.day ?? 1
        )
    }

    /// True when the components form a real calendar date (guards values
    /// restored from an edited backup or sync payload).
    public var isValid: Bool {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        guard let date = calendar.date(from: components) else { return false }
        let roundTrip = calendar.dateComponents([.year, .month, .day], from: date)
        return roundTrip.year == year && roundTrip.month == month && roundTrip.day == day
    }

    /// `MM/DD/YYYY`, the order the official form asks for, independent of
    /// the device locale.
    public var formattedForOfficialForm: String {
        String(format: "%02d/%02d/%04d", month, day, year)
    }

    /// The date at midday in `calendar`, for date-picker binding without
    /// daylight-saving edge cases at midnight.
    public func date(calendar: Calendar = .current) -> Date? {
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        components.hour = 12
        return calendar.date(from: components)
    }
}
