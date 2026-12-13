import Foundation
import SQLiteData

public enum MovementKind: String, CaseIterable, Codable, Hashable, Sendable {
    case homeWorkout = "home_workout"
    case briskWalk = "brisk_walk"

    public static let homeWorkoutMinimumDuration: TimeInterval = 15 * 60
    public static let briskWalkMinimumDuration: TimeInterval = 30 * 60

    public var title: String {
        switch self {
        case .homeWorkout: "Home Workout"
        case .briskWalk: "Brisk Walk"
        }
    }

    public var pluralTitle: String {
        switch self {
        case .homeWorkout: "Home Workouts"
        case .briskWalk: "Brisk Walks"
        }
    }

    public static func classify(
        workoutType: AppleHealthWorkoutType,
        durationSeconds: TimeInterval
    ) -> MovementKind? {
        switch workoutType {
        case .traditionalStrengthTraining,
             .functionalStrengthTraining,
             .highIntensityIntervalTraining,
             .coreTraining,
             .yoga,
             .pilates:
            durationSeconds >= homeWorkoutMinimumDuration ? .homeWorkout : nil
        case .walking:
            durationSeconds >= briskWalkMinimumDuration ? .briskWalk : nil
        case .other:
            nil
        }
    }
}

public enum AppleHealthWorkoutType: String, CaseIterable, Hashable, Sendable {
    case traditionalStrengthTraining
    case functionalStrengthTraining
    case highIntensityIntervalTraining
    case coreTraining
    case yoga
    case pilates
    case walking
    case other
}

public struct AppleHealthWorkoutSample: Equatable, Sendable {
    public let id: UUID
    public let startedAt: Date
    public let durationSeconds: TimeInterval
    public let activityType: AppleHealthWorkoutType

    public init(
        id: UUID = UUID(),
        startedAt: Date,
        durationSeconds: TimeInterval,
        activityType: AppleHealthWorkoutType
    ) {
        self.id = id
        self.startedAt = startedAt
        self.durationSeconds = durationSeconds
        self.activityType = activityType
    }
}

@Table("movements")
public struct Movement: Identifiable, Equatable, Sendable {
    public let id: UUID
    public var timestamp: Date
    @Column(as: MovementKind.RawRepresentation.self)
    public var kind: MovementKind
    public var durationSeconds: Double
    public var hkUUID: UUID?

    public init(
        id: UUID = UUID(),
        timestamp: Date,
        kind: MovementKind,
        durationSeconds: Double,
        hkUUID: UUID? = nil
    ) {
        self.id = id
        self.timestamp = timestamp
        self.kind = kind
        self.durationSeconds = durationSeconds
        self.hkUUID = hkUUID
    }
}

@Table("movementTicks")
public struct MovementTick: Identifiable, Equatable, Sendable {
    public let id: UUID
    public var dayKey: String
    @Column(as: MovementKind.RawRepresentation.self)
    public var kind: MovementKind
    public var createdAt: Date

    public static func deterministicID(dayKey: String, kind: MovementKind) -> UUID {
        deterministicUUID(for: "movement-tick:\(dayKey):\(kind.rawValue)")
    }

    public init(
        id: UUID? = nil,
        dayKey: String,
        kind: MovementKind,
        createdAt: Date = Date()
    ) {
        self.id = id ?? Self.deterministicID(dayKey: dayKey, kind: kind)
        self.dayKey = dayKey
        self.kind = kind
        self.createdAt = createdAt
    }

    public init(
        id: UUID? = nil,
        on date: Date,
        kind: MovementKind,
        calendar: Calendar = .current,
        createdAt: Date = Date()
    ) {
        let dayKey = calendar.civilDayKey(for: date)
        self.init(id: id, dayKey: dayKey, kind: kind, createdAt: createdAt)
    }
}

public struct WeeklyMovementTally: Equatable, Sendable {
    public let week: WeeklyReviewWeek
    public let homeWorkouts: Int
    public let briskWalks: Int
    public let homeWorkoutTarget: Int
    public let briskWalkTarget: Int
    public let manualTicks: [MovementTick]
    public let healthWorkouts: [Movement]

    public init(
        week: WeeklyReviewWeek,
        homeWorkouts: Int,
        briskWalks: Int,
        homeWorkoutTarget: Int,
        briskWalkTarget: Int,
        manualTicks: [MovementTick],
        healthWorkouts: [Movement]
    ) {
        self.week = week
        self.homeWorkouts = homeWorkouts
        self.briskWalks = briskWalks
        self.homeWorkoutTarget = homeWorkoutTarget
        self.briskWalkTarget = briskWalkTarget
        self.manualTicks = manualTicks
        self.healthWorkouts = healthWorkouts
    }

    public func count(for kind: MovementKind) -> Int {
        switch kind {
        case .homeWorkout: homeWorkouts
        case .briskWalk: briskWalks
        }
    }

    public func target(for kind: MovementKind) -> Int {
        switch kind {
        case .homeWorkout: homeWorkoutTarget
        case .briskWalk: briskWalkTarget
        }
    }

    public func hasManualTick(_ kind: MovementKind, onDayKey dayKey: String) -> Bool {
        manualTicks.contains { $0.kind == kind && $0.dayKey == dayKey }
    }

    public func hasHealthWorkout(
        _ kind: MovementKind,
        onDayKey dayKey: String,
        calendar: Calendar = .current
    ) -> Bool {
        healthWorkouts.contains {
            $0.kind == kind && calendar.civilDayKey(for: $0.timestamp) == dayKey
        }
    }
}

extension HealthStore {
    static let createMovementsTableSQL = """
        CREATE TABLE "movements" (
            "id" TEXT PRIMARY KEY NOT NULL ON CONFLICT REPLACE DEFAULT (uuid()),
            "timestamp" TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
            "kind" TEXT NOT NULL DEFAULT 'home_workout',
            "durationSeconds" REAL NOT NULL DEFAULT 0,
            "hkUUID" TEXT
        ) STRICT;
        CREATE INDEX "movements_timestamp" ON "movements" ("timestamp");
        CREATE INDEX "movements_hkUUID" ON "movements" ("hkUUID");
        """

    static let createMovementTicksTableSQL = """
        CREATE TABLE "movementTicks" (
            "id" TEXT PRIMARY KEY NOT NULL ON CONFLICT REPLACE DEFAULT (uuid()),
            "dayKey" TEXT NOT NULL DEFAULT '1970-01-01',
            "kind" TEXT NOT NULL DEFAULT 'home_workout',
            "createdAt" TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
        ) STRICT;
        CREATE INDEX "movementTicks_dayKey" ON "movementTicks" ("dayKey");
        """
}
