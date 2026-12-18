# CxjAnalyticsLogging

Local JSON Lines logs for analytics adapters. Each provider has its own files and exports. A shared [CxjLogging](https://github.com/coxijcake/CxjLogging) session connects them to the app log. No vendor SDK or network connection is required to record events.

**Swift 6.2+ · iOS 18+ · macOS 15+ · Swift Package Manager**

## Installation

In Xcode, choose **File → Add Package Dependencies → Add Local** and select the folder containing `Package.swift`. Add the **CxjAnalyticsLogging** product to your target. SwiftPM resolves CxjLogging from version 1.0.0 up to the next major version.

If your app also imports CxjLogging for `LogSession`, `LogPrivacy` or `LogFields`, link its product directly and use the same compatible 1.x dependency. Replace any previous branch or commit pin.

## Quick start

Define your own provider identifiers. Create the logger once at startup and inject each channel into the corresponding adapter. The example uses a throwing setup function so the app can decide how to handle configuration errors.

```swift
import CxjAnalyticsLogging
import CxjLogging

extension AnalyticsProvider {
    static let amplitude = Self("amplitude")
    static let custom = Self("internal_metrics")
}

func makeLogger(session: LogSession) throws -> CxjAnalyticsLogger {
    try CxjAnalyticsLogger(
        configuration: .init(
            providers: [.amplitude, .custom],
            maximumSessions: 3,
            maximumSessionBytes: 2 * 1_024 * 1_024,
            consoleEnabled: false
        ),
        session: session,
        privacy: LogPrivacy(additionalSensitiveKeys: ["weightKg"])
    )
}
```

Pass the same `LogSession` to the app's `LogFile` to correlate timestamps across streams. In a throwing context:

```swift
let session = LogSession()
let logger = try makeLogger(session: session)
let channel = try logger.channel(.amplitude)
let log: any AnalyticsLogging = channel

log.event("home_shown")
log.event("offer_shown", properties: [
    "placement": "onboarding",
    "trial": true,
    "price": 9.99,
    "note": .redacted
])
log.setUserProperties(["unit_system": "metric"])
log.unsetUserProperties(["unit_system"])
log.identify("example-id", privacy: .private)
log.reset()
```

Record the provider-specific payload at the point where the adapter calls its SDK. A record shows a local operation. It cannot confirm delivery to the provider. Keep diagnostic logging optional so a logging failure cannot block tracking.

## Records and privacy

| Operation | JSONL type | Additional fields |
| --- | --- | --- |
| `event` | `event` | `name`, `properties` |
| `setUserProperties` | `user_property_set` | `properties` |
| `unsetUserProperties` | `user_property_unset` | `unset` |
| `identify` | `identify` | `user_id` |
| `reset` | `reset` | — |

Each operation includes `provider`, `session_id`, `ts` and a per-stream `seq`. CxjLogging also writes session headers and may emit `dropped` markers when buffer or file limits are exceeded. Empty property changes are ignored. Use `.string(value)`, `.integer(value)`, `.array(...)` and other `LogValue` cases for dynamic values.

- Log only approved fields. Use `.redacted` to hide individual values. CxjLogging applies the configured key filter recursively before buffering records.
- `identify` defaults to private and skips evaluating the identifier. Even an explicit `.public` value is masked when the key filter covers `user_id`, as it does by default.
- Use fixed, public names for providers, events and property keys. Optional debug console output includes provider, operation and event names. It omits values and identifiers.
- Files and exports contain plaintext. Keep secrets and personal data out of them. Disable logging by omitting the logger at startup, for example in Release builds. Setting `consoleEnabled` to false only disables console output.

## Storage and export

Use one writer per directory and provider. Provider identifiers allow 1–70 ASCII letters, digits, hyphens or underscores. Configuration rejects empty provider lists and case-insensitive duplicates. Channel lookup throws for an unconfigured provider.

Defaults are three sessions and 2 MiB per session **per provider** in `Application Support/CxjLogging/analytics-<provider>`. Writes use CxjLogging's bounded queue. Call `try await logger.flush()` when entering the background.

```swift
let sessions = try await channel.sessions()
let allSessions = try await channel.export()
let current = try await channel.export(sessionID: logger.sessionID)
let snapshots = try await logger.exportAll()
```

Each channel implements `LogExporting`. Export flushes pending writes. A channel with no matching data throws. `exportAll(sessionID:)` skips empty providers and returns temporary URLs in configuration order. Remove each snapshot when sharing finishes.

`reset()` records a provider reset. To delete stored sessions, use `try await channel.clear()` or `try await logger.clearAll()`. Existing exported snapshots remain the caller's responsibility.

## Development

Run `swift test` from the package directory. The tests use temporary storage and synthetic data.

## License

[MIT](LICENSE)
