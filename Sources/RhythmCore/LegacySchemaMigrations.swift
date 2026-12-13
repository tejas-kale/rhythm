import Foundation
import GRDB
import SQLiteData

/// Preserves v1 schema migrations so existing stores keep their tables and data
/// untouched until the v2 migration exports and drops them.
extension HealthStore {
    private static let legacyProgramSingletonID = UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1))

    static func registerLegacyProgramMigration(in migrator: inout DatabaseMigrator) {
        migrator.registerMigration("createProgram") { db in
            try db.execute(sql: """
                CREATE TABLE "programs" (
                    "id" TEXT PRIMARY KEY NOT NULL ON CONFLICT REPLACE DEFAULT (uuid()),
                    "phase" INTEGER NOT NULL DEFAULT 1,
                    "startedAt" TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
                    "phaseStartedAt" TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
                ) STRICT
                """)
            let now = Date()
            try #sql("""
                INSERT INTO "programs" ("id", "phase", "startedAt", "phaseStartedAt")
                VALUES (\(legacyProgramSingletonID), 1, \(now), \(now))
                """)
                .execute(db)
        }
    }

    static func registerLegacyProgressionMigration(in migrator: inout DatabaseMigrator) {
        migrator.registerMigration("recordProgramPhaseTransitions") { db in
            try db.execute(sql: """
                ALTER TABLE "programs" ADD COLUMN "deferredUntil" TEXT;
                ALTER TABLE "programs" ADD COLUMN "focus" INTEGER;
                ALTER TABLE "programs" ADD COLUMN "focusUntil" TEXT;
                CREATE TABLE "phaseTransitions" (
                    "id" TEXT PRIMARY KEY NOT NULL ON CONFLICT REPLACE DEFAULT (uuid()),
                    "occurredAt" TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
                    "phase" INTEGER NOT NULL DEFAULT 1
                ) STRICT;
                CREATE INDEX "phaseTransitions_occurredAt" ON "phaseTransitions" ("occurredAt");
                INSERT INTO "phaseTransitions" ("id", "occurredAt", "phase")
                SELECT "id", "phaseStartedAt", "phase" FROM "programs";
                """)
        }
    }

    static func registerLegacyPlantSpeciesMigration(in migrator: inout DatabaseMigrator) {
        migrator.registerMigration("createPlantSpeciesEdits") { db in
            try db.execute(sql: """
                CREATE TABLE "plantSpeciesEdits" (
                    "id" TEXT PRIMARY KEY NOT NULL ON CONFLICT REPLACE DEFAULT (uuid()),
                    "speciesID" TEXT NOT NULL DEFAULT '',
                    "name" TEXT,
                    "mergedInto" TEXT,
                    "aliases" TEXT NOT NULL DEFAULT '[]'
                ) STRICT
                """)
        }
    }

    static func registerLegacyDailyCheckInMigration(in migrator: inout DatabaseMigrator) {
        migrator.registerMigration("createDailyCheckIns") { db in
            try db.execute(sql: """
                CREATE TABLE "dailyCheckIns" (
                    "id" TEXT PRIMARY KEY NOT NULL ON CONFLICT REPLACE DEFAULT (uuid()),
                    "day" TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
                    "dayKey" TEXT NOT NULL DEFAULT '',
                    "states" TEXT NOT NULL DEFAULT '[]',
                    "cravings" TEXT,
                    "reflection" TEXT,
                    "fastingStartedAt" TEXT,
                    "fastingEndedAt" TEXT
                ) STRICT;
                CREATE INDEX "dailyCheckIns_dayKey" ON "dailyCheckIns" ("dayKey");
                """)
        }
    }

    static func registerLegacySavedDishMigration(in migrator: inout DatabaseMigrator) {
        migrator.registerMigration("createSavedDishes") { db in
            try db.execute(sql: """
                CREATE TABLE "savedDishes" (
                    "id" TEXT PRIMARY KEY NOT NULL ON CONFLICT REPLACE DEFAULT (uuid()),
                    "name" TEXT NOT NULL DEFAULT '',
                    "nameKey" TEXT NOT NULL DEFAULT '',
                    "kind" TEXT NOT NULL DEFAULT 'meal',
                    "liquidSugar" INTEGER NOT NULL DEFAULT 0,
                    "wholeFood" INTEGER,
                    "fermentedServing" INTEGER NOT NULL DEFAULT 0,
                    "breaksFast" INTEGER NOT NULL DEFAULT 1,
                    "plantSpecies" TEXT NOT NULL DEFAULT '[]',
                    "lastUsedAt" TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
                ) STRICT;
                CREATE INDEX "savedDishes_nameKey" ON "savedDishes" ("nameKey");
                CREATE INDEX "savedDishes_lastUsedAt" ON "savedDishes" ("lastUsedAt");
                """)
        }
    }

    static func registerLegacyDietaryProfileMigration(in migrator: inout DatabaseMigrator) {
        migrator.registerMigration("createDietaryProfile") { db in
            try db.execute(sql: """
                CREATE TABLE "dietaryProfiles" (
                    "id" TEXT PRIMARY KEY NOT NULL ON CONFLICT REPLACE DEFAULT (uuid()),
                    "text" TEXT NOT NULL DEFAULT ''
                ) STRICT
                """)
        }
    }
}
