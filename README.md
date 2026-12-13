<img src="Docs/Sightbar.png" width="96" align="right" alt="">

# Sightbar

**A second bar for live controls on macOS.** Press **Option–Space** or click the sunglasses. Check your fan speed, switch headphones, or see which coding agents need you. Press Escape and get back to work.

<p align="center">
  <img src="Docs/handle.png" width="225" alt="Sightbar sunglasses with fan speed and agent counts"><br>
  <img src="Docs/row.png" width="520" alt="The open bar with Focus, fan RPM, volume, token usage and widget settings">
</p>

Pin as many widgets as you want to the active widget bar. Tab moves across pages when the row fills up. Pin separate readouts beside the sunglasses in the macOS menu bar. Option-click the glasses to collapse them. For crowded displays you can also switch to floating sunglasses.

[User guide](Docs/Guide.md) · [Build a widget](WIDGETS.md) · [Privacy](PRIVACY.md) · [Contribute](CONTRIBUTING.md)

## Build and run

This is a **source preview** for macOS 27 or later. It has been tested on Apple silicon. Use Xcode with the macOS 27 SDK or the matching command line tools. There are no package dependencies, developer account requirements or hosted services to set up.

```sh
git clone https://github.com/Ryanv030/Sightbar.git
cd Sightbar
./build.sh
open Sightbar.app
```

The script builds a local app in the project directory. To keep it in Applications, quit the app and move `Sightbar.app` there before granting permissions. There is no Developer ID signature or notarized download in this preview.

