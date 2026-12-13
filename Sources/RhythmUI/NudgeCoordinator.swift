#if os(iOS)
import Foundation
import RhythmCore

@MainActor
public final class NudgeCoordinator {
    public static let shared = NudgeCoordinator()

    private init() {}

    public func install() {}

    func configure(store: HealthStore) {}
}
#endif
