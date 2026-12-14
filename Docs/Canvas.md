# Build a Sightbar mini app

This guide covers Canvas 1. See [scripted widgets](Scripts.md) for Canvas 2, including interactive drawings, persistent local data and animated Active bar backgrounds.

A canvas widget is a JSON file. You design two surfaces, the badge in the Active bar and the panel that opens beneath it. Both can react to live readings and share local state. Sightbar handles drawing, keyboard navigation, access and app actions. A compatible build can import a new design immediately.

## Try one

1. Choose **Sliders → Create custom widget → Mini apps → Room check**.
2. In the sample preview, set a reference and see how the badge changes. Choose **Edit widget code** to change the design, or **Copy prompt** to ask an assistant for a variation. A web chat can do this without access to your Mac.
3. Paste the assistant’s JSON and choose **Preview widget**. Try the buttons with Tab and Return. Save, review access and pin the result. On your real Wi-Fi connection, set a new reference and try another room.
4. Export the design to share it. The file includes the initial state and any sample data you wrote. Live values, saved measurements, approval choices and app bindings stay on the Mac.

| Design | What to look for |
| --- | --- |
| [Signal dial](../Examples/Canvas/SignalDial.json) | A segmented gauge with different scales for signal strength and the gap above background noise |
| [Link history](../Examples/Canvas/LinkHistory.json) | Two chart traces and a button that switches to the gap over time |
| [Room check](../Examples/Canvas/RoomCheck.json) | Remember a measurement and show the difference in the badge |
| [Session goals](../Examples/Canvas/SessionGoals.json) | A task counter and a shortcut to an app you choose |
| [Agent orbit](../Examples/AgentOrbit.json) | Animated rings driven by T3 Code counts, with a switch to highlight requests |
| [Test run](../Examples/ProjectPulse.json) | An external app supplies the project name and three test counts |

The first four ship in Studio. Import the others from their files. You can try all six with sample data.

## Check a design locally

Point `app` at the executable in your own copy. From the repository root, use the commands below. Look for `canvas` version 1 in the guide. Older builds only support standard widgets.

```sh
app="Sightbar Dev.app/Contents/MacOS/Sightbar"
"$app" --widget-guide
"$app" --validate-widget Examples/AgentOrbit.json
"$app" --preview-widget Examples/AgentOrbit.json ./orbit-sample.png
```

Validation lists the requested access. The preview renders a still PNG with sample values and requires a new output path. These commands exit without installing the design. Check animations and controls in Studio.

## Your first button

Paste this into Studio. The panel button updates a counter in the badge. Every saved copy starts at zero and has its own counter.

```json
{
  "title": "Quick tally",
  "tint": "sky",
  "readings": ["clock"],
  "actions": [],
  "warnBelow": 0,
  "canvas": {
    "version": 1,
    "height": 84,
    "state": {"count": 0},
    "badge": [
      {"type":"text","x":59,"y":17,"align":"center","text":["cat","Done  ","@count"],"color":"tint"}
    ],
    "panel": [
      {"type":"text","x":8,"y":17,"text":["cat","@count"," done at ","$clock"]},
      {"type":"button","x":0,"y":44,"width":320,"height":32,"text":"Add one","set":"count","value":["+","@count",1]}
    ]
  }
}
```

The [standard widget fields](../WIDGETS.md) still declare the readings and actions. Canvas v1 excludes note transcripts. The persistent menu strip uses the compact readout. The panel title, access settings and approved app actions sit outside the artwork. Only the user can trigger these actions, and preview disables them.

## Draw the badge and panel

Coordinates are in points, measured from the top left. The badge is 118 × 34. The panel is 320 points wide with an integer `height` from 40 to 300. List 1–32 badge layers and 1–80 panel layers in drawing order, background first. Native controls sit above the drawing.

Every layer needs `type`, `x` and `y`. Use `show` for a numeric condition, `opacity` from 0 to 1 and `color` for the foreground. Choose `tint`, `cream`, `ink`, `dim`, `clear`, `lime`, `peach`, `lavender`, `pink`, `sky` or `#RRGGBB`. Give important states a word or number as well as a color.

