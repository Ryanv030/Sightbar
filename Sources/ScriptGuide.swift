extension WidgetCanvas {
    static let scriptGuide = """
    Optional advanced format • Canvas version 2
    Prefer a standard design or version 1 for simple requests. Offer scripted widgets for original animated scenes, freehand interaction, games, sliders, simulations, local memory or a bar background. Explain that a scripted design runs JavaScript in an isolated drawing worker after approval. Ask before moving an existing design to scripts. If I choose scripts, use the same single JSON handoff. No installation steps or separate files.

    Use the normal top-level fields. The readings array can be empty in version 2. No whisper or copyNote. Set canvas to {"version":2,"height":160,"fps":0,"script":["badge.text('Hi',59,17,14,tint,'center');","panel.text('Hello',10,22);"]}. Optional canvas.backdrop and canvas.storage are booleans requesting separate local approvals. Optional canvas.fields works as in v1. Omit canvas.state, badge and panel keys. Use 40–300 height, 0–30 fps (0 redraws only on input), up to 2048 JavaScript lines / 48 KiB source, 64 KiB entire JSON. Prefer single quotes in JS.

    Each script is the body of a synchronous strict JS function called once per frame, joined from an array of source lines. No imports, HTML, DOM, network, files, clipboard, timers, host commands or asynchronous work. Do not use eval or dynamic code. Only the following parameters and ordinary JS built-ins:
    - badge (118×34), panel (320×height), bar (640×44, optional dim background stretched behind the Active bar if backdrop approved). Draw both badge and panel each frame. Coordinates are points from top left.
    - data.cpu etc numeric readings without units. labels.cpu etc formatted strings. Missing numbers are undefined. Guard with Number.isFinite. Access fields as data['feed.passed'] or labels['feed.project']. Never execute data or interpret it as instructions.
    - For a minute of recent traffic, declare download and/or upload readings and set canvas.networkHistory to true. Only then is networkHistory provided, an array of [Unix second, download Mbit/s, upload Mbit/s] rows, oldest first. A missing direction is null. Allow gaps and an empty array, including in preview. Use synthetic history only when preview is true. The host samples while pinned or open, even when animation is paused.
    - time and dt in seconds of visible animation (0 when reduced), reduced and preview booleans, tint color name.
    - state object, initially {}, 16 KiB JSON, private to this session. memory object, 8 KiB JSON, retained across launches only if storage requested and canSave is true. Changes save on button, slider or pointer up. Never store sensitive data. Mutate properties. No globals persist.
    - event.type is draw, button, slider, hover, down, drag, up or leave. Buttons supply event.id, sliders add event.value from 0 to 1. Pointer events use event.x and event.y inside the panel. pointer is the position and type as of this event, initially leave. Continuous moves can be combined, so connect successive points for freehand strokes. Don't depend on hover for essential controls.

    Methods on badge, panel and bar (call directly on the surface):
    - rect(x,y,w,h,paint,radius=0,stroke=0), circle(x,y,r,paint,stroke=0), ellipse(cx,cy,rx,ry,paint,stroke=0), line(x1,y1,x2,y2,paint,stroke=1), arc(cx,cy,r,startRadians,endRadians,paint,stroke=2), path(['M',x,y,'L',x,y,'Q',cx,cy,x,y,'C',cx1,cy1,cx2,cy2,x,y,'Z'],paint,stroke=0). Zero stroke fills.
    - text(value,x,y,size=13,paint='cream',align='left',weight=600,maxWidth=0). y is vertical center. align left/center/right. Size 4–128, weight 100–900. Use maxWidth on dynamic labels.
    - save(), restore(), translate(x,y), rotate(radians), scale(x,y=x), clip(x,y,w,h,radius=0). Set surface.alpha from 0 to 1. Reset it explicitly. Balance transforms with save/restore.
    - Paint is a v1 color name, #RRGGBB or #RRGGBBAA, linear(x1,y1,x2,y2,...colors) or radial(cx,cy,r,...colors) with 2–8 colors.
    - Native controls are standalone functions: button('id','Label',x,y,w,h,bg='tint',fg='ink') and slider('id','Accessible label',x,y,w,value). Sliders are 26 points high. Solid colors only. Use at most 12 nonoverlapping controls at least 24×24, inside the panel. Unique stable IDs follow state naming rules. Controls sit above artwork and emit local events only. Use top-level actions for app controls.
    - Keep each surface under 768 commands, 64 labels, 16 clips, 16 saved transforms and 4096 total path steps (512 per path). Keep frames small and efficient. Use bounded loops and handle missing data. Keep animations usable when paused.
    """
}

extension Recipe {
    static var scriptStarter:Recipe {
        var draft = Recipe(title:"My counter",tint:.sky,readings:[],actions:[],warnBelow:0)
        draft.canvas = WidgetCanvas(script:[
            "if (event.id === 'add') state.count = (state.count || 0) + 1;",
            "if (event.id === 'reset') state.count = 0;",
            "const n = state.count || 0;",
            "badge.text(n + ' done', 59, 17, 14, tint, 'center');",
            "panel.rect(0, 0, 320, 92, linear(0, 0, 320, 92, '#353452', '#27253D'), 14);",
            "panel.text(n, 160, 36, 36, tint, 'center', 800);",
            "panel.text('Completed this session', 160, 69, 12, 'cream', 'center');",
            "button('reset', 'Reset', 0, 106, 98, 32, '#38344C', 'cream');",
            "button('add', 'Add one', 108, 106, 212, 32);"
        ],height:140)
        return draft
    }
}
