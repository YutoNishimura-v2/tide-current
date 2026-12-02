import Foundation
import OSLog

public struct MSILCurrentClient: Sendable {
    public struct Batch: Sendable {
        public let predictions: [MSILCurrent.Prediction]
        public let isSample: Bool
        public let savedAt: Date?

        public init(predictions: [MSILCurrent.Prediction], isSample: Bool, savedAt: Date? = nil) {
            self.predictions = predictions
            self.isSample = isSample
            self.savedAt = savedAt
        }
    }

    public enum LoadError: Error {
        case unavailableSample, unsuccessfulResponse, upstreamUnavailable
    }

    private let bundle: Bundle
    private let session: URLSession
    private static let hourlyCache = HourlyCache()
    private var relayBaseURL: String { bundle.object(forInfoDictionaryKey: "MSILRelayBaseURL") as? String ?? "" }

    public init(bundle: Bundle = .main, session: URLSession = .shared) {
        self.bundle = bundle
        self.session = session
    }

    public func tokyoBaySample() throws -> Batch {
        guard let url = bundle.url(forResource: "current-sample-tokyo-bay", withExtension: "json") else {
            throw LoadError.unavailableSample
        }
        let points = try MSILCurrent.parse(Data(contentsOf: url))
        return Batch(predictions: [.init(time: "202611270600", points: points)], isSample: true)
    }

    public func areas() async throws -> [MSILCurrentArea] {
        [.tokyoBay]
    }

    public func current(in area: MSILCurrentArea, now: Date = .now, allowSample: Bool = true) async throws -> Batch {
        do {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.calendar = Calendar(identifier: .gregorian)
            formatter.timeZone = TimeZone(secondsFromGMT: 9 * 3600)
            formatter.dateFormat = "yyyyMMddHH'00'"
            let requests = try (0...2).map { hour in
                let time = formatter.string(from: now.addingTimeInterval(Double(hour) * 3600))
                return (time, try MSILCurrent.request(areaCode: area.id, time: time, relayBaseURL: relayBaseURL))
            }
            async let current = fetchSlot(time: requests[0].0, request: requests[0].1)
            async let next = fetchSlot(time: requests[1].0, request: requests[1].1)
            async let later = fetchSlot(time: requests[2].0, request: requests[2].1)
            let slots = try await [current, next, later]
            try Task.checkCancellation()
            let savedAt = await Self.hourlyCache.saveRecent(slots, areaCode: area.id)
            return Batch(predictions: slots.map(\.prediction), isSample: false, savedAt: savedAt)
        } catch {
            try Task.checkCancellation()
            guard allowSample, area.id == CurrentMapDay.areaCode else { throw error }
            return try tokyoBaySample()
        }
    }

    /// Read the last three live slots saved by `current(in:)` without requesting data.
    public func cachedCurrent(in area: MSILCurrentArea) async -> Batch? {
        guard let cached = await Self.hourlyCache.snapshot(key: "recent-\(area.id).json") else { return nil }
        return Batch(predictions: cached.predictions, isSample: false, savedAt: cached.savedAt)
    }

    public func hourly(in area: MSILCurrentArea, day: String) async throws -> Batch {
        let times = try CurrentMapDay.hourlyTimes(for: day)
        let cacheKey = try CurrentMapDay.cacheKey(for: day, areaCode: area.id)
        let requests = try times.map {
            try MSILCurrent.request(areaCode: area.id, time: $0, relayBaseURL: relayBaseURL)
        }
        let batch = try await Self.hourlyCache.load(key: cacheKey, areaCode: area.id, times: times,
                                                   requests: requests, client: self)
        try Task.checkCancellation()
        return batch
    }

    /// Only the first three hours of the following day are needed for the home countdown.
    public func earlyHours(in area: MSILCurrentArea, day: String, reusing recent: Batch) async throws
        -> [MSILCurrent.Prediction] {
        let times = try CurrentMapDay.hourlyTimes(for: day).prefix(3)
        let cached = await cachedHourly(in: area, day: day)
        let known = Dictionary((cached + recent.predictions).map { ($0.time, $0) },
                               uniquingKeysWith: { _, recent in recent })
        var predictions: [MSILCurrent.Prediction] = []
        for time in times {
            try Task.checkCancellation()
            if let prediction = known[time] {
                predictions.append(prediction)
            } else {
                let request = try MSILCurrent.request(areaCode: area.id, time: time, relayBaseURL: relayBaseURL)
                predictions.append(try await fetch(time: time, request: request))
            }
        }
        return predictions
    }

