import Foundation
import GRDB
import SQLiteData

extension HealthStore {
    public func saveMovement(_ movement: Movement) throws {
        try database.write { db in
            try Movement.upsert { movement }.execute(db)
        }
    }

    public func movements() throws -> [Movement] {
        try database.read(Self.fetchMovements)
    }

    static func fetchMovements(_ db: Database) throws -> [Movement] {
        let movements = try Movement.order { ($0.timestamp.desc(), $0.id.asc()) }.fetchAll(db)
        return Movement.resolvingAppleHealthWorkouts(in: movements)
    }
}
