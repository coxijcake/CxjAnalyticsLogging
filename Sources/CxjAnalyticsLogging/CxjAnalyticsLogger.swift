import CxjLogging
import Foundation

/// Create one logger per directory and provider set. Its channels share a launch session.
public struct CxjAnalyticsLogger: Sendable {
    public let sessionID: UUID
    public let providers: [AnalyticsProvider]
    private let channels: [AnalyticsProvider: AnalyticsLogChannel]

    public init(
        configuration: AnalyticsLogConfiguration,
        session: LogSession = .init(),
        privacy: LogPrivacy = .init()
    ) throws {
        guard !configuration.providers.isEmpty else { throw AnalyticsLogError.noProviders }
        let console = configuration.consoleEnabled
            ? CxjLogger(subsystem: "CxjAnalyticsLogging", minimumLevel: .debug, privacy: privacy)
            : nil
        var channels: [AnalyticsProvider: AnalyticsLogChannel] = [:]
        var streams = Set<String>()
        for provider in configuration.providers {
            let config = try configuration.fileConfiguration(for: provider)
            // Prevent two writers targeting the same directory on case-insensitive volumes.
            guard streams.insert(config.stream.lowercased()).inserted else {
                throw AnalyticsLogError.duplicateProvider(provider)
            }
            let file = try LogFile(configuration: config, session: session, privacy: privacy)
            channels[provider] = AnalyticsLogChannel(
                provider: provider, file: file, console: console?.channel(provider.rawValue)
            )
        }
        self.channels = channels
        providers = configuration.providers
        sessionID = session.id
    }

    public func channel(_ provider: AnalyticsProvider) throws -> AnalyticsLogChannel {
        guard let channel = channels[provider] else { throw AnalyticsLogError.unknownProvider(provider) }
        return channel
    }

    /// Returns snapshots in configuration order, skipping providers with no matching data.
    /// The caller owns the temporary files after a successful export.
    public func exportAll(sessionID: UUID? = nil) async throws -> [URL] {
        var snapshots: [URL] = []
        do {
            for provider in providers {
                do {
                    snapshots.append(try await channel(provider).export(sessionID: sessionID))
                } catch LogFileError.noSessions {
                    continue
                } catch LogFileError.sessionNotFound {
                    continue
                }
            }
            return snapshots
        } catch {
            for url in snapshots { try? FileManager.default.removeItem(at: url) }
            throw error
        }
    }

    public func flush() async throws {
        for channel in channels.values { try await channel.flush() }
    }

    public func clearAll() async throws {
        for channel in channels.values { try await channel.clear() }
    }
}