    /// Read the completed hourly slots without requesting data or substituting the fixture.
    public func cachedHourly(in area: MSILCurrentArea, day: String) async -> [MSILCurrent.Prediction] {
        guard let key = try? CurrentMapDay.cacheKey(for: day, areaCode: area.id) else { return [] }
        return await Self.hourlyCache.predictions(key: key)
    }

    public func cachedMap(in area: MSILCurrentArea, day: String) async -> (predictions: [MSILCurrent.Prediction], savedAt: Date)? {
        guard let key = try? CurrentMapDay.cacheKey(for: day, areaCode: area.id) else { return nil }
        if let daily = await Self.hourlyCache.snapshot(key: key) { return daily }
        guard let recent = await Self.hourlyCache.snapshot(key: "recent-\(area.id).json") else { return nil }
        let prefix = day.replacingOccurrences(of: "-", with: "")
        let predictions = recent.predictions.filter { $0.time.hasPrefix(prefix) }
        return predictions.isEmpty ? nil : (predictions, recent.savedAt)
    }

    /// Read or request the hourly slot containing the catch in Japan time.
    /// The fixture is only applicable to the slot it actually represents.
    public func catchHour(in area: MSILCurrentArea, on day: String, hour: Int) async throws -> Batch? {
        let times = try CurrentMapDay.hourlyTimes(for: day)
        guard times.indices.contains(hour) else { return nil }
        let time = times[hour]
        let cacheKey = try CurrentMapDay.cacheKey(for: day, areaCode: area.id)
        if let cached = await Self.hourlyCache.prediction(key: cacheKey, time: time) {
            return Batch(predictions: [cached], isSample: false)
        }
        if var request = try? MSILCurrent.request(areaCode: area.id, time: time,
                                                 relayBaseURL: relayBaseURL) {
            request.timeoutInterval = 5
            if let prediction = try? await fetch(time: time, request: request) {
                return Batch(predictions: [prediction], isSample: false)
            }
            try Task.checkCancellation()
        }
        guard area.id == CurrentMapDay.areaCode else { return nil }
        let sample = try tokyoBaySample()
        return sample.predictions.first?.time == time ? sample : nil
    }

    private func fetch(time: String, request: URLRequest) async throws -> MSILCurrent.Prediction {
        try await fetchSlot(time: time, request: request).prediction
    }

    private struct FetchedSlot: Sendable {
        let prediction: MSILCurrent.Prediction
        let data: Data
    }

    private func fetchSlot(time: String, request: URLRequest) async throws -> FetchedSlot {
        let data = try await responseData(for: request)
        do {
            return try FetchedSlot(prediction: .init(time: time, points: MSILCurrent.parse(data)), data: data)
        } catch {
            Logger(subsystem: "TideCurrent", category: "MSILCurrentClient")
                .error("current parse failed time=\(time, privacy: .public) bytes=\(data.count) error=\(String(describing: error), privacy: .public)")
            throw error
        }
    }

    private func responseData(for request: URLRequest, retryClientRateLimit: Bool = false) async throws -> Data {
        try await MSILTransport.responseData(for: request, session: session,
                                             retryClientRateLimit: retryClientRateLimit)
    }

