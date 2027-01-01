import Foundation

/// Everything recorded about one test nap, so it can be studied and replayed later.
public struct NapLog: Codable, Sendable, Identifiable, Equatable {
    public enum Kind: String, Codable, Sendable { case nap, alarmTest, demo }

    public struct Event: Codable, Sendable, Equatable {
        public var time: Date
        public var name: String
        public var detail: String?
        public init(time: Date, name: String, detail: String? = nil) {
            self.time = time
            self.name = name
            self.detail = detail
        }
    }

    /// One read of the watch's own motion recording.
    public struct RecordingCheck: Codable, Sendable, Equatable {
        /// Seconds after the nap started.
        public var time: TimeInterval
        public var samplesPerMinute: [Int]
        /// Read again well after the nap, to tell late data from missing data.
        public var isLate: Bool
        public init(time: TimeInterval, samplesPerMinute: [Int], isLate: Bool = false) {
            self.time = time
            self.samplesPerMinute = samplesPerMinute
            self.isLate = isLate
        }

        /// Share of expected samples received, leaving out the newest minutes that Apple says can lag.
        public func share(ignoringNewest lag: TimeInterval = 180) -> Double? {
            let minutes = Int((isLate ? time : time - lag) / 60)
            guard minutes > 0 else { return nil }
            let perMinute = 60 * MotionBlock.sampleRate
            let received = samplesPerMinute.prefix(minutes).reduce(0.0) { $0 + min(Double($1), perMinute) }
            return received / (Double(minutes) * perMinute)
        }
    }

    public struct Answers: Codable, Sendable, Equatable {
        public enum Slept: String, Codable, Sendable, CaseIterable { case yes, unsure, no }
        public enum Feeling: String, Codable, Sendable, CaseIterable { case fresh, okay, groggy }
        public var slept: Slept?
        public var feeling: Feeling?
        public init(slept: Slept? = nil, feeling: Feeling? = nil) {
            self.slept = slept
            self.feeling = feeling
        }
    }

    public var id: UUID
    public var device: String
    public var systemVersion: String
    public var plan: AlarmPlan
    public var kind: Kind
    public var events: [Event] = []
    public var checks: [RecordingCheck] = []
    public var estimate: SleepEstimate = .unknown
    public var wokenAt: Date?
    public var wakeReason: WakeReason?
    public var watchBackupSet = false
    public var phoneBackupSet = false
    /// The watch's main alarm stopped working during this nap.
    public var mainAlarmFailed = false
    /// The user stopped the alarm or said they were awake. Until then the backups stay on.
    public var isEnded = false
    public var batteryAtStart: Float?
    public var batteryAtEnd: Float?
    public var answers = Answers()
    public var motion = PackedMotion()

    public init(id: UUID = UUID(), device: String, systemVersion: String, plan: AlarmPlan, kind: Kind = .nap) {
        self.id = id
        self.device = device
        self.systemVersion = systemVersion
        self.plan = plan
        self.kind = kind
    }

    public var start: Date { plan.request.start }
    public var asleepSince: Date? { estimate.onset.map(start.addingTimeInterval) }

    /// The next backup alarm that is really set, if any is left.
    public func nextBackup(after now: Date) -> Date? {
        [watchBackupSet ? plan.watchBackup : nil, phoneBackupSet ? plan.phoneBackup : nil]
            .compactMap { $0 }
            .filter { $0 > now }
            .min()
    }

    /// What to do with a nap that was still open when the app starts again.
    public enum Resume: Sendable, Equatable {
        /// The user had ended it. Only the result still has to be saved.
        case saveResult
        /// An alarm rang, or should have by now, and nobody stopped it. They may still be asleep.
        case askIfAwake
        case mainAlarmFailed
        /// watchOS still has to hand over the alarm session.
        case waitForSession
        /// So long ago that no session can be left. Save it, without touching any alarm.
        case closeQuietly
    }

    public func resume(at now: Date) -> Resume {
        if isEnded { return .saveResult }
        if now > plan.phoneBackup.addingTimeInterval(AlarmPlan.longestSession) { return .closeQuietly }
        if wokenAt != nil || now > plan.phoneBackup { return .askIfAwake }
        return mainAlarmFailed ? .mainAlarmFailed : .waitForSession
    }

    /// Estimated time asleep when the alarm rang.
    public var timeAsleep: TimeInterval? {
        guard let asleepSince, let wokenAt, wokenAt > asleepSince else { return nil }
        return wokenAt.timeIntervalSince(asleepSince)
    }

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .millisecondsSince1970
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(self)
    }

    public static func decoded(from data: Data) throws -> NapLog {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
        return try decoder.decode(NapLog.self, from: data)
    }
}

extension NapLog {
    /// Fields added later are optional when reading, so logs from older versions always open.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, or fallback: T) throws -> T {
            try values.decodeIfPresent(T.self, forKey: key) ?? fallback
        }
        self.init(
            id: try values.decode(UUID.self, forKey: .id),
            device: try read(.device, or: "unknown"),
            systemVersion: try read(.systemVersion, or: "unknown"),
            plan: try values.decode(AlarmPlan.self, forKey: .plan),
            kind: try read(.kind, or: .nap)
        )
        events = try read(.events, or: [])
        checks = try read(.checks, or: [])
        estimate = try read(.estimate, or: .unknown)
        wokenAt = try values.decodeIfPresent(Date.self, forKey: .wokenAt)
        wakeReason = try values.decodeIfPresent(WakeReason.self, forKey: .wakeReason)
        watchBackupSet = try read(.watchBackupSet, or: false)
        phoneBackupSet = try read(.phoneBackupSet, or: false)
        mainAlarmFailed = try read(.mainAlarmFailed, or: false)
        isEnded = try read(.isEnded, or: false)
        batteryAtStart = try values.decodeIfPresent(Float.self, forKey: .batteryAtStart)
        batteryAtEnd = try values.decodeIfPresent(Float.self, forKey: .batteryAtEnd)
        answers = try read(.answers, or: Answers())
        motion = try read(.motion, or: PackedMotion())
    }
}

/// Motion stored at 10 bytes a sample: milliseconds, then x, y and z in 1/4096 g.
public struct PackedMotion: Codable, Sendable, Equatable {
    public private(set) var data = Data()

    public init() {}

    public init(_ samples: [MotionSample]) {
        data.reserveCapacity(samples.count * 10)
        for sample in samples {
            append(UInt32(clamping: Int((sample.time * 1000).rounded())))
            for value in [sample.x, sample.y, sample.z] {
                append(UInt16(bitPattern: Int16(clamping: Int((value * 4096).rounded()))))
            }
        }
    }

    public var count: Int { data.count / 10 }

    public var samples: [MotionSample] {
        let bytes = [UInt8](data)
        return (0..<count).map { index in
            let base = index * 10
            let time = (0..<4).reduce(UInt32(0)) { $0 | UInt32(bytes[base + $1]) << (8 * UInt32($1)) }
            func axis(_ n: Int) -> Float {
                let low = UInt16(bytes[base + 4 + n * 2])
                let high = UInt16(bytes[base + 5 + n * 2])
                return Float(Int16(bitPattern: low | high << 8)) / 4096
            }
            return MotionSample(time: Double(time) / 1000, x: axis(0), y: axis(1), z: axis(2))
        }
    }

    private mutating func append(_ value: some FixedWidthInteger) {
        withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
    }
}
