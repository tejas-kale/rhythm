# Rhythm

A personal SwiftUI journal for iPhone and Mac. See [the v2 spec](spec.md) and [glossary](GLOSSARY.md).

Generate the Xcode project with XcodeGen, then open it in Xcode.

```sh
cd Apps
xcodegen generate
open Rhythm.xcodeproj
```

Choose the `RhythmIOS` scheme for iPhone or `RhythmMac` for macOS. The apps share the `RhythmCore` persistence and `RhythmUI` packages. Use Xcode's Test action on `RhythmMac` for the shared Core tests and on `RhythmIOS` for the iPhone simulator UI tests.

Signed device and Mac builds use the private CloudKit database in `iCloud.com.tejaskale.healthtracker`. The app uses that container on both platforms. Local development on an iOS simulator works without provisioning or an iCloud account. To run an unsigned Mac build against a local store, launch with `RHYTHM_LOCAL_ONLY=1`.

## Installed app compatibility

Rhythm uses the existing iOS and macOS bundle ID `com.tejaskale.healthtracker` and its CloudKit entitlement so signed updates keep their app identity, data container, and private CloudKit database. Changing the bundle ID after a build has been uploaded requires a separate App Store Connect app record. A different CloudKit container would require an Apple Developer association with the App ID, updated provisioning and entitlements, and a migration plan for the private records.

Existing installations continue to use `Application Support/Health Tracker/health-tracker.sqlite`. Fresh installations use `Application Support/Rhythm/rhythm.sqlite`. Persisted `healthTracker.*` backup and Apple Health preferences keep their original keys.

New exports and automatic backups use the `rhythm-` prefix. Automatic backup retention counts existing `health-tracker-YYYY-MM-DD.sqlite` snapshots together with new snapshots by date.
