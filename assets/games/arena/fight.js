'use strict';
const $=id=>document.getElementById(id);
const params=new URLSearchParams(location.search);
const online=params.get('mode')==='online';
const host=msg=>window.GameHost?.postMessage(JSON.stringify(msg));
const titles=['赤霄','凌霜'], skills=['炎突','冰魄'];
const sides=[$('one'),$('two')];
const vitals=sides.map(el=>({
  avatar:el.querySelector('i'),label:el.querySelector('b'),hp:el.querySelector('span'),
  bar:el.querySelector('em'),wins:el.querySelectorAll('u')
}));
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
function release(){ArenaPad.release();}
function playable(){return visible&&!menu&&view?.winnerSeat===-2&&view.roundWinner===-2;}
ArenaPad.init({
  playable,
  layout:params.get('layout'),
  input:keys=>{held=keys;send(keys);},
  save:layout=>host({type:'arenaLayout',layout}),
  closed:()=>{if(menu==='layout')settings();}
});
function show(kind,html){
  release();menu=kind;
  $('overlay').className=kind;
  $('overlay').hidden=!kind;
  $('panel').innerHTML=html;
  $('panel').scrollTop=0;
}
function selectFighter(){
  show('select','<h1>选择出战角色</h1><p>三局两胜 · 每局 60 秒</p>'+
    '<button class="pick" data-hero="0">赤霄<small>炎突 · 近身突进</small></button>'+
    '<button class="pick blue" data-hero="1">凌霜<small>冰魄 · 远程冰波</small></button>');
}
function start(id){
  match=new Arena.Match(id,1-id);
  lastHud=-1;seat=0;clock=0;ai=0;finishAt=0;
  ArenaArt.reset();show('','');view=match;previous=null;
  last=performance.now();tone(260,680,.21);
}
function settings(){
  show('settings','<h1>对战设置</h1><p>上推＋攻击：赤霄上勾拳，凌霜上踢腿<br>下推＋攻击：下扫腿　跳跃＋攻击：飞踢<br>每局 60 秒，击倒或血量领先获胜，先赢两局。</p>'+
    (online?'<p>联网对局继续计时</p>':['轻松','标准','挑战'].map((l,i)=>'<button data-level="'+i+'" class="'+(level===i?'primary':'')+'">'+l+'</button>').join(''))+
    '<button data-sound>音效 '+(sound?'开':'关')+'</button><br><button data-layout>自定义按键</button>'+
    (!online&&match?'<button data-select>重选角色</button>':'')+
    '<button class="primary" data-back>返回</button>');
}
function result(){
  const a=view.fighters[seat],b=view.fighters[1-seat],won=view.winnerSeat;
  const title=won===-1?'平局':won===seat?'胜利':'惜败';
  const reason=view.closed?'对手已离场':won===-1?'连续三局平局':(a.hp===0||b.hp===0)?'击倒':'时间到';
  const score=view.score[seat]+' : '+view.score[1-seat];
  show('result','<h1>'+title+'　'+score+'</h1><p>'+reason+'　·　剩余生命 '+a.hp+' : '+b.hp+'</p>'+
    (online?'<p>点击自己头像下方的「•••」，选择「离场」</p>':'<button class="primary" data-again>再战一局</button><button data-select>重选角色</button>')+
    '<button data-back>查看擂台</button>');
}
$('panel').onclick=e=>{
  const btn=e.target.closest('button');if(!btn)return;
  const d=btn.dataset;
  if('hero'in d)start(+d.hero);
  else if('select'in d)selectFighter();
  else if('again'in d)start(match.fighters[0].id);
  else if('layout'in d){show('','');menu='layout';ArenaPad.edit();}
  else if('back'in d){
    if(menu==='settings'&&view&&view.winnerSeat!==-2)result();
    else if(!view&&!online)selectFighter();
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
    if(menu==='layout'){ArenaPad.close(false);return;}
    settings();
  }
};
window.gameVisible=value=>{
  visible=value;release();last=performance.now();
  cancelAnimationFrame(raf);
  if(value&&ready)raf=requestAnimationFrame(loop);
};
window.arenaProfiles=(players,preview)=>{
  names=players;lastHud=-1;
  $('message').textContent=preview;
  $('message').hidden=!preview;
};
window.setGameState=next=>{
  if(!online||!next?.fighters||next.fighters.length!==2||![0,1].includes(next.seat))return;
  if(view&&(next.tick<view.tick||view.winnerSeat!==-2))return;
  if(!next.score){
    if(menu!=='error')show('error','请更新游戏服务器以支持三局两胜');
    return;
  }
  if(view&&next.roundTick<view.roundTick){
    previous=null;
    ArenaArt.reset();
  }else previous=view;
  view=next;seat=next.seat;arrived=performance.now();
  if(menu==='loading'&&ready)show('','');
};
function text(el,str){if(el.textContent!==str)el.textContent=str;}
let lastHud=-1,roundPaused=false;
function hud(t){
  const ended=view.winnerSeat!==-2;
  const pause=view.roundWinner!==-2;
  if(lastHud!==view.tick){
    lastHud=view.tick;
    view.fighters.forEach((p,i)=>{
      const v=vitals[i];
      v.avatar.classList.toggle('frost',p.id===1);
      text(v.label,(i===seat?'我 · ':'')+titles[p.id]+(names[i]?'  '+names[i]:''));
      text(v.hp,String(p.hp));
      if(v.bar.style.width!==p.hp+'%')v.bar.style.width=p.hp+'%';
      v.wins.forEach((pip,n)=>pip.classList.toggle('won',n<view.score[i]));
    });
    text($('clock'),String(Math.min(60,Math.ceil((Arena.endTick-view.roundTick)/Arena.rate))).padStart(2,'0'));
    text($('round'),'第 '+view.round+' 局');
    const p=view.fighters[seat];
    $('power').classList.toggle('ice',p.id===1);
    $('power').classList.toggle('cool',p.cool>0);
    text($('skill'),p.cool?(p.cool/Arena.rate).toFixed(1):skills[p.id]);
    ArenaPad.update(view,seat);
  }
  if(pause!==roundPaused){
    roundPaused=pause;
    release();ai=0;
    if(pause&&!ended)tone(340,view.roundWinner===seat?820:180,.35);
  }
  const hideControls=menu!=='layout'&&(ended||pause);
  if($('controls').hidden!==hideControls)$('controls').hidden=hideControls;
  let prompt=view.roundTick<Arena.countdown?String(Math.ceil((Arena.countdown-view.roundTick)/Arena.rate)):view.roundTick<Arena.countdown+24?'开战':'';
  if(pause)prompt=view.roundWinner===-1?'平局 · 重赛':view.roundWinner===seat?'本局胜利':'本局惜败';
  if(online&&t-arrived>1500)prompt='同步中';
  if(ended){
    if(!finishAt){
      if(menu==='layout')ArenaPad.close(false);
      show('','');finishAt=t+1050;tone(350,view.winnerSeat===seat?970:140,.55);
    }
    prompt=t<finishAt?(view.closed?'离场':view.roundTick>=Arena.endTick?'时间到':'K.O.'):'';
    if(t>=finishAt&&finishAt>0){finishAt=-1;result();}
  }
  text($('prompt'),prompt);
}
function loop(t){
  if(!visible)return;
  const dt=Math.max(0,Math.min(100,t-last));last=t;
  if(!online&&!menu&&match?.winnerSeat===-2){
    clock+=dt;
    while(clock>=1000/Arena.rate){
      clock-=1000/Arena.rate;
      if(match.roundTick%[25,15,8][level]===0)ai=Arena.bot(match,level);
      match.input(0,held);match.input(1,ai);match.step();
      if(match.roundTick===0)ArenaArt.reset();
    }
  }
  if(online&&held&&t-lastSent>=120&&playable())send(held);
  if(view){
    if(view.winnerSeat!==-2||view.roundWinner!==-2)previous=null;
    ArenaArt.draw(view,previous,Math.min(1,Math.max(0,(t-arrived)/34)),seat,t,dt);
    hud(t);
  }
  raf=requestAnimationFrame(loop);
}
menu='loading';
ArenaArt.loaded.then(()=>{
  ready=true;
  if(!online)selectFighter();
  else if(view)show('','');
  else if(menu!=='error')show('loading','正在同步对局…');
  host({type:'ready'});
  if(visible)raf=requestAnimationFrame(loop);
}).catch(()=>show('error','角色资源加载失败，请重新进入游戏'));
