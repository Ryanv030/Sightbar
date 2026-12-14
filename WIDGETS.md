# Building a Sightbar widget

## Shareable designs

Open **Sliders → Create custom widget** to edit [Network](Examples/Network.json), [Bluetooth](Examples/Bluetooth.json), [CPU & GPU](Examples/Processors.json) or [Wi-Fi](Examples/WiFi.json). Or import [Desk check](Examples/DeskCheck.json) to combine several kinds of Mac readings. The **More templates** menu only uses built-in Mac features. The following designs are optional imports that depend on your setup. [AirPods](Examples/AirPods.json) needs paired earbuds, [Deep work](Examples/DeepWork.json) uses Token Meter and Grok Bot, [Whisper Notes](Examples/WhisperNotes.json) uses the app of the same name and [Agent desk](Examples/AgentDesk.json) uses T3 Code and Token Meter.

No build tools or model are needed. Export from a saved widget or from Studio. Standard designs accept five required fields and an optional icon, up to 8 KiB. Add an optional [canvas](Docs/Canvas.md) for your own badge, panel, graphics and local interaction logic. Version 1 supports up to 32 KiB. [Canvas 2](Docs/Scripts.md) supports up to 64 KiB including a JavaScript drawing program. It requires separate approval to run. Unknown fields are rejected.

| Field | Accepted values |
| --- | --- |
| title | 1–32 characters with no control characters or surrounding whitespace |
| tint | lime, sky, peach, lavender, pink |
| readings | 1–4 unique entries (Canvas 2 also allows zero) from battery, storage, uptime, clock, date, cpu, gpu, wifiSignal, wifiNoise, wifiSNR, wifiRate, fans, volume, btConnected, btPaired, airpods, tokens, week, codex, reset, focus, working, attention, done, whisper, dataToday, download, upload, session, feed |
| actions | 0–3 unique entries from focus, mute, bluetooth, fans, volume, tokens, grok, tower, copyNote, openApp |
| warnBelow | Integer from 0 through 100 for battery, AirPods and Codex percentages. Use zero to disable warnings |
| canvas | Optional [versioned drawing and interaction program](Docs/Canvas.md). Use **Edit widget code** in Studio to revise. |
| symbol | Optional SF Symbol from the icon picker or the list in `--widget-guide`. Omit it for the automatic icon. |

**Access** is local to each saved widget. The first save, new permissions and changes to the canvas program prompt for review. Renaming the widget or changing its accent preserves existing choices. Unchecked items stay in the editable design. A canvas can still draw its artwork but receives no data from disabled readings. Standard and Canvas 1 widgets pause when no readings are allowed. Canvas 2 pauses when **Run JavaScript** is unchecked. Open a paused widget to change **Access**. Existing widgets retain their previously available features. Exports never include approvals, live values, local folders or app bindings.

