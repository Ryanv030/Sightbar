# Building a Sightbar widget

## Shareable designs

Import [Network](Examples/Network.json), [AirPods](Examples/AirPods.json), [Deep work](Examples/DeepWork.json), [Whisper Notes](Examples/WhisperNotes.json) or [Agent desk](Examples/AgentDesk.json) in Widget Studio. No build tools or model are needed. Export from a saved widget or from Studio. Only the following five fields are allowed, with a total file size of at most 8 KiB.

| Field | Accepted values |
| --- | --- |
| title | 1–32 characters with no control characters or surrounding whitespace |
| tint | lime, sky, peach, lavender, pink |
| readings | 1–4 unique entries from battery, storage, uptime, clock, date, fans, volume, airpods, tokens, week, codex, reset, focus, working, attention, done, whisper, dataToday, download, upload, session |
| actions | 0–3 unique entries from focus, mute, bluetooth, fans, volume, tokens, grok, tower, copyNote |
| warnBelow | Integer from 0 through 100. Zero disables percentage warnings |

Importing a recipe never grants access. Choose **Integrations** from the sunglasses menu to turn on a source. The `airpods` reading requires Bluetooth. The `tokens`, `week`, `codex` and `reset` readings require Token Meter. Agent readings require T3 Code. The `whisper` reading previews the latest Whisper Notes transcript in an opened widget. The `copyNote` action requires that reading and copies the full displayed note. When these are the only reading and action, the badge copies the latest note and its chevron opens up to five recent notes from the selected folder. Studio substitutes a sample. See [setup](Docs/Guide.md#whisper-notes).

The first reading normally supplies the badge. AirPods shows the lower reported earbud charge while connected. Codex readings reflect the earliest active limit present in Token Meter, which may only have a weekly window. Focus hides other visible apps on each press. Mute toggles the audio output. Copy note uses the current preview’s full text. The other buttons open a native control panel. No action runs on import or preview.

**Network** shows download and upload rates together. Network-only recipes with dataToday first and both download and upload use the stacked badge. Pick a single rate or session usage under **Bar badge** to display it alone. The panel splits today’s total into downloads and uploads. **Reset session** starts a new count without changing today’s total. Studio shows a sample.

All network widgets share a meter while one is pinned or open. Closing the last unpinned widget or quitting Sightbar ends the session. The daily total resumes when monitoring starts again and rolls over at local midnight. Rates use a five-second moving average, displayed in Mbps or Kbps below 1 Mbps. Usage totals use decimal GB. Wi-Fi and Ethernet include local transfers, so these figures can differ from carrier usage. The meter cannot separate a phone hotspot from other Wi-Fi.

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

The host gives app badges 118 × 34 points. The active widget bar pages across the display when needed. The sliders button lists both pinned and unpinned widgets. Users can open, reorder and pin widgets there. The host refreshes pinned widgets at launch and on opening, and refreshes pinned or open widgets on app changes and every 15 seconds while visible. It also refreshes a widget when its panel opens. Make refresh cheap, perform slow work off the main thread and publish results on the main actor. Keep user actions inside explicit buttons. A widget should tell users when its data is stale or unavailable.

The shared `.widgetCard()` style includes enabled buttons in the Tab order. Use `.panelField($focus)` for text input, `.panelMenu()` for a borderless menu and `.panelSlider { delta in … }` for a slider. Use stable IDs and non-lazy stacks or grids for short lists so keyboard users can reach offscreen controls. The close button uses Escape.

## Adding a data source

If a native widget reads another app’s files or paired devices, add its unique ID and plain-language description to [Integration](Sources/Integrations.swift). Adopt `IntegratedWidget`. Check `gate.enabled` before reading, even on manual refresh and in Studio. For background work, capture `gate.grant` and discard results if the grant has changed. Clear cached readings in `clearReadings()`. [TokenWidget](Sources/TokenWidget.swift) is a small example.

Keep reading separate from acting. Any change to another app or a device should require a deliberate user action. Add fixture tests with no real accounts and update [the data inventory](PRIVACY.md).
