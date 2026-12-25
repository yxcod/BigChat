'use strict';
const $=id=>document.getElementById(id);
const {tile,name:tileName}=Tiles;
const params=new URLSearchParams(location.search);
const online=params.get('mode')==='online';
const host=message=>window.GameHost?.postMessage(JSON.stringify(message));
const seats=[0,1,2,3], winds='东南西北', bots=[null,'小栗','云鹤','阿虎'];
const words={chi:'吃',peng:'碰',gang:'杠',add:'补杠',hidden:'暗杠',hu:'胡',pass:'过',discard:'出牌'};
const tags={self:'自摸',win:'点和',rob:'抢杠胡',seven:'七对',pure:'清一色',triples:'碰碰胡',bloom:'杠上开花'};
let level=Number(params.get('level')??1),sound=params.get('sound')!=='off', hints=params.get('hints')!=='off';
let table,state,hand=[],selected=-1,visible=true,timer,audio,opened='',startTime=0,busy=false,release;
const players=[];
const human=i=>online || i===0;
function hero(i){
  const attrs=human(i)?`class="portrait human" data-photo="${i}"`:`class="portrait p${i}"`;
  return `<div ${attrs}><em>${winds[i]}</em></div>`;
}
const label=i=>human(i)?'<span class="player-name" data-name="'+i+'"></span>':bots[i];
// Profiles arrive separately from moves. Patch text and photos in place so
// late responses never restart the timer, clear a selection or close a panel.
function fillPlayers(root){
  for(const el of root.querySelectorAll('[data-name]')){
    const i=Number(el.dataset.name);
    el.textContent=players[i]?.name || (i===state?.seat?'我':winds[i]+'家');
  }
  for(const el of root.querySelectorAll('[data-photo]')){
    const i=Number(el.dataset.photo), player=players[i];
    el.dataset.initial=player?.initial || winds[i];
    el.style.backgroundImage=player?.photo?'url("'+player.photo+'")':'';
    el.classList.toggle('has-photo',!!player?.photo);
  }
}
window.setMahjongPlayer=(i,profile)=>{
  if(!seats.includes(i) || !human(i) || typeof profile?.name!=='string')return;
  players[i]={
    name:profile.name.trim(),initial:profile.initial,
    photo:/^data:image\/png;base64,[A-Za-z0-9+/]+=*$/.test(profile.photo)?profile.photo:''
  };
  fillPlayers(document);
};
const bySeat=d=>(state.seat+d)%4;
const finished=()=>state.closed || state.winner!==-1;
const canDiscard=()=>!finished() && state.turn===state.seat && state.source<0;
const sort=arr=>arr.slice().sort((a,b)=>a-b);
const tiles=arr=>arr.map(t=>tile(t)).join('');
const landscape=matchMedia('(orientation: landscape)');
function fit(){
  const box=$('felt'), stage=$('stage');
  // Preserve tile proportions and spread the seats across the felt.
  const wide=landscape.matches;
  const width=box.clientWidth-6, height=box.clientHeight-6;
  const scale=Math.max(.1,Math.min(width/(wide?700:378),height/(wide?314:410)));
  stage.style.width=wide?Math.min(1050,width/scale)+'px':'';
  stage.style.transform='translate(-50%,-50%) scale('+scale+')';
}
landscape.addEventListener('change',()=>{
  fit();
  if(state)renderFelt();
});
window.addEventListener('resize',fit);
new ResizeObserver(fit).observe($('felt'));
function preferences(){
  $('sound').innerHTML='<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M3 9H7L12 5V19L7 15H3Z"/><path d="'+(sound?'M16 8Q20 12 16 16M19 5Q26 12 19 19':'M16 9L22 15M22 9L16 15')+'"/></svg>';
  host({type:'preferences',level,sound,hints});
}
document.addEventListener('pointerdown',()=>{
  try{
    const Audio=window.AudioContext || window.webkitAudioContext;
    if(!audio && Audio) audio=new Audio();
    if(audio?.state==='suspended') audio.resume().catch(()=>{});
  }catch(_){}
});
function tone(notes,span=.1){
  if(!audio || !sound || !visible) return;
  notes.forEach((frequency,i)=>{
    const time=audio.currentTime+i*span;
    const osc=audio.createOscillator(), gain=audio.createGain();
    osc.type='sine';
    osc.frequency.setValueAtTime(frequency,time);
    osc.frequency.exponentialRampToValueAtTime(frequency*.8,time+span);
    gain.gain.setValueAtTime(.13,time);
    gain.gain.exponentialRampToValueAtTime(.0001,time+span*1.8);
    osc.connect(gain).connect(audio.destination);
    osc.start(time);osc.stop(time+span*2);
  });
}
function burst(text,big=false){
  if(!visible)return;
  const fx=$('effects');
  const banner=document.createElement('div');
  const ring=document.createElement('div');
  ring.className='ripple'+(big?' victory':'');
  fx.append(ring);
  setTimeout(()=>ring.remove(),1100);
  banner.className='blast';banner.textContent=text;fx.append(banner);
  setTimeout(()=>banner.remove(),920);
  for(let i=0;i<(big?62:21);i++){
    const spark=document.createElement('i'), a=i*2.4,r=(.22+Math.random())*(big?260:135);
    spark.className='spark';
    spark.style.setProperty('--x',Math.cos(a)*r+'px');
    spark.style.setProperty('--y',Math.sin(a)*r+'px');
    if(i%3===0) spark.style.background='#ff7840';
    if(big && i%2) {spark.style.width='10px';spark.style.borderRadius='75% 0';}
    fx.append(spark);
    setTimeout(()=>spark.remove(),1150);
  }
}
function animate(el,frames,duration,delay=0){
  if(visible && el?.animate && !matchMedia('(prefers-reduced-motion: reduce)').matches)
    el.animate(frames,{duration,delay,fill:'backwards',easing:'cubic-bezier(.22,.75,.27,1)'});
}
function sets(i){
  return state.melds[i].map(m=>'<div class="group">'+tiles(Mahjong.meldTiles(m))+'</div>').join('');
}
function riverLayout(side,count){
  const wide=landscape.matches;
  // Reserve the center for the compass and keep the longest rivers inside their lanes.
  const dense=count>(side?20:12);
  const cols=wide ? (side?6:11) : side?(dense?6:5):(dense?8:6);
  const rows=Math.max(1,Math.ceil(count/cols));
  const height=wide?(side?204:78):(side?155:74);
  const limit=wide?(side?17:18):side?(dense?14:17):(dense?16:18);
  return {cols,width:Math.min(limit,Math.floor((height/rows-4)*.73))};
}
function renderFelt(){
  const {seat,turn,counts,rivers,last}=state;
  let faces='',discards='',wind='';
  for(const d of seats){
    const i=bySeat(d), pos=['self','right','top','left'][d];
    const active=i===turn && !finished();
    faces+='<div class="seat '+pos+(active?' active':'')+'">'+hero(i)+'<span class="label">'+label(i)+'</span></div>';
    if(d===0) faces+='<div class="melds">'+sets(i)+'</div>';
    else faces+='<div class="wall '+(d%2?'side':'')+(d===1?' rightWall':'')+'">'+tile(-1).repeat(counts[i])+sets(i)+'</div>';
    const r=rivers[i];
    const recent=last?.kind==='discard' && last.seat===i;
    const {width,cols}=riverLayout(d%2,r.length);
    discards+='<div class="river r'+d+'" style="--w:'+width+'px;grid-template-columns:repeat('+cols+',auto)">'+
      r.map((t,j)=>tile(t,recent&&j===r.length-1?'latest':'')).join('')+'</div>';
    wind+='<span class="wind '+(active?'on':'')+'" style="--angle:'+((2-d)*90)+'deg">'+'<b>'+winds[i]+'</b></span>';
  }
  $('dial').innerHTML=wind+'<strong>'+state.remaining+'</strong><small>余牌</small>';
  $('faces').innerHTML=faces;
  fillPlayers($('faces'));
  $('discards').innerHTML=discards;
  $('mode').textContent=(online?'好友桌':'单人桌')+' · '+winds[seat]+'家';
}
function renderHand(deal=false){
  let drawn=state.drawn && !finished();
  hand=state.hand.slice();
  const last=drawn?hand.pop():null;
  hand.sort((a,b)=>a-b);
  if(drawn)hand.push(last);
  const can=canDiscard();
  const ready=new Set();
  if(hints && can) for(const t of new Set(hand)){
    const remaining=hand.slice();
    remaining.splice(remaining.indexOf(t),1);
    if(Mahjong.waits(remaining,state.melds[state.seat]).length)ready.add(t);
  }
  $('hand').style.setProperty('--columns',Math.min(7,hand.length));
  $('hand').innerHTML=hand.map((t,i)=>tile(t,
    (drawn && i===hand.length-1?'drawn ':'')+(ready.has(t)?'ready ':'')+(i===selected?'raised':''),
    'data-idx="'+i+'" '+(can?'':'disabled'))).join('');
  $('stage').classList.toggle('choosing',!finished() && state.options.length>0);
  $('actions').classList.toggle('many',state.options.length>=4);
  $('actions').innerHTML=finished()?'':state.options.map((o,i)=>
    '<button class="'+o.kind+'" data-action="'+i+'">'+words[o.kind]+
    (o.kind==='chi'?tiles(Mahjong.meldTiles(o)):['add','hidden'].includes(o.kind)?tile(o.tile):'')+'</button>').join('');
  if(deal) [...document.querySelectorAll('.wall .tile')].forEach((el,i)=>animate(el,[{opacity:0,transform:'translateY(62px) rotate(24deg)'},{opacity:1,transform:'none'}],270,i*12));
  if(deal) [...$('hand').children].forEach((el,i)=>animate(el,[{opacity:0,transform:'translate(0,-90px) rotateY(90deg)'},{opacity:1,transform:'none'}],320,i*42));
  else if(drawn)animate($('hand').lastElementChild,[{transform:'translateY(-55px) rotate(12deg)',opacity:0},{transform:'none',opacity:1}],300);
  info();
}
function info(){
  let text;
  if(state.closed) text='有玩家离开，本局已结束';
  else if(finished()) text='<button data-panel="result">查看本局结算 ›</button>';
  else if(canDiscard()) text=selected<0?'轮到你出牌 · 点选后再点一次打出':'再点一次打出 '+tileName(hand[selected]);
  else if(state.source>=0) text=label(state.source)+(state.last.kind==='add'?' 补杠 ':' 打出 ')+tile(state.last.tile)+(state.turn===state.seat?' 请选择':' 等待响应');
  else text=label(state.turn)+' 正在出牌';
  if(!finished() && state.source<0 && hints && (selected>=0 || !canDiscard())){
    const rest=hand.slice();
    if(selected>=0)rest.splice(selected,1);
    const wait=Mahjong.waits(rest,state.melds[state.seat]);
    if(wait.length)text=(selected>=0?'打 '+tileName(hand[selected])+' 听':'听牌')+tiles(wait.slice(0,6))+(wait.length>6?' 等'+wait.length+'张':'');
  }
  $('info').innerHTML=text+'<strong id="clock"></strong>';
  fillPlayers($('info'));
  clock();
}
function clock(){
  if(!online || !state || finished() || !$('clock'))return;
  const left=Math.max(0,Math.ceil((state.source>=0?10:30)-(Date.now()-startTime)/1000));
  $('clock').textContent=left+'s';
  $('clock').style.color=left<=5?'#ff986b':'';
}
setInterval(clock,500);

