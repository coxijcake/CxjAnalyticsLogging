/// Define providers in the host app. Use a stable service name, never a user ID.
public struct AnalyticsProvider: Hashable, Sendable {
    public let rawValue: String

    public init(_ rawValue: String) {
        self.rawValue = rawValue
    }
}

public enum AnalyticsLogError: Error, Equatable, Sendable {
    case noProviders
    case duplicateProvider(AnalyticsProvider)
    case unknownProvider(AnalyticsProvider)
}