    private actor HourlyCache {
        private struct Flight {
            let task: Task<Batch, Error>
            var waiters: Set<UUID>
        }

        private var inFlight: [String: Flight] = [:]
        private var recent: (areaCode: String, entries: [String: Data])?
        private var directory: URL {
            URL.cachesDirectory.appendingPathComponent("TokyoBayHourly", isDirectory: true)
        }

        private func entries(at file: URL) -> [String: Data] {
            guard let data = try? Data(contentsOf: file),
                  let entries = try? JSONDecoder().decode([String: Data].self, from: data) else { return [:] }
            return entries
        }

        func saveRecent(_ slots: [FetchedSlot], areaCode: String) -> Date? {
            guard !Task.isCancelled else { return nil }
            let file = directory.appendingPathComponent("recent-\(areaCode).json")
            let entries = Dictionary(slots.map { ($0.prediction.time, $0.data) },
                                     uniquingKeysWith: { _, last in last })
            recent = (areaCode, entries)
            return save(entries, to: file)
        }

        func prediction(key: String, time: String) -> MSILCurrent.Prediction? {
            guard let data = entries(at: directory.appendingPathComponent(key))[time],
                  let points = try? MSILCurrent.parse(data) else { return nil }
            return .init(time: time, points: points)
        }

        func predictions(key: String) -> [MSILCurrent.Prediction] {
            entries(at: directory.appendingPathComponent(key)).compactMap { time, data in
                guard let points = try? MSILCurrent.parse(data) else { return nil }
                return .init(time: time, points: points)
            }
        }

        func snapshot(key: String) -> (predictions: [MSILCurrent.Prediction], savedAt: Date)? {
            let file = directory.appendingPathComponent(key)
            let rows = predictions(key: key).sorted { $0.time < $1.time }
            guard !rows.isEmpty,
                  let savedAt = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate else {
                return nil
            }
            return (rows, savedAt)
        }

        func load(key: String, areaCode: String, times: [String], requests: [URLRequest],
                  client: MSILCurrentClient) async throws -> Batch {
            let waiter = UUID()
            if inFlight[key] != nil {
                inFlight[key]?.waiters.insert(waiter)
            } else {
                let task = Task {
                    try await self.fill(key: key, areaCode: areaCode, times: times, requests: requests, client: client)
                }
                inFlight[key] = Flight(task: task, waiters: [waiter])
            }
            guard let task = inFlight[key]?.task else { throw CancellationError() }
            defer { release(key: key, waiter: waiter) }
            return try await withTaskCancellationHandler {
                try await task.value
            } onCancel: {
                Task { await self.release(key: key, waiter: waiter) }
            }
        }

        private func release(key: String, waiter: UUID) {
            guard inFlight[key]?.waiters.remove(waiter) != nil,
                  inFlight[key]?.waiters.isEmpty == true else { return }
            inFlight.removeValue(forKey: key)?.task.cancel()
        }

        private func fill(key: String, areaCode: String, times: [String], requests: [URLRequest],
                          client: MSILCurrentClient) async throws -> Batch {
            let file = directory.appendingPathComponent(key)
            var cached = entries(at: file)
            var predictions: [MSILCurrent.Prediction] = []
            var missing: [(String, URLRequest)] = []
            var reusedRecent = false
            let recentEntries = recent?.areaCode == areaCode ? recent?.entries ?? [:] : [:]
            for (time, request) in zip(times, requests) {
                if let data = cached[time], let points = try? MSILCurrent.parse(data) {
                    predictions.append(.init(time: time, points: points))
                } else if let data = recentEntries[time], let points = try? MSILCurrent.parse(data) {
                    predictions.append(.init(time: time, points: points))
                    cached[time] = data
                    reusedRecent = true
                } else {
                    missing.append((time, request))
                }
            }
            var savedAt: Date? = nil
            if reusedRecent, !Task.isCancelled {
                savedAt = save(cached, to: file)
            } else if missing.isEmpty {
                savedAt = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            }
            for offset in stride(from: 0, to: missing.count, by: 4) {
                try Task.checkCancellation()
                let chunk = missing[offset..<min(offset + 4, missing.count)]
                try await withThrowingTaskGroup(of: (MSILCurrent.Prediction, Data).self) { group in
                    for (time, request) in chunk {
                        group.addTask {
                            let data = try await client.responseData(for: request, retryClientRateLimit: true)
                            let points = try MSILCurrent.parse(data)
                            return (.init(time: time, points: points), data)
                        }
                    }
                    var changed = false
                    defer { if changed, !Task.isCancelled { savedAt = save(cached, to: file) } }
                    for try await (prediction, data) in group {
                        try Task.checkCancellation()
                        predictions.append(prediction)
                        cached[prediction.time] = data
                        changed = true
                    }
                }
            }
            return Batch(predictions: predictions.sorted { $0.time < $1.time }, isSample: false, savedAt: savedAt)
        }

        private func save(_ entries: [String: Data], to file: URL) -> Date? {
            do {
                return MSILDiskCache.save(try JSONEncoder().encode(entries), to: file, protecting: Set(inFlight.keys))
            } catch {
                Logger(subsystem: "TideCurrent", category: "HourlyCache").error("Could not encode hourly currents")
                return nil
            }
        }
    }
}

