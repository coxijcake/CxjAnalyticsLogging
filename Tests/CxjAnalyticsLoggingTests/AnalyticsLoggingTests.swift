import CxjAnalyticsLogging
import CxjLogging
import Foundation
import Testing

private extension AnalyticsProvider {
    static let first = Self("first")
    static let custom = Self("my_service-2")
}

private func directory() -> URL {
    URL.temporaryDirectory.appending(component: UUID().uuidString)
}

private func read(_ url: URL) throws -> [[String: Any]] {
    defer { try? FileManager.default.removeItem(at: url) }
    return try Data(contentsOf: url).split(separator: 10).map {
        let json = try JSONSerialization.jsonObject(with: Data($0))
        return try #require(json as? [String: Any])
    }
}

@Test func recordsEachOperationAndPreservesTypes() async throws {
    let root = directory()
    defer { try? FileManager.default.removeItem(at: root) }
    let logger = try CxjAnalyticsLogger(configuration: .init(providers: [.first], directory: root))
    let channel = try logger.channel(.first)
    let log: any AnalyticsLogging = channel
    log.event("opened")
    log.event("offer", properties: ["count": 3, "trial": true, "price": 4.99, "type": "safe"])
    log.setUserProperties([:])
    log.unsetUserProperties([])
    log.setUserProperties(["premium": true])
    log.unsetUserProperties(["premium"])
    log.identify("private-id")
    log.reset()

    let exporter: any LogExporting = channel
    let rows = try read(await exporter.export())
    #expect(rows.compactMap { $0["type"] as? String } == [
        "session_start", "event", "event", "user_property_set", "user_property_unset", "identify", "reset"
    ])
    #expect(rows.dropFirst().allSatisfy { $0["provider"] as? String == "first" })
    let offer = try #require(rows.first { $0["name"] as? String == "offer" })
    let props = try #require(offer["properties"] as? [String: Any])
    #expect(props["count"] as? Int == 3)
    #expect(props["trial"] as? Bool == true)
    #expect(props["price"] as? Double == 4.99)
    #expect(props["type"] as? String == "safe")
    #expect(rows.contains { $0["unset"] as? [String] == ["premium"] })
    #expect(rows.contains { $0["user_id"] as? String == "[REDACTED]" })
}

@Test func privateDataIsFilteredBeforeStorageAndExport() async throws {
    let root = directory()
    defer { try? FileManager.default.removeItem(at: root) }
    let logger = try CxjAnalyticsLogger(
        configuration: .init(providers: [.custom], directory: root, consoleEnabled: true),
        session: LogSession(metadata: ["token": "token-canary"]),
        privacy: LogPrivacy(additionalSensitiveKeys: ["weightKg"])
    )
    let log = try logger.channel(.custom)
    log.event("sample", properties: [
        "nested": .array([.object(["weight_kg": "weight-canary", "value": .redacted])])
    ])
    log.setUserProperties(["email": "mail-canary"])
    log.identify("default-canary", privacy: .public)
    let snapshot = try await log.export()
    defer { try? FileManager.default.removeItem(at: snapshot) }
    let files = try FileManager.default.contentsOfDirectory(
        at: root.appending(component: "analytics-my_service-2"), includingPropertiesForKeys: nil
    )
    #expect(files.count == 1)
    for url in files + [snapshot] {
        let text = try String(contentsOf: url, encoding: .utf8)
        #expect(!text.contains("canary"))
        #expect(text.components(separatedBy: "[REDACTED]").count == 6)
    }
}

@Test func privateIdentifyIsLazyEvenWithNoSensitiveKeys() async throws {
    let root = directory()
    defer { try? FileManager.default.removeItem(at: root) }
    let logger = try CxjAnalyticsLogger(
        configuration: .init(providers: [.first], directory: root),
        privacy: LogPrivacy(sensitiveKeys: [])
    )
    let channel = try logger.channel(.first)
    var evaluated = false
    func identifier() -> String {
        evaluated = true
        return "unexpected"
    }
    channel.identify(identifier())
    channel.identify(identifier(), privacy: .private)
    channel.identify("test-user", privacy: .public)
    #expect(!evaluated)
    let rows = try read(await channel.export())
    #expect(rows.compactMap { $0["user_id"] as? String } == ["[REDACTED]", "[REDACTED]", "test-user"])
}

