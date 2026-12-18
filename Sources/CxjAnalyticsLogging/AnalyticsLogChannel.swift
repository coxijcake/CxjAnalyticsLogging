import CxjLogging
import Foundation

/// A provider's diagnostic stream. Recording is synchronous and file I/O is buffered by CxjLogging.
public struct AnalyticsLogChannel: AnalyticsLogging, LogExporting {
    public let provider: AnalyticsProvider
    private let file: LogFile
    private let console: LogChannel?

    init(provider: AnalyticsProvider, file: LogFile, console: LogChannel?) {
        self.provider = provider
        self.file = file
        self.console = console
    }

    /// Use a static event name. Console output includes the name but never the properties.
    public func event(_ name: String, properties: LogFields) {
        record(.event, fields: ["name": .string(name), "properties": .object(properties)])
        console?.debug("event \(name, privacy: .public)")
    }

    public func setUserProperties(_ properties: LogFields) {
        guard !properties.isEmpty else { return }
        record(.set, fields: ["properties": .object(properties)])
    }

    public func unsetUserProperties(_ names: [String]) {
        guard !names.isEmpty else { return }
        record(.unset, fields: ["unset": .array(names.map(LogValue.string))])
    }

    /// Private identifiers are never evaluated. Public identifiers still pass through LogPrivacy.
    public func identify(_ userID: @autoclosure () -> String, privacy: LogMessage.Privacy) {
        let value: LogValue = switch privacy {
        case .private: .redacted
        case .public: .string(userID())
        }
        record(.identify, fields: ["user_id": value])
    }

    /// Records a reset by the provider. Use clear() to remove stored sessions.
    public func reset() {
        record(.reset)
    }

    private func record(_ type: AnalyticsRecordType, fields: LogFields = [:]) {
        var fields = fields
        fields["provider"] = .string(provider.rawValue)
        file.record(type: type.rawValue, fields: fields)
        if type != .event { console?.debug(type.rawValue) }
    }

    public func flush() async throws { try await file.flush() }
    public func sessions() async throws -> [UUID] { try await file.sessions() }
    public func export(sessionID: UUID?) async throws -> URL { try await file.export(sessionID: sessionID) }
    public func clear() async throws { try await file.clear() }
}
