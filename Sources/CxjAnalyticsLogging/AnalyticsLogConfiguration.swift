import CxjLogging
import Foundation

/// File limits apply independently to each provider.
public struct AnalyticsLogConfiguration: Sendable {
    public let providers: [AnalyticsProvider]
    public let directory: URL
    public let maximumSessions: Int
    public let maximumSessionBytes: Int
    public let consoleEnabled: Bool

    public init(
        providers: [AnalyticsProvider],
        directory: URL = URL.applicationSupportDirectory.appending(path: "CxjLogging"),
        maximumSessions: Int = 3,
        maximumSessionBytes: Int = 2 * 1_024 * 1_024,
        consoleEnabled: Bool = false
    ) {
        self.providers = providers
        self.directory = directory
        self.maximumSessions = maximumSessions
        self.maximumSessionBytes = maximumSessionBytes
        self.consoleEnabled = consoleEnabled
    }

    func fileConfiguration(for provider: AnalyticsProvider) throws -> LogFileConfiguration {
        guard !provider.rawValue.isEmpty else { throw LogFileError.invalidConfiguration }
        return try LogFileConfiguration(
            directory: directory,
            stream: "analytics-\(provider.rawValue)",
            maximumSessions: maximumSessions,
            maximumSessionBytes: maximumSessionBytes
        )
    }
}
