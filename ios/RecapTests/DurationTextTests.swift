import Foundation
import Testing
@testable import Recap

struct DurationTextTests {
    @Test func zero() { #expect(DurationFormat.string(seconds: 0) == "00:00") }
    @Test func underAMinute() { #expect(DurationFormat.string(seconds: 59) == "00:59") }
    @Test func tenMinutes() { #expect(DurationFormat.string(seconds: 600) == "10:00") }
    @Test func neverOneDigitSeconds() {
        #expect(DurationFormat.string(seconds: 605) == "10:05")
        #expect(DurationFormat.string(seconds: 605) != "10:5")
    }
    @Test func overAnHour() { #expect(DurationFormat.string(seconds: 3605) == "1:00:05") }
    @Test func negativeIsZero() { #expect(DurationFormat.string(seconds: -4) == "00:00") }

    @Test func spokenNamesUnits() {
        let spoken = DurationFormat.spoken(seconds: 605)
        #expect(spoken.contains("10 minutes"))
        #expect(spoken.contains("5 seconds"))
    }

    @Test func clockTimeKeepsTwoDigitMinutes() {
        let date = Date(timeIntervalSince1970: 14 * 3600 + 5 * 60)
        let utc = TimeZone(identifier: "UTC")!
        for id in ["en_US_POSIX", "pl_PL"] {
            let text = ClockTimeFormat.string(date, locale: Locale(identifier: id), timeZone: utc)
            #expect(text.contains("05"), "\(text)")
            #expect(!text.contains(":5"), "\(text)")
        }
    }

    @Test func clockTimeKeepsTheAfternoonInATwelveHourLocale() {
        let date = Date(timeIntervalSince1970: 14 * 3600 + 5 * 60)
        let utc = TimeZone(identifier: "UTC")!
        let us = ClockTimeFormat.string(date, locale: Locale(identifier: "en_US_POSIX"), timeZone: utc)
        #expect(us.contains("PM"), "\(us)")
        let pl = ClockTimeFormat.string(date, locale: Locale(identifier: "pl_PL"), timeZone: utc)
        #expect(pl.contains("14:05"), "\(pl)")
    }
}
