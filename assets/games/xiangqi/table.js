'use strict';
const $=id=>document.getElementById(id);
const args=new URLSearchParams(location.search);
let mode=args.get('mode')||'solo';
const online=mode==='online';
let level=Number(args.get('level')??1),sound=args.get('sound')!=='off',hints=args.get('hints')!=='off';
let board=XQ.initial(),moveHistory=[],outcome=null,remaining=3,selected=-1,targets=[],room={};
let matchNumber=1,replayPly=null;
let visible=true,ready=false,computer=null,audio,shownUndo=0,seenResult=0,panelKey='';
let since=performance.now(),credit=0,paused=false;
const panel=$('panel'),squares=[];
const side=()=>moveHistory.length%2?-1:1;
const team=s=>s>0?'红方':'黑方';
const mySide=()=>room.seat===1?-1:1;
const host=(type,data={})=>window.GameHost?.postMessage(JSON.stringify({type,...data}));
const note=text=>{$('notice').textContent=text};
const elapsed=()=>credit+(paused?0:performance.now()-since);
function resetClock(ms=0){credit=ms;since=performance.now()}
function displayClock(){
  const ms=room.undo?.pausedMs??elapsed(),seconds=Math.floor(ms/1000);
  $('clock').textContent=room.closed?'—':outcome?'终局':mode==='solo' && side()<0?'思考中':String(Math.floor(seconds/60)).padStart(2,'0')+':'+String(seconds%60).padStart(2,'0');
}
function stopComputer(){computer?.terminate();computer=null}
function availability(){
  if(!online){
    const next=!visible || document.hidden || panel.open || replayPly!==null;
    if(next!==paused){credit=elapsed();since=performance.now();paused=next}
    if(paused)stopComputer();else scheduleComputer();
  }
}
window.gameVisible=value=>{visible=value;availability();roundResult.reveal()};
document.addEventListener('visibilitychange',availability);
function scheduleComputer(){
  if(mode!=='solo'||side()!==-1||paused||outcome||!ready||computer)return;
  const worker=new Worker('opponent.js');computer=worker;
  worker.onmessage=e=>{
    if(computer!==worker)return;
    stopComputer();
    if(e.data && XQ.legal(board,-1,e.data.from,e.data.to))localMove(e.data);
  };
  worker.onerror=()=>{
    if(computer!==worker)return;
    stopComputer();
    const moves=XQ.moves(board,-1);
    if(moves.length)localMove(moves[0]);
  };
  worker.postMessage({board,level});
}
function unlock(){
  if(!sound)return;
  try{audio??=new (window.AudioContext||window.webkitAudioContext)();if(audio.state==='suspended')audio.resume().catch(()=>{})}catch(_){}
}
document.addEventListener('pointerdown',unlock,{passive:true});
function clickSound(capture){
  if(!sound||!visible||audio?.state!=='running')return;
  const osc=audio.createOscillator(),gain=audio.createGain(),t=audio.currentTime;
  osc.frequency.setValueAtTime(capture?540:760,t);osc.frequency.exponentialRampToValueAtTime(190,t+.07);
  gain.gain.setValueAtTime(.1,t);gain.gain.exponentialRampToValueAtTime(.001,t+.085);
  osc.connect(gain);gain.connect(audio.destination);osc.start(t);osc.stop(t+.09);
  osc.onended=()=>{osc.disconnect();gain.disconnect()};
}
function append(move){
  const s=side(),m={...move,label:XQ.notation(board,move),taken:board[move.to],capture:!!board[move.to]};
  XQ.play(board,m);m.check=XQ.check(board,-s);moveHistory.push(m);
}
function clearSelection(){selected=-1;targets=[]}
function clearEffects(){
  roundResult.clear();
  document.querySelectorAll('.capture-effect').forEach(el=>el.remove());
}
function rebuild(moves){
  board=XQ.initial();moveHistory=[];moves.forEach(append);clearSelection();
}
function presentMove(){
  const last=moveHistory.at(-1);
  clickSound(last.capture);
  captureEffect(last);
}
function settle(){
  const winner=outcome.winner;
  if(!online)host('matchEnded',{
    matchNumber,mode,level,ending:outcome.ending,
    winnerSeat:!winner?-1:winner===1?0:1,moveCount:moveHistory.length
  });
  const won=winner && (mode==='local'||winner===mySide());
  const title=!winner?'和棋':mode==='local'?team(winner)+'胜':won?'胜利':'惜败';
  const reason=(winner?team(winner)+'胜 · ':'')+endText();
  roundResult.show(title,reason+' · 共 '+moveHistory.length+' 手',won,moveHistory.at(-1)?.capture?700:240);
}
function localMove(m){
  append({...m,ms:mode==='solo'&&side()<0?null:Math.round(elapsed())});
  clearSelection();outcome=XQ.ending(board,moveHistory,side());
  resetClock();note('');draw();presentMove();
  if(outcome)settle();else scheduleComputer();
}
const endText=()=>({mate:'将死',stalemate:'困毙',perpetual:'长将判负',repetition:'重复局面和棋',quiet:'连续六十回合未吃子，和棋'})[outcome?.ending];
function draw(){
  const replay=replayPly!==null, ply=replay?Math.min(replayPly,moveHistory.length):moveHistory.length;
  const position=replay?XQ.initial():board;
  if(replay) for(let i=0;i<ply;i++) XQ.play(position,moveHistory[i]);
  const s=ply%2?-1:1,last=moveHistory[ply-1],checked=XQ.check(position,s),flipped=online&&mySide()<0;
  $('review').hidden=!replay;
  if(replay){
    $('step').max=moveHistory.length;$('step').value=ply;
    $('back').disabled=ply===0;$('next').disabled=ply===moveHistory.length;
    $('at').textContent='第 '+ply+' / '+moveHistory.length+' 手';
  }
  $('mode').textContent=mode==='solo'?'人机对弈':online?'好友对弈':'同机双人';
  $('turn').textContent=replay?'棋谱回看':room.closed?'棋局回顾':outcome?(outcome.winner?team(outcome.winner)+'胜 · '+endText():endText()):room.undo?'悔棋待确认':team(s)+(checked?'应将':'行棋');
  $('side').textContent=online?'我执'+(mySide()>0?'红':'黑')+' · 本手用时':mode==='solo'?'我执红棋 · 本手用时':team(s)+' · 本手用时';
  $('last').textContent=last?'上一手　'+last.label+(last.check?' · 将军':last.capture?' · 吃子':''):'红方先行';
  $('count').textContent='第 '+(Math.floor(ply/2)+1)+' 回合';
  for(let slot=0;slot<90;slot++){
    const i=flipped?89-slot:slot,b=squares[slot],p=position[i],target=!replay&&hints&&targets.includes(i);
    b.dataset.pos=i;
    b.className=['square',last?.to===i?'last':'',last?.from===i?'origin':'',selected===i?'selected':'',target?(p?'capture':'target'):'',p===s&&checked?'checked':''].join(' ');
    if(b.dataset.piece!==String(p)){
      b.replaceChildren();b.dataset.piece=p;
      if(p){const man=document.createElement('span');man.className='man '+(p>0?'red':'black');man.textContent=XQ.name(p);b.append(man)}
    }
    b.setAttribute('aria-label',(p?team(Math.sign(p))+XQ.name(p):'空位')+' '+String.fromCharCode(65+i%9)+(10-Math.floor(i/9)));
    b.setAttribute('aria-pressed',String(i===selected));
  }
  displayClock();
}
function tap(i){
  if(room.closed||!ready||outcome||panel.open||room.undo||replayPly!==null)return;
  const s=side();
  if((online&&s!==mySide())||(mode==='solo'&&s<0)){note('请等待对方走棋');return}
  if(i===selected){clearSelection();draw();return}
  if(Math.sign(board[i])===s){
    selected=i;targets=XQ.moves(board,s).filter(m=>m.from===i).map(m=>m.to);
    note(!targets.length?'这枚棋子当前没有合法走法':'');draw();return;
  }
  if(selected<0)return;
  if(!targets.includes(i)){note(XQ.check(board,s)?'须先解除将军':'这一步不符合行棋规则');return}
  const action={kind:'move',from:selected,to:i};
  if(online){host('action',{action});return}
  localMove(action);
}
for(let i=0;i<90;i++){
  const b=document.createElement('button');b.className='square';b.onclick=()=>tap(Number(b.dataset.pos));
  $('squares').append(b);squares.push(b);
}
function sizeBoard(){
  const area=document.querySelector('main'),w=Math.min(area.clientWidth,area.clientHeight*.9);
  const el=$('board');el.style.width=w+'px';el.style.height=w*10/9+'px';el.style.setProperty('--piece',w*.065+'px');
  const d=Math.min(devicePixelRatio||1,2);$('canvas').width=Math.max(1,Math.round(w*d));$('canvas').height=Math.max(1,Math.round(w*10/9*d));
}
new ResizeObserver(sizeBoard).observe(document.querySelector('main'));sizeBoard();
function close(){panelKey='';if(panel.open)panel.close();availability()}
function dialog(key,title){
  panel.toggleAttribute('data-sheet',['settings','records','rules'].includes(key));
  panelKey=key;$('title').textContent=title;$('content').replaceChildren();$('actions').replaceChildren();
  if(!panel.open)panel.showModal();availability();
}
panel.addEventListener('close',availability);
function body(text){const p=document.createElement('p');p.textContent=text;$('content').append(p)}
function button(label,action,primary=false){
  const b=document.createElement('button');b.className=primary?'primary':'';b.textContent=label;b.onclick=action;$('actions').append(b);
}
function confirm(title,text,yes,fn){
  dialog('confirm',title);body(text);button('取消',close);button(yes,()=>{fn();close()},true);
}
function answer(){
  const u=room.undo;
  dialog('undo','对方申请悔棋');body('同意后，双方棋盘将回到对方上一次行棋前。');
  for(const accept of [false,true])button(accept?'同意':'拒绝',()=>{host('undoAnswer',{accept,undoId:u.id});close()},accept);
}
function undo(){
  if(room.closed)return;
  if(online && room.undo){
    if(room.undo.seat!==room.seat)return answer();
    return confirm('撤回悔棋申请？','原棋局将继续。','撤回',()=>host('undoAnswer',{accept:false,undoId:room.undo.id}));
  }
  if(online && outcome)return note('本局已结束');
  if(!moveHistory.length || online && moveHistory.length<=room.seat)return note('还没有可以撤回的着法');
  if(online){host('undoRequest');return}
  if(mode==='solo'&&!remaining)return note('本局三次悔棋机会已用完');
  dialog('undo',mode==='solo'?'撤回上一回合？':'对方申请悔棋');
  body(mode==='solo'?'将回到你上一手之前，本局还可悔棋 '+remaining+' 次。':'请对手决定是否撤回上一手。');
  button(mode==='solo'?'取消':'拒绝',()=>{close();if(mode==='local')note('对方拒绝了您的悔棋申请')});
  button(mode==='solo'?'确认悔棋':'同意',()=>{
    const keep=mode==='solo'?2*Math.floor((moveHistory.length-1)/2):moveHistory.length-1;
    if(outcome)host('matchReopened',{matchNumber});
    if(mode==='solo')remaining--;rebuild(moveHistory.slice(0,keep));outcome=null;resetClock();close();draw();note('已悔棋');
  },true);
}
function review(ply){
  clearEffects();
  replayPly=ply;clearSelection();close();availability();draw();
  note(online?'正在回看，在线对局仍在继续。':'正在回看棋谱');
}
$('step').oninput=e=>review(Number(e.target.value));
$('back').onclick=()=>review(Math.max(0,replayPly-1));
$('next').onclick=()=>review(Math.min(moveHistory.length,replayPly+1));
function live(){replayPly=null;note('');availability();draw()}
$('live').onclick=live;
function records(){
  dialog('records','对局棋谱');const list=document.createElement('div');list.className='scroll';$('content').append(list);
  if(!moveHistory.length)body('行棋后可在此查看着法与用时。');
  moveHistory.forEach((m,i)=>{
    const row=document.createElement('button');row.className='entry';row.onclick=()=>review(i+1);
    for(const text of [Math.floor(i/2)+1+'. '+(i%2?'黑':'红'),m.label+(m.check?' 将':m.capture?' 吃':''),m.ms==null?'—':(m.ms/1000).toFixed(1)+' 秒']){
      const item=document.createElement('span');item.textContent=text;row.append(item);
    }
    list.prepend(row);
  });if(moveHistory.length)button('从开局回看',()=>review(0));button('返回棋局',close,true);
}
function choice(label,values,selected){
  const row=document.createElement('label');row.textContent=label;const select=document.createElement('select');
  values.forEach((value,i)=>select.add(new Option(value,String(i))));select.selectedIndex=selected;row.append(select);$('content').append(row);return select;
}
function newGame(next){
  clearEffects();
  matchNumber++;stopComputer();mode=next;rebuild([]);remaining=3;outcome=null;resetClock();note('');draw();
}
function settings(){
  dialog('settings','棋桌设置');
  const ai=mode==='solo'?choice('电脑棋力',['入门','进阶','高手'],level):null;
  const dots=choice('合法着点提示',['关闭','开启'],Number(hints)),tones=choice('落子音效',['关闭','开启'],Number(sound));
  if(!online){
    button('重新开局',()=>confirm('重新开局？','当前棋谱将清空。','开局',()=>newGame(mode)));
    const other=mode==='solo'?'local':'solo';button(other==='local'?'同机双人':'人机对弈',()=>confirm('切换模式？','将从初始棋局重新开始。','切换',()=>newGame(other)));
  }
  button('行棋规则',()=>{
    dialog('rules','行棋规则');
    body('红先黑后。点选己方棋子，再点合法着点。马受马腿阻挡，象受象眼阻挡且不能过河；炮吃子须隔一子。兵卒过河可横走，不能后退。');
    body('将帅不得照面。被将军必须应将；将死或困毙均判负。');
    body('本棋桌采用休闲循环规则：同一局面、同方行棋出现三次，单方连续将军判负，其余判和。连续六十回合未吃子判和。');
    button('返回设置',settings,true);
  });
  button('保存',()=>{if(ai)level=ai.selectedIndex;hints=!!dots.selectedIndex;sound=!!tones.selectedIndex;host('preferences',{level,sound,hints});close();draw()},true);
}
window.gameControl=key=>{if(!ready)return;clearEffects();if(replayPly!==null)live();({undo,settings,records})[key]?.()};
window.setGameState=state=>{
  if(!ready)return;
  const moves=state.moves||[],old=moveHistory.length;
  const same=old===moves.length&&moveHistory.every((m,i)=>m.from===moves[i].from&&m.to===moves[i].to);
  const ended=!!outcome;
  const advanced=room.seat!=null && moves.length===old+1 &&
    moveHistory.every((m,i)=>m.from===moves[i].from&&m.to===moves[i].to);
  if(!same){
    if(replayPly!==null)replayPly=Math.min(replayPly,moves.length);
    if(!advanced)clearEffects();
    rebuild(moves);note('');
  }
  room=state;outcome=state.ending?{ending:state.ending,winner:state.winnerSeat==null?0:state.winnerSeat===0?1:-1}:null;resetClock(state.elapsedMs||0);
  if(state.closed){
    clearSelection();
    if(panelKey==='undo'||panelKey==='confirm')close();
    note('');draw();return;
  }
  if(!state.undo&&panelKey==='undo')close();
  if(state.undo){
    if(state.undo.seat===state.seat)note('等待对方回应悔棋申请');
    else if(shownUndo!==state.undo.id){if(replayPly!==null)live();shownUndo=state.undo.id;answer()}
  }else if(state.undoResult && seenResult!==state.undoResult.id){
    seenResult=state.undoResult.id;
    note(({accepted:'已同意悔棋，棋局已恢复',rejected:state.undoResult.seat===state.seat?'对方拒绝了您的悔棋申请':'已拒绝悔棋',cancelled:'悔棋申请已撤回'})[state.undoResult.status]);
  }
  draw();
  if(advanced && replayPly===null)presentMove();
  if(outcome&&!ended)settle();
};
window.boardReady=()=>{ready=true;resetClock();draw();host('ready')};
setInterval(displayClock,300);
