# Using Sightbar

[Back to the project](../README.md) · [Privacy and permissions](../PRIVACY.md)

## Getting around

Fans and sound are available immediately. In **Integrations**, select the optional sources you want and save. To change your choices later, right-click the sunglasses or open **Sliders → Integrations**. Turning off a source unpins its widget and blocks new reads. Custom designs remain installed and show **Off** for disabled readings. Opening a locked widget brings up the same choices.

Click the sunglasses or press **Option–Space**. Each opening starts on one compact row. Press **Tab** or **Shift–Tab** to cycle through the widgets and sliders, then **Return** to activate the highlighted item. Focus and Notes each have two stops. **Return** on the label runs Focus or copies the latest note. **Tab** once more and press **Return** on the chevron to open settings or history. **↓** opens the same panel from either stop. Left and right arrows also work on the bar. Press **1–9** to open one of the first nine pinned panels directly. **Escape** returns to the bar, and another Escape dismisses it.

Inside a widget, **Tab** and **Shift–Tab** move the lime outline through available controls. **Return** or **Space** presses the highlighted button. Use the arrow keys on sliders. Text fields keep their usual editing keys. In Grok, **Shift–Tab** from the message field moves back through the bots. Press **Return** to choose one and resume typing. With a saved Focus list, **Shift–Tab** from a newly opened Focus panel jumps straight to **Focus** or **Refocus**. The widget picker also includes pin and reorder controls.

### Global shortcuts

Open **Sliders → Shortcuts** or right-click the glasses and choose **Keyboard Shortcuts**. Select a shortcut by clicking it or using Tab and Return. Press a key with Control, Option or Command. You can also include Shift. Escape cancels recording. Use **×** to disable just that shortcut or **↺** to restore its default. Changes apply immediately and stay on this Mac. You can always open the bar by clicking the glasses.

| Action | Default |
| --- | --- |
| Active widget bar | Option–Space |
| Backup launcher | Control–Option–B |
| Focus / Refocus | Control–Option–F |
| Bluetooth | Control–Option–A |
| Agent Control Tower | Control–Option–T |
| Grok Bot composer | Control–Option–G |

If another Sightbar action has the combination or macOS rejects it, the previous shortcut stays in place. Disable a binding before assigning it to another action. Some system shortcuts never reach the recorder, and app-specific shortcuts can be overridden by global ones. Choose an uncommon combination. If a saved custom key is unavailable at launch, the editor shows **Unavailable** so you can reassign it.

At launch, the default launcher tries Control–Space and then Control–grave if Option–Space is taken. The default Focus, Bluetooth and Tower shortcuts try adding Shift when busy. Check **Shortcuts** for the active bindings. The rest of this guide uses the defaults.

### Customize Sightbar

Open the sliders or right-click the glasses and choose **Customize Sightbar**. Changes save immediately.

