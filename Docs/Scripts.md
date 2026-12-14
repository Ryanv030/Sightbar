# Scripted widgets

Use Canvas 2 for an interactive scene, game, editor or simulation. [Canvas 1](Canvas.md) works well for gauges and simple controls. The [standard builder](../WIDGETS.md) still lets you combine readings and actions without code.

## Try a mini app

In **Sliders → Create custom widget → Mini apps**, choose a design under **JavaScript**.

- **[Network activity](../Examples/Canvas/NetworkActivity.json)** shows current traffic, the change since ten seconds ago and how long 1 GB would take at each rate. Choose **Download** or **Upload** to zoom in on a single direction. Move over the graph to inspect a moment. Its first minute fills in as Sightbar samples your Mac.
- **[Koi currents](../Examples/Canvas/Koi.json)** maps download and upload rates to fish movement. Tap the water, try night mode and pause the fish. Enable **Draw behind the Active bar** for the pond background.
- **[Pocket pixels](../Examples/Canvas/Pixel.json)** lets you paint a badge with a mouse or trackpad. Choose a color and drag on the grid. Try Mirror or Undo. To keep your work between launches, enable **Remember widget data on this Mac** when saving. The sample sketch stays in Studio.
- **New script** opens an editable counter. Change the script directly or select **Edit JSON** to change the inputs, height or other options.

**Preview widget** checks the format and updates the draft. Read **Edit script** before running unfamiliar code. **Run sample** runs the code with synthetic values, no saved data and disabled app actions. **Stop sample** clears the preview session. Changing the program asks you to run it again.

Choose **Copy prompt to refine**, paste that into your chat, then optionally choose **Copy sample** and paste the image into the same chat. The text prompt includes the design, including authored scripts and sample values. The image may show your interactions with the sample. Check both before sharing. Paste the revised JSON into Studio. Use **Swap versions** to switch between drafts.

**Add to bar** and **Save to library** open an access review for new designs. Script execution, local storage and Active bar backgrounds each start unchecked. Enable **Run JavaScript in the drawing sandbox** for live use. Until you check it, the save button reads **Save paused** and the storage and background options stay disabled. Change any choice in **Access**. Only run designs you trust.

Canvas widgets are stored separately from standard widgets so older versions cannot rewrite their scripts. Sightbar 0.13 cannot display them. If you edit your bar in an older version, you may need to pin the widgets again after upgrading.

## Write your first script

Import this JSON or paste it into the widget editor. It gives you a draggable slider, a gradient and a custom badge without requesting any live readings.

```json
{
  "title": "Color study",
  "tint": "peach",
  "readings": [],
  "actions": [],
  "warnBelow": 0,
  "canvas": {
    "version": 2,
    "height": 155,
    "fps": 0,
    "script": [
      "if (event.id === 'mix') state.mix = event.value;",
      "const t = state.mix ?? 0.6;",
      "const label = Math.round(t * 100) + '%';",
      "badge.circle(22,17,5+8*t,tint);",
      "badge.text(label,98,17,15,'cream','right');",
      "panel.rect(0,0,320,110,linear(0,0,320,110,'#242042','#524172'),14);",
      "panel.circle(28+264*t,55,24,linear(0,30,0,80,tint,'pink'));",
      "slider('mix','Position',8,122,304,t);"
    ]
  }
}
```

`script` contains the lines of a synchronous JavaScript function body. In **Edit script**, type the JavaScript directly, without JSON quotes. Each call starts fresh. Draw the badge and panel on every call. Use the supplied objects for state.

