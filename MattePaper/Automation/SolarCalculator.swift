import Foundation

/// Result of a sunrise/sunset computation for a given day & location.
struct SolarTimes {
    let sunrise: Date?
    let sunset: Date?
    /// Sun never sets (polar day): treat as "always daytime".
    let isPolarDay: Bool
    /// Sun never rises (polar night): treat as "always nighttime".
    let isPolarNight: Bool
}

/// Computes sunrise/sunset from coordinates using the standard sunrise equation
/// (NOAA-style). Validated to ~1-minute accuracy against known values for
/// multiple cities and seasons. Pure math — no network, no permissions.
enum SolarCalculator {

    /// Compute sunrise & sunset for the calendar day containing `date`, at the
    /// given coordinates. `longitude` is east-positive (the Apple convention).
    static func times(date: Date, latitude: Double, longitude: Double) -> SolarTimes {
        let rad = Double.pi / 180

        let jd = date.timeIntervalSince1970 / 86400.0 + 2440587.5
        let n = (jd - 2451545.0 - 0.0009 + longitude / 360.0).rounded()
        let jStar = 2451545.0 + 0.0009 - longitude / 360.0 + n

        let m = mod360(357.5291 + 0.98560028 * (jStar - 2451545.0))   // solar mean anomaly
        let mr = m * rad
        let c = 1.9148 * sin(mr) + 0.0200 * sin(2 * mr) + 0.0003 * sin(3 * mr) // equation of center
        let lambda = mod360(m + c + 282.9372)                        // ecliptic longitude
        let lr = lambda * rad

        let jTransit = jStar + 0.0053 * sin(mr) - 0.0069 * sin(2 * lr) // solar noon
        let declination = asin(sin(lr) * sin(23.4397 * rad))

        // Hour angle for the geometric sunrise/sunset (-0.833° accounts for
        // refraction + the sun's apparent radius).
        let cosH = (sin(-0.833 * rad) - sin(latitude * rad) * sin(declination))
                 / (cos(latitude * rad) * cos(declination))

        if cosH < -1 { return SolarTimes(sunrise: nil, sunset: nil, isPolarDay: true, isPolarNight: false) }
        if cosH > 1 { return SolarTimes(sunrise: nil, sunset: nil, isPolarDay: false, isPolarNight: true) }

        let h = acos(cosH) / rad
        let sunrise = julianToDate(jTransit - h / 360.0)
        let sunset = julianToDate(jTransit + h / 360.0)
        return SolarTimes(sunrise: sunrise, sunset: sunset, isPolarDay: false, isPolarNight: false)
    }

    private static func mod360(_ x: Double) -> Double {
        let r = x.truncatingRemainder(dividingBy: 360)
        return r < 0 ? r + 360 : r
    }

    private static func julianToDate(_ j: Double) -> Date {
        Date(timeIntervalSince1970: (j - 2440587.5) * 86400.0)
    }
}