enum MSILDiskCache {
    @discardableResult
    static func save(_ data: Data, to file: URL, protecting names: Set<String>) -> Date? {
        let files = FileManager.default
        let directory = file.deletingLastPathComponent()
        let isNewEntry = !files.fileExists(atPath: file.path)
        do {
            try files.createDirectory(at: directory, withIntermediateDirectories: true)
            try data.write(to: file, options: .atomic)
        } catch {
            Logger(subsystem: "TideCurrent", category: "MSILDiskCache").error("Could not persist the MSIL cache")
            return nil
        }
        let savedAt = Date.now
        guard isNewEntry else { return savedAt }
        do {
            let key = URLResourceKey.contentModificationDateKey
            let protected = names.union([file.lastPathComponent])
            let entries = try files.contentsOfDirectory(at: directory, includingPropertiesForKeys: [key])
                .filter { $0.pathExtension == "json" && !protected.contains($0.lastPathComponent) }
                .map { url in (url, try url.resourceValues(forKeys: [key]).contentModificationDate ?? .distantPast) }
                .sorted { $0.1 > $1.1 }
            for (expired, _) in entries.dropFirst(max(0, 32 - protected.count)) {
                try files.removeItem(at: expired)
            }
        } catch {
            Logger(subsystem: "TideCurrent", category: "MSILDiskCache").error("Could not prune the MSIL cache")
        }
        return savedAt
    }
}

enum MSILTransport {
    private static let logger = Logger(subsystem: "TideCurrent", category: "MSILCurrentClient")

    private struct Failure: Decodable {
        let code: String
    }

    static func responseData(for request: URLRequest, session: URLSession,
                             retryClientRateLimit: Bool = false) async throws -> Data {
        let target = request.url?.absoluteString ?? "(nil)"
        do {
            var (data, response) = try await session.data(for: request, delegate: RejectRedirects())
            if retryClientRateLimit, let delay = clientRateLimitDelay(data: data, response: response) {
                try await Task.sleep(for: .seconds(delay))
                (data, response) = try await session.data(for: request, delegate: RejectRedirects())
                logger.info("current request \(target, privacy: .public) retried status=429 retryAfter=\(delay)s")
            }
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                let status = (response as? HTTPURLResponse)?.statusCode ?? -1
                let failureCode = data.count <= 1024 ? (try? JSONDecoder().decode(Failure.self, from: data))?.code : nil
                logger.error("current request \(target, privacy: .public) status=\(status) code=\(failureCode ?? "none", privacy: .public)")
                if (response as? HTTPURLResponse)?.statusCode == 502,
                   data.count <= 1024,
                   (try? JSONDecoder().decode(Failure.self, from: data))?.code == "UPSTREAM_UNAVAILABLE" {
                    throw MSILCurrentClient.LoadError.upstreamUnavailable
                }
                throw MSILCurrentClient.LoadError.unsuccessfulResponse
            }
            logger.info("current request \(target, privacy: .public) status=\(http.statusCode) bytes=\(data.count)")
            return data
        } catch let error as MSILCurrentClient.LoadError {
            throw error
        } catch {
            logger.error("current request \(target, privacy: .public) error=\(String(describing: error), privacy: .public)")
            throw error
        }
    }

    private static func clientRateLimitDelay(data: Data, response: URLResponse) -> Int? {
        guard let http = response as? HTTPURLResponse, http.statusCode == 429, data.count <= 1024,
              (try? JSONDecoder().decode(Failure.self, from: data))?.code == "CLIENT_RATE_LIMIT",
              let header = http.value(forHTTPHeaderField: "Retry-After"),
              let seconds = Int(header), (1...60).contains(seconds) else { return nil }
        return seconds
    }

    private final class RejectRedirects: NSObject, URLSessionTaskDelegate {
        func urlSession(
            _ session: URLSession, task: URLSessionTask,
            willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
            completionHandler: @escaping (URLRequest?) -> Void
        ) {
            completionHandler(nil)
        }
    }
}
