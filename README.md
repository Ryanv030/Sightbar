<img src="Docs/Sightbar.png" width="96" align="right" alt="">

# Sightbar

**Build custom menu bar widgets for your Mac.** Combine live readings, app shortcuts and buttons in one widget. Pick its icon, color and warning level. Press **Option–Space** or click the sunglasses to open your bar.

[Create your first widget](#build-a-custom-widget) from scratch, adapt a template or ask your favorite assistant for ideas. You can do the entire design in a web chat without giving it access to your files.

<p align="center">
  <img src="Docs/handle.png" width="225" alt="Sightbar sunglasses with fan speed and agent counts"><br>
  <img src="Docs/row.png" width="520" alt="The open bar with Focus, fan RPM, volume, token usage and widget settings">
</p>

Pin as many widgets as you want to the active widget bar. Tab moves across pages when the row fills up. Pin separate readouts beside the sunglasses in the macOS menu bar. Option-click the glasses to collapse them. For crowded displays you can also switch to floating sunglasses.

[User guide](Docs/Guide.md) · [Build a widget](WIDGETS.md) · [Privacy](PRIVACY.md) · [Contribute](CONTRIBUTING.md)

## Download and install

Open [**GitHub Releases**](https://github.com/Ryanv030/Sightbar/releases) and look for a release with a `Sightbar-…-macOS-arm64.zip` asset. Releases with only source archives require the development steps below.

The app ZIP requires an Apple silicon Mac running macOS 27 or later. Unzip the download, quit any running copy of Sightbar and drag **Sightbar.app** into **Applications**. Open it there and click the sunglasses in the menu bar.

Official app ZIPs use Developer ID signing and Apple notarization. If you previously built Sightbar yourself, macOS may ask you to grant access again when you switch. For menu clicks and fan controls, check **System Settings → Privacy & Security → Accessibility**. Enable the copy from Applications. Subsequent official updates use the same app identity. Right-click the glasses and choose **Check Menu Access** to see whether Sightbar can reach the menu bar and Macs Fan Control.

### Build and run

For development, use Xcode with the macOS 27 SDK or matching command line tools. There are no package dependencies or developer account requirements.

```sh
git clone https://github.com/Ryanv030/Sightbar.git
cd Sightbar
./build.sh
open "Sightbar Dev.app"
```

The script builds Sightbar Dev with separate preferences and a separate bundle identifier. Quit the installed release before testing it so the two copies do not compete for global shortcuts. Development copies may need new permission grants after a rebuild.

**Installing Sightbar for someone?** Once the bar opens, [walk them through menu bar setup](#for-installing-agents) in chat. Sightbar won’t prompt them automatically.

## Make it yours

1. **Pick your sources.** Fans and sound work immediately on supported hardware. T3 Code, Grok Bot, Token Meter, Whisper Notes and Bluetooth start off. Turn on only the ones you want in **Integrations**.
2. **Arrange the bar.** Drag a widget left or right on the active bar to move it. To move widgets between pages or change the menu bar, click the sliders. In **Customize Sightbar**, choose **Persistent** for the menu bar or **Active** for the shortcut row. Drag pinned rows or use their arrows to reorder them. **Library** shows both pin choices side by side. Click a widget’s name to open it without pinning it. Choose which apps stay visible in **Focus** before hiding anything.
3. **Learn one shortcut.** Press **Option–Space**, use **Tab** or **Shift–Tab** to move, then press **Return**. On **Focus** and **Notes**, Return runs the action. Tab once more to reach the chevron for settings or history. Inside a widget, keep tabbing to a control, then use **Return** or **Space** on buttons and the arrow keys on sliders. Keys **1–9** open the first nine pinned panels directly. Press **Escape** to step back.

**Change a hotkey.** Open **Sliders → Shortcuts** or right-click the glasses and choose **Keyboard Shortcuts**. Select a shortcut, then press a new combination with Control, Option or Command. Escape cancels, × disables and ↺ restores the default. The backup launcher defaults to **Control–Option–B**. [How conflicts work](Docs/Guide.md#global-shortcuts)

**Want to show or hide app icons?** Open **Sliders → Persistent → Manage other icons**. In **System Settings → Menu Bar**, scroll to **Allow in the Menu Bar** and switch individual apps on or off. Use **Library** to change Sightbar’s own pins. **Glasses only** temporarily hides Sightbar’s readouts while keeping your pins.

| Widget | What you can do |
| --- | --- |
| Fans and sound | Toggle Automatic and Full blast from the bar. Open fan history from the glasses. Adjust or mute sound. |
| [Bluetooth](Examples/Bluetooth.json) | Count connected and paired devices. Open device controls to connect or disconnect an accessory. |
| [CPU & GPU](Examples/Processors.json) | Watch processor usage in the bar. Open two graphs of recent activity on Macs that report both readings. |
| [Wi-Fi](Examples/WiFi.json) | See a color-coded [signal rating](Docs/Guide.md#wi-fi). Open it for signal strength, noise and link speed to your router. |
| Focus | Keep selected apps visible. Press Control–Option–F again to hide new clutter. |
| Agent Control Tower | Check working, waiting and completed T3 Code chats. Expand helpers or jump into a thread. |
| Grok Bot | Pick a bot, draft a message, review in Grok or explicitly send through the desktop app. |
| [Whisper Notes](Docs/Guide.md#whisper-notes) | Copy the latest transcription or choose from the five most recent notes. |
| [Network](Examples/Network.json) | See upload and download speeds, track data usage while monitoring, and reset the session counter. |
| Token Meter | Inspect today’s usage, seven-day totals and available plan limits from the local cache. |

Click **ⓘ** beside a reading to [see what the number means](Docs/Guide.md#explain-a-reading). You can also Tab to the icon and press Return.

## Build a custom widget

**Make a mini app without rebuilding Sightbar.** In a build with Canvas support, open **Sliders → Create custom widget → Mini apps**. Pick **Room check**, try its controls with sample data, then pin it and set a signal reference at your desk. Walk closer to your router and the badge shows the difference. The whole design lives in [one JSON file](Examples/Canvas/RoomCheck.json).

**See what changed on your network.** Choose [Network activity](Examples/Canvas/NetworkActivity.json) under **Mini apps → JavaScript**. The badge animates with traffic. Open it to compare download and upload over the last minute, focus on one direction or hover over a point for the exact rate. You can change the animation and the entire panel in **Edit script**.

**For custom interactions**, try [Koi currents](Examples/Canvas/Koi.json) or [Pocket pixels](Examples/Canvas/Pixel.json) in **Mini apps → JavaScript**. Review the code, choose **Run sample**, then use **Add to bar** and explicitly enable **Run JavaScript**. Saving local data and painting behind the bar are optional. See the [script guide](Docs/Scripts.md) for the drawing API and trust model.

Your assistant can draw an original Active bar badge and panel, add local buttons, animate shapes and graph readings. Use **Copy prompt** to remix a design or **Edit widget code** to change it yourself. Developers can [connect their app](Docs/Canvas.md#connect-your-app) to a widget or try [Agent orbit](Examples/AgentOrbit.json) with T3 Code. The persistent menu strip keeps a compact text readout.

<p align="center"><img src="Docs/agent-orbit.png" width="354" alt="Agent orbit sample with three rings for working threads, requests and completed threads"></p>

For a standard widget, try making [Desk check](Examples/DeskCheck.json). Show free space in the bar, then open the panel for today’s data usage, download speed, the time and two buttons for Focus and volume. You can change every part of it.

<p align="center"><img src="Docs/studio.png" width="612" alt="Build a custom widget with an assistant, start from scratch or choose a mini app or Mac widget"></p>

**With an assistant**

1. Choose **Copy prompt** (⌘C). Studio opens a text box for the reply. Paste the prompt into your favorite chat and tell your assistant what you do on your Mac.
2. Pick an idea and copy the widget code. Press your bar shortcut or click the sunglasses to return. Paste into the box (⌘V) and choose **Preview widget** (⌘Return).
3. Try the sample preview, edit the design and choose **Add to bar** or **Save to library**. Review the readings and buttons before you enable them.

**On your own** — Pick **Network**, **Bluetooth**, **CPU & GPU** or **Wi-Fi** under **Mac widgets**. Adjust the name and colors or choose **Add to bar** as it is. **Customize readings & buttons** opens the full editor. Choose **Start from scratch** to combine up to four readings and three buttons. **More templates** includes Date & time, Free space & uptime, Volume & mute and Data usage. These work without extra apps or accessories. The editor works offline. You can [share the finished design](WIDGETS.md) without including your live data, app bindings or permissions.

<p align="center"><img src="Docs/custom-widget.png" width="612" alt="Desk check widget editor with a free space badge, a sample preview, and Focus and volume buttons"></p>

Need a reading from your own workflow? Try [Build queue](Examples/LocalValue.json). It displays a short value supplied by a separate local app or script. You pick the app its button opens on your Mac. [Connect a local value](WIDGETS.md#connect-a-local-value) without recompiling Sightbar.

### Updates

Right-click the sunglasses and choose **Updates → Check for Updates**. Automatic checks are off by default. Enable **Check GitHub daily** for a dot on the menu bar glasses when a newer release is available. Choose **Include beta releases** to see previews too. Beta builds default to including previews unless you’ve chosen otherwise. Open the release for notes and installation instructions. This version does not install updates automatically.

## For installing agents

Offer this optional walkthrough after the first launch. Ask one step at a time. The user can skip straight to cleanup or keep their current setup.

### 1. Find out which icons earn their space

> Which menu bar icons do you use most? What do you glance at, and which ones do you click to get something done? I can list the apps allowed in your menu bar if that’s easier.

If they opt in, open **Sliders → Persistent → Manage other icons** and read the app names and switches under **Allow in the Menu Bar**. An enabled app may be closed or hidden in overflow. Group long lists by purpose and ask which ones they rely on. If they want ideas beyond the menu bar, check app names in **Sliders → Running apps**, `/Applications` and `~/Applications`. Skip documents, messages and account data.

### 2. Offer widget replacements

> Would you like me to turn any of those routines into Sightbar widgets? Which information should stay beside the glasses, and what would you like to reach with Option–Space? You can try the widgets before hiding any icons.

Offer **two or three ideas** based on their answers. Recommend specific apps and accessories only when the user has confirmed they use them. If they haven’t named any, start with built-in readings such as storage, time or network speeds. Explain what each widget shows, what a click or Return does, any access it needs and which original features they’d still need the app for. Distinguish existing widgets, Studio recipes and ideas that require new code.

| If they often… | Suggest |
| --- | --- |
| Check free space before large downloads | **[Desk check](Examples/DeskCheck.json)** shows free space on the bar and download speed in its panel. No companion app required. |
| Switch between T3 Code and an editor | **Agent Control Tower** beside the glasses. Show running, waiting and done counts. Click the counts to open the tower. Requires the T3 Code integration. |
| Check AirPods before calls | **Call check** on the Active bar. Show an AirPods icon and charge. Open a panel with Bluetooth and output volume controls. Requires Bluetooth access. |
| Dictate in Whisper Notes and paste into a writing app | **[Whisper Notes](Examples/WhisperNotes.json)** on the Active bar. Press Return on the waveform to copy the latest note, or use the chevron for recent notes. Requires the Whisper Notes integration and setup of the notes folder. |
| Hunt for exported files after leaving a design app | **Exports** on the Active bar. A folder icon opens a panel with a button for their chosen folder. This needs a native widget. |

### 3. Set up and try their picks

> Which ones should I set up? For each, would you like a symbol, a short label or a live number? Should it stay beside the glasses, appear on the Active bar, or both?

[Build or pin their choices](#make-the-chosen-icon) and preserve existing pins. Leave the originals visible while the user tries the widgets. Offer to change any conflicting hotkeys in **Sliders → Shortcuts**. Verify the live readings, panel and keyboard navigation. Let the user try actions like copying a note or hiding windows.

### 4. Offer a separate menu bar cleanup

> What should I do with the original icons?
>
> - **Keep everything** as it is.
> - **Hide duplicates** where you’ve tried the Sightbar replacement.
> - **Pick individually** which icons to keep or hide.
> - **Sightbar only** — hide every other app icon and keep Apple’s system controls.

Before changing anything, name the affected apps and flag any controls that depend on the original icon. For example, hiding **Macs Fan Control** can break Sightbar’s fan preset toggle. For menu-only apps, check how the user can reopen them. A widget choice alone doesn’t authorize hiding an icon.

Apply their selection through **Manage other icons**. For **Sightbar only**, make sure **Use menu bar** is on and leave **Sightbar** enabled. Change only the agreed app switches. Leave apps running and Apple’s controls unchanged. Recheck the switches, report any exceptions and show the user how to restore an icon from the same screen or unpin a widget in **Library**.

### Make the chosen icon

Check **Sliders → Library** first. If the widget exists, pin it under **Active** for the shortcut row or **Menu** for the persistent strip. Enable only the integrations the user chooses.

**For a custom combination**, open **Sliders → Create custom widget → Start from scratch**. Choose a tint, readings and panel buttons. **Bar badge** puts a reading first and normally sets the Active icon and value. To try the [Desk check recipe](Examples/DeskCheck.json), choose **Import** in Studio or copy this code and select **Paste widget**.

```json
{
  "title": "Desk check",
  "tint": "sky",
  "symbol": "chart.bar.fill",
  "readings": ["storage", "dataToday", "download", "clock"],
  "actions": ["focus", "volume"],
  "warnBelow": 0
}
```

Preview it, then choose **Add to bar** for Active or **Save to library** for later pinning. The persistent strip normally shows the value as text. For a different icon, use the menu beside the widget name or change the optional `symbol` field. The user reviews each reading and action before saving. Leave that choice to them.

**If you’re the agent**, run `/Applications/Sightbar.app/Contents/MacOS/Sightbar --widget-guide` to get this build’s supported IDs. Validate the file with `/Applications/Sightbar.app/Contents/MacOS/Sightbar --validate-widget Examples/DeskCheck.json`. Offer the design for review. To open an installed app, use `openApp` and have the user link it locally. To show a count from another tool, first agree on a [local source](WIDGETS.md#connect-a-local-value) and who will keep it updated. Explain any extra permissions and get approval before setting up a producer.

**For custom graphics or interactions**, check that the installed app’s `--widget-guide` includes canvas version 1. Follow the [Canvas guide](Docs/Canvas.md). Use `--preview-widget design.json sample.png` to inspect the badge and panel offline. Canvas 2 contains JavaScript. Ask before running an imported script and only add `--run-script` when approved. Keep test values fictional, ask before connecting a producer and let the user choose access. You can share the resulting JSON independently of the app.

**For a new native integration or an unsupported system action**, adapt the [native Downloads example](WIDGETS.md#native-extensions).

1. In `badge()`, use `AnyView(Label("Exports", systemImage: "folder.fill"))` for an SF Symbol. For an installed app’s artwork, load `NSWorkspace.shared.icon(forFile: appURL.path)` into a resizable SwiftUI `Image(nsImage:)`. Keep the badge legible at 118 × 34 points.
2. Put buttons in `panel(close:)`. Register the widget in [AppWidget.swift](Sources/AppWidget.swift) with a unique ID. Using the app’s bundle ID connects its **Running apps** icon to the panel.
3. For a custom persistent readout, update [MenuStrip.swift](Sources/MenuStrip.swift) separately. Follow the [integration pattern](WIDGETS.md#adding-a-data-source) for new data access, then [test and rebuild](CONTRIBUTING.md#local-checks).

## Permissions and limits

- Optional **Accessibility** access enables menu clicks, fan presets and verified Grok send attempts. macOS may also request **Bluetooth** access. See [what Sightbar reads and stores](PRIVACY.md).
- Fan readings and Bluetooth power controls depend on undocumented macOS interfaces. Cache formats, desktop links and English menu labels can change. Some Macs have no fans. Check [the guide](Docs/Guide.md) for individual requirements and fallbacks.
- This independent project has no affiliation with the makers of the apps it integrates with.

## Development

Run `./build.sh test` for the fixture suite and `./build.sh smoke` for the offline prompt and paste test. See [Contributing](CONTRIBUTING.md) for additional development checks, [Security](SECURITY.md) for private reports and [the MIT license](LICENSE) for reuse. The app bundle includes [third-party notices](ThirdPartyNotices.txt).
