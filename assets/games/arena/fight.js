'use strict';
const $=id=>document.getElementById(id);
const params=new URLSearchParams(location.search);
const online=params.get('mode')==='online';
const host=msg=>window.GameHost?.postMessage(JSON.stringify(msg));
const titles=['赤霄','凌霜'], skills=['炎突','冰魄'];
const sides=[$('one'),$('two')];
const touch=new Map(), keyboard=new Map();
let sound=params.get('sound')!=='off',level=Number(params.get('level')??1);
let match,view,previous,seat=0,held=0,clock=0,ai=0,last=0,arrived=0,lastSent=0;
let visible=true,menu='',audio,finishAt=0,names=[],ready=false,raf;
function tone(a,b,length){
  if(!audio||!sound||!visible)return;
  const node=audio.createOscillator(),gain=audio.createGain(),t=audio.currentTime;
  node.type='triangle';
  node.frequency.setValueAtTime(a,t);node.frequency.exponentialRampToValueAtTime(b,t+length);
  gain.gain.setValueAtTime(.22,t);gain.gain.exponentialRampToValueAtTime(.001,t+length);
  node.connect(gain).connect(audio.destination);node.start();node.stop(t+length);
}
document.addEventListener('pointerdown',()=>{
  try{
    audio??=new (window.AudioContext||window.webkitAudioContext)();
    if(audio.state==='suspended')audio.resume().catch(()=>{});
  }catch(_){}
},true);
function send(keys){
  if(online) host({type:'arenaInput',keys});
  else match?.input(0,keys);
  lastSent=performance.now();
}
function controls(){
  const keys=[...touch.values(),...keyboard.values()].reduce((a,b)=>a|b,0);
  if(held===keys)return;
  held=keys;send(held);
  for(const btn of document.querySelectorAll('[data-key]'))
    btn.classList.toggle('down',!!(held&Number(btn.dataset.key)));
}
function release(){touch.clear();keyboard.clear();controls();}
function playable(){return visible&&!menu&&view?.winnerSeat===-2;}
for(const el of document.querySelectorAll('[data-key]')){
  el.onpointerdown=e=>{
    if(!playable())return;
    e.preventDefault();
    el.setPointerCapture(e.pointerId);
    touch.set(e.pointerId,Number(el.dataset.key));controls();
  };
  el.onpointerup=el.onpointercancel=el.onlostpointercapture=e=>{
    touch.delete(e.pointerId);controls();
  };
}
const bindings={ArrowLeft:1,KeyA:1,ArrowRight:2,KeyD:2,KeyS:4,ArrowDown:4,KeyW:8,ArrowUp:8,KeyJ:16,KeyK:32};
window.onkeydown=e=>{
  if(!playable()||!bindings[e.code])return;
  e.preventDefault();keyboard.set(e.code,bindings[e.code]);controls();
};
window.onkeyup=e=>{keyboard.delete(e.code);controls();};
window.onblur=release;
document.addEventListener('visibilitychange',release);
function show(kind,html){
  release();menu=kind;
  $('overlay').className=kind;
  $('overlay').hidden=!kind;
  $('panel').innerHTML=html;
  $('panel').scrollTop=0;
}
function selectFighter(){
  show('select','<h1>选择出战角色</h1><p>与另一位角色进行 60 秒对战</p>'+
    '<button class="pick" data-hero="0">赤霄<small>炎突 · 近身突进</small></button>'+
    '<button class="pick blue" data-hero="1">凌霜<small>冰魄 · 远程冰波</small></button>');
}
function start(id){
  match=new Arena.Match(id,1-id);
  seat=0;clock=0;ai=0;finishAt=0;
  ArenaArt.reset();show('','');view=match;previous=null;
  last=performance.now();tone(260,680,.21);
}
function settings(){
  show('settings','<h1>对战设置</h1><p>按住方向键移动，点跳后点攻可空中踢击。<br>地面按住挡可防御，专属技能冷却 3 秒。<br>击倒对方或时间到时血量更高即获胜。</p>'+
    (online?'<p>联网对局继续计时</p>':['轻松','标准','挑战'].map((l,i)=>'<button data-level="'+i+'" class="'+(level===i?'primary':'')+'">'+l+'</button>').join(''))+
    '<button data-sound>音效 '+(sound?'开':'关')+'</button><br>'+
    (!online&&match?'<button data-select>重选角色</button>':'')+
    '<button class="primary" data-back>返回</button>');
}
function result(){
  const a=view.fighters[seat],b=view.fighters[1-seat],won=view.winnerSeat;
  const title=won===-1?'平局':won===seat?'胜利':'惜败';
  const reason=view.closed?'对手已离场':(a.hp===0||b.hp===0)?'击倒':'时间到';
  show('result','<h1>'+title+'</h1><p>'+reason+'　·　剩余生命 '+a.hp+' : '+b.hp+'</p>'+
    (online?'<p>点击侧边「离场」退出对局</p>':'<button class="primary" data-again>再战一局</button><button data-select>重选角色</button>')+
    '<button data-back>查看擂台</button>');
}
$('panel').onclick=e=>{
  const btn=e.target.closest('button');if(!btn)return;
  const d=btn.dataset;
  if('hero'in d)start(+d.hero);
  else if('select'in d)selectFighter();
  else if('again'in d)start(match.fighters[0].id);
  else if('back'in d){
    if(!view&&!online)selectFighter();
    else show('','');
  }else{
    if('sound'in d)sound=!sound;
    if('level'in d)level=+d.level;
    host({type:'preferences',level,sound});tone(480,800,.08);settings();
  }
};
window.gameControl=kind=>{
  if(kind==='release')release();
  if(kind==='settings'&&ready){
    if(view&&view.winnerSeat!==-2)result();
    else settings();
  }
};
window.gameVisible=value=>{
  visible=value;release();last=performance.now();
  cancelAnimationFrame(raf);
  if(value&&ready)raf=requestAnimationFrame(loop);
};
window.arenaProfiles=(players,preview)=>{
  names=players;
  $('message').textContent=preview;
  $('message').hidden=!preview;
};
window.setGameState=next=>{
  if(!online||!next?.fighters||next.fighters.length!==2||![0,1].includes(next.seat))return;
  if(view&&(next.tick<view.tick||view.winnerSeat!==-2))return;
  previous=view;view=next;seat=next.seat;arrived=performance.now();
  if(menu==='loading'&&ready)show('','');
};
function text(el,str){if(el.textContent!==str)el.textContent=str;}
function hud(t){
  view.fighters.forEach((p,i)=>{
    const root=sides[i];
    const avatar=root.querySelector('i');
    avatar.classList.toggle('frost',p.id===1);
    const label=(i===seat?'我 · ':'')+titles[p.id]+(names[i]?'  '+names[i]:online?'':'');
    text(root.querySelector('b'),label);
    text(root.querySelector('span'),String(p.hp));
    const bar=root.querySelector('em');
    if(bar.style.width!==p.hp+'%')bar.style.width=p.hp+'%';
  });
  text($('clock'),String(Math.min(60,Math.ceil((1890-view.tick)/30))).padStart(2,'0'));
  const p=view.fighters[seat];
  $('power').classList.toggle('ice',p.id===1);
  $('power').classList.toggle('cool',p.cool>0);
  text($('power'),p.cool?(p.cool/30).toFixed(1):skills[p.id]);
  const done=view.winnerSeat!==-2;
  $('controls').hidden=done;
  let prompt=view.tick<90?String(Math.ceil((90-view.tick)/30)):view.tick<105?'开战':'';
  if(online&&t-arrived>1500)prompt='同步中';
  if(done){
    if(!finishAt){
      finishAt=t+1050;release();tone(350,view.winnerSeat===seat?970:140,.55);
    }
    prompt=t<finishAt?(view.closed?'离场':view.tick>=1890?'时间到':'K.O.'):'';
    if(t>=finishAt&&finishAt>0){finishAt=-1;result();}
  }
  text($('prompt'),prompt);
}
function loop(t){
  if(!visible)return;
  const dt=Math.max(0,Math.min(100,t-last));last=t;
  if(!online&&playable()){
    clock+=dt;
    while(clock>=1000/30){
      clock-=1000/30;
      if(match.tick%[16,10,6][level]===0)ai=Arena.bot(match,level);
      match.input(0,held);match.input(1,ai);match.step();
    }
  }
  if(online&&held&&t-lastSent>=120&&playable())send(held);
  if(view){
    if(!online||!previous||view.winnerSeat!==-2)previous=null;
    ArenaArt.draw(view,previous,Math.min(1,Math.max(0,(t-arrived)/50)),seat,t,dt);
    hud(t);
  }
  raf=requestAnimationFrame(loop);
}
menu='loading';
ArenaArt.loaded.then(()=>{
  ready=true;
  if(!online)selectFighter();
  else if(view)show('','');
  else show('loading','正在同步对局…');
  host({type:'ready'});
  if(visible)raf=requestAnimationFrame(loop);
}).catch(()=>show('error','角色资源加载失败，请重新进入游戏'));
