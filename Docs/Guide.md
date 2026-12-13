# Using Sightbar

[Back to the project](../README.md) · [Privacy and permissions](../PRIVACY.md)

## Getting around

Fans and sound are available immediately. In **Integrations**, select the optional sources you want and save. To change your choices later, right-click the sunglasses or open **Sliders → Integrations**. Turning off a source unpins its widget and blocks new reads. Custom designs remain installed and show **Off** for disabled readings. Opening a locked widget brings up the same choices.

Click the sunglasses or press **Option–Space**. Each opening starts on one compact row. Press **Tab** or **Shift–Tab** to cycle through the widgets and sliders, then **Return** to activate the highlighted item. Focus and Notes each have two stops. **Return** on the label runs Focus or copies the latest note. **Tab** once more and press **Return** on the chevron to open settings or history. **↓** opens the same panel from either stop. Left and right arrows also work on the bar. Press **1–9** to open one of the first nine pinned panels directly. **Escape** returns to the bar, and another Escape dismisses it.

Inside a widget, **Tab** and **Shift–Tab** move the lime outline through available controls. **Return** or **Space** presses the highlighted button. Use the arrow keys on sliders. Text fields keep their usual editing keys. In Grok, **Shift–Tab** from the message field moves back through the bots. Press **Return** to choose one and resume typing. With a saved Focus list, **Shift–Tab** from a newly opened Focus panel jumps straight to **Focus** or **Refocus**. The widget picker also includes pin and reorder controls.

Control–Option–B is the backup shortcut. **Control–Option–G** jumps straight to the Grok Bot composer even if it’s unpinned. Change the quick key under **Sliders → Settings → Sunglasses shortcut**. If the preferred key is busy, Sightbar tries Control–Space and then Control–grave. It leaves other apps’ shortcuts alone.

### Customize Sightbar

Open the sliders or right-click the glasses and choose **Customize Sightbar**. Changes save immediately.

