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
  avatar:el.querySelector('i'),label:el.querySelector('b'),
  bar:el.querySelector('em'),rage:el.querySelector('s'),energy:el.querySelector('output'),
  cells:el.querySelector('.cells'),status:el.querySelector('.status'),wins:el.querySelectorAll('u')
}));
let legacy=false,oldGuard=false;
let sound=params.get('sound')!=='off',level=Number(params.get('level')??1);
let matchNumber=0,match,view,seat=0,held=0,clock=0,ai=0,last=0,arrived=0,lastSent=0;
let visible=true,menu='',finishAt=0,names=[],ready=false,raf;
const audio=arenaAudio();
audio.enable(sound);
window.addEventListener('pagehide',audio.stop);
document.addEventListener('visibilitychange',()=>audio.show(visible&&!document.hidden));
function resetPresentation(){
  ArenaArt.reset();audio.reset();
}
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
// Let pad events reach the simulation before unlocking the WebView mixer.
window.addEventListener('pointerdown',audio.unlock);
window.addEventListener('touchend',audio.unlock);
window.addEventListener('keydown',audio.unlock);
function show(kind,html){
  release();menu=kind;
  $('overlay').className=kind;
  $('overlay').hidden=!kind;
  $('panel').innerHTML=html;
  $('panel').scrollTop=0;
}
let pick=0,opponent=-1;
const portraitKey=id=>Arena.heroes[id].file.replace(/^pick_/,'');
function chooseStage(number){
  const index=Number.isInteger(number)&&number>=0&&number<5?number:0;
  // The stage is local scenery only. Don't touch the simulation's RNG.
  document.querySelector('main').style.backgroundImage=
    index?'url(stage-'+index+'.webp),url(stage.webp)':'url(stage.webp)';
}
if(online)chooseStage(Number(params.get('stage')));
function roster(side){
  return '<div class="deck '+side+'" role="group" aria-label="'+(side==='me'?'我方英雄':'人机英雄')+'">'+
    Arena.roster.map(id=>{
      const name=Arena.heroes[id].name;
      return '<button data-'+(side==='me'?'hero':'cpu')+'="'+id+'" aria-label="'+(side==='me'?'选择':'对手')+name+'">'+
        '<img alt="" src="face_'+portraitKey(id)+'.webp"><span>'+name+'</span></button>';
    }).join('')+'</div>';
}
function selectionDetail(){
  for(const [side,id] of [['me',pick],['bot',opponent]]){
    const box=$(side+'Preview');
    if(box.dataset.id===String(id))continue;
    box.dataset.id=String(id);
    const hero=Arena.heroes[id];
    box.innerHTML=hero?
      '<img class="splash" alt="" src="pick_'+portraitKey(id)+'.webp">'+
      '<div class="identity"><div><b>'+hero.name+'</b><em>'+hero.role+'</em></div>'+
      '<small>生命 '+hero.hp+'　移速 '+hero.speed+'</small></div>'+
      '<div class="moveNames">'+hero.moves[0].name+'　·　'+hero.moves[1].name+
      '<strong>'+hero.moves[3].name+'</strong></div>':
      '<div class="mystery"><b>?</b></div><div class="identity"><b>随机对手</b><small>也可在下方指定英雄</small></div>';
  }
  for(const button of $('panel').querySelectorAll('[data-hero],[data-cpu]')){
    const d=button.dataset;
    button.setAttribute('aria-pressed',String('hero'in d?+d.hero===pick:+d.cpu===opponent));
  }
}
function selectFighter(){
  view=match=null;
  $('toggleAi').hidden=true;
  show('select','<div class="showdown">'+
    '<div class="duelist me" id="mePreview"></div><div class="duelist bot" id="botPreview"></div>'+
    '<div class="flare" aria-hidden="true">'+Array.from({length:18},(_,i)=>
      '<i style="left:'+(i*53%100)+'%;animation-delay:-'+(i*.73)+'s;animation-duration:'+(2+i%5*.52)+'s"></i>').join('')+'</div>'+
    '<div class="banner"><b>我方</b><b>人机</b></div>'+
    '<div class="duelMark"><h1>选择英雄</h1><img alt="PK" src="pk.webp"></div></div>'+
    '<div class="decks">'+roster('me')+'<div class="decision">'+
    '<button class="primary" data-play>出 战</button>'+
    '<button data-cpu="-1">随机对手</button></div>'+roster('bot')+'</div>'+
    '<div class="draftFoot"><span>我方选人</span><b>'+['轻松','标准','挑战'][level]+'　·　三局两胜　·　每局 90 秒</b><span>指定对手</span></div>');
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
  if(!Arena.roster.includes(id))return;
  rival=Arena.rivalFor(id,rival);
  chooseStage(Math.floor(Math.random()*5));
  motion.reset();
  matchNumber++;
  match=new Arena.Match(id,rival);
  lastHud=-1;seat=0;clock=0;finishAt=0;
  setAiPaused(false);
  $('toggleAi').hidden=false;
  resetPresentation();show('','');view=match;
  last=performance.now();audio.ui('ready');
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
  const guide=legacy?'旧版房间 · 每局 60 秒<br>上推＋攻击出上段，下推＋攻击扫腿，跳跃＋攻击飞踢。<br>服务器更新后开放更多斗士、双技能和大招。':
    hero.file==='pick_qian'?
    '<b>千机 · 牵丝</b>　普攻从傀儡出手。第四击默认下砸，前＋攻击双掌击退，↑挑飞，↓绕后扫倒。<br>'+
    '<b>出傀</b>　沿地突进并驻留约 4 秒。普攻改从驻点发动，注意保护本体。<br>'+
    '<b>罗网</b>　近身或傀儡附近缚敌 0.9 秒。夹在两者之间时，伤害由 15 提高到 21。放偶后↓＋罗网交换人偶位置，共用 7 秒冷却。<br>'+
    '<b>绝技 · 万象戏台</b>　首击命中可控目标后，实体傀儡与两道幻影合击。第四击命中可立即接绝技。格挡可阻止开台。':
    hero.file==='pick_ling'?
    '<b>'+hero.name+' · 腿法</b>　第二击选路。连按攻击以回旋踢击退，↑＋攻击挑飞可接空中连踢，↓＋攻击扫腿击倒。<br>'+
    '<b>铃韵</b>　腿击命中叠一层。3 秒未命中后每秒衰减一层。四层强化下一次技能或绝技。<br>'+
    '<b>双铃牵月</b>　冷却 7 秒。甩辫拉近，束缚 1.2 秒，仍可格挡反击。↓＋牵月改为绊倒。满铃破普通格挡。<br>'+
    '<b>惊鸿连环腿</b>　冷却 5.5 秒。地面突进五踢，空中斜落重踏。对束缚目标和满铃时各加两踢。<br>'+
    '<b>绝技 · 万铃葬花</b>　首击抓住可控目标，腾空八踢后下砸，满铃追加落梅爆破。第四击命中可立即接绝技。':
    hero.file==='shen'?
    '<b>沈行舟 · 四式</b>　第二剑选路。直接普攻长刺退敌，↑＋攻击挑空后可接踏风。微醺后＋攻击，第三剑命中穿身，第四剑回斩。<br>'+
    '<b>踏风</b>　清醒时使出醉影留痕，命中穿身，0.45 秒内再按回斩。饮酒后改为沧浪四剑，每剑 7 点伤害，四剑全部命中且未被格挡时，末剑追加 12 点。共用 4 秒冷却。<br>'+
    '<b>举杯邀月</b>　饮酒需 0.55 秒。首饮微醺 8 秒，间隔 2.5 秒可续饮。第二口进入酣醉后，饮酒冷却 15 秒。酣醉持续 5 秒，随后微醺 4 秒。<br>'+
    '<b>醉卧流云</b>　酣醉时↓＋饮酒仰身 0.35 秒，避开上中段近击后反撩。独立冷却 2.5 秒。<br>'+
    '<b>一剑横江</b>　月白剑气保留酒意。满怒后喝到酣醉，在地面按住↓再点大招（键盘 S＋U）使出醉斩明月。首刺可挡，命中可控目标才断月。':
    (fighter?.monkKit||(!fighter&&hero.file==='monk'))?
    '<b>无忧 · 化劲</b>　受击前 0.25 秒内按下后退可化解一次直接攻击，冷却 1.2 秒。成功积一层禅意，0.5 秒内再按攻击可使出因果报应。脱战 8 秒后逐层消散。<br>'+
    '<b>四掌连击</b>　前三掌 10 / 11 / 13。第四掌轻按双掌震退，后＋攻击换位摔倒。单独长按第四掌，蓄力 0.3 秒击退，0.6 秒击飞或破普通格挡。<br>'+
    '<b>四两拨千斤</b>　化解一次进攻击退对手或反弹飞行物。满禅意延长到 1.2 秒，反击眩晕。后＋化劲换位摔倒，空中＋化劲俯冲震地，共用 5 秒冷却。<br>'+
    '<b>佛珠镇邪</b>　命中定身 1.2 秒，收回追加伤害。满禅意定身 1.6 秒并引爆，冷却 5.5 秒。定身可出招和格挡。<br>'+
    '<b>万佛朝宗</b>　金身 6 秒，减伤 45%，免普攻硬直，普攻提升 30%，禅意常满，化劲窗口 0.4 秒。↓＋大招提前结束金身，0.6 秒后如来神掌落地击倒。':
    (fighter?.voltKit||(!fighter&&hero.file==='volt'))?
    '<b>紫电 · 雷狱拳套</b>　近战普攻命中蓄一格雷能，最多三格。脱战 5 秒后逐格消散。格挡计段但不蓄电，末击被挡不控制。<br>'+
    '<b>四段普攻</b>　前三拳 9 / 10 / 12。第四拳直击 23 并硬直 0.6 秒，↑＋攻击挑空 16，后＋攻击滑退放雷拳 18。<br>'+
    '<b>雷闪步</b>　突进 18，眩晕 0.4 秒。满电加长突进并追击 10。<b>后＋雷闪 · 霹雳回身</b>　普通后撤挡飞行物 0.5 秒，成功充两格。满电消耗三格，前方留下 1.5 秒雷阵，持续反弹敌方飞行物，可穿行、可出招。共用 3.5 秒冷却。<br>'+
    '<b>轰雷拳</b>　拳影 17，满电 29 并击退。<b>↓＋轰雷 · 引雷桩</b>　成桩命中眩晕 0.5 秒，雷场持续 4 秒，范围内减速 60%，每半秒 3 伤害，雷闪经过时引爆 12 并晕 0.5 秒。共用 4 秒冷却。<br>'+
    '<b>超载雷暴</b>　6 秒满电，移速提高 25%，普攻加速约 15% 并附带拳影，同一拳近战和拳影只伤害一次。<b>↓＋大招 · 天罚落雷</b>　提前结束超载，预警 0.4 秒后击飞，伤害 35 加每剩余秒 3 点，落雷命中空中目标伤害翻倍。':
    hero.file==='mengli'?
    '<b>梦璃 · 琴音印记</b>　每次点按弹奏一次，间隔 0.45 秒，四段伤害 6 / 6 / 7 / 11。命中叠印，2 秒未续消散。四印额外 10 伤害，眩晕 0.5 秒。普通格挡不叠印。<br>'+
    '<b>弦音护心</b>　减伤 30% 持续 1 秒，震退近敌并造成 12 伤害。<b>后＋护心 · 余音遁影</b>　后撤，残影半秒后爆发。两式命中均叠印，共用 4 秒冷却。<br>'+
    '<b>春江花月</b>　音阵持续 2 秒，留在阵内最多回复 24 生命，敌人回复一半。<b>↓＋花月 · 离魂曲</b>　改为每半秒 5 伤害并叠印，共用 8 秒冷却。<br>'+
    '<b>九霄凤鸣</b>　悬空霸体 4 秒，减伤 70%。长按攻击连奏，四印额外 16 伤害并眩晕 1 秒。普通格挡仍叠印，格挡引爆时额外伤害降至 10。大招不触发疲劳。<br>'+
    '<b>大招中 ↓＋长按攻击 · 凤凰绝响</b>　蓄力 0.8 秒，消耗印记击飞，伤害 24＋每印 5 点。提前或自然落地均震退近敌，造成 12 伤害。':
    (fighter?.jadeKit||(!fighter&&hero.file==='jade'))?
    '<b>'+hero.name+' · 双燕峨眉刺</b>　连按或按住普攻，四段伤害 7 / 8 / 9 / 16。起手方向决定连招。<br>'+
    '<b>疾雨连星</b>　原地快攻，末击短暂硬直。<b>前＋普攻 · 回燕穿林</b>　第二击命中穿身，贴墙也能换位，回身击退。<br>'+
    '<b>上＋普攻 · 扶摇逐燕</b>　第二击挑空，跃起追击，落地击倒。穿身和挑空被格挡时无效。<br>'+
    '<b>穿风步</b>　冷却 2.8 秒。突进 18 伤害，命中后再点一次穿至背后。穿风步在墙角空间不足时停在正面。<br>'+
    '<b>双燕回</b>　冷却 3.8 秒。两燕各 10 伤害，回程命中定身 0.5 秒，仍可攻击、放技能和格挡。<b>↓＋双燕回 · 回旋岚</b>　16 伤害，挑空后可接普攻追击，共用冷却。<br>'+
    '<b>风行无影</b>　7 秒内前进加速 40%，攻速提高 35%，四连末击命中后残影追击 8 伤害。':
    (fighter?.cragKit||(!fighter&&hero.file==='crag'))?
    '<b>玄岳 · 双锤四连</b>　横扫千军击退，潜龙升岳挑空，双星坠岳击倒。格挡计段，末段被挡不控人。<br>'+
    '<b>回星引</b>　8 伤害，拉近后晕 1 秒。接一次普攻再重砸，能赶上双倍伤害。<br>'+
    '<b>双星撼岳</b>　重砸 22，命中眩晕目标 44。空中改为飞星连坠，10＋14，双中可穿普通格挡击飞。<br>'+
    '<b>怒岳真身</b>　满怒变身 5 秒，普攻伤害提升约 75%，回星引穿普通格挡并晕 1.5 秒，后退金钟免伤。<br>'+
    '<b>镇岳回轮</b>　狂暴时替代重砸，2 秒内最多 5 次接触，各 5 点，眩晕翻倍。拦截飞弹，首次反震 6 点。三种形态共用冷却。':
    frost?'<b>凌霜 · 四连击</b>　霜轮回旋 50% 击退，冰川升坠 25% 击倒，飞雪折返 25% 定身。被挡也计段。<br>'+
    '<b>回旋冰珠</b>　去程 20 伤害，回程仅施加 80% 减速印记，持续 1.5 秒。<br>'+
    '<b>↓＋回旋冰珠</b>　每次弹中 9 伤害，无印记，与回旋冰珠共用冷却。<br>'+
    '<b>霜环</b>　击退周围对手，造成 19 伤害。<br>'+
    '<b>寒魄冰雨</b>　普攻命中积攒怒气。满怒召唤 2 秒冰雨，每段 5 伤害，减速 80%。带印记时冻结 1.2 秒。':
    '<b>'+hero.name+'</b>　上推＋攻击击飞　下推＋攻击扫腿　跳跃＋攻击飞踢<br>'+
    '<b>'+first.name+'</b> '+describe(first)+'　<b>'+second.name+'</b> '+describe(second)+'<br>'+
    '<b>秘技 '+secret.name+'</b>　下推＋'+first.name+'　'+describe(secret)+'，与'+first.name+'共用冷却<br>'+
    '<b>大招 '+ultimate.name+'</b>　'+(hero.file==='monk'?'兼容模式 · 回复生命':hero.file==='volt'?'兼容模式 · 6.5 秒伤害提高一半':hero.file==='frost'?'冰弹冻结 1.6 秒':hero.file==='jade'?'兼容模式 · 7 秒加速与快速连拳':hero.file==='crag'?'兼容模式 · 6 秒霸体，伤害减半':hero.ultimate)+'<br>'+
    (hero.file==='blaze'&&blazeEnabled()?
      ((!online||view?.strikes)?'<b>四连击</b>　四段伤害 10 / 11 / 13 / 24，被挡也算一段。第四击为崩拳（70%）或重砸（30%），未被挡时击退或击倒。<br>':'')+
      '<b>烈焰升龙拳</b>　上推＋炎突，挑空敌人并造成 30 伤害。<br>'+
      '<b>焰轮囚阵</b>　后退后迅速前推＋焰轮，困敌灼烧 1.5 秒。<br>'+
      '<b>焰狱坠日</b>　囚阵困敌时满怒按大招，消耗囚阵造成 80 伤害。<br>':'')+
    '普攻命中 +20 怒气，击飞或眩晕 −15。满怒后点击金色大招键。超时按剩余生命比例判胜。';
  const defense=hero.file==='mengli'?
    '<b>后退格挡</b>　普攻命中积攒 20 怒气，连续 4 次普通音波被挡会疲劳 0.5 秒。':
    oldGuard?'旧版房间 · 单独向后推摇杆原地格挡':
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
  if('hero'in d){pick=+d.hero;selectionDetail();audio.ui('select');}
  else if('cpu'in d){opponent=+d.cpu;selectionDetail();audio.ui('select');}
  else if('play'in d)start(pick);
  else if('select'in d)selectFighter();
  else if('again'in d)start(pick);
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
    if('sound'in d){sound=!sound;audio.enable(sound);if(sound)audio.unlock();}
    if('level'in d)level=+d.level;
    host({type:'preferences',level,sound});audio.ui('select');settings();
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
  visible=value;audio.show(visible&&!document.hidden);release();last=performance.now();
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
  if(view&&next.roundTick<view.roundTick)resetPresentation();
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
        v.avatar.style.backgroundImage='url(face_'+portraitKey(p.id)+'.webp)';
        v.avatar.style.backgroundColor=hero.color+'44';
      }
      text(v.label,(i===seat?'我 · ':'')+hero.name+(names[i]?'  '+names[i]:''));
      const percent=(100*p.hp/(legacy?100:p.maxHp)).toFixed(2)+'%';
      if(v.bar.style.width!==percent)v.bar.style.width=percent;
      if(!legacy){
        if(v.rage.style.width!==p.rage+'%')v.rage.style.width=p.rage+'%';
        v.rage.classList.toggle('full',p.rage===100);
        text(v.energy,String(p.rage));
      }
      const meter=!!(p.voltKit||p.monkKit||p.id===9),count=p.id===9?p.bells:p.monkKit?p.zen:p.cells;
      v.cells.classList.toggle('rings',p.id===9);
      v.label.classList.toggle('voltName',meter);
      if(v.cells.hidden===meter)v.cells.hidden=!meter;
      v.cells.classList.toggle('zen',!!p.monkKit);
      if(meter&&v.cells.dataset.count!==String(count))v.cells.dataset.count=String(count);
      const moon=p.pose===Arena.shen.Moon;
      const wineHint=i===seat&&p.wine===2?(p.rage<100?' · 需满怒':p.canUlt?' · ↓＋大招断月':''):'';
      const target=display.fighters[1-i];
      const grab=i===seat&&(p.id===9||p.id===10)&&p.rage===100;
      const status=grab&&Arena.captureLink(p,target)?'可接绝技':
        grab&&!p.canUlt&&Arena.captureProtected(target)&&p.pose<=2?'对手免控':
        p.pose===Arena.qian.SilkNet?'丝缚 '+((54-p.age)/60).toFixed(1)+'s':
        p.pose===Arena.qian.Ensnared?'万象戏台':p.thread?'驻傀 '+(p.thread/60).toFixed(1)+'s'+(p.altCool||p.thread<=8||p.gust||p.tether?'':' · ↓易位'):p.pose===Arena.ling.Suspended?'万铃葬花':p.tether>72?'牵引':p.tether?'缠足 '+(p.tether/60).toFixed(1)+'s':p.bells===4?'铃韵 · 强化':moon&&p.connected?(display.fighters[1-i].blocked?'首刺被格挡':'目标免控'):
        moon&&p.age>16?'首刺未命中':p.recut?'醉影 · 再按回斩':p.wine?(p.wine===2?'酣醉 ':'微醺 ')+(p.wineLeft/60).toFixed(1)+'s'+wineHint:p.pose===15?'眩晕 '+((p.lock-p.age)/60).toFixed(1)+'s':
        p.karma?'因果 · 按攻击':p.pose===Arena.monk.GATHER?(p.age>=18?'重掌 · 蓄力':'蓄劲') :
        p.buff===Arena.monk.Golden?'金身 '+(p.buffLeft/60).toFixed(1)+'s':
        p.perfect?'化劲':p.cage?'佛珠镇邪':p.zen===3?'禅意圆满':
        p.shock?'雷桩 −60%':p.pose===Arena.volt.COUNTER&&!p.barrier?'回身 · 挡飞行物':
        p.buff===Arena.volt.Overload?'超载 '+(p.buffLeft/60).toFixed(1)+'s':
        p.id===7&&p.pose===13?(p.charge?'绝响 '+Math.floor(100*p.charge/48)+'%':'凤鸣 '+((240-p.age)/60).toFixed(1)+'s'):
        p.pose===Arena.crag.PULLED?'牵引':
        p.pose===Arena.crag.ORBIT?'回轮 '+((120-p.age)/60).toFixed(1)+'s':
        p.buff===Arena.crag.Rage&&p.pose===2?'金钟免伤 '+(p.buffLeft/60).toFixed(1)+'s':
        p.pose===Arena.frost.FROZEN?'冻结 '+((p.lock-p.age)/60).toFixed(1)+'s':
        p.pose===Arena.frost.ROOTED?'锁霜':p.pose===Arena.frost.ICE_LIFT?'浮空':
        p.mark?'回珠 −80% '+(Math.ceil(p.mark/6)/10).toFixed(1)+'s':p.chill?'冰雨 −80%':
        p.gust?(display.fighters[1-i].monkKit?'佛珠定身 ':'风燕定身 ')+(Math.ceil(p.gust/6)/10).toFixed(1)+'s':
        p.fatigue?'疲劳 '+(Math.ceil(p.fatigue*10/Arena.rate)/10).toFixed(1)+'s':
        p.pose===2?(oldGuard?'格挡':'后退格挡'):p.pressure?'被挡 '+p.pressure+'/'+Arena.pressureLimit:
        p.pose===TRAPPED?'焰囚 '+(Math.ceil((p.lock-p.age)/6)/10).toFixed(1)+'s':
        p.pose===REELING?'击退':p.pose===KNOCKED?'倒地':
        p.pose===SEALED?'坠日':p.pose===14||p.pose===LIFTED?'击飞':
        p.buffLeft?['','','','','霸体','疾速','增伤','回复','','狂暴'][p.buff]+' '+Math.ceil(p.buffLeft/60)+'s':
        p.barrier?'雷阵 '+(Math.ceil(p.barrier/6)/10).toFixed(1)+'s':p.voltKit&&p.cells===3?'满电':p.ward?'护心 '+(p.ward/60).toFixed(1)+'s':p.resist?'抗控':'';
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
    const bard=p.id===7,singing=bard&&p.pose===13,retreat=(held&3)===(p.dir>0?1:2);
    const monk=!!p.monkKit,golden=p.buff===Arena.monk.Golden;
    const volt=!!p.voltKit,over=volt&&p.buff===Arena.volt.Overload;
    const back=(held&3)===(p.x>display.fighters[1-seat].x?2:1);
    const finish=volt&&p.chain===3&&p.linkUntil>=display.tick;
    const shen=p.id===8,ling=p.id===9,qian=p.id===10;
    $('controls').classList.toggle('qian',qian);
    const canSwap=qian&&p.thread>8&&!p.gust&&!p.tether;
    $('controls').classList.toggle('deployed',canSwap&&low);
    $('controls').classList.toggle('ling',ling);
    $('controls').classList.toggle('resonance',ling&&p.bells===4);
    $('controls').classList.toggle('shen',shen);
    $('controls').classList.toggle('drunk',!!p.wine);
    $('controls').classList.toggle('monk',monk);
    $('punch').classList.toggle('gathering',!!p.karma||p.pose===Arena.monk.GATHER);
    $('controls').classList.toggle('volt',volt);
    $('controls').classList.toggle('charged',volt&&p.cells===3);
    $('controls').classList.toggle('mengli',bard);
    $('punch').classList.toggle('singing',singing);
    text($('attackLabel'),qian?'控偶':ling?'腿击':shen?'剑击':monk?(p.karma?'因果':p.chain===3?(back?'归元':'伏魔'):p.pose===Arena.monk.GATHER?'蓄力':'掌击'):finish?(held&64?'雷勾':back?'退雷':'崩雷'):singing?(low?'绝响':'连奏'):bard?'弹奏':'攻击');
    $('controls').classList.toggle('jade',!!p.jadeKit);
    $('controls').classList.toggle('hammers',!!p.cragKit);
    $('power').classList.toggle('ice',p.id===1);
    $('power').classList.toggle('hiddenMove',monk?back||!!p.y:volt?back:low&&!p.cragKit&&!p.jadeKit&&!bard&&!qian);
    $('power').classList.toggle('recast',p.slip>0&&!p.gust);
    $('alt').classList.toggle('hiddenMove',low&&(!!p.jadeKit||bard||volt));
    function cooldown(id,label,remaining,move){
      $(id).classList.toggle('cool',remaining>0);
      text($(label),remaining?(Math.ceil(remaining/6)/10).toFixed(1):move.name);
    }
    const blaze=!p.id&&blazeEnabled();
    const dragon=blaze&&!low&&(held&64);
    const eclipse=!p.id&&display.fighters[1-seat].pose===TRAPPED;
    text($('ultimateLabel'),qian?'戏台':ling?'葬花':shen?(p.wine===2&&low?'断月':'横江'):monk?(golden?'↓神掌':'金身'):volt?(over?'↓天罚':'超载'):eclipse?'坠日':bard?'凤鸣':p.cragKit?'狂暴':'大招');
    $('ultimate').classList.toggle('eclipse',eclipse||Arena.captureLink(p,display.fighters[1-seat])||(over||golden||shen&&p.wine===2)&&low);
    cooldown('power','skill',p.slip>0&&!p.gust?0:p.cool,qian?{name:'出傀'}:ling?{name:low?'绊月':'牵月'}:monk?{name:p.y?'伏虎':back?'斗转':'化劲'}:volt?{name:back?(p.cells===3?'雷阵':'回身'):'雷闪'}:bard?{name:retreat?'遁影':'护心'}:p.jadeKit?{name:p.slip>0&&!p.gust?'穿身':'穿风'}:dragon?{name:'升龙'}:p.iceKit?{name:low?'弹珠':'回珠'}:Arena.movesFor(p)[low?2:0]);
    cooldown('alt','skill2',p.altCool,qian?{name:low&&canSwap?'易位':'罗网'}:ling?{name:p.y?'俯踢':'连踢'}:monk?{name:'佛珠'}:volt?{name:low?'雷桩':'轰雷'}:bard?{name:low?'离魂':'花月'}:p.jadeKit?{name:low?'回旋':'双燕'}:p.cragKit?
      {name:p.buff===Arena.crag.Rage?'回轮':p.y?'连坠':'撼岳'}:Arena.movesFor(p)[1]);
    if(shen){
      cooldown('power','skill',p.recut?0:p.cool,{name:p.recut?'回斩':p.wine?'四剑':'醉影'});
      cooldown('alt','skill2',p.wine===2?p.secretCool:p.altCool,{name:p.wine===2?(low?'流云':'↓流云'):'饮酒'});
    }
    ArenaPad.update(display,seat);
  }
  if(pause!==roundPaused){
    roundPaused=pause;
    if(!online)$('toggleAi').hidden=pause;
    release();ai=0;
    if(pause&&!ended)audio.ui(view.roundWinner===seat?'win':'lose');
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
      show('','');finishAt=t+1050;audio.ui(view.winnerSeat===seat?'win':'lose');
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
      if(match.roundTick===0)resetPresentation();
    }
  }
  if(online&&held&&t-lastSent>=120&&playable())send(held);
  if(view){
    const state=online?playback.sample(performance.now()):view;
    // Legacy previews already interpolate and do not expose a running tick.
    const animate=online?state.replay:!menu;
    const display=ArenaNet.camera(animate?motion.sample(state,t,playback):state,seat);
    audio.frame(display);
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
},error=>{
  console.error('Arena image load failed',error);
  show('error','角色资源加载失败，请检查游戏安装包');
}).catch(error=>{
  console.error('Arena initialization failed',error);
  show('error','擂台初始化失败');
});
