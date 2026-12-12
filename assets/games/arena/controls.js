'use strict';
// Positions are relative to the safe WebView rectangle, sizes to its short side.
const ArenaPad=(()=>{
  const byId=id=>document.getElementById(id);
  const stick=byId('stick'),knob=byId('knob'),intent=byId('intent');
  const zone=byId('stickZone'),ultimate=byId('ultimate');
  const buttons=Array.from(document.querySelectorAll('#controls button')).filter(el=>el!==ultimate);
  const toolbar=document.querySelector('.tools'),slider=byId('size');
  const fingers=new Map(), keyboard=new Map();
  const bindings={ArrowLeft:1,KeyA:1,ArrowRight:2,KeyD:2,KeyS:128,ArrowDown:128,
    KeyW:64,ArrowUp:64,Space:8,KeyL:4,KeyJ:16,KeyK:32,KeyI:256,KeyU:512};
  const defaults={
    stick:[.237,.223,.353],guard:[-.395,.113,.157],jump:[-.313,.506,.154],
    punch:[-.164,.153,.222],power:[-.354,.312,.161],alt:[-.538,.239,.16]
  };
  const clamp=(x,a,b)=>Math.max(a,Math.min(b,x));
  let options,saved={},draft=null,selected=stick,drag=null,steering=null,keys=0;
  let bounds,hero=0,geometry=[],toolbarHeight=0,width=0,height=0;
  function publish(){
    let next=0;
    for(const n of fingers.values())next|=n;
    for(const n of keyboard.values())next|=n;
    if((next&192)===192)next&=~192;
    if(ultimate.hidden)next&=~512;
    if(next===keys)return;
    keys=next;
    for(const el of buttons)el.classList.toggle('down',!!(keys&Number(el.dataset.key)));
    const label=keys&64?(hero?'上踢腿':'上勾拳'):keys&128?'下扫腿':'';
    intent.hidden=!label;intent.textContent=label;
    options.input(keys);
  }
  function centre(){
    steering=null;
    stick.classList.remove('tracking');
    stick.style.transform='';
    knob.style.transform='';
  }
  function release(){
    centre();fingers.clear();keyboard.clear();drag=null;publish();
  }
  // Only the excess drag beyond the rim moves the temporary origin.
  // Clamp the artwork separately so a touch near an edge starts neutral.
  function steer(e){
    const home=geometry[0],d=home.d;
    const dx=e.clientX-steering.x,dy=e.clientY-steering.y;
    const length=Math.hypot(dx,dy),scale=Math.min(1,d*.29/(length||1));
    const offsetX=dx*scale,offsetY=dy*scale;
    steering.x=e.clientX-offsetX;
    steering.y=e.clientY-offsetY;
    const x=clamp(steering.x,bounds.left,bounds.right);
    const nearMenu=Math.min(x,width-x)<bounds.corner;
    const y=clamp(steering.y,nearMenu?bounds.top:Math.min(home.y,bounds.top),bounds.bottom);
    steering.base={x,y,d};
    stick.style.transform='translate(-50%,-50%) translate3d('+(x-home.x)+'px,'+(y-home.y)+'px,0)';
    knob.style.transform='translate3d('+offsetX+'px,'+offsetY+'px,0)';
    let bits=0;
    if(length>d*.075){
      if(Math.abs(dx)>length*.38)bits|=dx<0?1:2;
      if(Math.abs(dy)>length*.52)bits|=dy<0?64:128;
    }
    fingers.set(e.pointerId,bits);publish();
  }
  // The ultimate follows a relocated punch button. Try the space above it
  // first, then scan nearby free positions clear of all pads and native menus.
  function placeUltimate(unit,menuEdge,menuY){
    const attack=geometry[buttons.indexOf(byId('punch'))];
    const d=Math.max(40,unit*.166),r=d/2+4,reach=attack.d/2+r+4;
    function place(x,y){
      if(x<r||x>width-r||y<r+height*.16||y>height-r)return false;
      if(Math.abs(Math.min(x,width-x)-menuEdge)<22+r&&Math.abs(y-menuY)<22+r)return false;
      if(geometry.some(p=>Math.hypot(p.x-x,p.y-y)<p.d/2+r))return false;
      Object.assign(ultimate.style,{left:x+'px',top:y+'px',width:d+'px',height:d+'px',fontSize:d+'px'});
      return true;
    }
    for(let radius=reach;radius<Math.hypot(width,height);radius+=r*.75){
      for(let i=0;i<24;i++){
        const angle=Math.ceil(i/2)*Math.PI/12*(i%2?-1:1);
        if(place(attack.x+radius*Math.sin(angle),attack.y-radius*Math.cos(angle)))return;
      }
    }
  }
  function layout(useDefaults=false){
    const w=innerWidth,h=innerHeight,unit=Math.min(h,w*.60,580);
    width=w;height=h;
    const config=useDefaults?{}:draft||saved;
    geometry=buttons.map(el=>{
      const [x0,y0,size]=defaults[el.id];
      const [fx,fy,zoom]=config[el.id]||[(x0<0?1:0)+unit*x0/w,1-unit*y0/h,100];
      const d=Math.max(el===stick?74:40,unit*size*zoom/100),margin=d/2+5;
      const x=clamp(fx*w,margin,w-margin);
      const y=clamp(fy*h,toolbarHeight+margin,h-margin);
      Object.assign(el.style,{left:x+'px',top:y+'px',width:d+'px',height:d+'px',fontSize:d+'px'});
      return {x,y,d};
    });
    // The Flutter menu follows the local portrait. Keep both seats usable
    // with the same saved layout when the player joins a different room.
    const portrait=Math.min(w*.068,h*.13);
    const menuEdge=Math.max(22,w*.025+portrait/2);
    const menuY=Math.max(50,h*.014+portrait)+22;
    // The activation area follows the hand chosen in the layout editor.
    const home=geometry[0],radius=home.d/2+3,right=home.x>w/2;
    zone.style.top=(menuY+22)+'px';
    zone.style.left=right?'50%':'0';
    bounds={
      left:right?Math.min(home.x,w/2+radius):radius,
      right:right?w-radius:Math.max(home.x,w/2-radius),
      corner:menuEdge+22+radius,
      top:menuY+22+radius,
      bottom:h-radius
    };
    let overlap=false,menuOverlap=false;
    geometry.forEach(({x,y,d},i)=>{
      const collision=geometry.some((p,j)=>i!==j&&Math.hypot(p.x-x,p.y-y)<(p.d+d)/2+1);
      const dx=Math.max(0,Math.abs(Math.min(x,w-x)-menuEdge)-22);
      const dy=Math.max(0,Math.abs(y-menuY)-22);
      const overMenu=Math.hypot(dx,dy)<d/2;
      buttons[i].classList.toggle('overlap',!!draft&&(collision||overMenu));
      menuOverlap ||= overMenu;
      overlap ||= collision||overMenu;
    });
    // Another display ratio can bring saved controls together. Use defaults
    // temporarily on this viewport and keep the original layout for editing.
    if(!draft){
      if(overlap&&Object.keys(config).length){
        layout(true);
      }else placeUltimate(unit,menuEdge,menuY);
      return;
    }
    byId('save').disabled=overlap;
    byId('guide').textContent=menuOverlap?'请避开两侧头像下的菜单位置':overlap?'按键重叠，请移开红框按键':'拖动调整位置，选中按键后滑动调节大小';
  }
  function select(el){
    selected.classList.remove('selected');
    selected=el;selected.classList.add('selected');
    byId('current').textContent=el.getAttribute('aria-label');
    slider.value=draft[el.id]?.[2]??100;
    byId('scale').textContent=slider.value+'%';
  }
  function edit(){
    release();ultimate.hidden=true;draft={...saved};byId('editor').hidden=false;
    document.body.classList.add('editing');
    toolbarHeight=toolbar.offsetHeight;
    byId('controls').hidden=false;
    select(stick);layout();
  }
  function close(save){
    if(!draft)return;
    if(save){
      saved=draft;
      options.save(saved);
    }
    release();draft=null;toolbarHeight=0;
    byId('editor').hidden=true;document.body.classList.remove('editing');
    for(const el of buttons)el.classList.remove('selected','overlap');
    layout();options.closed();
  }
  function init(config){
    options=config;
    try{
      const raw=JSON.parse(config.layout||'{}');
      for(const el of buttons){
        const v=raw[el.id];
        if(Array.isArray(v)&&v.length===3&&v.every(Number.isFinite)&&
           v[0]>=0&&v[0]<=1&&v[1]>=0&&v[1]<=1&&v[2]>=70&&v[2]<=145)saved[el.id]=v;
      }
    }catch(_){}
    layout();
    window.addEventListener('resize',()=>{
      release();if(draft)toolbarHeight=toolbar.offsetHeight;
      layout();
    });
    // Action buttons sit above the zone and always keep their own pointer.
    for(const [index,el] of [...buttons,zone,ultimate].entries()){
      const joystick=el===stick||el===zone;
      el.onpointerdown=e=>{
        if(el===ultimate&&(draft||ultimate.hidden))return;
        if(draft){
          if(drag||el===zone)return;
        }else if(!options.playable()||(joystick&&steering))return;
        e.preventDefault();el.setPointerCapture(e.pointerId);
        if(draft){
          select(el);
          drag={id:e.pointerId,x:e.clientX-geometry[index].x,y:e.clientY-geometry[index].y};
        }else if(joystick){
          steering={id:e.pointerId,x:e.clientX,y:e.clientY};
          stick.classList.add('tracking');
          steer(e);
        }else{
          fingers.set(e.pointerId,Number(el.dataset.key));publish();
        }
      };
      el.onpointermove=e=>{
        if(draft&&drag?.id===e.pointerId){
          const r=geometry[index].d/2+5;
          draft[el.id]=[clamp(e.clientX-drag.x,r,innerWidth-r)/innerWidth,
            clamp(e.clientY-drag.y,r+toolbarHeight,innerHeight-r)/innerHeight,+slider.value];
          layout();
        }else if(steering?.id===e.pointerId)steer(e);
      };
      el.onpointerup=el.onpointercancel=el.onlostpointercapture=e=>{
        if(drag?.id===e.pointerId)drag=null;
        if(steering?.id===e.pointerId)centre();
        fingers.delete(e.pointerId);publish();
      };
    }
    window.onkeydown=e=>{
      if(!options.playable()||!bindings[e.code]||
        (e.code==='KeyU'&&(e.repeat||ultimate.hidden)))return;
      e.preventDefault();keyboard.set(e.code,bindings[e.code]);publish();
    };
    window.onkeyup=e=>{keyboard.delete(e.code);publish();};
    window.onblur=release;
    document.addEventListener('visibilitychange',release);
    slider.oninput=()=>{
      const p=geometry[buttons.indexOf(selected)];
      draft[selected.id]=[p.x/innerWidth,p.y/innerHeight,+slider.value];
      byId('scale').textContent=slider.value+'%';
      layout();
    };
    byId('reset').onclick=()=>{draft={};select(stick);layout();};
    byId('save').onclick=()=>close(true);
    byId('cancel').onclick=()=>close(false);
  }
  function update(view,seat){
    hero=view.fighters[seat].id;
    if(draft)return;
    const usable=view.winnerSeat===-2&&view.roundWinner===-2&&view.fighters[seat].canUlt;
    ultimate.hidden=!usable;
    if(!usable&&(keys&512)){
      for(const [id,key] of fingers)if(key===512)fingers.delete(id);
      keyboard.delete('KeyU');
      publish();
    }
    // Keep edge fights legible behind the transparent thumb controls.
    geometry.forEach((home,i)=>{
      const {x,y,d}=i===0&&steering?steering.base:home;
      const near=view.fighters.some(p=>Math.abs(x-p.x*width/1000)<d*.5+width*.053&&
        y-d*.5<height*.69&&y+d*.5>height*.34);
      buttons[i].classList.toggle('near',near);
    });
  }
  return {init,edit,close,release,update};
})();
