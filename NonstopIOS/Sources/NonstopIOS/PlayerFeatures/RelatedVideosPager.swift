import NonstopIOSCore
import Observation

@MainActor
@Observable
final class RelatedVideosPager {
    typealias Sleep = @Sendable (Duration) async throws -> Void

    private(set) var isLoading = false
    private(set) var cursor: RelatedVideosCursor?
    private(set) var settledLoads = 0
    var canLoadMore: Bool { cursor != nil }

    private let api: any RelatedVideosFetching
    private let sleep: Sleep
    private var generation = 0
    static let maxPagesPerLoad = 3
    static let retryDelays: [Duration] = [.seconds(1), .seconds(3)]

    init(api: any RelatedVideosFetching, sleep: @escaping Sleep = { try await Task.sleep(for: $0) }) {
        self.api = api
        self.sleep = sleep
    }

    func reset(to cursor: RelatedVideosCursor?) {
        generation += 1
        settledLoads += 1
        self.cursor = cursor
        isLoading = false
    }

    func loadMore(excluding listedIds: Set<String>) async -> [Video] {
        guard !isLoading else { return [] }
        isLoading = true
        let loadGeneration = generation
        defer {
            if generation == loadGeneration {
                isLoading = false
                settledLoads += 1
            }
        }
        var knownIds = listedIds
        for _ in 0..<Self.maxPagesPerLoad {
            guard let current = cursor else { return [] }
            guard let batch = await fetchPage(after: current) else {
                if generation == loadGeneration && !Task.isCancelled { cursor = nil }
                return []
            }
            guard generation == loadGeneration else { return [] }
            cursor = batch.next
            let fresh = batch.videos.filter { knownIds.insert($0.id).inserted }
            if !fresh.isEmpty { return fresh }
        }
        cursor = nil
        return []
    }

    private func fetchPage(after cursor: RelatedVideosCursor) async -> RelatedVideosBatch? {
        let delaysBeforeAttempt: [Duration?] = [nil] + Self.retryDelays
        for delay in delaysBeforeAttempt {
            if let delay {
                do { try await sleep(delay) } catch { return nil }
            }
            guard !Task.isCancelled else { return nil }
            do {
                return try await api.fetchRelatedVideos(after: cursor)
            } catch {
                continue
            }
        }
        return nil
    }
}
