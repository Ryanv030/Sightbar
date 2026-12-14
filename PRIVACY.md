# Privacy and permissions

Sightbar is a local macOS utility. It has no analytics, crash uploader, account requirement or backend. You can build and use it without a model. It runs with the privileges of a regular Mac app. Review source changes before installing native extensions.

## What is read

The default bar samples available fan speeds through AppleSMC and reads the current output device and its volume through Core Audio. It does not record audio. Other built-in readings can show time, date, uptime, free disk space and battery charge. Running apps and Focus use macOS app names, icons, bundle identifiers and process state when you open or use those features.

The Network widget reads macOS byte counters for Wi-Fi and Ethernet while a widget with a network reading is pinned on the active bar, displayed in the menu bar or open. It does not inspect packet contents, destinations, network names or individual apps. Studio uses sample numbers.

When a script requests network history, the access review identifies each direction that will include the last 60 seconds. Sightbar samples approved rates about once a second while the widget is pinned, displayed or open. The meter keeps the history in memory and clears each direction when the last widget using its history stops. The script only receives the directions you approved for that widget.

CPU and GPU widgets sample system-wide activity and keep up to 30 recent samples in memory. The Wi-Fi widget reads signal, noise and transmit rate from the current connection through CoreWLAN. It does not scan for nearby networks, read the network name or generate test traffic.

Widget Studio uses sample previews. Each saved widget has its own approval list for readings and actions. Edit it in **Access**. Older designs keep their existing permissions. This approval is separate from macOS prompts and shared integrations. Disabling a reading for one widget leaves other widgets using the same source alone.

Canvas 1 widgets use limited drawing, arithmetic and conditional instructions. Numeric state and a short chart history stay in memory for each widget. Changing the program or its access and quitting reset them. Neither canvas format can read Whisper transcripts.

[Canvas 2](Docs/Scripts.md) includes JavaScript source. Importing and validating a design never executes it. **Run sample** and the explicit CLI option `--run-script` use synthetic values. Saved designs require separate permission to run live. The app runs scripts in a sandboxed XPC drawing service with a fresh QuickJS context per frame. Its input can include approved readings, widget state, timing, pointer positions inside the panel and local control events. The scripting API provides no files, clipboard, network, shell, Accessibility or native app controls. Sightbar validates the drawings and keeps real app actions separate. A widget can display misleading information or draw any data you share with it. Only run trusted designs.

**Draw behind the Active bar** lets artwork appear behind the controls. **Remember widget data on this Mac** lets the widget save up to 8 KiB in local preferences, potentially including readings. Changing the program, its permissions or an integration used by an approved reading clears that memory. Removing the widget clears it too. Changing the frame rate preserves it. This data stays out of exports. The copied prompt includes the authored design and script. **Copy sample** copies a PNG of the preview that can include your sample interactions.

An approved **Local value** reading checks only that widget’s `value.json` under Application Support. A separate producer supplies the value and up to 12 optional named fields. A canvas can use only fields it declares, with matching types. Treat all data in this file as visible to that widget. Sightbar never starts the producer, contacts a URL from the file or removes the file. **Copy path** writes the file path to the system clipboard. **Open app** stores an app identifier chosen locally and opens it only when pressed.

The following sources start **off**. Use the sunglasses menu or **Sliders → Integrations** to choose them. Turning a source off unpins its widget, clears its current readings and blocks future reads. An already started read may finish in the background, but its result is discarded. Finish an in-progress send or Bluetooth change before disabling that source. A widget import, Studio preview or shortcut cannot grant access.

