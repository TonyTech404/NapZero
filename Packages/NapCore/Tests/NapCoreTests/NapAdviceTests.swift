import Foundation
import Testing

@testable import NapCore

private let utc: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    return calendar
}()
/// Midnight, UTC.
private let midnight = utc.startOfDay(for: Date(timeIntervalSinceReferenceDate: 800_000_000))

private func at(_ hour: Double) -> Date { midnight + hour * 3600 }
private func asleep(_ from: Double, _ to: Double) -> DateInterval { DateInterval(start: at(from), end: at(to)) }
private func advice(_ answer: NapAnswer?) -> NapAdvice? { if case .nap(let advice) = answer { advice } else { nil } }

private func nap(wokenAt hour: Double, asleep: Bool = true, kind: NapLog.Kind = .nap) throws -> NapLog {
    let plan = try AlarmPlan(NapRequest(start: at(hour) - 1800, sleepGoal: 1200))
    var log = NapLog(device: "", systemVersion: "", plan: plan, kind: kind)
    log.estimate = asleep ? .asleep(since: 600, confidence: .medium) : .awake
    log.wokenAt = at(hour)
    return log
}

@Suite struct RecentSleepTests {
    @Test func addsUpOneNight() throws {
        let sleep = try #require(RecentSleep([asleep(1, 3), asleep(3.2, 6.2)], now: at(12)))
        #expect(sleep.minutes == 300)
        #expect(sleep.until == at(6.2))
        #expect(sleep.napped == nil)
    }

    @Test func countsTheSameNightOnce() {
        let twoApps = [asleep(1, 6), asleep(1.5, 5), asleep(2, 6.5)]
        #expect(RecentSleep(twoApps, now: at(12))?.minutes == 330)
    }

    @Test func roundsToHalfHours() {
        #expect(RecentSleep([asleep(1, 6.2)], now: at(12))?.minutes == 300)
        #expect(RecentSleep([asleep(1, 6.3)], now: at(12))?.minutes == 330)
    }

    @Test func leavesOutOlderSleep() {
        // Today's short night must not be hidden by yesterday's long one.
        let sleep = RecentSleep([asleep(-22, -15), asleep(3, 7)], now: at(9))
        #expect(sleep?.minutes == 240)
        #expect(RecentSleep([asleep(-22, -15)], now: at(12)) == nil)
        #expect(RecentSleep([], now: at(12)) == nil)
    }

    @Test func cutsSleepAtTheEdgeOfTheDay() {
        #expect(RecentSleep([asleep(-14, -10)], now: at(12))?.minutes == 120)
    }

    @Test func wakingAtNightIsNotANap() {
        let sleep = RecentSleep([asleep(-1, 4), asleep(5.5, 6.5)], now: at(12))
        #expect(sleep?.minutes == 360)
        #expect(sleep?.until == at(6.5))
        #expect(sleep?.napped == nil)
    }

    @Test func seesALaterNap() {
        let sleep = RecentSleep([asleep(1, 6), asleep(12, 12.5)], now: at(14))
        #expect(sleep?.until == at(6))
        #expect(sleep?.napped == at(12.5))
    }

    /// Slept 8 hours: as the 24 hours move on, it must never turn into a "short" night.
    @Test(arguments: Array(stride(from: 7.0, to: 48, by: 0.25)))
    func aFullNightNeverLooksShort(hour: Double) {
        let answer = NapAnswer(
            sleep: RecentSleep([asleep(-1, 7)], now: at(hour)), breakMinutes: 60, naps: [], now: at(hour))
        #expect(answer == nil || answer == .sleptEnough)
    }
}

@Suite struct NapAdviceTests {
    private let short = RecentSleep([asleep(1, 6)], now: at(12))

    @Test func suggestsANapOnlyAfterShortSleep() {
        let answer = advice(NapAnswer(sleep: short, breakMinutes: 60, naps: [], now: at(12)))
        #expect(answer?.sleptMinutes == 300)
        #expect(answer?.napMinutes == 20)
        for (minutes, isEnough) in [(0, false), (390, false), (420, true), (540, true)] {
            let typed = RecentSleep(typed: minutes, at: at(8))
            let answer = NapAnswer(sleep: typed, breakMinutes: 60, naps: [], now: at(12))
            #expect((answer == .sleptEnough) == isEnough)
        }
    }

