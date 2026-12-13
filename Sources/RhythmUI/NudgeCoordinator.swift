#if os(iOS)
import Foundation
import Observation
import OSLog
import RhythmCore
import UserNotifications

@MainActor
@Observable
public final class NudgeCoordinator: NSObject, UNUserNotificationCenterDelegate {
    public static let shared = NudgeCoordinator()

    private static let preferenceKey = "rhythm.nudges.eveningReminder"
    private static let logger = Logger(subsystem: "com.tejaskale.rhythm", category: "Nudges")

    private(set) var preferences: NudgePreferences
    private(set) var authorization = UNAuthorizationStatus.notDetermined
    var shouldOpenLogEating = false

    @ObservationIgnored private let center = UNUserNotificationCenter.current()
    @ObservationIgnored private var store: HealthStore?
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var needsRefresh = false

    private override init() {
        preferences = Self.load(NudgePreferences.self, for: Self.preferenceKey) ?? NudgePreferences()
        super.init()
    }

    public func install() {
        center.delegate = self
        center.setNotificationCategories([])
    }

    func configure(store: HealthStore) {
        self.store = store
        refresh()
    }

    func observeJournal(_ store: HealthStore) async {
        configure(store: store)
        do {
            for try await _ in store.nudgeJournalUpdates() {
                refresh()
            }
        } catch is CancellationError {
        } catch {
            Self.logger.error("Couldn’t observe journal changes for reminders.")
        }
    }

    func refresh() {
        needsRefresh = true
        guard refreshTask == nil else { return }
        refreshTask = Task { [weak self] in
            await self?.reconcileUntilSettled()
        }
    }

    func refreshAuthorization() async {
        authorization = await center.notificationSettings().authorizationStatus
    }

    func requestAuthorization() async throws {
        _ = try await center.requestAuthorization(options: [.alert, .sound])
        await refreshAuthorization()
        refresh()
    }

    func setEnabled(_ enabled: Bool) {
        preferences.isEnabled = enabled
        savePreferences()
    }

    func setTime(_ time: NudgeClockTime) {
        preferences.time = time
        savePreferences()
    }

    private var canNotify: Bool {
        switch authorization {
        case .authorized, .provisional, .ephemeral: true
        default: false
        }
    }

    private func savePreferences() {
        Self.save(preferences, for: Self.preferenceKey)
        refresh()
    }

    private func reconcileUntilSettled() async {
        while needsRefresh {
            needsRefresh = false
            await reconcile()
        }
        refreshTask = nil
    }

    private func reconcile() async {
        await refreshAuthorization()

        guard canNotify, preferences.isEnabled else {
            center.removeAllPendingNotificationRequests()
            if !preferences.isEnabled {
                center.removeAllDeliveredNotifications()
            }
            return
        }

        guard let store else { return }

        let now = Date()
        let calendar = Calendar.current
        let currentPreferences = preferences
        let reminders = await Task.detached(priority: .utility) {
            (try? store.scheduledEveningReminders(
                after: now,
                preferences: currentPreferences,
                calendar: calendar
            )) ?? []
        }.value

        let requests = await center.pendingNotificationRequests()
        let wanted = Dictionary(uniqueKeysWithValues: reminders.map { ($0.id, $0) })
        let existing = Dictionary(uniqueKeysWithValues: requests.compactMap { request in
            Self.occurrence(from: request).map { (request.identifier, $0) }
        })

        let stalePendingIDs = requests.map(\.identifier).filter { wanted[$0] == nil }
        if !stalePendingIDs.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: stalePendingIDs)
        }

        for reminder in reminders where existing[reminder.id] != reminder {
            let content = UNMutableNotificationContent()
            content.title = "Evening reminder"
            content.body = "No Intake logged today."
            content.sound = .default
            content.userInfo = [
                "nudgeDay": reminder.day.timeIntervalSince1970,
                "nudgeTime": reminder.delivery.timeIntervalSince1970,
            ]
            var components = calendar.dateComponents(
                [.year, .month, .day, .hour, .minute, .second],
                from: reminder.delivery
            )
            components.timeZone = calendar.timeZone
            components.calendar = calendar
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            do {
                try await center.add(UNNotificationRequest(identifier: reminder.id, content: content, trigger: trigger))
            } catch {
                Self.logger.error("Couldn’t schedule evening reminder.")
            }
        }

        await removeStaleDeliveredNotifications(store: store, calendar: calendar)
    }

    private func removeStaleDeliveredNotifications(store: HealthStore, calendar: Calendar) async {
        let delivered = await center.deliveredNotifications()
        var staleIDs: [String] = []
        var eveningOccurrences: [NudgeOccurrence] = []

        for notification in delivered {
            if let occurrence = Self.occurrence(from: notification.request) {
                eveningOccurrences.append(occurrence)
            } else {
                staleIDs.append(notification.request.identifier)
            }
        }

        if !eveningOccurrences.isEmpty {
            let completedIDs = await Task.detached(priority: .utility) {
                eveningOccurrences.compactMap { occurrence -> String? in
                    (try? store.hasIntake(on: occurrence.day, calendar: calendar)) == true ? occurrence.id : nil
                }
            }.value
            staleIDs.append(contentsOf: completedIDs)
        }

        if !staleIDs.isEmpty {
            center.removeDeliveredNotifications(withIdentifiers: staleIDs)
        }
    }

    public nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        guard let occurrence = Self.occurrence(from: notification.request) else { return [] }
        return await present(occurrence)
    }

    public nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        guard let occurrence = Self.occurrence(from: response.notification.request) else { return }
        await handleResponse(occurrence, action: response.actionIdentifier)
    }

    private func present(_ occurrence: NudgeOccurrence) -> UNNotificationPresentationOptions {
        guard preferences.isEnabled else { return [] }
        if (try? store?.hasIntake(on: occurrence.day)) == true {
            return []
        }
        return [.banner, .list, .sound]
    }

    private func handleResponse(_ occurrence: NudgeOccurrence, action: String) {
        center.removeDeliveredNotifications(withIdentifiers: [occurrence.id])
        if action == UNNotificationDefaultActionIdentifier {
            shouldOpenLogEating = true
        }
        refresh()
    }

    private nonisolated static func occurrence(from request: UNNotificationRequest) -> NudgeOccurrence? {
        let info = request.content.userInfo
        guard request.identifier.hasPrefix(NudgeOccurrence.eveningIdentifierPrefix),
              let day = info["nudgeDay"] as? Double,
              let delivery = info["nudgeTime"] as? Double else {
            return nil
        }
        return NudgeOccurrence(
            id: request.identifier,
            day: Date(timeIntervalSince1970: day),
            delivery: Date(timeIntervalSince1970: delivery)
        )
    }

    private static func load<Value: Decodable>(_ type: Value.Type, for key: String) -> Value? {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(type, from: $0) }
    }

    private static func save<Value: Encodable>(_ value: Value, for key: String) {
        if let data = try? JSONEncoder().encode(value) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}
#endif
