import Foundation
import SQLiteData

public enum HealthRecordSource: String, Sendable {
    case manual, healthkit
}

public enum MovementKind: String, Sendable {
    case workout, steps
}

@Table("movements")
public struct Movement: Identifiable, Sendable {
    public let id: UUID
    public var timestamp: Date
    public var kindValue: String
    public var activity: String
    public var durationSeconds: Double?
    public var distanceMeters: Double?
    public var steps: Int?
    public var note: String?
    public var sourceValue: String
    public var hkUUID: UUID?

    public var kind: MovementKind? { MovementKind(rawValue: kindValue) }
    public var source: HealthRecordSource? { HealthRecordSource(rawValue: sourceValue) }

    public init(
        id: UUID = UUID(),
        timestamp: Date,
        kind: MovementKind = .workout,
        activity: String,
        durationSeconds: Double? = nil,
        distanceMeters: Double? = nil,
        steps: Int? = nil,
        note: String? = nil,
        source: HealthRecordSource = .manual,
        hkUUID: UUID? = nil
    ) {
        self.id = id
        self.timestamp = timestamp
        self.kindValue = kind.rawValue
        self.activity = activity
        self.durationSeconds = durationSeconds
        self.distanceMeters = distanceMeters
        self.steps = steps
        self.note = note
        self.sourceValue = source.rawValue
        self.hkUUID = hkUUID
    }
}
