#if os(iOS)
import Foundation
import RhythmCore
@preconcurrency import HealthKit
import Observation
import OSLog

@MainActor
@Observable
public final class AppleHealthAccess {
    public static let shared = AppleHealthAccess()

    public let isAvailable = HKHealthStore.isHealthDataAvailable()
    public private(set) var hasRequestedAccess = UserDefaults.standard.bool(forKey: AppleHealthAccess.requestKey)
    public private(set) var isRefreshing = false
    public private(set) var refreshMessage: String?

    @ObservationIgnored private let healthKit = HKHealthStore()
    @ObservationIgnored private var store: HealthStore?
    @ObservationIgnored private var observers: [HKObserverQuery] = []
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var pendingObserverRefresh = false

    private static let requestKey = "healthTracker.appleHealthAccessRequested"
    private let logger = Logger(subsystem: "com.tejaskale.rhythm", category: "HealthKit")

    private init() {}

    func configure(store: HealthStore) {
        guard self.store == nil else { return }
        self.store = store
        if hasRequestedAccess {
            observeChanges()
        }
    }

    public func requestAccess() async throws {
        guard isAvailable else { return }
        let readTypes = Set<HKObjectType>(observedTypes)
        try await healthKit.requestAuthorization(toShare: [], read: readTypes)
        UserDefaults.standard.set(true, forKey: Self.requestKey)
        hasRequestedAccess = true
        observeChanges()
        await refresh()
    }

    public func refresh() async {
        guard isAvailable, hasRequestedAccess, let store else { return }
        if let refreshTask {
            await refreshTask.value
            return
        }

        let task = Task {
            isRefreshing = true
            defer { isRefreshing = false }
            repeat {
                pendingObserverRefresh = false
                await importChanges(into: store)
            } while pendingObserverRefresh
        }
        refreshTask = task
        await task.value
        refreshTask = nil
    }

    private var observedTypes: [HKSampleType] {
        [.workoutType()]
    }

    private func observeChanges() {
        #if !targetEnvironment(simulator)
        guard isAvailable, observers.isEmpty else { return }
        for type in observedTypes {
            let observer = HKObserverQuery(sampleType: type, predicate: nil) { [weak self] _, completion, error in
                let finished = ObserverCompletion(handler: completion)
                Task { @MainActor in
                    if error == nil, let self {
                        if self.refreshTask != nil {
                            self.pendingObserverRefresh = true
                        }
                        await self.refresh()
                    }
                    finished.handler()
                }
            }
            observers.append(observer)
            healthKit.execute(observer)
            Task {
                do {
                    try await healthKit.enableBackgroundDelivery(for: type, frequency: .hourly)
                } catch {
                    logger.warning("Apple Health background delivery could not start.")
                }
            }
        }
        #endif
    }

    private func importChanges(into store: HealthStore) async {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        guard let backfill = calendar.date(byAdding: .day, value: -29, to: today) else { return }

        refreshMessage = nil
        await runQuery {
            try await importAnchored(.workout, from: backfill, into: store, predicate: {
                .workout($0)
            }, batch: { workouts in
                .workouts(workouts.map { workout in
                    Movement(
                        id: workout.uuid, timestamp: workout.startDate,
                        activity: workout.workoutActivityType.journalName,
                        durationSeconds: workout.duration,
                        distanceMeters: workout.totalDistance?.doubleValue(for: .meter()),
                        source: .healthkit, hkUUID: workout.uuid
                    )
                })
            })
        }
    }

    private func runQuery(_ action: () async throws -> Void) async {
        do {
            try await action()
        } catch let error as HKError where error.code == .errorNoData {
        } catch let error as HKError where error.code == .errorDatabaseInaccessible {
            refreshMessage = "Apple Health will refresh when your iPhone is unlocked."
        } catch {
            if refreshMessage == nil {
                refreshMessage = "Apple Health couldn’t refresh. Pull down to try again."
            }
            logger.error("An Apple Health import failed.")
        }
    }

    private func importAnchored<Sample: HKSample>(
        _ kind: AppleHealthDataKind,
        from backfill: Date,
        into store: HealthStore,
        predicate: (NSPredicate) -> HKSamplePredicate<Sample>,
        batch: ([Sample]) -> AppleHealthBatch
    ) async throws {
        let checkpoint = try store.appleHealthCheckpoint(for: kind)
        let start = checkpoint?.startDate ?? backfill
        let anchor = try checkpoint.flatMap {
            try NSKeyedUnarchiver.unarchivedObject(ofClass: HKQueryAnchor.self, from: $0.anchorData)
        }
        let query = HKAnchoredObjectQueryDescriptor(
            predicates: [predicate(HKQuery.predicateForSamples(withStart: start, end: nil))],
            anchor: anchor
        )
        let result = try await query.result(for: healthKit)
        // HealthKit returns an empty result when the person hasn’t allowed reads.
        // Leave the initial backfill open until data is available.
        guard checkpoint != nil || !result.addedSamples.isEmpty || !result.deletedObjects.isEmpty else { return }
        let anchorData = try NSKeyedArchiver.archivedData(withRootObject: result.newAnchor, requiringSecureCoding: true)
        try store.applyAppleHealthBatch(
            batch(result.addedSamples),
            deleting: result.deletedObjects.map(\.uuid),
            checkpoint: AppleHealthCheckpoint(startDate: start, anchorData: anchorData)
        )
    }

    private struct ObserverCompletion: @unchecked Sendable {
        let handler: HKObserverQueryCompletionHandler
    }
}

private extension HKWorkoutActivityType {
    var journalName: String {
        switch self {
        case .walking: "Walking"
        case .running: "Running"
        case .cycling: "Cycling"
        case .traditionalStrengthTraining, .functionalStrengthTraining: "Resistance training"
        case .swimming: "Swimming"
        case .hiking: "Hiking"
        case .yoga: "Yoga"
        case .pilates: "Pilates"
        case .rowing: "Rowing"
        case .elliptical: "Elliptical"
        case .dance: "Dance"
        case .highIntensityIntervalTraining: "High intensity interval training"
        case .crossTraining: "Cross-training"
        case .tennis: "Tennis"
        case .soccer: "Football"
        case .basketball: "Basketball"
        case .golf: "Golf"
        default: "Workout"
        }
    }
}
#endif
