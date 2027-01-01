#if DEBUG
    import Foundation
    import NapCore

    /// Made-up naps for checking the screens: launch with `-sampleNaps YES`. Never saved.
    enum SampleNaps {
        static let entries: [PhoneModel.Entry] = (0..<60).compactMap { index in
            let goal = [20, 20, 30, 15][index % 4]
            let day = Calendar.current.startOfDay(for: .now).addingTimeInterval(-Double(index * 4 + 1) * 86_400)
            let start = day.addingTimeInterval(Double(12 * 3600 + index * 97 % 3600))
            let request = NapRequest(start: start, sleepGoal: Double(goal) * 60, backBy: start + Double(goal + 30) * 60)
            guard let plan = try? AlarmPlan(request) else { return nil }
            var log = NapLog(device: "", systemVersion: "", plan: plan)
            log.watchBackupSet = true
            log.phoneBackupSet = true
            if index % 9 == 5 {
                log.estimate = .awake
                log.wokenAt = plan.latestWake
                log.wakeReason = .latestWake
                log.answers.slept = .unsure
            } else {
                let onset = Double(6 + index * 7 % 13) * 60
                log.estimate = .asleep(since: onset, confidence: .medium)
                log.wokenAt = plan.wakeTime(asleepSince: start + onset)
                log.wakeReason = .sleepGoalReached
                log.answers.feeling =
                    goal == 30 ? [.groggy, .okay][index / 4 % 2] : [.fresh, .fresh, .okay][index % 3]
            }
            return PhoneModel.Entry(url: URL(filePath: "/sample/\(index).json"), modified: nil, log: log)
        }
    }
#endif
