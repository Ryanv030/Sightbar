# Privacy and permissions

Sightbar is a local macOS utility. It has no analytics, crash uploader, account requirement or backend. You can build and use it without a model. It runs with the privileges of a regular Mac app. Review source changes before installing native extensions.

## What is read

The default bar samples available fan speeds through AppleSMC and reads the current output device and its volume through Core Audio. It does not record audio. Other built-in readings can show time, date, uptime, free disk space and battery charge. Running apps and Focus use macOS app names, icons, bundle identifiers and process state when you open or use those features.

The Network widget reads macOS byte counters for Wi-Fi and Ethernet while a widget with a network reading is pinned on the active bar, displayed in the menu bar or open. It does not inspect packet contents, destinations, network names or individual apps. Studio uses sample numbers.

The following sources start **off**. Use the sunglasses menu or **Sliders → Integrations** to choose them. Turning a source off unpins its widget, clears its current readings and blocks future reads. An already started read may finish in the background, but its result is discarded. Finish an in-progress send or Bluetooth change before disabling that source. A widget import, Studio preview or shortcut cannot grant access.

| Source | Local input | Actions |
| --- | --- | --- |
| T3 Code | `~/.t3/userdata/environment-id` and a read-only query against `statev2.sqlite` for chat titles, project names, models, IDs, statuses, timestamps and helper relationships. No transcript queries. | Open chats or the new-chat composer through T3 links. Counts beside the glasses can refresh every two seconds while T3 runs. |
| Grok Bot | Sign-in state, account slot, current selection and bot roster under `~/Library/Application Support/Grok Bot`. | Review and Send pass the bot ID and draft to Grok Bot through a URL. Send also inspects the app’s controls, recipient and draft before a single button press. Avoid sensitive text in URLs. |
| Token Meter | Usage records and limit history in `scan-cache.json` and `capacity-history.json` under `~/Library/Application Support/Token Meter`. | Display totals and limits, or open Token Meter. |
| Whisper Notes | On demand, Sightbar reads the selected library’s `messages.json` for the latest five notes. For unavailable libraries or combined widgets it runs the Apple Shortcut named `Sightbar Whisper Notes`. Check that it contains only **Get Last Transcription**. | The folder path is saved in preferences. Text stays in memory until quick copy finishes or the panel closes. Copying writes the full note to the system clipboard, where clipboard history and Universal Clipboard may retain it. Studio shows sample text. |
| Bluetooth | Device names, addresses, connection state and reported battery levels from macOS System Information. | Request connections, disconnections or a radio power change. Powering off affects all Bluetooth devices. |

## System permissions

**Accessibility** allows interaction with other apps. Sightbar uses it for status menu clicks in Running apps, preset selection in Macs Fan Control and the explicit Grok Send action. A menu button may act immediately. Option-click requests the application window instead. Review in Grok works separately from assisted sending. macOS may request **Bluetooth** permission for device controls. You can revoke either permission in **System Settings → Privacy & Security**.

## What persists

- Network monitoring saves only the date and the day’s received and sent byte totals in local preferences. Session counters stay in memory.
- App preferences include independent menu bar and active widget pins, launcher placement and compact mode, widget designs and titles, enabled sources, shortcuts, Focus selections, app ordering, the selected bot ID, and Studio account labels and registration IDs. Focus saves the list of apps to keep visible. It discards the old list of hidden processes. Local preferences use `io.github.sightbar.app`.
- Bot drafts live in memory until cleared, submitted or the app quits. Disabling the integration keeps unsent drafts for the current session. Grok Bot can keep a draft or message once you hand it off.
- A design export contains its title, tint, reading names, button names and warning threshold. Review titles before sharing. Exports exclude readings, account details and credentials.
- A ChatGPT connection stores its tokens and verified account binding in the Mac Keychain. Sign out from the Studio account menu for each connected account. Sightbar stops using the session, tries to revoke it and clears access, refresh and ID tokens locally. It retains the registration, account label and host association for later sign-in. If revocation can’t be confirmed, disconnect the app in ChatGPT Settings. If Keychain cannot be updated, the app reports that separately and blocks reuse of the pending session.

## When data leaves your Mac

Widgets do not contact a model to refresh. Optional Studio generation with **Local** starts a separate Ollama process on loopback with cloud features disabled. Install the software and model weights yourself. Sightbar does not download them.

**ChatGPT** and **Codex** use [Sign in with ChatGPT](https://developers.openai.com/siwc/token-sharing-open-source) in your browser and a loopback callback. Connecting, listing models, refreshing credentials and signing out contact OpenAI. Generating or revising sends the prompt, widget instructions and any design being revised, including its title. Live readings, transcripts, device identifiers and chat lists are excluded. Codex runs via a verified local CLI with a temporary home and read-only session. Sightbar does not use the CLI’s saved login or fall back to an API key.

Third-party apps handle links, submitted messages and any network activity under their own settings and policies. Share only synthetic examples in bug reports. See [Security](SECURITY.md) for private reporting.