| Layer | Required beyond type and position | Options and behavior |
| --- | --- | --- |
| `text` | `text` | Position marks the vertical center. Set `align` to `left`, `center` or `right`. Use `width` to shrink long labels, `size` 8–76 and `weight` 500, 600 or 700. |
| `symbol` | `name` | Literal SF Symbol name, optional `size` |
| `rect`, `ellipse` | `width`, `height` | Fill by default. Use `gradient` for a second color at the bottom or `stroke` for an outline. Rectangles accept a corner `radius`. |
| `arc` | `radius`, `start`, `end` | Degrees clockwise from 3 o’clock about the center at x, y. Optional `stroke` width. |
| `path` | `points` | Flat array of 2–64 relative x, y pairs. Set `stroke` for an open line or fill the polygon with an optional `gradient`. |
| `chart` | `source`, `width`, `height`, `min`, `max` | Use a numeric reading ID without `$`. Overlay traces to compare readings. Optional `stroke` width. |
| `button` | `width`, `height`, `text`, `set`, `value` | Set one declared state name without `@` to the numeric result. Optional `size`, `background` and `radius`. |
| `info` | `source` | Built-in explanation for a supported reading such as `wifiNoise`. The button is 24 × 24. |

Keep buttons and info controls in the panel. Give each a fixed, nonoverlapping position and size of at least 24 × 24 inside the panel. Use up to ten controls. Use `repeat` on artwork to draw 1–64 copies, with up to 192 total copies per surface. `$i` starts at 0.

## Bind data and behavior

- `$cpu`, `$wifiSignal` and other declared readings carry their display labels and, when available, numeric values. Use `["num","$cpu"]` to drop units. Percentages run from 0 to 100. Network rates use Mbps, totals and storage use bytes, Wi-Fi signal and noise use dBm, their gap uses dB, and the transmit rate uses Mbps. Clock and date are text.
- Guard missing numbers with `["has","$wifiSignal"]`. For example, `["if",["has","$wifiSignal"],"$wifiSignal","Waiting for Wi-Fi"]`. Hide a gauge with `show` when its input is missing. A missing reading, invalid calculation or division by zero produces an unavailable value.
- `@count` reads a state variable. Declare up to 16 numeric initial values. A button can set one value at a time. The preview has its own state. Saving an edit, changing access or quitting clears the live session.
- `$t` is elapsed time in seconds for this widget. Animation runs while visible at up to 15 frames per second. Reduce Motion and static previews use 0. Charts keep up to a minute of visible samples in five-second intervals. Animation does not increase the data collection rate.

Write an expression as an array with the operator first. For example, `["clamp",["/","$cpu",100],0,1]` gives a fraction for a progress bar. Use 1 and 0 for true and false.

| Arguments | Operators |
| --- | --- |
| One | `round`, `floor`, `abs`, `sin`, `cos` (radians), `not`, `num`, `has` |
| Two numeric | `+`, `-`, `*`, `/`, `%`, `min`, `max`, `<`, `<=`, `>`, `>=`, `==`, `and`, `or` |
| Three | `["if",condition,yes,no]` evaluates the chosen branch. `["clamp",number,low,high]` limits a number. |
| One to twelve | `cat` joins labels, up to 160 characters in the result. |

Keep the entire design within 32 KiB, expressions within 12 levels and the total within 4,096 expression nodes including repeats. Use single-line literals up to 256 bytes. A field or state name starts with an ASCII letter and may include letters, digits and underscores, up to 24 characters.

## Connect your app

Start with [Test run](../Examples/ProjectPulse.json). Its `readings` includes `feed`. Its `canvas.fields` defines the names, types and fictional samples for a project label and three counts. Use `$feed` for the main label or `$feed.passed` for a declared field.

1. Save the widget and allow **Read this widget’s local value.json**. In the saved widget, choose **Copy path** to create its folder and copy the file path.
2. Ask the user before connecting a trusted app or script. Have it write a temporary file in that folder and replace `value.json` atomically. See the [shell example](../WIDGETS.md#connect-a-local-value).
3. To offer a shortcut, include `openApp` in `actions`. The user enables it and selects **Choose app** on their own Mac.

```json
{"value":"34/40","fields":{"project":"Example project","passed":34,"failed":2,"total":40}}
```

The file must be regular UTF-8 JSON up to 1,024 bytes. Include `value` as a string. Optional `fields` can contain up to 12 short strings or finite numbers with magnitude at most 10¹⁵. Strings must have 1–32 printable characters without surrounding whitespace. Only fields matching the declared names and types reach the drawing. Keep sensitive data out of the file and exported samples.

Sightbar checks the file on opening and about every 15 seconds while visible. Revoking access stops reads. The producer runs separately and must be stopped separately.

Canvas 1 instructions cannot run Swift, HTML, JavaScript or shell commands, choose file paths, or make network requests. New layouts, artwork, calculations and interactions using the supported features travel as JSON. A new native capability or privileged action requires a Sightbar update.
