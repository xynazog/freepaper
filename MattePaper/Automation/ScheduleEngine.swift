import Foundation
import CoreLocation

/// How the circadian schedule decides when the overlay is allowed on.
enum ScheduleMode: String, Codable, CaseIterable, Identifiable {
    case off       // schedule disabled — overlay follows the master toggle only
    case custom    // on between two clock times
    case solar     // on during day or night, from sunrise/sunset

    var id: String { rawValue }
    var displayName: String {
        switch self {
        case .off: return "Off"
        case .custom: return "Custom times"
        case .solar: return "Sunrise / Sunset"
        }
    }
}

/// User-configurable schedule settings.
struct ScheduleConfig {
    var mode: ScheduleMode
    var customOnMinutes: Int    // minutes from midnight (on)
    var customOffMinutes: Int   // minutes from midnight (off)
    var solarDuringDay: Bool    // true: on between sunrise & sunset; false: on at night
}

/// Pure logic that answers "should the schedule allow the overlay right now?"
/// and "when is the next transition?" — kept separate from state/UI so it's
/// easily testable.
enum ScheduleEngine {

    /// Whether the schedule permits the overlay at `now`. When the schedule is
    /// off, or when solar mode lacks a usable coordinate, this returns `true`
    /// (the schedule never *suppresses* unexpectedly — the master toggle wins).
    static func allows(now: Date,
                       config: ScheduleConfig,
                       coordinate: CLLocationCoordinate2D?,
                       calendar: Calendar = .current) -> Bool {
        switch config.mode {
        case .off:
            return true

        case .custom:
            let minutes = minutesOfDay(now, calendar: calendar)
            return inWindow(minutes, on: config.customOnMinutes, off: config.customOffMinutes)

        case .solar:
            guard let coord = coordinate else { return true }
            // Compute today's sunrise/sunset using local noon for stability.
            let noon = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: now) ?? now
            let times = SolarCalculator.times(date: noon,
                                              latitude: coord.latitude,
                                              longitude: coord.longitude)
            if times.isPolarDay { return config.solarDuringDay }
            if times.isPolarNight { return !config.solarDuringDay }
            guard let sunrise = times.sunrise, let sunset = times.sunset else { return true }
            let isDay = now >= sunrise && now < sunset
            return config.solarDuringDay ? isDay : !isDay
        }
    }

    /// Minutes since local midnight for `date`.
    static func minutesOfDay(_ date: Date, calendar: Calendar = .current) -> Int {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    /// Is `minutes` within [on, off), accounting for windows that wrap midnight?
    static func inWindow(_ minutes: Int, on: Int, off: Int) -> Bool {
        if on == off { return false }            // zero-length window
        if on < off { return minutes >= on && minutes < off }
        return minutes >= on || minutes < off    // wraps past midnight
    }
}