function schedule(){
  clearTimeout(timer);
  if(!visible || online || finished() || !state.turn || opened)return;
  timer=setTimeout(()=>{
    table.play(table.turn,table.bot(level));
    update(table.view());
  },state.source>=0?390:680);
}
function update(next){
  if(!next || !Array.isArray(next.hand))return;
  startTime=Date.now()-(next.elapsedMs||0);
  if(state && next.step===state.step && !!next.closed===!!state.closed) return;
  const previous=state;
  state=next;busy=false;clearTimeout(release);selected=-1;
  renderFelt();renderHand(!previous);
  const last=state.last;
  if(finished()){
    clearTimeout(timer);
    if(!state.closed){
      const win=state.winner===state.seat;
      burst(win?(state.result.tags[0]==='self'?'自摸':'胡'):(state.winner<0?'流局':'和牌'),true);
      tone(win?[523,659,784,1046,1318]:[587,493,392],.14);
      opened='result';
      setTimeout(()=>{if(opened==='result') panel('result');},800);
    }
  } else {
    if(last && last!==previous?.last && JSON.stringify(last)!==JSON.stringify(previous?.last)){
      if(last.kind==='discard'){
        const from=[[0,165],[150,0],[0,-165],[-150,0]][(last.seat-state.seat+4)%4];
        animate(document.querySelector('.latest'),[{transform:'translate('+from[0]+'px,'+from[1]+'px) scale(2.5) rotate(-12deg)'},{transform:'scale(1)'}],340);
        tone([1050,620],.047);
      } else {
        burst(words[last.kind]);tone(last.kind==='peng'?[440,880]:[523,784,1046]);
      }
    }
    schedule();
  }
}
function act(action){
  if(!visible || busy || finished()) return;
  if(online){
    busy=true;
    release=setTimeout(()=>{busy=false;},1600);
    host({type:'action',action});
  }else if(table.play(0,action))update(table.view());
}
function select(i){
  if(!canDiscard() || busy)return;
  if(selected===i) return act({kind:'discard',tile:hand[i]});
  selected=i;tone([880],.055);
  [...$('hand').children].forEach((el,j)=>el.classList.toggle('raised',i===j));
  info();
}
function start(){
  clearTimeout(timer);
  table=new Mahjong.Table();state=null;update(table.view());
  tone([440,554,659],.08);
}
function closePanel(){
  opened='';$('shade').hidden=true;schedule();
}
function panel(kind){
  if(!state)return;
  clearTimeout(timer);opened=kind;
  let body='';
  if(kind==='result'){
    const r=state.result;
    body='<h1>'+(state.winner<0?'荒牌流局':state.winner===state.seat?'恭喜和牌':label(state.winner)+' 和牌')+'</h1>';
    if(r)body+='<div class="positive">'+r.tags.map(t=>tags[t]).join(' · ')+'　'+r.unit+' 分'+(r.from>=0?' · '+label(r.from)+'放铳':'')+'</div>';
    body+='<div class="results">';
    for(const i of seats){
      const score=r?.scores[i]||0;
      body+='<div><div class="line">'+hero(i)+label(i)+'<strong class="'+(score>0?'positive':'negative')+'">'+(score>0?'+':'')+score+'</strong></div><div class="row">'+sets(i)+tiles(sort(state.reveal[i]))+'</div></div>';
    }
    body+='</div>';
    if(!online)body+='<button class="gold" data-new>再来一局</button>';
  }else if(kind==='settings'){
    body='<h1>牌桌设置</h1>';
    if(!online)body+='<div class="line">牌友难度 '+['轻松','标准','高手'].map((l,i)=>'<button class="'+(i===level?'gold':'ghost')+'" data-level="'+i+'">'+l+'</button>').join('')+'</div>';
    body+='<div class="line"><button class="ghost" data-sound>音效　'+(sound?'开':'关')+'</button><button class="ghost" data-hint>听牌提示　'+(hints?'开':'关')+'</button></div>';
    if(!online)body+='<button class="ghost" data-panel="restart">重新发牌</button>';
  }else if(kind==='restart'){
    body='<h1>放弃这局牌？</h1><button class="gold" data-new>重新发牌</button>';
  }else if(kind==='records'){
    body='<h1>本局牌河</h1>';
    for(const i of seats)body+='<div class="line">'+hero(i)+label(i)+' · 已打 '+state.rivers[i].length+' 张</div><div class="row">'+sets(i)+'</div><div class="row">'+tiles(state.rivers[i])+'</div>';
  }else{
    body='<h1>全信麻将</h1><p>四人单局，万、筒、条、风牌与箭牌共 136 张。东家坐庄，按东南西北轮流摸打。点选手牌，再点一次打出。标有「听」的牌打出后可听牌。</p><p>仅下家能吃，三家均可碰、杠、胡。胡优先，其次碰杠，最后吃。同级按座次，仅一人胡牌。过牌放弃本次响应。可暗杠、补杠、抢补杠，杠后补摸。</p><p>四组顺子或刻杠加一对将，或七个不同对子即可胡。底分 1，七对或碰碰胡加 2，清一色加 3，杠上开花加 1。自摸三家各付，点和由放铳者付。牌尽流局，本局得分仅作展示。</p><p>好友桌出牌 30 秒、响应 10 秒。超时自动打出最后一张或过牌，收起后继续计时。</p>';
  }
  $('panel').innerHTML=body+'<button class="ghost" data-close>返回牌桌</button>';
  fillPlayers($('panel'));
  $('shade').toggleAttribute('data-sheet',kind!=='restart');
  $('shade').hidden=false;
  if(kind==='result') [...$('panel').querySelectorAll('.row')].forEach((row,i)=>
    animate(row,[{opacity:0,transform:'translateX(-25px)'},{opacity:1,transform:'none'}],340,100+i*95));
  $('panel').parentElement.scrollTop=0;
}
document.addEventListener('click',e=>{
  const b=e.target.closest('button');
  if(!b)return;
  const d=b.dataset;
  if(b.id==='sound'||'sound' in d){
    sound=!sound;preferences();tone([760]);if(opened)panel(opened);
  }else if(b.id==='help')panel('rules');
  else if('idx' in d)select(+d.idx);
  else if('action' in d)act(state.options[+d.action]);
  else if(d.panel)panel(d.panel);
  else if('close' in d)closePanel();
  else if('new' in d && !online){closePanel();start();}
  else if('hint' in d){hints=!hints;preferences();renderHand();panel('settings');}
  else if('level' in d){level=+d.level;preferences();panel('settings');}
});
window.gameControl=kind=>{
  if(kind!=='hint') {panel(kind);return;}
  if(!state || online || opened || finished())return;
  if(state.options.some(o=>o.kind==='hu')){burst('可胡牌');return;}
  if(!canDiscard()){burst(state.source>=0?'待响应':'请稍候');return;}
  const best=Mahjong.discard(hand,2,state.rivers.flat().concat(state.melds.flat().flatMap(Mahjong.meldTiles)));
  selected=-1;
  select(hand.indexOf(best));
  $('info').insertAdjacentText('afterbegin','建议 · ');
};
window.gameVisible=v=>{visible=v;if(state)schedule();};
window.setGameState=next=>{if(online)update(next);};
preferences();fit();
if(!online)start();
else $('info').textContent='正在同步牌桌…';
host({type:'ready'});
