import CxjLogging

/// Inject a channel into each adapter after mapping its provider-specific payload.
public protocol AnalyticsLogging: Sendable {
    func event(_ name: String, properties: LogFields)
    func setUserProperties(_ properties: LogFields)
    func unsetUserProperties(_ names: [String])
    func identify(_ userID: @autoclosure () -> String, privacy: LogMessage.Privacy)
    func reset()
}

public extension AnalyticsLogging {
    func event(_ name: String) {
        event(name, properties: [:])
    }

    func identify(_ userID: @autoclosure () -> String) {
        identify(userID(), privacy: .private)
    }
}
