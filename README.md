<img src="Docs/Sightbar.png" width="96" align="right" alt="">

# Sightbar

**A second bar for live controls on macOS.** Press **Option–Space** or click the lime sunglasses. Check your fan speed, switch headphones, or see which coding agents need you. Press Escape and get back to work.

<p align="center">
  <img src="Docs/handle.png" width="225" alt="Sightbar sunglasses with fan speed and agent counts"><br>
  <img src="Docs/row.png" width="520" alt="The open bar with Focus, fan RPM, volume, token usage and widget settings">
</p>

Pin up to four widgets. The rest are one click away in the widget picker. The floating sunglasses stay accessible even when your system menu bar fills up. You can switch to a native menu bar icon at any time.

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

## Make it yours

1. **Pick your sources.** Fans and sound work immediately on supported hardware. T3 Code, Grok Bot, Token Meter, Whisper Notes and Bluetooth start off. Turn on only the ones you want in **Integrations**.
2. **Arrange the bar.** Click the sliders, pin a widget, and use the arrows to move it. Click a widget’s name to open it without pinning it. Choose which apps stay visible in **Focus** before hiding anything.
3. **Learn one shortcut.** Press **Option–Space**, use **Tab** or **Shift–Tab** to move, then press **Return**. Inside a widget, keep tabbing to a control, then use **Return** or **Space** on buttons and the arrow keys on sliders. Keys **1–4** on the bar open pinned widgets directly. Press **Escape** to step back.

Right-click the glasses to see the active shortcuts. If another app owns Option–Space, Sightbar tries Control–Space and then Control–grave. **Control–Option–B** is a backup. Sightbar leaves other apps’ settings alone.

| Widget | What you can do |
| --- | --- |
| Fans and sound | Check RPM history, switch Macs Fan Control presets, mute or change the output volume. |
| Bluetooth | Check AirPods battery levels and connect or disconnect paired devices. |
| Focus | Keep selected apps visible. Press Control–Option–F again to hide new clutter. |
| Agent Control Tower | Check working, waiting and completed T3 Code chats. Expand helpers or jump into a thread. |
| Grok Bot | Pick a bot, draft a message, review in Grok or explicitly send through the desktop app. |
| [Whisper Notes](Docs/Guide.md#whisper-notes) | Preview the last transcription and copy the full note using Apple Shortcuts. |
| [Network](Examples/Network.json) | See upload and download speeds, track data usage while monitoring, and reset the session counter. |
| Token Meter | Inspect today’s usage, seven-day totals and available plan limits from the local cache. |

## Build a widget in a minute

Choose **Sliders → Create widget**. Pick a starter, choose a reading for the badge, and add buttons. For example, try [AirPods & Volume](Examples/AirPods.json) with an alert below 20% and a mute button. Preview the design, then choose **Add to bar**.

<p align="center"><img src="Docs/studio.png" width="645" alt="Widget Studio showing an AirPods battery and volume design with Bluetooth and Mute controls"></p>

You can use the editor offline, share a small JSON design or [write a native SwiftUI widget](WIDGETS.md). Model assistance is optional. Studio supports local Ollama models and a separate ChatGPT sign-in for ChatGPT or Codex. Online requests can consume plan allowance or credits. Installed widgets run without model calls. Screenshots use sample readings.

## Permissions and limits

- Optional **Accessibility** access enables menu clicks, fan presets and verified Grok send attempts. macOS may also request **Bluetooth** access. See [what Sightbar reads and stores](PRIVACY.md).
- Fan readings and Bluetooth power controls depend on undocumented macOS interfaces. Cache formats, desktop links and English menu labels can change. Some Macs have no fans. Check [the guide](Docs/Guide.md) for individual requirements and fallbacks.
- This independent project has no affiliation with the makers of the apps it integrates with.

## Development

Run `./build.sh test` for the fixture suite and `./build.sh smoke` for the local sign-in callback check. See [Contributing](CONTRIBUTING.md) for optional provider tests, [Security](SECURITY.md) for private reports and [the MIT license](LICENSE) for reuse. The app bundle includes [third-party notices](ThirdPartyNotices.txt).