| Source | Local input | Actions |
| --- | --- | --- |
| T3 Code | `~/.t3/userdata/environment-id` and a read-only query against `statev2.sqlite` for chat titles, project names, models, IDs, statuses, timestamps and helper relationships. No transcript queries. | Open chats or the new-chat composer through T3 links. Counts beside the glasses can refresh every two seconds while T3 runs. |
| Grok Bot | Sign-in state, account slot, current selection and bot roster under `~/Library/Application Support/Grok Bot`. | Review and Send pass the bot ID and draft to Grok Bot through a URL. Send also inspects the app’s controls, recipient and draft before a single button press. Avoid sensitive text in URLs. |
| Token Meter | Usage records and limit history in `scan-cache.json` and `capacity-history.json` under `~/Library/Application Support/Token Meter`. | Display totals and limits, or open Token Meter. |
| Whisper Notes | On demand, Sightbar reads the selected library’s `messages.json` for the latest five notes. For unavailable libraries or combined widgets it runs the Apple Shortcut named `Sightbar Whisper Notes`. Check that it contains only **Get Last Transcription**. | The folder path is saved in preferences. Text stays in memory until quick copy finishes or the panel closes. Copying writes the full note to the system clipboard, where clipboard history and Universal Clipboard may retain it. Studio shows sample text. |
| Bluetooth | Device names, addresses, connection state and reported battery levels from macOS System Information. | Request connections, disconnections or a radio power change. Powering off affects all Bluetooth devices. |

## System permissions

**Accessibility** allows interaction with other apps. Sightbar uses it for status menu clicks in Running apps, preset selection in Macs Fan Control and the explicit Grok Send action. **Check Menu Access** checks the current process’s Accessibility status, Finder’s menu bar and the availability of the Macs Fan Control menu button. The check never presses a button or changes a preset. A menu button may act immediately. Option-click requests the application window instead. Review in Grok works separately from assisted sending. macOS may request **Bluetooth** permission for device controls. You can revoke either permission in **System Settings → Privacy & Security**.

## What persists

- Network monitoring saves only the date and the day’s received and sent byte totals in local preferences. Session counters stay in memory.
- App preferences include independent menu bar and active widget pins, launcher placement and compact mode, widget designs and titles, enabled sources, shortcuts, Focus selections, app ordering and the selected bot ID. Focus saves the list of apps to keep visible. It discards the old list of hidden processes. Signed releases use `io.github.sightbar.app` for local preferences. Development builds use `io.github.sightbar.app.dev`.
- Bot drafts live in memory until cleared, submitted or the app quits. Disabling the integration keeps unsent drafts for the current session. Grok Bot can keep a draft or message once you hand it off.
- A design export contains its title, optional icon, tint, reading names, button names and warning threshold. A canvas export also includes its graphics, expressions, initial state and sample fields. Keep secrets and personal data out of design text and examples. Local approvals and app bindings stay in preferences. **Copy prompt** puts the instructions, supported format and any current draft on your clipboard. It excludes live readings, local paths, accounts and the list of installed apps. Review any text you typed into the widget title before sharing.
- Studio reads the clipboard only on an explicit paste. The reply box keeps its text in memory when you switch apps. Clear it with **Clear** or **Back**. A successful preview replaces the reply text with the validated design and shows sample data. Pasting never installs a widget, runs code or enables an integration.
- Earlier previews offered a ChatGPT connection. This build leaves existing registrations and Keychain records untouched. It does not load or refresh them. Updating the app does not revoke a previous authorization. You can disconnect that authorization in ChatGPT settings.

## When data leaves your Mac

**Updates** checks the public Sightbar releases on api.github.com only when requested or when you turn on daily checks. GitHub receives a normal HTTPS request including your IP address. No widget contents, account credentials or installed version are sent. Sightbar stores the last check time, channel preference and any newer release tag. Viewing a release opens GitHub in your browser.

The distributed app does not include a model client or assistant sign-in. If you paste a prompt into a third-party chat, the text you share is subject to that service’s policies. Clipboard history and Universal Clipboard may also retain copied text.

Third-party apps handle links, submitted messages and any network activity under their own settings and policies. Share only synthetic examples in bug reports. See [Security](SECURITY.md) for private reporting.