| Parameter | How to use it |
| --- | --- |
| `badge`, `panel`, `bar` | Draw in 118 × 34, 320 × `height` and 640 × 44 points respectively. Each has `width` and `height`. Top left is (0, 0). |
| `data`, `labels` | Approved numeric readings and display strings. Check `Number.isFinite(data.cpu)` before using a number. For an [external app](Canvas.md#connect-your-app), use `data['feed.passed']` or `labels['feed.project']`. |
| `networkHistory` | With `"networkHistory":true` inside `canvas` and a `download` or `upload` reading, each row is `[Unix second, download Mbit/s, upload Mbit/s]`. Rows run oldest to newest. A direction without access is `null`. Expect gaps after sleep and an empty array during preview or startup. |
| `event` | One of `draw`, `button`, `slider`, `hover`, `down`, `drag`, `up` or `leave` in `event.type`. Controls include `event.id`. Sliders supply `event.value`. Pointer events inside the panel include `event.x` and `event.y`. |
| `pointer` | Pointer position and type as of this event, initially `leave`. Continuous moves may be combined. For smooth strokes, connect successive positions as in Pocket pixels. |
| `time`, `dt` | Elapsed visible time and time since the previous frame, in seconds. Both are zero in a still or with Reduce Motion. |
| `reduced`, `preview`, `tint` | Reduce Motion or still image, sample mode, and the selected accent color name. |
| `state` | Per-widget session object, up to 16 KiB of JSON. Mutate properties. |
| `memory`, `canSave` | Up to 8 KiB of JSON. Only persists with `"storage":true` and local approval. Write on button, slider or pointer up. Check `canSave` to show whether changes will persist. |

Set `fps` to 0 for redraws on input or to 1–30 for animation. Keep animations usable when reduced. Set `"backdrop":true` to request drawing on `bar`. The first approved, visible widget on the current page supplies a dimmed, stretched background. Native controls remain above it. The compact macOS status item uses a reading or title.

### Animate your own network widget

<img src="NetworkActivity.png" width="354" alt="Network activity sample with animated badge, current rates, one-minute graph and direction controls">

Starting in 0.14.0 beta 2, you can use the same minute of traffic in a chart, a moving scene or both. Set `canvas.networkHistory` to `true` and request the directions you use. Sightbar samples local Wi-Fi and Ethernet counters about once a second while the widget is pinned, displayed or open. Each rate is a five-second moving average. It includes local transfers and measures the traffic passing through your Mac. A quiet connection can read zero even with a fast internet plan.

The native meter keeps this history in memory. Your script only draws while visible. Use `networkHistory` directly on each frame and check for missing values before drawing. The bundled widget uses synthetic history only in sample mode. Edit the `panel` drawing calls to animate the expanded view, or leave the graph in place and change just the `badge`.

## Drawing reference

Call methods on a surface, for example `panel.circle(20,20,10,tint)`. A stroke width of zero fills the shape. Angles use radians. Use positive dimensions and finite coordinates.

```js
rect(x,y,width,height,paint,radius=0,stroke=0)
circle(cx,cy,radius,paint,stroke=0)
ellipse(cx,cy,rx,ry,paint,stroke=0)
line(x1,y1,x2,y2,paint,stroke=1)
arc(cx,cy,radius,start,end,paint,stroke=2)
path(['M',x,y,'L',x,y,'Q',cx,cy,x,y,'C',cx1,cy1,cx2,cy2,x,y,'Z'],paint,stroke=0)
text(value,x,y,size=13,paint='cream',align='left',weight=600,maxWidth=0)
save()
restore()
translate(x,y)
rotate(radians)
scale(x,y=x)
clip(x,y,width,height,radius=0)
```

Use `surface.alpha` from 0 to 1. Reset alpha explicitly. Balance transforms and clips with `save()` and `restore()`. Text is vertically centered at y. Align left, center or right. Size ranges from 4 to 128 and weight from 100 to 900. Give dynamic labels a maximum width.

Use the [Canvas palette](Canvas.md#draw-the-badge-and-panel), `#RRGGBB` or `#RRGGBBAA`. Gradients use 2–8 evenly spaced colors, for example `linear(0,0,320,0,'sky','tint')` or `radial(80,80,50,'cream','#FFF8E800')`.

These standalone functions add native, keyboard-accessible controls above the artwork.

```js
button('reset','Reset',0,120,96,30,'tint','ink')
slider('speed','Speed',110,122,200,0.5)
```

Button background and text colors are optional solid colors. Sliders are 26 points high with values from 0 to 1. Give each control a unique stable identifier starting with a letter and up to 23 more ASCII letters, digits or underscores. Keep targets at least 24 × 24, separate and within the panel. Use Tab and Return or Space for buttons and arrow keys for sliders. External actions appear separately through the existing approved `actions` field.

## Validate and render

```sh
app="Sightbar Dev.app/Contents/MacOS/Sightbar"
"$app" --widget-guide
"$app" --validate-widget Examples/Canvas/Koi.json
# After reviewing the script, explicitly run one still with sample data.
"$app" --preview-widget Examples/Canvas/Koi.json ./koi-sample.png --run-script
```

Validation checks the envelope and access requests without executing JavaScript. A sample frame only covers the path it exercises. Test other states in Studio. The output file must be new.

## Limits and trust

Sightbar runs [QuickJS](../Vendor/README.md) in a separate App Sandbox XPC service. It passes structured data and validates drawing results. The worker exposes no app actions, DOM, module loader, networking, clipboard, filesystem or shell API. Use code you trust. An untrusted widget can misrepresent information or display data you authorize. Never enter credentials into a widget.

- Up to 64 KiB of JSON including 48 KiB of script in 2,048 lines. Height is 40–300 points. Use 0–4 readings and 0–3 native actions. Canvas excludes note transcripts.
- Up to 768 commands, 64 labels, 16 clips, 16 levels of saved transforms and 4,096 path steps per surface. Limit paths to 512 segments. Use up to 12 native controls. Keep the frame reply within 128 KiB.
- Each call has an 8 MiB JavaScript heap budget and a 30 ms interrupt target. A separate watchdog can stop the drawing helper. A stopped widget can be restarted from its panel.
- Session state resets when Sightbar quits. The widget can keep local memory in app preferences. Changing a script, its permissions or an integration its readings use clears its state and memory. Removing the widget clears both. Renaming, recoloring or adjusting the frame rate preserves them. Keep sensitive data out of memory. Exports contain the design and authored examples, never saved runtime state or approvals.
