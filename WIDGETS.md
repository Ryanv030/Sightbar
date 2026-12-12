# Building a Sightbar widget

## Shareable designs

Import [AirPods](Examples/AirPods.json), [Deep work](Examples/DeepWork.json) or [Agent desk](Examples/AgentDesk.json) in Widget Studio. No build tools or model are needed. Export from a saved widget or from Studio. Only the following five fields are allowed, with a total file size of at most 8 KiB.

| Field | Accepted values |
| --- | --- |
| title | 1–32 characters with no control characters or surrounding whitespace |
| tint | lime, sky, peach, lavender, pink |
| readings | 1–4 unique entries from battery, storage, uptime, clock, date, fans, volume, airpods, tokens, week, codex, reset, focus, working, attention, done |
| actions | 0–3 unique entries from focus, mute, bluetooth, fans, volume, tokens, grok, tower |
| warnBelow | Integer from 0 through 100. Zero disables percentage warnings |

Importing a recipe never grants access. Choose **Integrations** from the sunglasses menu to turn on a source. The `airpods` reading requires Bluetooth. The `tokens`, `week`, `codex` and `reset` readings require Token Meter. Agent readings require T3 Code. A disabled source shows **Off** in previews and installed widgets.

The first reading supplies the badge. AirPods shows the lower reported earbud charge while connected. Codex readings reflect the earliest active limit present in Token Meter, which may only have a weekly window. Focus and mute buttons toggle directly. The other buttons open a native control panel. No action runs on import or preview.

**Agent desk** combines T3 activity with Codex capacity. The readings `working`, `attention` and `done` are counts from the local Agent Control Tower. The `tower` action opens its panel. Only the reading names and layout travel in an exported design. Chat titles, identifiers and live values stay on the Mac.

## Native extensions

A widget has a small badge and a panel. These are native SwiftUI components compiled into the app. Only build code you trust. There is no downloaded plugin loader or sandbox for third-party code.

1. Create a Swift file in Sources. This example gives Finder a shortcut to Downloads.

```swift
import SwiftUI

@MainActor final class DownloadsWidget: AppWidget {
    let id = "com.apple.finder"
    let title = "Downloads"

    func refresh() {}

    func badge() -> AnyView {
        AnyView(Label(title, systemImage: "arrow.down.circle"))
    }

    func panel(close: @escaping () -> Void) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 14) {
            WidgetTitle(title: title, symbol: "folder", close: close)
            Button("Open Downloads") {
                let folder = FileManager.default.homeDirectoryForCurrentUser
                    .appendingPathComponent("Downloads")
                if NSWorkspace.shared.open(folder) { close() }
            }
            .foregroundStyle(Color.lime)
        }.widgetCard())
    }
}
```

2. Add `DownloadsWidget()` to the entries array in [AppWidget.swift](Sources/AppWidget.swift). Give each widget a unique ID. Using the associated app's bundle ID connects its icon to the panel.
3. Run `./build.sh test`. Quit the previous copy, run `./build.sh` and then `open Sightbar.app`.

The host gives each app badge 118 × 34 points. The bar has four slots. The sliders button lists every widget, including those without a slot. Users can open, reorder and pin widgets there. The host refreshes pinned widgets at launch and on opening, and refreshes pinned or open widgets on app changes and every 15 seconds while visible. It also refreshes a widget when its panel opens. Make refresh cheap, perform slow work off the main thread and publish results on the main actor. Keep user actions inside explicit buttons. A widget should tell users when its data is stale or unavailable.

## Adding a data source

If a native widget reads another app’s files or paired devices, add its unique ID and plain-language description to [Integration](Sources/Integrations.swift). Adopt `IntegratedWidget`. Check `gate.enabled` before reading, even on manual refresh and in Studio. For background work, capture `gate.grant` and discard results if the grant has changed. Clear cached readings in `clearReadings()`. [TokenWidget](Sources/TokenWidget.swift) is a small example.

Keep reading separate from acting. Any change to another app or a device should require a deliberate user action. Add fixture tests with no real accounts and update [the data inventory](PRIVACY.md).