Importing a recipe never grants access. Choose **Integrations** from the sunglasses menu to turn on a source. The `btConnected` and `btPaired` counts, `airpods` reading and `bluetooth` action require Bluetooth. The `tokens`, `week`, `codex` and `reset` readings require Token Meter. Agent readings require T3 Code. The `whisper` reading previews the latest Whisper Notes transcript in an opened widget. The `copyNote` action requires that reading and copies the full displayed note. When these are the only reading and action, the badge copies the latest note and its chevron opens up to five recent notes from the selected folder. Studio substitutes a sample. See [setup](Docs/Guide.md#whisper-notes).

The [Network](Examples/Network.json) combination puts both transfer rates on the badge. Pair `cpu` and `gpu` to show both utilization percentages and a history of up to 30 samples. GPU availability depends on the driver. The `wifiSignal` badge uses a color and a word from Excellent to Weak. In the panel, `wifiSignal` and `wifiNoise` are in dBm, `wifiSNR` is their difference in dB and `wifiRate` is the transmit link rate in Mbps.

The first reading normally supplies the badge. AirPods shows the lower reported earbud charge while connected. Codex readings reflect the earliest active limit present in Token Meter, which may only have a weekly window. Focus hides other visible apps on each press. Mute toggles the audio output. Copy note uses the current preview’s full text. For **Open app**, select **Choose app** in the saved panel. You can replace the target later, or turn the button off in **Access** to forget it. The other buttons open a native control panel. No action runs on import or preview.

**Network** shows download and upload rates together. Network-only recipes with dataToday first and both download and upload use the stacked badge. Pick a single rate or session usage under **Bar badge** to display it alone. The panel splits today’s total into downloads and uploads. **Reset session** starts a new count without changing today’s total. Studio shows a sample.

All network widgets share a meter while one is pinned or open. Closing the last unpinned widget or quitting Sightbar ends the session. The daily total resumes when monitoring starts again and rolls over at local midnight. Rates use a five-second moving average, displayed in Mbps or Kbps below 1 Mbps. Usage totals use decimal GB. Wi-Fi and Ethernet include local transfers, so these figures can differ from carrier usage. The meter cannot separate a phone hotspot from other Wi-Fi.

**Agent desk** combines T3 activity with Codex capacity. The readings `working`, `attention` and `done` are counts from the local Agent Control Tower. The `tower` action opens its panel. Only the reading names and layout travel in an exported design. Chat titles, identifiers and live values stay on the Mac.

## Work with any agent

Use **Sliders → Create custom widget → Copy prompt**. Paste the prompt into any assistant. The prompt asks the assistant to learn about your routine first and suggest two or three ideas. It lists supported features without sending an inventory of installed apps. It asks the assistant to use only the integrations you confirm. You can do this entirely in a web chat. If you want to open an app, choose the actual application on your Mac after saving.

Copy the resulting JSON code block. Paste it into the box that opened in Studio and choose **Preview widget** (⌘Return). **Copy again** leaves the box intact. Studio accepts a single JSON object or a single fenced JSON block. The same size and field checks apply as for file imports. A rejected reply leaves your draft intact.

When editing a saved widget, the copied prompt includes the portable draft. A successful preview revises that draft. Choose **New** first to make a separate widget. Importing a file always starts a separate design.

An agent with terminal access can get the exact supported format, check a file and [render a sample PNG](Docs/Canvas.md#check-a-design-locally). These commands exit without starting the bar or installing anything.

```sh
app=/Applications/Sightbar.app/Contents/MacOS/Sightbar
"$app" --widget-guide
"$app" --validate-widget Examples/DeskCheck.json
```

The validator prints the readings and actions for a valid design. Invalid designs exit with a nonzero status. To share your design, export the JSON. Include a sample value and setup instructions for anything that depends on another tool.

## Connect a local value

Use [Build queue](Examples/LocalValue.json) to try this with a count from your build tool, a timer or another local source. A separate producer must supply the data. Sightbar never runs the producer or grants it access to your apps.

1. Import the example, save it and allow **Read this widget’s local value.json**. Optionally allow **Open app** and use **Choose app** to link the button on this Mac.
2. Click **Copy path** in the widget. This creates its folder and copies the full path to `~/Library/Application Support/Sightbar/Widgets/<UUID>/value.json`. Each saved widget has a different UUID. Editing a widget keeps its path.
3. Give the path to a trusted local producer. For a first test, use this command in Terminal and paste the path when prompted.

```sh
printf 'Paste the widget path and press Return\n'
IFS= read -r widget_file
printf '%s\n' '{"value":"3 ready"}' > "$widget_file.tmp" && mv "$widget_file.tmp" "$widget_file"
```

Write a regular UTF-8 JSON file of at most 1,024 bytes, with a string named `value` and, for a canvas, an optional [fields object](Docs/Canvas.md#connect-your-app). Use 1–32 printable characters without surrounding whitespace. Replace the file atomically. Symbolic links are rejected. Keep values short for the badge. Missing or invalid data shows **Waiting**. The panel shows when the file last changed.

Sightbar reads on opening and about every 15 seconds while visible. Put `feed` first to show the value on the bar. Disabling this reading or removing the widget stops its reads. Stop your producer separately and remove its file when you no longer want it. No source, app choice or path travels with the JSON.

## Reading explanations

The Mac templates get their **ⓘ** buttons from [ReadingHelp.swift](Sources/ReadingHelp.swift). The explanation belongs to the reading, so it also works in a custom combination. To add help for a new reading, implement its case in `Recipe.Reading.explanation(value:)`. Explain the unit, how to interpret a change and any unavailable state. Use only the displayed value so the explanation needs no new permissions. Return `nil` for a row without help.

## Native extensions

Start with a [canvas](Docs/Canvas.md) for original layouts and interactive graphics. Sightbar draws the supplied instructions with SwiftUI. Adding a design that uses supported inputs and operations needs no native build. A new privileged action, renderer feature or native data provider requires a code change. Canvas 2 runs approved JavaScript in a separate drawing worker. Widgets cannot load Swift, HTML or CSS. Only build native code you trust.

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
3. Run `./build.sh test`. Quit the previous copy, run `./build.sh` and then `open "Sightbar Dev.app"`.

The host gives app badges 118 × 34 points. The active widget bar pages across the display when needed. The sliders button lists both pinned and unpinned widgets. Users can open, reorder and pin widgets there. The host refreshes pinned widgets at launch and on opening, and refreshes pinned or open widgets on app changes and every 15 seconds while visible. It also refreshes a widget when its panel opens. Make refresh cheap, perform slow work off the main thread and publish results on the main actor. Keep user actions inside explicit buttons. A widget should tell users when its data is stale or unavailable.

The shared `.widgetCard()` style includes enabled buttons in the Tab order. Use `.panelField($focus)` for text input, `.panelMenu()` for a borderless menu and `.panelSlider { delta in … }` for a slider. Use stable IDs and non-lazy stacks or grids for short lists so keyboard users can reach offscreen controls. The close button uses Escape.

## Adding a data source

If a native widget reads another app’s files or paired devices, add its unique ID and plain-language description to [Integration](Sources/Integrations.swift). Adopt `IntegratedWidget`. Check `gate.enabled` before reading, even on manual refresh and in Studio. For background work, capture `gate.grant` and discard results if the grant has changed. Clear cached readings in `clearReadings()`. [TokenWidget](Sources/TokenWidget.swift) is a small example.

Keep reading separate from acting. Any change to another app or a device should require a deliberate user action. Add fixture tests with no real accounts and update [the data inventory](PRIVACY.md).
