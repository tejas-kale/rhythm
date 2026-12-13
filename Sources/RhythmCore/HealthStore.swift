import Foundation
public import GRDB
import SQLiteData

public final class HealthStore: Sendable {
    public let database: any DatabaseWriter
    public let databaseURL: URL
    public let syncEngine: SyncEngine?
    public let cloudKitSetupFailed: Bool

    public init(databaseURL: URL, cloudKitContainer: String? = nil) throws {
        self.databaseURL = databaseURL
        try FileManager.default.createDirectory(
            at: databaseURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let database = try DatabasePool(path: databaseURL.path)
        self.database = database

        var migrator = DatabaseMigrator()
        Self.registerLegacyProgramMigration(in: &migrator)
        migrator.registerHealthMetricsMigration()
        Self.registerLegacyProgressionMigration(in: &migrator)
        Self.registerIntakeMigration(in: &migrator)
        Self.registerLegacyPlantSpeciesMigration(in: &migrator)
        Self.registerLegacyDailyCheckInMigration(in: &migrator)
        migrator.registerAppleHealthMigration()
        Self.registerWeeklyReviewMigration(in: &migrator)
        Self.registerLegacySavedDishMigration(in: &migrator)
        Self.registerLegacyDietaryProfileMigration(in: &migrator)
        try migrator.migrate(database)

        if let cloudKitContainer {
            do {
                syncEngine = try SyncEngine(
                    for: database,
                    tables: Movement.self, Intake.self, WeeklyReview.self,
                    containerIdentifier: cloudKitContainer,
                    startImmediately: false
                )
                cloudKitSetupFailed = false
            } catch {
                syncEngine = nil
                cloudKitSetupFailed = true
            }
        } else {
            syncEngine = nil
            cloudKitSetupFailed = false
        }
    }
}
