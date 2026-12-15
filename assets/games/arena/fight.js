'use strict';
const $=id=>document.getElementById(id);
const params=new URLSearchParams(location.search);
const online=params.get('mode')==='online';
const {TRAPPED,SEALED,LIFTED,REELING,KNOCKED}=Arena.blaze;
const blazeEnabled=()=>!online||!!view?.replay?.blaze;
const motion=new ArenaNet.MotionView();
const playback=online?new ArenaNet.Playback():null;
const host=msg=>window.GameHost?.postMessage(JSON.stringify(msg));
const meter=online?new ArenaNet.Meter():null;
const peer=online?new PeerLink({
  mode:params.get('route'),stun:params.get('stun')??'stun:stun.cloudflare.com:3478,stun:stun.l.google.com:19302',
  signal:(kind,data)=>live.send({type:'gameSignal',kind,data}),
  onRtt:(route,ms,now)=>meter.record(route,ms,now),
  receive:action=>playback.remoteInput(action)
}):null;
const live=online?new LiveStream({
  host,receive:s=>window.setGameState(s),
  signal:msg=>peer.message(msg),
  link:(up,reason,seat,version)=>{
    if(up)peer.streamReady(seat,version===1);
    else if(live.timer)peer.streamLost();
    else peer.stop();
    meter.path=up?'游戏专线':('兼容通道 '+(reason||''));
    meter.ping=meter.jitter=meter.bridge=null;playback.ping=null;
  },
  udp:(ms,loss,now)=>{
    meter.udp(ms,loss,now);
    playback.ping=ms??meter.ping;
  },
  pong:(ms,now)=>{meter.pong(ms,now);playback.ping=meter.udpPing??ms;}
}):null;
window.streamUnavailable=()=>live?.unavailable();
window.bindStream=info=>{
  if(!live||live.socket)return;
  peer.lanAddresses=info.lanAddresses;
  peer.ipv6Stun=info.ipv6Stun;
  live.bind(info);
};
window.closeStream=()=>live?.stop();
window.addEventListener('pagehide',window.closeStream);
const diagnostics=$('performance');
diagnostics.querySelector('button').onclick=e=>{
  const panel=diagnostics.querySelector('output');
  panel.hidden=!panel.hidden;
  e.currentTarget.setAttribute('aria-expanded',String(!panel.hidden));
};
window.arenaBridgeTime=ms=>{if(meter&&!live.bound)meter.bridge=ms;};
const tabs=diagnostics.querySelectorAll('nav button');
const pages=diagnostics.querySelectorAll('output section');
tabs.forEach((tab,i)=>tab.onclick=()=>{
  tabs.forEach((item,j)=>{
    item.setAttribute('aria-pressed',String(j===i));
    pages[j].hidden=j!==i;
  });
});
const sides=[$('one'),$('two')];
const vitals=sides.map(el=>({
  avatar:el.querySelector('i'),label:el.querySelector('b'),hp:el.querySelector('span'),
  bar:el.querySelector('em'),rage:el.querySelector('s'),energy:el.querySelector('output'),
  status:el.querySelector('.status'),wins:el.querySelectorAll('u')
}));
let legacy=false,oldGuard=false;
let sound=params.get('sound')!=='off',level=Number(params.get('level')??1);
let matchNumber=0,match,view,seat=0,held=0,clock=0,ai=0,last=0,arrived=0,lastSent=0;
let visible=true,menu='',audio,finishAt=0,names=[],ready=false,raf;
function tone(a,b,length){
  if(!audio||!sound||!visible)return;
  const node=audio.createOscillator(),gain=audio.createGain(),t=audio.currentTime;
  node.type='triangle';
  node.frequency.setValueAtTime(a,t);node.frequency.exponentialRampToValueAtTime(b,t+length);
  gain.gain.setValueAtTime(.22,t);gain.gain.exponentialRampToValueAtTime(.001,t+length);
  node.connect(gain).connect(audio.destination);node.start(t);node.stop(t+length);
}
// Dispatch the first pad input before starting the browser audio context.
document.addEventListener('pointerdown',()=>{
  if(!sound)return;
  try{
    audio??=new (window.AudioContext||window.webkitAudioContext)();
    if(audio.state==='suspended')audio.resume().catch(()=>{});
  }catch(_){}
});
function send(keys){
  lastSent=performance.now();
  if(online){
    keys=ArenaNet.keys(keys,seat);
    // Older rooms only understand stationary guard (bit 4).
    const p=view?.fighters[seat];
    if(oldGuard&&p&&!p.y&&keys===(p.dir>0?1:2))keys=4;
    if(legacy)keys&=255;
    const action={type:'arenaInput',keys,seq:playback.input(keys,lastSent)};
    if(playback.at!=null){
      action.at=playback.at;
      peer.send({keys,seq:action.seq,at:action.at,round:view.round});
    }
    if(!live.send(action))host(action);
  }else match?.input(0,keys);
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
let pick=0,opponent=-1;
function selectionDetail(){
  const hero=Arena.heroes[pick];
  for(const button of document.querySelectorAll('[data-hero]'))
    button.setAttribute('aria-pressed',String(+button.dataset.hero===pick));
  $('brief').style.setProperty('--accent',hero.color);
  $('brief').innerHTML='<div class="stats"><b>'+hero.role+'</b>　生命 '+hero.hp+'　拳力 '+(hero.file==='blaze'?'9–20':hero.file==='frost'?'8–18':hero.file==='crag'?'12–22':hero.punch)+
    '　移速 '+hero.speed+'　<span>'+hero.style+'</span></div>'+
    '<div class="tech">技能　'+hero.moves[0].name+' / '+hero.moves[1].name+
    (pick===2?'　　空中 · 飞星连坠　狂暴 · 镇岳回轮':'　　秘技　↓＋'+hero.moves[0].name+' · '+hero.moves[2].name)+'</div>'+
    '<strong>'+hero.moves[3].name+'</strong>　'+hero.ultimate;
  text($('cpu'),'对手 · '+(Arena.heroes[opponent]?.name??'随机')+'  ↻');
}
function selectFighter(){
  view=match=null;
  $('toggleAi').hidden=true;
  show('select','<header><h1>选择斗士</h1><span>三局两胜　/　每局 90 秒</span></header>'+
    '<div class="roster">'+Arena.heroes.map((hero,id)=>
      '<button class="pick" data-hero="'+id+'" style="--accent:'+hero.color+';--art:url('+hero.file+'.webp)">'+
      '<i></i><b>'+hero.name+'</b><small>'+hero.role+'</small></button>').join('')+'</div>'+
    '<div class="versus"><div id="brief"></div><div class="launch">'+
    '<button id="cpu" data-cpu></button><button class="primary" data-play>出　战</button></div></div>');
  selectionDetail();
}
let aiPaused=false;
function setAiPaused(paused){
  aiPaused=paused;
  ai=0;
  if(paused)Arena.stopBot(match);
  const button=$('toggleAi');
  button.setAttribute('aria-pressed',String(paused));
  text(button.querySelector('span'),paused?'恢复 AI':'暂停 AI');
}
if(!online)$('toggleAi').onclick=()=>{
  if(!match||!playable())return;
  setAiPaused(!aiPaused);
  if(!aiPaused)ai=Arena.bot(match,level);
};
function start(id,rival=opponent){
  if(rival<0)rival=(id+1+Math.floor(Math.random()*(Arena.heroes.length-1)))%Arena.heroes.length;
  motion.reset();
  matchNumber++;
  match=new Arena.Match(id,rival);
  lastHud=-1;seat=0;clock=0;finishAt=0;
  setAiPaused(false);
  $('toggleAi').hidden=false;
  ArenaArt.reset();show('','');view=match;
  last=performance.now();tone(260,680,.21);
}
function routeOptions(){
  return '<div class="routes">'+Object.entries(PeerLink.labels).map(([id,label])=>
    '<button data-route="'+id+'" aria-pressed="'+(peer.mode===id)+'">'+label+'</button>'
  ).join('')+'</div><p id="routeStatus"></p>'+
    '<p>智能推荐先试局域网，公网直连优先 IPv6。直连会向对手提供网络地址。中转优先 UDP，失败自动切回 WebSocket。</p>';
}
function routeStatus(){
  const el=$('routeStatus');
  if(el)text(el,'当前 · '+(peer.active||live.bound?(peer.active?PeerLink.labels[peer.active]:meter.udpPing!=null?'UDP 中转':'WebSocket 中转'):'兼容通道')+'　'+
    (live.bound?peer.status:meter.path)+'　·　对局继续计时');
}
function settings(){
  const hero=Arena.heroes[view?.fighters[seat]?.id??pick];
  const fighter=view?.fighters[seat];
  const [first,second,secret,ultimate]=fighter?Arena.movesFor(fighter):hero.moves;
  const frost=hero.file==='frost'&&(!online||fighter?.iceKit);
  const describe=move=>({1:'突进',2:'飞弹',3:'震波'}[move.kind])+(move.control>0?'眩晕':move.control<0?'击飞':'')+' · '+move.damage+' 伤害';
  const guide=legacy?'旧版房间 · 每局 60 秒<br>上推＋攻击出上段，下推＋攻击扫腿，跳跃＋攻击飞踢。<br>服务器更新后开放七名斗士、双技能和大招。':
    (fighter?.cragKit||(!fighter&&hero.file==='crag'))?
    '<b>玄岳 · 双锤四连</b>　横扫千军击退，潜龙升岳挑空，双星坠岳击倒。格挡计段，末段被挡不控人。<br>'+
    '<b>回星引</b>　8 伤害，拉近后晕 1 秒。接一次普攻再重砸，能赶上双倍伤害。<br>'+
    '<b>双星撼岳</b>　重砸 22，命中眩晕目标 44。空中改为飞星连坠，10＋14，双中可穿普通格挡击飞。<br>'+
    '<b>怒岳真身</b>　满怒变身 5 秒，普攻翻倍，回星引穿普通格挡并晕 1.5 秒，后退金钟免伤。<br>'+
    '<b>镇岳回轮</b>　狂暴时替代重砸，2 秒内最多 5 次接触，各 5 点，眩晕翻倍。拦截飞弹，首次反震 6 点。三种形态共用冷却。':
    frost?'<b>凌霜 · 四连击</b>　霜轮回旋 50% 击退，冰川升坠 25% 击倒，飞雪折返 25% 定身。被挡也计段。<br>'+
    '<b>回旋冰珠</b>　去程 18 伤害，回程仅施加 80% 减速印记，持续 1.5 秒。<br>'+
    '<b>↓＋回旋冰珠</b>　每次弹中 8 伤害，无印记，与回旋冰珠共用冷却。<br>'+
    '<b>霜环</b>　击退周围对手，造成 16 伤害。<br>'+
    '<b>寒魄冰雨</b>　普攻命中积攒怒气。满怒召唤 2 秒冰雨，每段 5 伤害，减速 80%。带印记时冻结 1.2 秒。':
    '<b>'+hero.name+'</b>　上推＋攻击击飞　下推＋攻击扫腿　跳跃＋攻击飞踢<br>'+
    '<b>'+first.name+'</b> '+describe(first)+'　<b>'+second.name+'</b> '+describe(second)+'<br>'+
    '<b>秘技 '+secret.name+'</b>　下推＋'+first.name+'　'+describe(secret)+'，与'+first.name+'共用冷却<br>'+
    '<b>大招 '+ultimate.name+'</b>　'+(hero.file==='frost'?'冰弹冻结 1.6 秒':hero.file==='crag'?'兼容模式 · 6 秒霸体，伤害减半':hero.ultimate)+'<br>'+
    (hero.file==='blaze'&&blazeEnabled()?
      ((!online||view?.strikes)?'<b>四连击</b>　连按或按住普攻，被挡也算一段。第四击为崩拳（70%）或重砸（30%），未被挡时击退或击倒。<br>':'')+
      '<b>烈焰升龙拳</b>　上推＋炎突，挑空敌人。<br>'+
      '<b>焰轮囚阵</b>　后退后迅速前推＋焰轮，困敌灼烧 1.5 秒。<br>'+
      '<b>焰狱坠日</b>　囚阵困敌时满怒按大招，消耗囚阵造成 80 伤害。<br>':'')+
    '普攻命中 +20 怒气，击飞或眩晕 −15。满怒后点击金色大招键。超时按剩余生命比例判胜。';
  const defense=oldGuard?'旧版房间 · 单独向后推摇杆原地格挡':
    '<b>后退格挡</b>　只向后推摇杆，承受约 15% 伤害。<br>连续 4 击被挡，进攻方疲劳 0.5 秒。停手超过 0.75 秒清零。';
  show('settings','<h1>对战设置</h1>'+(online?routeOptions():'')+'<p class="moves">'+guide+'<br>'+defense+'</p>'+
    (online?'':['轻松','标准','挑战'].map((l,i)=>'<button data-level="'+i+'" class="'+(level===i?'primary':'')+'">'+l+'</button>').join(''))+
    '<button data-sound>音效 '+(sound?'开':'关')+'</button><br><button data-layout>自定义按键</button>'+
    (!online&&match?'<button data-select>重选角色</button>':'')+
    '<button class="primary" data-back>返回</button>');
  if(online)routeStatus();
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
  if('hero'in d){pick=+d.hero;selectionDetail();tone(320,500,.06);}
  else if('cpu'in d){opponent=(opponent+2)%(Arena.heroes.length+1)-1;selectionDetail();}
  else if('play'in d)start(pick);
  else if('select'in d)selectFighter();
  else if('again'in d)start(match.fighters[0].id,match.fighters[1].id);
  else if('route'in d&&peer){
    peer.select(d.route);
    host({type:'gameRoute',route:peer.mode});
    for(const b of $('panel').querySelectorAll('[data-route]'))
      b.setAttribute('aria-pressed',String(b.dataset.route===peer.mode));
    routeStatus();
  }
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
  motion.reset();
  meter?.resume();
  visible=value;release();last=performance.now();
  cancelAnimationFrame(raf);
  if(value&&ready)raf=requestAnimationFrame(loop);
};
window.arenaProfiles=(players,preview)=>{
  names=players;lastHud=-1;
  $('message').textContent=preview;
  $('message').hidden=!preview;
};
window.setGameState=packet=>{
  if(!online)return;
  const next=ArenaNet.decode(packet);
  if(!Array.isArray(next?.fighters)||next.fighters.length!==2||![0,1].includes(next.seat))return;
  if(view&&(next.tick<view.tick||view.winnerSeat!==-2))return;
  if(!next.score||next.fighters.some(p=>!Arena.heroes[p.id])){
    if(menu!=='error')show('error','对战版本不一致，请更新游戏服务器和客户端');
    return;
  }
  // During a rolling upgrade the original two-character server can still
  // arbitrate its own rules. Never invent meter or skills on that connection.
  if(!view){
    legacy=next.fighters.every(p=>p.maxHp==null&&p.id<=1);
    oldGuard=next.fighters[0].pressure==null;
    document.body.classList.toggle('legacy',legacy);
  }
  const now=performance.now();
  if(!playback.receive(next,now,{
    route:peer.active??(meter.udpPing!=null?'udp':'ws'),
    rtt:peer.active?peer.rtt:playback.ping,
    jitter:peer.active?peer.jitter:meter.udpPing!=null?meter.udpJitter:meter.jitter
  }))return;
  if(view&&next.roundTick<view.roundTick)ArenaArt.reset();
  meter.receive(next,now);
  view=next;seat=next.seat;arrived=now;
  if(menu==='loading'&&ready)show('','');
  if(next.winnerSeat!==-2||next.closed){lastHud=-1;live.stop();}
};
function text(el,str){if(el.textContent!==str)el.textContent=str;}
let lastHud=-1,roundPaused=false;
function hud(t,display){
  const ended=view.winnerSeat!==-2;
  const pause=view.roundWinner!==-2;
  if(lastHud!==view.tick||view.replay){
    lastHud=view.tick;
    display.fighters.forEach((p,i)=>{
      const v=vitals[i===seat?0:1],hero=Arena.heroes[p.id];
      if(v.avatar.dataset.id!==String(p.id)){
        v.avatar.dataset.id=String(p.id);
        v.avatar.style.backgroundImage='url('+hero.file+'.webp)';
        v.avatar.style.backgroundColor=hero.color+'44';
      }
      text(v.label,(i===seat?'我 · ':'')+hero.name+(names[i]?'  '+names[i]:''));
      text(v.hp,String(p.hp));
      const percent=(100*p.hp/(legacy?100:p.maxHp)).toFixed(2)+'%';
      if(v.bar.style.width!==percent)v.bar.style.width=percent;
      if(!legacy){
        if(v.rage.style.width!==p.rage+'%')v.rage.style.width=p.rage+'%';
        v.rage.classList.toggle('full',p.rage===100);
        text(v.energy,String(p.rage));
      }
      const status=p.pose===Arena.crag.PULLED?'牵引':
        p.pose===Arena.crag.ORBIT?'回轮 '+((120-p.age)/60).toFixed(1)+'s':
        p.buff===Arena.crag.Rage&&p.pose===2?'金钟免伤 '+(p.buffLeft/60).toFixed(1)+'s':
        p.pose===Arena.frost.FROZEN?'冻结 '+((p.lock-p.age)/60).toFixed(1)+'s':
        p.pose===Arena.frost.ROOTED?'锁霜':p.pose===Arena.frost.ICE_LIFT?'浮空':
        p.mark?'回珠 −80% '+(Math.ceil(p.mark/6)/10).toFixed(1)+'s':p.chill?'冰雨 −80%':
        p.fatigue?'疲劳 '+(Math.ceil(p.fatigue*10/Arena.rate)/10).toFixed(1)+'s':
        p.pose===2?(oldGuard?'格挡':'后退格挡'):p.pressure?'被挡 '+p.pressure+'/'+Arena.pressureLimit:
        p.pose===TRAPPED?'焰囚 '+(Math.ceil((p.lock-p.age)/6)/10).toFixed(1)+'s':
        p.pose===REELING?'击退':p.pose===KNOCKED?'倒地':
        p.pose===SEALED?'坠日':p.pose===14||p.pose===LIFTED?'击飞':p.pose===15?'眩晕 '+((p.lock-p.age)/60).toFixed(1)+'s':
        p.buffLeft?['','','','','霸体','疾速','增伤','回复','','狂暴'][p.buff]+' '+Math.ceil(p.buffLeft/60)+'s':
        p.resist?'抗控':'';
      text(v.status,ended||pause?'':status);
      v.status.classList.toggle('warning',!!p.fatigue||p.pressure===Arena.pressureLimit-1);
      v.status.classList.toggle('defending',p.pose===2);
      v.wins.forEach((pip,n)=>pip.classList.toggle('won',n<view.score[i]));
    });
    const seconds=legacy?60:90;
    const elapsed=Math.max(0,view.roundTick-Arena.countdown);
    text($('clock'),String(Math.max(0,seconds-Math.floor(elapsed/Arena.rate))).padStart(2,'0'));
    text($('round'),'第 '+view.round+' 局');
    const p=display.fighters[seat],hero=Arena.heroes[p.id],low=!legacy&&!!(held&128);
    if($('power').dataset.hero!==String(p.id)){
      $('power').dataset.hero=String(p.id);
      $('power').style.setProperty('--heroColor',hero.color);
    }
    $('controls').classList.toggle('hammers',!!p.cragKit);
    $('power').classList.toggle('ice',p.id===1);
    $('power').classList.toggle('hiddenMove',low&&!p.cragKit);
    function cooldown(id,label,remaining,move){
      $(id).classList.toggle('cool',remaining>0);
      text($(label),remaining?(Math.ceil(remaining/6)/10).toFixed(1):move.name);
    }
    const blaze=!p.id&&blazeEnabled();
    const dragon=blaze&&!low&&(held&64);
    const eclipse=!p.id&&display.fighters[1-seat].pose===TRAPPED;
    text($('ultimateLabel'),eclipse?'坠日':p.cragKit?'狂暴':'大招');
    $('ultimate').classList.toggle('eclipse',eclipse);
    cooldown('power','skill',p.cool,dragon?{name:'升龙'}:p.iceKit?{name:low?'弹珠':'回珠'}:Arena.movesFor(p)[low?2:0]);
    cooldown('alt','skill2',p.altCool,p.cragKit?
      {name:p.buff===Arena.crag.Rage?'回轮':p.y?'连坠':'撼岳'}:Arena.movesFor(p)[1]);
    ArenaPad.update(display,seat);
  }
  if(pause!==roundPaused){
    roundPaused=pause;
    if(!online)$('toggleAi').hidden=pause;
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
      if(!online)host({
        type:'matchEnded',matchNumber,mode:'solo',level,
        winnerSeat:view.winnerSeat,score:view.score,tick:view.tick,
        fighters:view.fighters.map(p=>p.id)
      });
      if(menu==='layout')ArenaPad.close(false);
      show('','');finishAt=t+1050;tone(350,view.winnerSeat===seat?970:140,.55);
    }
    prompt=t<finishAt?(view.closed?'离场':view.roundTick>=(legacy?Arena.countdown+60*Arena.rate:Arena.endTick)?'时间到':'K.O.'):'';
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
      if(!aiPaused&&match.roundTick%[25,15,8][level]===0)ai=Arena.bot(match,level);
      match.input(0,held);match.input(1,ai);match.step();
      if(match.roundTick===0)ArenaArt.reset();
    }
  }
  if(online&&held&&t-lastSent>=120&&playable())send(held);
  if(view){
    const state=online?playback.sample(performance.now()):view;
    // Legacy previews already interpolate and do not expose a running tick.
    const animate=online?state.replay:!menu;
    const display=ArenaNet.camera(animate?motion.sample(state,t,playback):state,seat);
    ArenaArt.draw(display,seat,t,dt);
    hud(t,display);
    if(online){
      const hidden=!!menu||view.winnerSeat!==-2;
      if(diagnostics.hidden!==hidden)diagnostics.hidden=hidden;
      const stats=meter.sample(t,t-arrived,playback,peer);
      if(stats){
        if(menu==='settings')routeStatus();
        diagnostics.style.setProperty('--signal',stats.color);
        text(diagnostics.querySelector('span'),stats.label);
        pages.forEach((box,page)=>{
          const fields=stats.pages[page];
          while(box.children.length>fields.length)box.lastChild.remove();
          fields.forEach((label,i)=>text(box.children[i]??box.appendChild(document.createElement('b')),label));
        });
      }
    }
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
  if(online&&!view?.closed&&(!view||view.winnerSeat===-2))live.start();
  if(visible)raf=requestAnimationFrame(loop);
}).catch(()=>show('error','角色资源加载失败，请重新进入游戏'));
