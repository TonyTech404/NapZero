import Foundation
import HealthKit
import NapCore

/// Reads how long the user slept from Apple Health. It only reads, and keeps nothing.
enum SleepReader {
    private static let store = HKHealthStore()
    private static let sleep = HKCategoryType(.sleepAnalysis)

    static var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    /// Apple never tells an app whether the user said yes. A refusal looks like having no sleep data.
    static func requestPermission() async throws {
        try await store.requestAuthorization(toShare: [], read: [sleep])
    }

    /// Throws while the iPhone is locked, because Health is encrypted then.
    static func recentSleep(now: Date = .now) async throws -> RecentSleep? {
        let day = HKQuery.predicateForSamples(withStart: now.addingTimeInterval(-24 * 3600), end: now)
        let asleep = HKCategoryValueSleepAnalysis.predicateForSamples(
            equalTo: HKCategoryValueSleepAnalysis.allAsleepValues)
        let query = HKSampleQueryDescriptor(
            predicates: [
                .categorySample(
                    type: sleep, predicate: NSCompoundPredicate(andPredicateWithSubpredicates: [day, asleep]))
            ],
            sortDescriptors: [])
        let spans = try await query.result(for: store).map { DateInterval(start: $0.startDate, end: $0.endDate) }
        return RecentSleep(spans, now: now)
    }

    /// iOS also wakes the app in the background for new sleep, but doesn't promise how soon.
    static func follow(_ onChange: @escaping @Sendable () async -> Void) async {
        let query = HKObserverQuery(sampleType: sleep, predicate: nil) { _, done, error in
            let finish = Finish(call: done)
            Task {
                if error == nil { await onChange() }
                // After three missed calls, iOS stops waking the app.
                finish.call()
            }
        }
        store.execute(query)
        try? await store.enableBackgroundDelivery(for: sleep, frequency: .immediate)
    }

    static func stopFollowing() async { try? await store.disableBackgroundDelivery(for: sleep) }

    private struct Finish: @unchecked Sendable { let call: HKObserverQueryCompletionHandler }
}