**Installing Sightbar for someone?** Once the bar opens, [walk them through menu bar setup](#for-installing-agents) in chat. Sightbar won’t prompt them automatically.

## Make it yours

1. **Pick your sources.** Fans and sound work immediately on supported hardware. T3 Code, Grok Bot, Token Meter, Whisper Notes and Bluetooth start off. Turn on only the ones you want in **Integrations**.
2. **Arrange the bar.** Click the sliders. In **Customize Sightbar**, choose **Persistent** for the menu bar or **Active** for the shortcut row. Drag pinned rows or use their arrows to reorder them. **Library** shows both pin choices side by side. Click a widget’s name to open it without pinning it. Choose which apps stay visible in **Focus** before hiding anything.
3. **Learn one shortcut.** Press **Option–Space**, use **Tab** or **Shift–Tab** to move, then press **Return**. On **Focus** and **Notes**, Return runs the action. Tab once more to reach the chevron for settings or history. Inside a widget, keep tabbing to a control, then use **Return** or **Space** on buttons and the arrow keys on sliders. Keys **1–9** open the first nine pinned panels directly. Press **Escape** to step back.

Right-click the glasses to see the active shortcuts. If another app owns Option–Space, Sightbar tries Control–Space and then Control–grave. **Control–Option–B** is a backup.

**Want to show or hide app icons?** Open **Sliders → Persistent → Manage other icons**. In **System Settings → Menu Bar**, scroll to **Allow in the Menu Bar** and switch individual apps on or off. Use **Library** to change Sightbar’s own pins. **Glasses only** temporarily hides Sightbar’s readouts while keeping your pins.

| Widget | What you can do |
| --- | --- |
| Fans and sound | Toggle Automatic and Full blast from the bar. Open fan history from the glasses. Adjust or mute sound. |
| Bluetooth | Check AirPods battery levels and connect or disconnect paired devices. |
| Focus | Keep selected apps visible. Press Control–Option–F again to hide new clutter. |
| Agent Control Tower | Check working, waiting and completed T3 Code chats. Expand helpers or jump into a thread. |
| Grok Bot | Pick a bot, draft a message, review in Grok or explicitly send through the desktop app. |
| [Whisper Notes](Docs/Guide.md#whisper-notes) | Copy the latest transcription or choose from the five most recent notes. |
| [Network](Examples/Network.json) | See upload and download speeds, track data usage while monitoring, and reset the session counter. |
| Token Meter | Inspect today’s usage, seven-day totals and available plan limits from the local cache. |

## Build a widget in a minute

Choose **Sliders → Create widget**. Pick a starter, choose a reading for the badge, and add buttons. For example, try [AirPods & Volume](Examples/AirPods.json) with an alert below 20% and a mute button. Preview the design, then choose **Add to bar**.

<p align="center"><img src="Docs/studio.png" width="645" alt="Widget Studio showing an AirPods battery and volume design with Bluetooth and Mute controls"></p>

You can use the editor offline, share a small JSON design or [write a native SwiftUI widget](WIDGETS.md). Model assistance is optional. Studio supports local Ollama models and a separate ChatGPT sign-in for ChatGPT or Codex. Online requests can consume plan allowance or credits. Installed widgets run without model calls. Screenshots use sample readings.

## For installing agents

Offer this optional walkthrough after the first launch. Ask one step at a time. The user can skip straight to cleanup or keep their current setup.

### 1. Find out which icons earn their space

> Which menu bar icons do you use most? What do you glance at, and which ones do you click to get something done? I can list the apps allowed in your menu bar if that’s easier.

If they opt in, open **Sliders → Persistent → Manage other icons** and read the app names and switches under **Allow in the Menu Bar**. An enabled app may be closed or hidden in overflow. Group long lists by purpose and ask which ones they rely on. If they want ideas beyond the menu bar, check app names in **Sliders → Running apps**, `/Applications` and `~/Applications`. Skip documents, messages and account data.

### 2. Offer widget replacements

> Would you like me to turn any of those routines into Sightbar widgets? For example, I could keep T3 counts beside the glasses and put Token Meter on the bar you open with Option–Space. You can try both before hiding the originals.

Offer **two or three ideas** based on their apps. Explain what each widget shows, what a click or Return does, any access it needs and which original features they’d still need the app for. Distinguish existing widgets, Studio recipes and ideas that require new code.

| If they often… | Suggest |
| --- | --- |
| Switch between T3 Code and an editor | **Agent Control Tower** beside the glasses. Show running, waiting and done counts. Click the counts to open the tower. Requires the T3 Code integration. |
| Check headphones before Zoom calls | **Call check** on the Active bar. Show an AirPods icon and charge. Open a panel with Bluetooth and output volume controls. Requires Bluetooth access. |
| Dictate in Whisper Notes and paste into a writing app | **[Whisper Notes](Examples/WhisperNotes.json)** on the Active bar. Press Return on the waveform to copy the latest note, or use the chevron for recent notes. Requires the Whisper Notes integration and setup of the notes folder. |
| Hunt for exported files after leaving a design app | **Exports** on the Active bar. A folder icon opens a panel with a button for their chosen folder. This needs a native widget. |

### 3. Set up and try their picks

> Which ones should I set up? For each, would you like a symbol, a short label or a live number? Should it stay beside the glasses, appear on the Active bar, or both?

[Build or pin their choices](#make-the-chosen-icon) and preserve existing pins. Leave the originals visible while the user tries the widgets. Verify the live readings, panel and keyboard navigation. Let the user try actions like copying a note or hiding windows.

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

**For a custom combination**, open **Sliders → Create widget**. Choose a tint, readings and panel buttons. **Bar badge** puts a reading first and normally sets the Active icon and value. For example, `airpods` gives you earbuds and `volume` gives you a speaker. To build Call check, save this [recipe](WIDGETS.md#shareable-designs) as `CallCheck.json` and choose **Import** in Studio.

```json
{
  "title": "Call check",
  "tint": "sky",
  "readings": ["airpods", "volume", "battery"],
  "actions": ["bluetooth", "volume"],
  "warnBelow": 20
}
```

Preview it, then choose **Add to bar** for Active or **Save to library** for later pinning. The persistent strip normally shows the value as text. JSON accepts only the five fields above and supported readings and actions.

**For a specific symbol, app logo or new action**, adapt the [native Downloads example](WIDGETS.md#native-extensions).

1. In `badge()`, use `AnyView(Label("Exports", systemImage: "folder.fill"))` for an SF Symbol. For an installed app’s artwork, load `NSWorkspace.shared.icon(forFile: appURL.path)` into a resizable SwiftUI `Image(nsImage:)`. Keep the badge legible at 118 × 34 points.
2. Put buttons in `panel(close:)`. Register the widget in [AppWidget.swift](Sources/AppWidget.swift) with a unique ID. Using the app’s bundle ID connects its **Running apps** icon to the panel.
3. For a custom persistent readout, update [MenuStrip.swift](Sources/MenuStrip.swift) separately. Follow the [integration pattern](WIDGETS.md#adding-a-data-source) for new data access, then [test and rebuild](CONTRIBUTING.md#local-checks).

## Permissions and limits

- Optional **Accessibility** access enables menu clicks, fan presets and verified Grok send attempts. macOS may also request **Bluetooth** access. See [what Sightbar reads and stores](PRIVACY.md).
- Fan readings and Bluetooth power controls depend on undocumented macOS interfaces. Cache formats, desktop links and English menu labels can change. Some Macs have no fans. Check [the guide](Docs/Guide.md) for individual requirements and fallbacks.
- This independent project has no affiliation with the makers of the apps it integrates with.

## Development

Run `./build.sh test` for the fixture suite and `./build.sh smoke` for the local sign-in callback check. See [Contributing](CONTRIBUTING.md) for optional provider tests, [Security](SECURITY.md) for private reports and [the MIT license](LICENSE) for reuse. The app bundle includes [third-party notices](ThirdPartyNotices.txt).
