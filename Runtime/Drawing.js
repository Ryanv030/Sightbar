// This library runs only in the worker. The host validates the resulting
// commands independently, including frames returned by a modified library.
((source, f) => {
  "use strict";
  const controls = [];
  function surface(width, height, commands) {
    function paint(target, op, color, stroke, args) {
      commands.push([op, color, stroke, target.alpha, ...args]);
    }
    return {
      width, height, alpha: 1,
      rect(x,y,w,h,color,r=0,stroke=0) { paint(this,"rect",color,stroke,[x,y,w,h,r]); },
      circle(x,y,r,color,stroke=0) { this.ellipse(x,y,r,r,color,stroke); },
      ellipse(x,y,rx,ry,color,stroke=0) { paint(this,"ellipse",color,stroke,[x,y,rx,ry]); },
      line(x,y,X,Y,color,stroke=1) { this.path(["M",x,y,"L",X,Y],color,stroke); },
      arc(x,y,r,start,end,color,stroke=2) { paint(this,"arc",color,stroke,[x,y,r,start,end]); },
      path(points,color,stroke=0) { paint(this,"path",color,stroke,points); },
      text(value,x,y,size=13,color="cream",align="left",weight=600,width=0) {
        paint(this,"text",color,0,[x,y,size,align,weight,width,String(value)]);
      },
      save() { commands.push(["save"]); },
      restore() { commands.push(["restore"]); },
      translate(x,y) { commands.push(["translate",x,y]); },
      rotate(radians) { commands.push(["rotate",radians]); },
      scale(x,y=x) { commands.push(["scale",x,y]); },
      clip(x,y,w,h,r=0) { commands.push(["clip",x,y,w,h,r]); }
    };
  }
  const badge=[], panel=[], bar=[];
  const skip = () => {};
  const inactiveBar = {width:640, height:44, alpha:1, rect:skip, circle:skip, ellipse:skip, line:skip,
    arc:skip, path:skip, text:skip, save:skip, restore:skip, translate:skip, rotate:skip, scale:skip, clip:skip};
  const state=JSON.parse(f.state), memory=JSON.parse(f.memory);
  const api = {
    badge:surface(118,34,badge), panel:surface(320,f.height,panel), bar:f.backdrop ? surface(640,44,bar) : inactiveBar,
    data:f.data, labels:f.labels, time:f.time, dt:f.dt, reduced:f.reduced, preview:f.preview,
    state, memory, canSave:f.canSave, event:f.event, pointer:f.pointer, tint:f.tint,
    linear:(x,y,X,Y,...colors)=>["linear",x,y,X,Y,...colors],
    radial:(x,y,r,...colors)=>["radial",x,y,r,...colors],
    button:(id,label,x,y,w,h,bg="tint",fg="ink")=>controls.push({kind:"button",id,label,x,y,w,h,bg,fg}),
    slider:(id,label,x,y,w,value)=>controls.push({kind:"slider",id,label,x,y,w,h:26,value})
  };
  if (f.networkHistory) api.networkHistory = f.networkHistory;
  // Only the source field becomes a function. Readings, input events and
  // persisted data always arrive as structured arguments.
  const draw = new Function(...Object.keys(api), '"use strict";\n' + source);
  draw(...Object.values(api));
  return JSON.stringify({badge,panel,bar:f.backdrop ? bar : [],controls,state:JSON.stringify(state),memory:JSON.stringify(memory)});
})