- **Persistent** controls the readouts beside the glasses in the macOS menu bar. Click a reading to open its panel. Turn off **Color** for a monochrome icon. Green shows running agents, orange shows requests for attention and lavender shows completed work. Option-click the glasses for **Glasses only**, then Option-click again to restore your choices. If the strip gets crowded, right-click the glasses for extra panels or click the dots when space permits. macOS may hide the entire item when space runs out.
- **Manage other icons** opens System Settings → Menu Bar. Adjust built-in controls or scroll to **Allow in the Menu Bar** to hide individual apps. Keep Sightbar enabled, and keep Macs Fan Control enabled if using the fan toggle.
- **Library** lists all widgets with separate Menu and Active pins. A widget can appear in either place, both or neither. In each bar’s tab, drag the grip of a pinned row or use the arrows to move it.
- **Active** controls the row opened by the sunglasses or the shortcut. There is no pin limit. When the row fills up, use Tab, Shift–Tab or the page arrows to reach the remaining widgets. Click any widget name in that list to open it. If you unpin everything, the **+** button opens the same editor. Changes are saved locally.
- Click the fan icon or highlight it and press Return to toggle **Automatic** and **Full blast**. Sightbar checks the active preset before switching. If neither preset is clearly marked, the toggle makes no change. Click the RPM reading or open **Sliders → Library → Fan speeds** to see both fan speeds and up to a minute of history. Click a fan to choose its reading. Pin **Fan speeds** under Persistent to display its RPM. Sightbar reads RPM directly and delegates preset changes to Macs Fan Control. The undocumented AppleSMC interface varies by hardware and OS release. See [SMC protocol notes](https://github.com/raminsharifi/MacFanControl). Unavailable readings display a dash.
- Click the speaker to adjust or mute the default output. Some external devices manage their own volume.
- For a floating launcher, open the sliders and turn off **Use menu bar** in Persistent. Drag the floating sunglasses along the top edge. This mode has separate RPM and T3 toggles in the right-click menu. The native pins return when you switch back. If macOS hides the icon, press Control–Option–B to reach the sliders.
- Highlight **Bluetooth** and press **Return** or **↓** to open the device list. The badge can show a headset name or battery percentage.

## Network

Choose **Sliders → Create widget → Network → Add to bar** to install the Network starter. The active bar shows **↓ download** above **↑ upload** in Mbps, switching to Kbps below 1 Mbps. Usage totals are in decimal GB. Open Network for today’s total, separate download and upload totals, and a resettable session counter.

Sightbar reads the Mac’s Wi-Fi and Ethernet byte counters about once a second while visible and every 15 seconds in the background. Each rate averages the most recent five seconds of traffic, updating about once a second. After a gap, the average starts with fresh samples. Daily and session totals count the original byte changes. A dash means Sightbar is waiting for a recent sample. Local transfers count too. No speed-test traffic is generated. Monitoring runs while Network is pinned or its panel is open. It cannot recover traffic from before monitoring started. Resetting the session leaves today’s total intact.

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

**Control–Option–F** clears clutter. First choose which apps stay visible in **Sliders → Focus**. On the bar, click **Focus** or **Refocus** or highlight it and press **Return**. The bar closes when Focus runs. Click the chevron beside the label or press **↓** while highlighted to edit the list without hiding anything. If the list is empty or none of the chosen apps are visible, Sightbar opens settings automatically. Each pass hides other visible regular apps across Spaces, leaving menu extras and already-hidden apps alone. At least one chosen app must be visible. Apps stay hidden when you quit Sightbar. Open an app normally whenever you want it back.

**Control–Option–A** opens **Bluetooth**. Known AirPods appear first. Click Connect or Disconnect for a single device. Disconnected battery readings are last-known values. The optional power control uses an undocumented macOS interface and asks for confirmation before switching everything off. macOS may request Bluetooth access. Some devices and profiles require Bluetooth Settings. For either shortcut, Sightbar tries the same key with Shift added if registration fails. Check the right-click menu for the registered keys.

**Automatic** and **Full blast** select [Macs Fan Control presets](https://crystalidea.com/macs-fan-control/fan-presets) for all fans. Enable its menu bar icon and allow Sightbar in Accessibility. Sightbar can start Macs Fan Control minimized. The menu can briefly appear while Sightbar locates the two English preset names and checks which is marked. If the switch is unconfirmed, check the active preset in Macs Fan Control. Sightbar never retries the preset press automatically. Switching presets can discard unsaved custom fan settings.

## Widget Studio

Choose **Sliders → Create widget**, or right-click the sunglasses and choose **Widget Studio**.

Studio can combine the sources listed under **Readings** and **Buttons**. Connecting a model does not grant access to other apps. Choose **New** to clear a draft and start blank.

1. Pick a starter, adjust the menus, or describe a new widget. Try “Show my AirPods battery and volume, warn me below 20%, and add mute and Bluetooth buttons.”
2. Optionally generate a design with a model. Ask for changes with **Revise**. **Swap versions** compares the last two designs. The preview shows live readings with actions disabled.
3. Save to the library or choose **Add to bar**. Open the saved widget to edit, export or remove it.
4. Share only the exported JSON. It contains the title, color, reading names, action names and warning threshold. Import opens an editable preview. See [the format and extension guide](../WIDGETS.md).

### Whisper Notes

1. For a latest-note fallback, create **Sightbar Whisper Notes** in Apple Shortcuts with just [Whisper Notes](https://whispernotes.app/)’ **Get Last Transcription** action. Leave the text as output. Check the shortcut before enabling the integration because Sightbar runs it by name.
2. Save the **Whisper Notes** starter in Studio and enable **Whisper Notes** in Integrations. Studio only shows sample text.
3. Open the chevron beside **Notes** and use **Choose folder…** to select the storage folder shown in Whisper Notes. Select the folder containing `messages.json`. macOS may ask to allow access. If the library is unavailable, Sightbar tries the shortcut for one note. Choose the folder again if you move your library.
4. Click **Notes** or press **Return** on it to copy the latest transcription and dismiss the bar. The chevron opens up to five recent notes, newest first. Click a row or use **Tab** and **Return** to copy the full transcription and close just the panel. **Refresh** reloads the list. Closing the panel clears the text from Sightbar.

Sightbar skips deleted and blank notes. The local library limit is 64 MiB and the copy limit is 2 MiB per note. Widgets combining Whisper Notes with other readings or actions use the shortcut for a single preview.

### Models and privacy

- **Local** uses a local Ollama installation and existing model weights. It starts a dedicated loopback process on demand with cloud disabled. It checks versioned Ollama folders in the user's Applications directory first, then standard application and Homebrew locations. No weights are downloaded. A compatible chat model with JSON support is required.
- **ChatGPT** uses [Sign in with ChatGPT for open-source and locally hosted tools](https://developers.openai.com/siwc/token-sharing-open-source). Choose **Continue with ChatGPT**, authorize plan usage and select a model. Prompts, design instructions and the design being revised go to OpenAI. Live readings and hardware identifiers are excluded. Sign-in opens the system browser. Return to Studio after consent.
- **Codex** uses the same Sightbar-specific authorization via the [documented app-server configuration](https://developers.openai.com/siwc/token-sharing-open-source/codex-app-server). It requires the OpenAI-signed standalone CLI. A temporary home keeps this session apart from personal projects. Shell, plugins, hooks, web search and delegation are disabled. The session is ephemeral and read-only. Sightbar never reads the CLI's stored login.
- The Mac Keychain stores Sightbar's credentials. Local preferences include the host identifier and account labels. The account menu offers sign-out and a link to [usage and limits](https://chatgpt.com/settings/usage). Eligibility and available models vary. Requests can use plan allowance or credits. There is no API-key fallback, Claude login, hosted relay, or automatic generation on refresh. A paid or remotely hosted distribution needs its own review against the providers' current requirements.
- Built widgets run without inference. Never include sensitive information in prompts or widget titles. The generated and imported designs share the same strict validator. No dynamic Swift, scripts, remote endpoints or arbitrary paths can be supplied in a design.

## Optional running apps

Choose **Sliders → Running apps** or start typing a name on the bar. The app list loads on demand and updates while open. Escape clears a search and then returns to the widgets. The sunglasses button next to the tabs also returns to widgets. Sightbar leaves the system menu bar icons alone.

- With optional Accessibility permission, a click tries the app's first menu bar button. Some buttons perform an action directly. Option-click always requests the application window. The Macs Fan Control icon opens the live panel, which includes separate app and menu actions.
- Without Accessibility permission, click an ordinary app to open or activate it. Type to search across groups. Tab and Shift–Tab cycle through matches across pages. Return opens the highlighted app or the first visible result.
- Choose **Chat**, **Web**, **Dev**, **Create** or **Tools**. Drag any app onto a tab or right-click it to change its group. Automatic grouping uses the app’s identifier and declared category.
- Drag sideways to sort. When there’s more than one page, use the arrows or the left and right keys. Group changes and ordering are saved locally.
- All includes regular macOS apps and standalone third-party background utilities. System services and common helpers are filtered out. Multiple instances of the same app share one icon. Some menu-only utilities ignore reopen requests. Choose **Enable app menus…** in Settings to request Accessibility permission. No permission is needed to switch between ordinary apps.

The optional floating control can cover a small part of another app’s title bar on the primary display. Move it or switch to the native icon as needed.

## App widgets

Enable the source in **Integrations**, then open or pin **Grok Bot** or **Token Meter** from **Sliders**. In Running apps, click the matching app icon for the same widget. Option-click the icon to open the app directly.

**Grok Bot** loads the visible bots in the desktop app's local roster for the signed-in account. No shared links are needed. It reads only the relevant desktop status, account slot, selection and roster files. This cache format is unofficial and may change. The picker remembers the last selected bot. Each bot has a separate in-memory draft.

- **Review in Grok** uses the [documented prompt link](https://docs.grok.com/grok-bot/deep-links) to fill an empty composer. Grok replaces line breaks with spaces. Avoid secrets in URL drafts.
- **Open Settings** goes to macOS Accessibility. **Show Sightbar** reveals this exact copy in Finder. If Sightbar is already enabled but the widget still says **Accessibility needed**, remove the outdated entry and add this copy with the plus button. Open the widget again with Control–Option–G. The widget rechecks access on opening, when active and once a second while visible. Setup never submits a message.
- **Send to …** hands off the selected bot ID and message to Grok Bot. Sightbar uses Accessibility to check the chat heading, exact draft and English Send control before pressing once. Grok may come forward. If verification fails or the chat already has a different draft, check the chat manually. Sightbar never retries a send. A cleared composer indicates submission. Only Grok can confirm delivery.
- The integration uses the installed Grok Bot app. No bot credentials or chat transcripts are required. An app update or localized interface may prevent automated sending.

**Token Meter** reads the installed app's local version 4 scan cache and capacity history in `~/Library/Application Support/Token Meter`. It checks for changes on opening and every 15 seconds while visible. Token Meter normally saves once a minute. The widget flags stale snapshots after three minutes. It does not read auth files or conversations. Today starts at local midnight. Seven days includes today and the previous six calendar days. Totals sum fresh input, cache writes, cache reads and output across the sources already included by Token Meter. Grok CLI data does not include Grok Bot conversations. Limits shows the latest saved reading for each active long window, with reset times. Short windows may only be visible in the full app. Hover a limit to see the reading time.

See [Building a widget](../WIDGETS.md) for a minimal Swift example.
