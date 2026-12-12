// Anchor effects to the rendered square so Black's rotated board uses the same coordinates.
function captureEffect(move) {
  if (!move.taken || document.hidden || !visible || replayPly !== null || panel.open) return;
  const cell = document.querySelector('[data-pos="'+move.to+'"]');
  const area = $('board');
  const origin = cell.getBoundingClientRect(), bounds = area.getBoundingClientRect();
  const x = origin.left - bounds.left + origin.width / 2;
  const y = origin.top - bounds.top + origin.height / 2;
  const radius = origin.width;
  const kind = Math.abs(move.taken);
  const special = [4,5,6].includes(kind);
  const reduced = matchMedia('(prefers-reduced-motion:reduce)').matches;
  const color = ({4:'#317458',5:'#ffe49a',6:'#d9471e'})[kind] || '#fff4cc';
  const fx = document.createElement('div');
  fx.setAttribute('aria-hidden','true');
  fx.className = 'capture-effect';
  fx.dataset.kind = kind;
  fx.style.cssText = 'position:absolute;z-index:4;pointer-events:none;inset:0;overflow:hidden';
  area.append(fx);
  setTimeout(()=>fx.remove(),special?960:530);

  function sprite(css, frames, duration, delay=0) {
    const part = document.createElement('span');
    part.style.cssText = 'position:absolute;left:'+x+'px;top:'+y+'px;'+css;
    fx.append(part);
    part.animate(frames,{duration,delay,fill:'both',easing:'ease-out'});
    return part;
  }
  const center = 'translate(-50%,-50%) ';
  const ring = 'width:'+radius+'px;height:'+radius+'px;border-radius:50%;border:2px solid '+color+';box-shadow:0 0 6px '+color;
  if (reduced) {
    sprite(ring,[{transform:center,opacity:1},{transform:center,opacity:0}],300);
    return;
  }
  function ripple(scale,delay) {
    sprite(ring,[{transform:center+'scale(.62)',opacity:1},{transform:center+'scale('+scale+')',opacity:0}],450,delay);
  }
  ripple(special?1.9:1.28,0);
  if (kind===5) {
    // Rook: two crossing streaks of gold.
    for (const angle of [-36,36]) {
      const axis = center+'rotate('+angle+'deg) ';
      sprite('width:'+radius*3.5+'px;height:4px;border-radius:50%;background:linear-gradient(90deg,transparent,#fff,#ffcb59,transparent);box-shadow:0 0 6px #b77a19',
        [{transform:axis+'scaleX(.08)',opacity:1},{transform:axis+'scaleX(1)',opacity:1,offset:.36},{transform:axis+'scaleX(1.1)',opacity:0}],380,angle>0?80:0);
    }
  } else if (kind===6) {
    // Cannon: successive pressure waves.
    ripple(2.7,75);
    ripple(2.1,155);
  } else if (kind===4) {
    // Horse: curved jade trails.
    for (const angle of [0,120,240]) {
      sprite(ring+';border-color:'+color+' transparent transparent;box-shadow:none',
        [{transform:center+'rotate('+angle+'deg) scale(.8)',opacity:1},
         {transform:center+'rotate('+(angle+215)+'deg) scale(2.6)',opacity:0}],580);
    }
  }
  const count = special?16:6;
  for (let i=0;i<count;i++) {
    const angle = i*2*Math.PI/count, distance = radius*(special?1.35:.72)*(1+i%3*.23);
    const offset = 'translate('+Math.cos(angle)*distance+'px,'+Math.sin(angle)*distance+'px)';
    sprite('width:4px;height:'+(special?9:5)+'px;background:'+color+';border-radius:70% 8%;box-shadow:0 0 3px #965221',
      [{transform:'scale(.4)',opacity:1},{transform:offset+' rotate('+angle+'rad) scale(.3)',opacity:0}],special?540:325);
  }
  if (!special) return;
  const label = sprite('background:#283b2cf2;color:#ffe2a8;border:1px solid #e5bf78;border-radius:15px;font:bold 15px "Songti SC",serif;padding:4px 11px;white-space:nowrap',
    [{opacity:0,transform:center+'scale(.65)'},{opacity:1,transform:center+'scale(1.12)',offset:.2},
     {opacity:1,transform:center,offset:.72},{opacity:0,transform:center+'translateY(-8px)'}],800,60);
  label.textContent = '吃'+XQ.name(move.taken);
  label.style.left = Math.max(40,Math.min(bounds.width-40,x))+'px';
  label.style.top = (y<radius*1.5?y+radius:y-radius)+'px';
}
