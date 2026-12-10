import DarwinMetrics
import Foundation

public struct PortStopPlan: Sendable {
    public let selectedCount: Int
    public let endpoints: [SocketReading]
    public var owners: [SocketReading] {
        var seen = Set<ProcessID>()
        return endpoints.filter { seen.insert($0.owner).inserted }
    }
}

public struct PortStopResult: Sendable {
    public let requested: Int
    public let skipped: Int
    /// Processes confirmed gone shortly after the request. The rest ignored or are slow to honour SIGTERM.
    public let exited: Int
    public var stillRunning: Int { requested - exited }
}

public actor PortActions {
    public init() {}

    public func prepare(_ selected: [SocketReading]) -> PortStopPlan {
        var eligibility: [ProcessID: Bool] = [:]
        let endpoints = selected.filter { row in
            if let canStop = eligibility[row.owner] { return canStop }
            let allowed = gs_can_stop_listener(row.owner.pid, row.owner.started)
            eligibility[row.owner] = allowed
            return allowed
        }
        return .init(selectedCount: selected.count, endpoints: endpoints)
    }

    public func confirm(_ plan: PortStopPlan) async -> PortStopResult {
        let current = Set(await SystemProvider().ports().sockets)
        var signalled: [ProcessID] = []
        for (owner, endpoints) in Dictionary(grouping: plan.endpoints, by: \.owner) {
            guard endpoints.contains(where: current.contains) else { continue }
            if gs_stop_listener(owner.pid, owner.started) { signalled.append(owner) }
        }
        // Give well-behaved servers a moment to shut down, then report what actually happened.
        var remaining = signalled
        let provider = SystemProvider()
        for _ in 0..<20 where !remaining.isEmpty {
            remaining = await remaining.asyncFilter { await provider.process($0) != nil }
            if !remaining.isEmpty { try? await Task.sleep(for: .milliseconds(100)) }
        }
        return .init(requested: signalled.count, skipped: plan.owners.count - signalled.count,
                     exited: signalled.count - remaining.count)
    }
}

private extension Array {
    func asyncFilter(_ keep: (Element) async -> Bool) async -> [Element] {
        var result: [Element] = []
        for element in self where await keep(element) { result.append(element) }
        return result
    }
}