    @Test func theBreakDecidesTheLength() {
        let expected = [15: nil, 20: 10, 35: 10, 40: 20, 70: 20, 75: 30, 120: 30]
        for (minutes, nap) in expected { #expect(NapAdvice.napMinutes(forBreak: minutes) == nap) }
        #expect(NapAnswer(sleep: short, breakMinutes: 15, naps: [], now: at(12)) == .breakTooShort)
    }

    /// Every suggestion has to work with the alarm rules: time to fall asleep, and one of the lengths in the app.
    @Test func everySuggestionFitsItsBreak() throws {
        for minutes in SavedBreak.breakOptions {
            guard let nap = NapAdvice.napMinutes(forBreak: minutes) else { continue }
            let saved = SavedBreak(name: "", sleepMinutes: nap, breakMinutes: minutes)
            #expect(try #require(saved.minutesToFallAsleep) >= 5)
            #expect(SavedBreak.sleepOptions.contains(nap))
        }
    }

    @Test func staysQuietAfterANap() throws {
        func answer(_ naps: [NapLog], _ sleep: RecentSleep?) -> NapAnswer? {
            NapAnswer(sleep: sleep, breakMinutes: 60, naps: naps, now: at(14))
        }
        #expect(answer([try nap(wokenAt: 12.5)], short) == .alreadyNapped)
        #expect(answer([try nap(wokenAt: 12.5)], RecentSleep(typed: 300, at: at(13))) == .alreadyNapped)
        #expect(answer([], RecentSleep([asleep(1, 6), asleep(12, 12.5)], now: at(14))) == .alreadyNapped)
        // Yesterday's nap, a nap without sleep and a pretend nap don't count.
        let others = [
            try nap(wokenAt: -11), try nap(wokenAt: 12.5, asleep: false), try nap(wokenAt: 12.5, kind: .demo),
        ]
        #expect(advice(answer(others, short)) != nil)
    }

    @Test func forgetsOldSleep() {
        #expect(NapAnswer(sleep: nil, breakMinutes: 60, naps: [], now: at(12)) == nil)
        #expect(NapAnswer(sleep: short, breakMinutes: 60, naps: [], now: at(22.9)) != nil)
        #expect(NapAnswer(sleep: short, breakMinutes: 60, naps: [], now: at(23)) == nil)
        let typed = RecentSleep(typed: 300, at: at(8))
        #expect(NapAnswer(sleep: typed, breakMinutes: 60, naps: [], now: at(20)) == nil)
    }

    @Test func remindsOnceBeforeTheBreak() throws {
        let day = try #require(advice(NapAnswer(sleep: short, breakMinutes: 60, naps: [], now: at(7))))
        #expect(day.reminder(breakStart: 12 * 60, now: at(7), calendar: utc) == at(12) - 300)
        // Not again on the same day, and not for tomorrow.
        #expect(day.reminder(breakStart: 12 * 60, now: at(12) - 300, calendar: utc) == nil)
        #expect(day.reminder(breakStart: 12 * 60, now: at(13), calendar: utc) == nil)
    }

    @Test func remindsOnANightShift() throws {
        // Slept 9 AM to 2 PM, works from 10 PM, break at 2 AM.
        let sleep = RecentSleep([asleep(9, 14)], now: at(15))
        let night = try #require(advice(NapAnswer(sleep: sleep, breakMinutes: 60, naps: [], now: at(15))))
        #expect(night.reminder(breakStart: 2 * 60, now: at(15), calendar: utc) == at(26) - 300)
    }

    @Test func looksAgainAnHourBeforeTheBreak() {
        #expect(NapAdvice.nextLook(breakStart: 12 * 60, now: at(7), calendar: utc) == at(11))
        // Too late for today, so tomorrow.
        #expect(NapAdvice.nextLook(breakStart: 12 * 60, now: at(11), calendar: utc) == at(35))
        // Past midnight.
        #expect(NapAdvice.nextLook(breakStart: 30, now: at(20), calendar: utc) == at(23.5))
    }

    @Test func writesHours() {
        #expect([0, 30, 60, 300, 330].map(NapAdvice.hours) == ["0 h", "½ h", "1 h", "5 h", "5½ h"])
    }

    @Test func travelsToTheWatch() throws {
        let sent = NapAdvice(sleptMinutes: 300, napMinutes: 20, expires: at(23))
        #expect(try JSONDecoder().decode(NapAdvice.self, from: JSONEncoder().encode(sent)) == sent)
    }
}
