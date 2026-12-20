import SwiftUI

enum DurationFormat {
    /// "00:59", "10:05", "1:00:05". Negative counts as zero.
    static func string(seconds: Int) -> String {
        let total = max(seconds, 0)
        if total >= 3600 {
            return Duration.seconds(total).formatted(.time(pattern: .hourMinuteSecond(padHourToLength: 1)))
        }
        return Duration.seconds(total).formatted(.time(pattern: .minuteSecond(padMinuteToLength: 2)))
    }

    /// "10 minutes, 5 seconds" for VoiceOver.
    static func spoken(seconds: Int) -> String {
        let total = max(seconds, 0)
        return Duration.seconds(total).formatted(
            .units(allowed: [.hours, .minutes, .seconds], width: .wide, zeroValueUnits: .hide))
            .replacingOccurrences(of: "^$", with: "0 seconds", options: .regularExpression)
    }
}

enum ClockTimeFormat {
    /// A wall-clock time such as "14:05", or "02:05 PM" where the locale uses a 12-hour clock;
    /// minutes always carry two digits.
    static func string(_ date: Date, locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        var style = Date.FormatStyle(locale: locale, timeZone: timeZone)
            .hour(.twoDigits(amPM: .abbreviated))
            .minute(.twoDigits)
        style.locale = locale
        return date.formatted(style)
    }
}

/// An elapsed-time label: monospaced digits so it never jumps sideways.
struct DurationText: View {
    enum Style { case hero, row }

    let seconds: Int
    var style: Style = .hero

    private var timerSize = TimerFontSize()

    /// "1 hour, 5 minutes, 3 seconds" for VoiceOver.
    static func spokenLabel(_ seconds: Int) -> String { DurationFormat.spoken(seconds: seconds) }

    var body: some View {
        Text(DurationFormat.string(seconds: seconds))
            .font(style == .hero ? timerSize.font : Font.recapBody.monospacedDigit())
            .monospacedDigit()
            .contentTransition(.numericText())
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .accessibilityLabel(DurationText.spokenLabel(seconds))
            .accessibilityAddTraits(style == .hero ? .updatesFrequently : [])
    }
}

#Preview {
    VStack(spacing: Space.l) {
        DurationText(seconds: 605)
        DurationText(seconds: 3605)
        DurationText(seconds: 59, style: .row)
    }
}