- **Persistent** controls the readouts beside the glasses in the macOS menu bar. Click a reading to open its panel. Turn off **Color** for a monochrome icon. Green shows running agents, orange shows requests for attention and lavender shows completed work. Option-click the glasses for **Glasses only**, then Option-click again to restore your choices. If the strip gets crowded, right-click the glasses for extra panels or click the dots when space permits. macOS may hide the entire item when space runs out.
- **Manage other icons** opens System Settings → Menu Bar. Adjust built-in controls or scroll to **Allow in the Menu Bar** to hide individual apps. Keep Sightbar enabled, and keep Macs Fan Control enabled if using the fan toggle.
- **Library** lists all widgets with separate Menu and Active pins. A widget can appear in either place, both or neither. In each bar’s tab, drag the grip of a pinned row or use the arrows to move it.
- **Active** controls the row opened by the sunglasses or the shortcut. There is no pin limit. When the row fills up, use Tab, Shift–Tab or the page arrows to reach the remaining widgets. Click any widget name in that list to open it. If you unpin everything, the **+** button opens the same editor. Changes are saved locally.
- Click the fan icon or highlight it and press Return to toggle **Automatic** and **Full blast**. Sightbar checks the active preset before switching. If neither preset is clearly marked, the toggle makes no change. Click the RPM reading or open **Sliders → Library → Fan speeds** to see both fan speeds and up to a minute of history. Click a fan to choose its reading. Pin **Fan speeds** under Persistent to display its RPM. Sightbar reads RPM directly and delegates preset changes to Macs Fan Control. The undocumented AppleSMC interface varies by hardware and OS release. See [SMC protocol notes](https://github.com/raminsharifi/MacFanControl). Unavailable readings display a dash.
- Click the speaker to adjust or mute the default output. Some external devices manage their own volume.
- For a floating launcher, open the sliders and turn off **Use menu bar** in Persistent. Drag the floating sunglasses along the top edge. This mode has separate RPM and T3 toggles in the right-click menu. The native pins return when you switch back. If macOS hides the icon, press Control–Option–B to reach the sliders.
- Highlight **Bluetooth** and press **Return** or **↓** to open the device list. The badge shows the number of connected devices when Bluetooth is on.

## Explain a reading

Open a saved widget and click **ⓘ** next to a reading, or reach it with **Tab** or **Shift–Tab** and press **Return** or **Space**. The explanation opens below the readings and follows the current value. Choose another icon to switch explanations. Use the same icon again or press **Escape** to dismiss help. A second **Escape** closes the panel.

For example, **Background noise** measures radio energy on the Wi-Fi channel. A more negative value is quieter. **Signal above noise** tells you how much the signal stands out from that background. A bigger gap is better.

The readings from **Wi-Fi**, **Network**, **Bluetooth** and **CPU & GPU** keep their explanations when you combine them in a custom design. The icons appear in the saved panel. The bar and Studio previews stay compact.

## Network

Choose **Sliders → Create custom widget → Network → Add to bar** to install the Network starter. The active bar shows **↓ download** above **↑ upload** in Mbps, switching to Kbps below 1 Mbps. Usage totals are in decimal GB. Open Network for today’s total, separate download and upload totals, and a resettable session counter.

Sightbar reads the Mac’s Wi-Fi and Ethernet byte counters about once a second while visible and every 15 seconds in the background. Each rate averages the most recent five seconds of traffic, updating about once a second. After a gap, the average starts with fresh samples. Daily and session totals count the original byte changes. A dash means Sightbar is waiting for a recent sample. Local transfers count too. No speed-test traffic is generated. Monitoring runs while Network is pinned or its panel is open. It cannot recover traffic from before monitoring started. Resetting the session leaves today’s total intact.

## Wi-Fi

**Wi-Fi** rates the signal reaching your Mac. The label works in both color and monochrome. Open the widget to see the exact signal power in dBm. A number closer to zero means a stronger signal.

| Badge | Color | Signal in dBm |
| --- | --- | --- |
| Excellent | Green | −55 or higher |
| Good | Blue | −67 to −56 |
| Fair | Amber | −74 to −68 |
| Weak | Red | −75 or lower |

Click **ⓘ** beside a reading, or Tab to it and press Return. A checkmark shows where your measurement falls. These ranges are rough guides. Even with a strong signal, a busy network can slow things down.

- **Background noise** gets quieter as the number gets more negative. Sightbar labels −90 dBm or lower as quiet, −89 to −81 as moderate, and −80 or higher as noisy. The gap between your signal and the noise matters more than noise alone.
- **Signal above noise** measures that gap. A signal of −54 dBm with noise at −94 dBm gives 40 dB of separation. Aim for [25 dB or more for calls and 20 dB or more for browsing](https://documentation.meraki.com/Wireless/Design_and_Configure/Architecture_and_Best_Practices/Signal-to-Noise_Ratio_%28SNR%29_and_Wireless_Signal_Strength). Below 20 dB, your connection may cut out.
- **Link to router** shows the speed your Mac uses to send data to your router. [Maximum speeds vary by hardware and Wi-Fi standard](https://support.apple.com/guide/deployment/dep268652e6c/web). For example, an older link can peak at 144 Mbps, while faster ones can reach 866–1,200 Mbps or more. Compare the reading at your desk with the reading near your router. Use **Network** to see how much data is actually moving.

The widget checks the current connection about every five seconds while displayed. **Off** means the radio is off. **No link** means the Mac has no usable signal reading. A dash marks an unavailable measurement.

## CPU & GPU

**CPU & GPU** puts both percentages in the bar. Open it to see up to 30 recent samples, newest on the right. CPU usage measures the share of time all cores spent busy. GPU usage comes from the graphics driver. If the driver supplies no reading, Sightbar shows a dash. CPU needs two samples after a pause.

## Agent Control Tower

Pin **Agent Control Tower** under **Persistent** for live T3 counts, or press **Control–Option–T**. If that shortcut is taken, Sightbar tries Control–Option–Shift–T. Right-click the glasses to see the registered shortcut. In floating mode, turn off **Beside glasses** in the panel to hide the counts. The full widget is also available from **Sliders → Library → Agent Control Tower**, including when using the native menu bar icon.

The counters cover local main chats. A conversation and its helpers count once. Settled, snoozed, archived and deleted chats are excluded.

- Green **▶ Working** includes active chats, queued work and parents waiting for delegated work. A cancelled follow-up does not hide a running turn.
- Amber **! Needs you** lists pending questions and approvals first, then failures. Handle requests inside T3 Code.
- Violet **✓ Done** shows completed main chats until they are settled or work resumes. Cancelled and interrupted runs do not count as completions.

Type part of a title, project or model to narrow the list. Use **Tab** or **↓** to move forward and **Shift–Tab** or **↑** to go back. **Return** opens the highlighted chat or the first match if you haven’t moved yet. Tab continues to the other panel controls after the last chat. The arrow keys wrap within the results. The selection follows the same chat through live updates. If that chat disappears, press Tab to choose again. Click a count or press **Command–1**, **Command–2** or **Command–3** to filter by Working, Needs you or Done. Repeat to clear the filter.

A numbered chevron beside a chat reveals its subagents. Click it or select the chat and press **Command–D**. Expanded helpers are available to Tab and Return without changing the counters. **Command–N** opens a blank composer in T3 Code. Sightbar sends no prompts.

This integration reads local T3 Code desktop metadata from `~/.t3/userdata/environment-id` and the v2 projections in `statev2.sqlite`. The SQLite connection is read-only. While T3 is running, visible counts and the open panel refresh every two seconds. The footer shows the last successful refresh time. Click the circular arrow to check immediately. The widget reads titles, project names, models, identifiers, statuses and timestamps. It never queries message tables or opens account credentials. It requires neither Accessibility nor model credits. Remote machines are excluded. The local database schema and `t3code:` links are version-dependent. A future T3 update could require changes.

## Quick controls

**Control–Option–F** clears clutter. First choose which apps stay visible in **Sliders → Library → Focus**. On the bar, click **Focus** or **Refocus** or highlight it and press **Return**. The bar closes when Focus runs. Click the chevron beside the label or press **↓** while highlighted to edit the list without hiding anything. If the list is empty or none of the chosen apps are visible, Sightbar opens settings automatically. Each pass hides other visible regular apps across Spaces, leaving menu extras and already-hidden apps alone. At least one chosen app must be visible. Apps stay hidden when you quit Sightbar. Open an app normally whenever you want it back.

**Control–Option–A** opens **Bluetooth**. Connected devices appear first. Click Connect or Disconnect for a single device. Disconnected battery readings are last-known values. The optional power control uses an undocumented macOS interface and asks for confirmation before switching everything off. macOS may request Bluetooth access. Some devices and profiles require Bluetooth Settings. For either shortcut, Sightbar tries the same key with Shift added if registration fails. Check the right-click menu for the registered keys.

**Automatic** and **Full blast** select [Macs Fan Control presets](https://crystalidea.com/macs-fan-control/fan-presets) for all fans. Enable its menu bar icon and allow Sightbar in Accessibility. Sightbar can start Macs Fan Control minimized. The menu can briefly appear while Sightbar locates the two English preset names and checks which is marked. If the switch is unconfirmed, check the active preset in Macs Fan Control. Sightbar never retries the preset press automatically. Switching presets can discard unsaved custom fan settings.

### Check menu access

Right-click the sunglasses and choose **Check Menu Access**. This read-only check shows the running app path, whether macOS grants Accessibility, whether Finder’s menu bar responds, and whether Macs Fan Control exposes a usable menu button. A missing button can mean its icon is hidden or the app is unresponsive. Check its settings before changing Accessibility. The check leaves your preset alone.

If Accessibility is off, enable the installed copy in **System Settings → Privacy & Security → Accessibility**, quit Sightbar and reopen it from Applications. Official builds use the same Developer ID team and bundle identifier. Sightbar Dev has separate permissions.

## Widget Studio

Open **Sliders → Create custom widget** or right-click the sunglasses and choose **Custom Widget Studio**.

**Start from scratch** to combine your own readings and actions. Give the widget a name, choose a symbol and color, and use **Bar badge** to select the main reading. **Warn below** changes the color of low percentages.

Under **Mac widgets**, pick **Network**, **Bluetooth**, **CPU & GPU** or **Wi-Fi**. The cards use sample values. Set a name and colors, then choose **Add to bar**. Review the readings and buttons, then choose **Save access**. For Bluetooth, also enable **Bluetooth** in **Integrations**. The custom widget shows connected and paired counts and has a **Manage devices** button. Open **More templates** for four more built-in options.

- **Date & time** shows the time in the bar and the date in the panel.
- **Free space & uptime** shows available disk space and how long your Mac has been running.
- **Volume & mute** opens volume controls and lets you toggle mute when your audio output supports it.
- **Data usage** shows how much data your Mac has transferred today and since your last session reset.

For designs that use specific apps or accessories, choose **Import** and select a [widget design](../WIDGETS.md#shareable-designs).

### Try an interactive mini app

In **Create custom widget → Mini apps**, try **Signal dial** to switch between signal strength and the gap above noise. **Link history** compares the last minute of readings while the widget is visible. **Room check** remembers a reference point as you move. **Session goals** counts completed tasks and can open an app of your choice.

For a [scripted widget](Scripts.md), choose **Koi currents**, **Pocket pixels** or **New script** under JavaScript. Check **Edit script** before running unfamiliar designs. Choose **Run sample** to try the widget with synthetic data. When saving, check **Run JavaScript in the drawing sandbox** or the widget stays paused. Storage and Active bar artwork have separate approval boxes. Use **Access** to change these choices.

Try buttons in the sample preview before granting access. Press Tab and Return or Space, or click a button. Choose **Edit widget code** to edit the [portable design](Canvas.md) or **Copy prompt** to revise it in chat. Preview changes, then save. Pressing an app action in preview is disabled.

Local counters and reference points are temporary. They reset when you save edits, change access or quit. A new layout triggers another review of the readings and actions. A widget with no allowed readings pauses.

### Adjust a template

Choose **Edit** on a saved template to change its name or colors. **Customize readings & buttons** opens the full editor with those changes intact. Designs with custom combinations open directly in the editor. Appearance changes keep existing access choices. Adding a new reading or button triggers a review before saving. You can always review grants from **Access** on the saved widget.

<p align="center"><img src="widget-settings.png" width="612" alt="CPU and GPU settings with paired chart colors and a shortcut to the full editor"></p>

### Get ideas from any assistant

1. Choose **Copy prompt** (⌘C). Studio opens a text box for the reply. Paste the prompt into whichever chat you already use. It works in a browser without access to your Mac. Describe a routine and any apps or devices you use for it. For example, “I check free space before downloading large files.” You can ask for ideas using only built-in readings.
2. Choose a suggestion or combine ideas. Copy the single block of widget code in the reply. There is no file to download.
3. Use your bar shortcut or click the sunglasses to return to the box. Paste the code with **⌘V** or **Paste from clipboard**. Choose **Preview widget** (⌘Return). You can correct any errors in the box and try again.
4. Check the sample preview and make any edits. **Add to bar** pins the widget. **Save to library** keeps it available for later. Review each reading and action and choose **Save access**. In a saved widget, **Access** lets you change these choices or disable all readings to pause the widget.

<p align="center"><img src="paste-widget.png" width="612" alt="Paste widget code screen with the reply box, Copy again and Preview widget"></p>

**Copy again** copies the prompt without changing the text in the box. **Back** or **Escape** clears the box and returns to your original design. If you already have widget code, choose **Paste widget** at the top of Studio to preview it directly.

For revisions, choose **Edit**. If you see the template settings, choose **Customize readings & buttons**. Choose **Copy prompt to refine** to include the current design. After pasting the prompt into chat, you can use **Copy sample** to send a sample image. Run a scripted sample first if you want its image. A successful preview updates your draft. **Swap versions** lets you compare it with the previous draft. Choose **New** to start a separate widget. **Import** opens a separate design from a JSON file. **Export** saves a [portable design](../WIDGETS.md).

### Connect local apps and data

To launch any Mac app, add **Open app** under **Buttons**, then use **Choose app** after saving. Sightbar keeps that choice on your Mac. Some readings require an integration. A chat can design the controls but cannot access your apps’ data through Sightbar.

For data outside the built-in readings, **Local value** needs a separate source that writes the value. Use **Copy path** on the saved widget to [connect a producer](../WIDGETS.md#connect-a-local-value). A pasted design alone cannot supply a new live data source.

### Whisper Notes

1. For a latest-note fallback, create **Sightbar Whisper Notes** in Apple Shortcuts with just [Whisper Notes](https://whispernotes.app/)’ **Get Last Transcription** action. Leave the text as output. Check the shortcut before enabling the integration because Sightbar runs it by name.
2. In Studio, choose **Import** and select the downloaded [Whisper Notes design](../Examples/WhisperNotes.json). You can also choose **Start from scratch**, add the **Whisper Notes** reading and **Copy note** button, and give the widget a name. Save the widget and enable **Whisper Notes** in Integrations. Studio only shows sample text.
3. Open the chevron beside **Notes** and use **Choose folder…** to select the storage folder shown in Whisper Notes. Select the folder containing `messages.json`. macOS may ask to allow access. If the library is unavailable, Sightbar tries the shortcut for one note. Choose the folder again if you move your library.
4. Click **Notes** or press **Return** on it to copy the latest transcription and dismiss the bar. The chevron opens up to five recent notes, newest first. Click a row or use **Tab** and **Return** to copy the full transcription and close just the panel. **Refresh** reloads the list. Closing the panel clears the text from Sightbar.

Sightbar skips deleted and blank notes. The local library limit is 64 MiB and the copy limit is 2 MiB per note. Widgets combining Whisper Notes with other readings or actions use the shortcut for a single preview.

### Studio privacy

Studio does not sign in to any assistant or contact a model. **Copy prompt** includes the supported widget format and your current draft if you have one. Review widget titles before sharing. Previews use samples. See [Privacy](../PRIVACY.md) for the clipboard and earlier sign-in behavior.

## Optional running apps

Choose **Sliders → Running apps** or start typing a name on the bar. The app list loads on demand and updates while open. Escape clears a search and then returns to the widgets. The sunglasses button next to the tabs also returns to widgets. Sightbar leaves the system menu bar icons alone.

- With optional Accessibility permission, a click tries the app's first menu bar button. Some buttons perform an action directly. Option-click always requests the application window. The Macs Fan Control icon opens the live panel, which includes separate app and menu actions.
- Without Accessibility permission, click an ordinary app to open or activate it. Type to search across groups. Tab and Shift–Tab cycle through matches across pages. Return opens the highlighted app or the first visible result.
- Choose **Chat**, **Web**, **Dev**, **Create** or **Tools**. Drag any app onto a tab or right-click it to change its group. Automatic grouping uses the app’s identifier and declared category.
- Drag sideways to sort. When there’s more than one page, use the arrows or the left and right keys. Group changes and ordering are saved locally.
- All includes regular macOS apps and standalone third-party background utilities. System services and common helpers are filtered out. Multiple instances of the same app share one icon. Some menu-only utilities ignore reopen requests. Choose **Enable app menus…** in Settings to request Accessibility permission. No permission is needed to switch between ordinary apps.

The optional floating control can cover a small part of another app’s title bar on the primary display. Move it or switch to the native icon as needed.

## Updates

Right-click the sunglasses and choose **Updates**. **Check for Updates** checks GitHub once. **Check GitHub daily** enables optional background checks while Sightbar runs. **Include beta releases** shows prereleases. It defaults to on when running a beta and respects an explicit choice. A dot on the menu bar glasses indicates a newer release. Open **Updates → View Sightbar…** to read the release notes and follow the installation instructions. The check never replaces your app.

## App widgets

Enable the source in **Integrations**, then open or pin **Grok Bot** or **Token Meter** from **Sliders**. In Running apps, click the matching app icon for the same widget. Option-click the icon to open the app directly.

**Grok Bot** loads the visible bots in the desktop app's local roster for the signed-in account. No shared links are needed. It reads only the relevant desktop status, account slot, selection and roster files. This cache format is unofficial and may change. The picker remembers the last selected bot. Each bot has a separate in-memory draft.

- **Review in Grok** uses the [documented prompt link](https://docs.grok.com/grok-bot/deep-links) to fill an empty composer. Grok replaces line breaks with spaces. Avoid secrets in URL drafts.
- **Open Settings** goes to macOS Accessibility. **Show Sightbar** reveals this exact copy in Finder. If Sightbar is already enabled but the widget still says **Accessibility needed**, quit and reopen the installed copy, then choose **Check Menu Access** from the sunglasses menu. Open the widget again with Control–Option–G. The widget rechecks access on opening, when active and once a second while visible. Setup never submits a message.
- **Send to …** hands off the selected bot ID and message to Grok Bot. Sightbar uses Accessibility to check the chat heading, exact draft and English Send control before pressing once. Grok may come forward. If verification fails or the chat already has a different draft, check the chat manually. Sightbar never retries a send. A cleared composer indicates submission. Only Grok can confirm delivery.
- The integration uses the installed Grok Bot app. No bot credentials or chat transcripts are required. An app update or localized interface may prevent automated sending.

**Token Meter** reads the installed app's local version 4 scan cache and capacity history in `~/Library/Application Support/Token Meter`. It checks for changes on opening and every 15 seconds while visible. Token Meter normally saves once a minute. The widget flags stale snapshots after three minutes. It does not read auth files or conversations. Today starts at local midnight. Seven days includes today and the previous six calendar days. Totals sum fresh input, cache writes, cache reads and output across the sources already included by Token Meter. Grok CLI data does not include Grok Bot conversations. Limits shows the latest saved reading for each active long window, with reset times. Short windows may only be visible in the full app. Hover a limit to see the reading time.

See [Building a widget](../WIDGETS.md) for a minimal Swift example.
