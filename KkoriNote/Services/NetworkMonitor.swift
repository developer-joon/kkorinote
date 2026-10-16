import Foundation
import Network
import Observation

/// 오프라인 배너 표시용 (FEATURE_SPEC §0.1).
@Observable
final class NetworkMonitor {
    private(set) var isOnline = true
    @ObservationIgnored private let monitor = NWPathMonitor()

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let online = path.status == .satisfied
            Task { @MainActor in self?.isOnline = online }
        }
        monitor.start(queue: DispatchQueue(label: "kkori.network"))
    }

    deinit { monitor.cancel() }
}
