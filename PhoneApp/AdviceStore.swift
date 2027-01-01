import BackgroundTasks
import Foundation
import NapCore
import Observation
import UIKit

/// Nap advice from the user's last sleep. Part of Pro, and nothing here can affect an alarm.
@MainActor @Observable
final class AdviceStore {
    static let shared = AdviceStore()
    /// Also listed in project.yml.
    nonisolated static let lookAgain = "com.napzero.prototype.advice"
    /// Typed hours go to the caches folder, because iCloud never backs that up.
    private static let typedFile = URL.cachesDirectory.appending(path: "typedSleep.json")

    private(set) var usesHealth = UserDefaults.standard.bool(forKey: "advice.health")
    private(set) var reminds = UserDefaults.standard.bool(forKey: "advice.reminds")
    /// Notifications are switched off for Siesta in Settings.
    private(set) var remindersBlocked = false
    /// Minutes after midnight.
    var breakStart = UserDefaults.standard.object(forKey: "advice.breakStart") as? Int ?? 12 * 60 {
        didSet { changed(breakStart, oldValue, "advice.breakStart") }
    }
    var breakMinutes = UserDefaults.standard.object(forKey: "advice.breakMinutes") as? Int ?? 60 {
        didSet { changed(breakMinutes, oldValue, "advice.breakMinutes") }
    }

    /// Only ever in memory.
    private var fromHealth: RecentSleep?
    private var typed = (try? Data(contentsOf: typedFile)).flatMap {
        try? JSONDecoder().decode(RecentSleep.self, from: $0)
    }
    private var naps: [NapLog] = []
    private var isFollowing = false

    /// The newest answer wins, so typing it in corrects Health until the next sleep.
    var sleep: RecentSleep? {
        [typed, fromHealth].compactMap { $0 }.filter { .now < $0.expires }.max { $0.until < $1.until }
    }

    var answer: NapAnswer? { NapAnswer(sleep: sleep, breakMinutes: breakMinutes, naps: naps, now: .now) }

    var advice: NapAdvice? { if case .nap(let advice) = answer { advice } else { nil } }

    /// Runs at each launch. iOS may have started the app in the background because there is new sleep.
    func start() async {
        if usesHealth { await follow() }
        await refresh()
    }

    /// What made the app look. The last 30 in the background are kept, to learn on a real iPhone when iOS wakes the app.
    enum Cause: String { case app, newSleep, planned }

    func refresh(_ cause: Cause = .app) async {
        if !ProStore.shared.isUnlocked { await ProStore.shared.refresh() }
        if ProStore.shared.isUnlocked {
            naps = await Task.detached { PhoneLogs.latestNaps() }.value
            if usesHealth {
                do {
                    fromHealth = try await SleepReader.recentSleep()
                    note(cause, "read")
                } catch {
                    note(cause, "locked")
                    // Health is locked with the iPhone. What the watch and the reminder already have
                    // stays as it is, unless the user just took the nap.
                    if NapAnswer.hasNapped(naps, since: .now.addingTimeInterval(-3 * 3600)) { clear() }
                    planNextLook(after: .now.addingTimeInterval(30 * 60))
                    return
                }
            }
        }
        await apply()
    }

    func useHealth(_ isOn: Bool) async {
        if isOn {
            guard (try? await SleepReader.requestPermission()) != nil else { return }
            await follow()
        } else {
            await SleepReader.stopFollowing()
            fromHealth = nil
        }
        usesHealth = isOn
        UserDefaults.standard.set(isOn, forKey: "advice.health")
        await refresh()
    }

    /// Nil forgets what was typed.
    func type(_ minutes: Int?) async {
        typed = minutes.map { RecentSleep(typed: $0, at: .now) }
        if let typed {
            try? JSONEncoder().encode(typed).write(to: Self.typedFile)
        } else {
            try? FileManager.default.removeItem(at: Self.typedFile)
        }
        await apply()
    }

    func remind(_ isOn: Bool) async {
        reminds = isOn
        UserDefaults.standard.set(isOn, forKey: "advice.reminds")
        if isOn { _ = await NapReminder.requestPermission() }
        await apply()
    }

    /// When the reminder will come, if one is due.
    var reminder: Date? { reminds ? advice?.reminder(breakStart: breakStart, now: .now) : nil }

    private func apply() async {
        if reminds { remindersBlocked = !(await NapReminder.isAllowed()) }
        let advice = ProStore.shared.isUnlocked ? advice : nil
        WatchLink.shared.share(advice.flatMap { try? JSONEncoder().encode($0) }, as: .advice)
        if let advice, let reminder {
            await NapReminder.set(at: reminder, napMinutes: advice.napMinutes)
        } else {
            NapReminder.cancel()
        }
        planNextLook(after: NapAdvice.nextLook(breakStart: breakStart, now: .now))
    }

    /// New sleep normally wakes the app, but Health can be locked at that moment. iOS picks the exact time.
    private func planNextLook(after date: Date?) {
        guard let date, usesHealth, reminds, ProStore.shared.isUnlocked else {
            return BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: Self.lookAgain)
        }
        let request = BGAppRefreshTaskRequest(identifier: Self.lookAgain)
        request.earliestBeginDate = date
        try? BGTaskScheduler.shared.submit(request)
    }

    /// Only times, never sleep hours.
    private func note(_ cause: Cause, _ result: String) {
        guard UIApplication.shared.applicationState == .background else { return }
        let looks = UserDefaults.standard.stringArray(forKey: "advice.looks") ?? []
        let look = "\(Date.now.formatted(.iso8601)) \(cause.rawValue) \(result)"
        UserDefaults.standard.set(Array((looks + [look]).suffix(30)), forKey: "advice.looks")
    }

    private func clear() {
        WatchLink.shared.share(nil, as: .advice)
        NapReminder.cancel()
    }

    private func follow() async {
        guard !isFollowing else { return }
        isFollowing = true
        await SleepReader.follow { await AdviceStore.shared.refresh(.newSleep) }
    }

    private func changed(_ value: Int, _ old: Int, _ key: String) {
        guard value != old else { return }
        UserDefaults.standard.set(value, forKey: key)
        Task { await apply() }
    }
}