@Test func separateStreamsShareOneSessionWithApp() async throws {
    let root = directory()
    defer { try? FileManager.default.removeItem(at: root) }
    let session = LogSession()
    let app = try LogFile(configuration: .init(directory: root), session: session)
    app.record(type: "diagnostic", fields: [:])
    let logger = try CxjAnalyticsLogger(
        configuration: .init(providers: [.custom, .first], directory: root), session: session
    )
    #expect(logger.sessionID == session.id)
    #expect(try await logger.exportAll().isEmpty)
    let first = try logger.channel(.first)
    let other = try logger.channel(.custom)
    first.event("one")
    other.event("two")
    let snapshots = try await logger.exportAll(sessionID: session.id)
    let groups = try snapshots.map(read)
    #expect(groups.map { $0.compactMap { $0["name"] as? String } } == [["two"], ["one"]])
    for rows in groups {
        #expect(rows.allSatisfy { $0["session_id"] as? String == session.id.uuidString })
    }
    try await first.clear()
    #expect(try await first.sessions().isEmpty)
    #expect(try await other.sessions() == [session.id])
    #expect(try await logger.exportAll().map(read).count == 1)
    try await logger.clearAll()
    #expect(try await other.sessions().isEmpty)
    #expect(try await app.sessions() == [session.id])
}

@Test func configurationProtectsAgainstConflictingWriters() throws {
    let root = directory()
    defer { try? FileManager.default.removeItem(at: root) }
    func make(_ providers: [AnalyticsProvider]) throws -> CxjAnalyticsLogger {
        try CxjAnalyticsLogger(configuration: .init(providers: providers, directory: root))
    }
    #expect(throws: AnalyticsLogError.noProviders) { try make([]) }
    #expect(throws: AnalyticsLogError.duplicateProvider(.first)) { try make([.first, .first]) }
    #expect(throws: AnalyticsLogError.duplicateProvider(.first)) { try make([.init("FIRST"), .first]) }
    for value in ["", "../first", "a/b", String(repeating: "a", count: 71)] {
        #expect(throws: LogFileError.invalidConfiguration) { try make([.init(value)]) }
    }
    let logger = try make([.first])
    #expect(throws: AnalyticsLogError.unknownProvider(.custom)) { try logger.channel(.custom) }
}

@Test func sessionRetentionAndFilteredExports() async throws {
    let root = directory()
    defer { try? FileManager.default.removeItem(at: root) }
    let config = AnalyticsLogConfiguration(providers: [.first, .custom], directory: root, maximumSessions: 2)
    let sessions = (1...3).map { LogSession(startedAt: Date(timeIntervalSince1970: Double($0))) }
    for session in sessions {
        let logger = try CxjAnalyticsLogger(configuration: config, session: session)
        try logger.channel(.first).event("open")
        try await logger.flush()
    }
    let logger = try CxjAnalyticsLogger(configuration: config)
    let first = try logger.channel(.first)
    #expect(try await first.sessions() == sessions.dropFirst().map(\.id))
    #expect(try await logger.exportAll(sessionID: sessions[0].id).isEmpty)
    let rows = try read(await first.export(sessionID: sessions[1].id))
    #expect(rows.count == 2)
    #expect(rows.allSatisfy { $0["session_id"] as? String == sessions[1].id.uuidString })
}

@Test func concurrentProducersUseOneSequencePerProvider() async throws {
    let root = directory()
    defer { try? FileManager.default.removeItem(at: root) }
    let logger = try CxjAnalyticsLogger(configuration: .init(providers: [.first], directory: root))
    let channel = try logger.channel(.first)
    await withTaskGroup(of: Void.self) { group in
        for index in 0..<100 {
            group.addTask { channel.event("test", properties: ["index": .integer(index)]) }
        }
    }
    let rows = try read(await channel.export())
    let sequence = rows.compactMap { $0["seq"] as? Int }
    #expect(sequence.count == 100)
    #expect(sequence == sequence.sorted())
    #expect(Set(sequence).count == 100)
}

@Test func providerFilesRespectCustomSizeLimit() async throws {
    let root = directory()
    defer { try? FileManager.default.removeItem(at: root) }
    let logger = try CxjAnalyticsLogger(
        configuration: .init(providers: [.first], directory: root, maximumSessionBytes: 2_048),
        session: LogSession(includeSystemInfo: false)
    )
    let log = try logger.channel(.first)
    for index in 0..<40 {
        log.event("test", properties: ["index": .integer(index)])
    }
    let snapshot = try await log.export()
    let bytes = try Data(contentsOf: snapshot).count
    #expect(bytes <= 2_048)
    let rows = try read(snapshot)
    #expect(rows.first?["type"] as? String == "session_start")
    let last = try #require(rows.last?["properties"] as? [String: Int])
    #expect(last["index"] == 39)
}
