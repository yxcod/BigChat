const test = require('node:test');
const assert = require('node:assert/strict');
const Arena = require('../../../assets/games/arena/rules.js');
const {keys, camera, decode, Playback, MotionView} = require('../../../assets/games/arena/netcode.js');

const LEFT=1, RIGHT=2, JUMP=8, STRIKE=16, SKILL=32, UP=64, LOW=128, ALT=256;
function snapshot(seat=0) {
  const m = new Arena.Match(0,1);
  m.tick=m.roundTick=150;
  m.fighters.forEach(f=>f.ack=0);
  return {...m, seat};
}

test('both clients play from the left without swapping identities, hits or results', () => {
  const s=snapshot(1);
  Object.assign(s.fighters[1], {orb:616, orbDir:-1, hp:176, rage:20});
  s.score=[0,1];
  s.winnerSeat=1;
  const original=structuredClone(s);
  for (const seat of [0,1]) {
    const shown=camera(s,seat);
    const me=shown.fighters[seat], rival=shown.fighters[1-seat];
    assert.deepEqual([me.x,me.dir,rival.x,rival.dir],[265,1,735,-1]);
    assert.equal(me.id,seat);
    assert.deepEqual(shown.score,[0,1]);
    assert.equal(shown.winnerSeat,1);
    assert.equal(shown.fighters[1].hp,176);
    assert.equal(shown.fighters[1].orb,seat?384:616);
    assert.equal(shown.fighters[1].orbDir,seat?1:-1);
    assert.equal(shown.fighters[0].orb,-1);
  }
  assert.deepEqual(s,original);
  for(let mask=0;mask<1024;mask++) {
    assert.equal(keys(mask,0),mask);
    assert.equal(keys(keys(mask,1),1),mask);
    assert.equal(keys(mask,1)&~3,mask&~3);
  }
});

test('both sticks approach and retreat to guard on the next draw before any server echo',()=>{
  for(const seat of [0,1]){
    for(const [mask,pose] of [[RIGHT,1],[LEFT,2],[JUMP|STRIKE,5],[STRIKE|UP,9],
        [STRIKE|LOW,10],[SKILL,6],[ALT,11],[SKILL|LOW,12]]){
      const original=snapshot(seat);
      const play=new Playback();
      play.receive(original,0);
      play.input(keys(mask,seat),4);
      const mine=camera(play.sample(16),seat).fighters[seat];
      assert.equal(mine.pose,pose);
      if(mask===RIGHT)assert.ok(mine.x>265);
      if(mask===LEFT)assert.ok(mine.x<265);
      assert.equal(original.fighters[seat].pose,0);
      assert.equal(play.state.tick,150);
    }
  }
});

test('a very short tap survives a frame and a confirmed input never fires again',()=>{
  const net=new Playback();
  const s=snapshot();
  net.receive(s,0);
  net.input(STRIKE,2);
  const seq=net.input(0,6);
  assert.equal(net.sample(12).fighters[0].pose,4);
  const newer=snapshot();
  newer.tick+=6;
  newer.fighters[0].ack=seq;
  net.receive(newer,106);
  assert.equal(net.rtt,100);
  assert.equal(net.sample(107).fighters[0].pose,0);
  assert.equal(net.receive(s,110),false);
  assert.equal(net.receive(newer,120),false);
  assert.equal(net.pending.length,0);
  const end={...newer,closed:true,winnerSeat:1};
  assert.ok(net.receive(end,121));
  assert.equal(net.sample(140).winnerSeat,1);
  assert.equal(net.receive({...s,tick:180},145),false);
});

test('speculative attacks cannot modify combat results or play through a server stun',()=>{
  const net=new Playback();
  const s=snapshot();
  s.fighters[1].x=350;
  s.fighters[1].hp=1;
  net.receive(s,0);
  net.input(STRIKE,0);
  const predicted=net.sample(92);
  assert.equal(predicted.fighters[1].hp,1);
  assert.equal(predicted.fighters[0].rage,0);
  assert.equal(predicted.fighters[1].hit,-1);
  assert.equal(predicted.winnerSeat,-2);
  assert.deepEqual(predicted.score,[0,0]);
  const newer=snapshot();
  newer.tick+=6;
  Object.assign(newer.fighters[0],{pose:15,lock:24,age:22,hp:130,hit:155});
  net.receive(newer,100);
  assert.equal(net.sample(140).fighters[0].pose,15);
  assert.equal(net.sample(140).fighters[0].hp,130);
});

test('stalls cap speculative movement, new rounds discard old inputs, legacy frames remain usable',()=>{
  const state=snapshot(1), net=new Playback();
  net.receive(state,0);
  net.input(LEFT,1);
  const moved=net.sample(215).fighters[1].x;
  assert.ok(moved<735&&moved>=735-12*Arena.heroes[1].speed);
  assert.equal(net.sample(2000).fighters[1].x,moved);
  const restarted={...snapshot(1),tick:310,roundTick:1};
  net.receive(restarted,2001);
  assert.equal(net.pending.length,0);
  assert.equal(net.sample(2003).fighters[1].x,735);
  const legacy={...snapshot(1),tick:440};
  for(const f of legacy.fighters){
    delete f.vy;delete f.ack;delete f.held;
  }
  net.receive(legacy,4100);
  net.input(LEFT,4101);
  assert.ok(net.sample(4116).fighters[1].x<735);
  net.receive({...legacy,tick:448},4230);
  assert.equal(net.pending.length,0);
});

test('compact frames unpack without depending on a preceding frame',()=>{
  const row=[1,735,30,-1,231,280,20,false,45,300,1,4,276,13,12,5,8,9,610,-1,100,2,true,2,0,17,1,147,-5,true,16,152];
  const state={seat:1,tick:150,fightersV1:[row,row]};
  const p=decode(state).fighters[1];
  assert.deepEqual([p.id,p.x,p.y,p.dir,p.hp,p.age,p.orb,p.hit,p.blocked,p.ack,p.held,p.vy,p.connected,p.buffered,p.expires],
      [1,735,30,-1,231,8,610,100,true,17,1,-5,true,16,152]);
  assert.equal(decode({...state,fightersV1:[row,[]]}),null);
  assert.equal(decode(snapshot()).fighters.length,2);
});

test('diagnostics distinguish network RTT from input confirmation and expire stale samples',()=>{
  const {Meter}=require('../../../assets/games/arena/netcode.js');
  const meter=new Meter(), net=new Playback();
  meter.pong(40,1);meter.pong(55,2);
  for(let i=0;i<60;i++){
    if(i%2===0)meter.receive({serverMs:.34});
    meter.sample(i*16,30,net);
  }
  const report=meter.sample(1000,20,net);
  assert.match(report.label,/55 ms/);
  assert.match(report.details,/30 帧/);
  assert.match(report.details,/0.34 ms/);
  assert.match(meter.sample(7200,2000,net).label,/同步中/);
});

function replayFrame(m,seat=0,edges=[]){
  const extra=m.fighters.flatMap(f=>[f.orbDamage,f.pressureUntil,f.pressed]);
  return structuredClone({...m,seat,replay:{draws:m.draws,extra,edges}});
}
test('rollback keeps a primary cooldown across a direction change on either seat',()=>{
  for(const seat of [0,1])for(const first of [SKILL,UP|SKILL,LOW|SKILL]){
    const m=new Arena.Match(0,0),net=new Playback();
    m.tick=m.roundTick=180;
    m.input(seat,first);m.step();m.input(seat,0);
    for(let i=0;i<40;i++)m.step();
    const state=replayFrame(m,seat);
    state.replay.blaze=[0,0];
    for(const f of state.fighters)f.secretCool=f.cool; // legacy wire alias
    net.ping=0;
    net.receive(state,0);
    net.input(first===SKILL?LOW|SKILL:SKILL,0);
    const predicted=net.sample(50);
    const p=predicted.fighters[seat];
    assert.equal(p.pose,0);
    assert.equal(p.cool,140-(predicted.tick-state.tick));
    assert.equal(p.altCool,0);
  }
});
test('rollback predicts a contact, then corrects a late block without confirming a KO',()=>{
  const net=new Playback(), m=new Arena.Match(0,1);
  m.roundTick=m.tick=160;
  m.fighters[1].x=355;
  m.fighters[1].hp=8;
  net.ping=0;
  net.receive(replayFrame(m),0);
  const seq=net.input(STRIKE,0);
  assert.equal(net.at,160);
  const predicted=net.sample(60);
  assert.equal(predicted.fighters[1].hp,0);
  assert.equal(predicted.winnerSeat,-2);
  assert.equal(predicted.roundWinner,-2);
  assert.equal(net.state.fighters[1].hp,8);
  m.input(0,STRIKE);m.input(1,RIGHT);
  for(let n=0;n<4;n++)m.step();
  m.fighters[0].ack=seq;
  net.receive(replayFrame(m),70);
  const corrected=net.sample(70);
  assert.equal(corrected.fighters[1].blocked,true);
  assert.equal(corrected.fighters[1].hp,m.fighters[1].hp);
  assert.deepEqual(corrected.score,[0,0]);
  assert.equal(net.corrections,1);
  assert.equal(net.pending.length,0);
});
test('replay unconfirmed short tap and remote input through skipped frames for either seat',()=>{
  for(const seat of [0,1]){
    const p=new Playback(), m=new Arena.Match(3,2);
    m.tick=m.roundTick=180;
    p.ping=0;
    p.receive(replayFrame(m,seat),0);
    p.input(JUMP,0);p.input(0,1);
    const mask=keys(RIGHT,1-seat);
    m.input(1-seat,mask);
    for(let n=0;n<5;n++)m.step();
    p.receive(replayFrame(m,seat,[[180,1-seat,mask,1]]),82);
    const a=p.sample(82);
    m.step();
    assert.equal(a.fighters[seat].y,81);
    assert.equal(a.fighters[1-seat].x,m.fighters[1-seat].x);
    assert.equal(a.fighters[seat].y,p.sample(82).fighters[seat].y);
    const end={...replayFrame(m,seat),winnerSeat:1,score:[0,2]};
    p.receive(end,92);
    assert.deepEqual(p.sample(400),end);
  }
});

test('direct input predicts either opponent before relay and yields to authority',()=>{
  for(const seat of [0,1]){
    const net=new Playback(), m=new Arena.Match(0,1);
    m.tick=m.roundTick=170;
    net.ping=0;
    net.receive(replayFrame(m,seat),0);
    const input={round:m.round,keys:JUMP,seq:1,at:170};
    for(const invalid of [{round:99},{at:250},{at:100},{keys:UP|LOW},{keys:1024},{seq:0}]){
      assert.equal(net.remoteInput({...input,...invalid}),false);
    }
    assert.equal(net.remoteInput(input),true);
    assert.equal(net.remoteInput(input),false);
    assert.equal(net.remoteInput({...input,keys:0,seq:2}),true);
    net.input(JUMP,0);
    const shown=net.sample(25);
    assert.ok(shown.fighters.every(f=>f.y>0));
    assert.equal(net.state.fighters[1-seat].y,0);
    m.step();
    m.fighters[1-seat].ack=2;
    net.receive(replayFrame(m,seat),32);
    assert.equal(net.remote.length,0);
    assert.equal(net.remoteInput(input),false);
    assert.equal(net.sample(32).fighters[1-seat].y,0);
  }
});

test('jittery 10 Hz checkpoints cannot pace the local fighter or block a mid-stall tap',()=>{
  const p=new Playback(), m=new Arena.Match(0,1);
  p.ping=140;
  m.tick=m.roundTick=180;
  const queue=[];
  let previous,duplicates=0;
  for(let i=0;i<140;i++){
    const now=i*1000/60;
    if(i%6===0)queue.push([i+[0,3,0,1,2][i/6%5],replayFrame(m)]);
    while(queue.length&&queue[0][0]<=i&&!(i>=45&&i<=67)){
      p.receive(queue.shift()[1],now);
    }
    if(i===60)p.input(STRIKE,now);
    if(i===61)p.input(0,now);
    const view=p.sample(now);
    if(i===60)assert.equal(view.fighters[0].pose,4);
    if(previous){
      const step=view.tick-previous.tick;
      assert.ok(step>=0&&step<=2);
      if(!step)duplicates++;
    }
    previous=view;
    m.step();
  }
  assert.ok(duplicates<4);
  assert.equal(p.state.winnerSeat,-2);
});

test('cached simulation rewinds for a late remote action and limits a long outage',()=>{
  const p=new Playback(), m=new Arena.Match(0,1);
  p.ping=0;m.roundTick=m.tick=200;
  p.receive(replayFrame(m),0);
  const first=p.sample(80);
  assert.equal(p.remoteInput({round:1,seq:1,at:201,keys:JUMP}),true);
  const revised=p.sample(80);
  assert.equal(first.fighters[1].y,0);
  assert.ok(revised.fighters[1].y>0);
  assert.equal(p.sample(5000).tick,245);
  m.tick=m.roundTick=500;
  p.receive(replayFrame(m),5000);
  assert.equal(p.remote.length,0);
  assert.equal(p.sample(5000).tick,501);
});

test('a late server ack outside the edge window cannot rewind a held direction',()=>{
  // A real 10 Hz trace: tick 156 missed input 153. At tick 162 that input
  // is acknowledged but no longer in the last eight ticks of replay data.
  const step=1000/Arena.rate;
  for(const seat of [0,1])for(const guarding of [false,true]){
    const net=new Playback(),m=new Arena.Match(0,1);
    m.tick=m.roundTick=150;
    net.ping=0;
    const key=i=>keys(guarding?LEFT:RIGHT,i);
    const sync=()=>net.receive(replayFrame(m,seat),(m.tick-150)*step);
    function press(tick,seq){
      net.input(key(seat),(tick-150)*step);
      assert.equal(net.remoteInput({at:tick,round:m.round,keys:key(1-seat),seq}),true);
    }
    sync();
    press(153,1);
    const stale=replayFrame(m,seat);
    stale.tick=stale.roundTick=156;
    net.receive(stale,6*step);
    press(161,2);
    const before=net.sample(11*step);
    while(m.tick<162){
      if(m.tick===153)for(const i of [0,1]){
        m.input(i,key(i));m.fighters[i].ack=1;
      }
      m.step();
    }
    sync();
    const after=net.sample(12*step);
    for(const i of [0,1]){
      const expected=(i===0?1:-1)*(guarding?-1:5);
      assert.equal(after.fighters[i].x-before.fighters[i].x,expected);
      assert.equal(after.fighters[i].x,m.fighters[i].x+expected);
    }
  }
});

test('motion follows the display clock through repeated ticks, double ticks and small rollbacks',()=>{
  for(const hz of [60,90,120])for(const seat of [0,1]){
    const motion=new MotionView(),m=snapshot(seat);
    const f=m.fighters[seat],start=f.x;
    Object.assign(f,{pose:1,held:keys(RIGHT,seat)});
    let last;
    for(let frame=0;frame<hz;frame++){
      const tick=Math.floor(frame*60/hz);
      m.tick=150+tick-(frame===8?1:0);
      f.x=start+(seat?-5:5)*(m.tick-150-(tick>=12?3:0));
      const original=f.x;
      const draw=camera(motion.sample(m,frame*1000/hz),seat).fighters[seat];
      assert.equal(f.x,original);
      assert.equal(f.stride,undefined);
      if(last){
        const dx=draw.x-last.x;
        assert.ok(dx>0&&dx<1.46*5*60/hz, JSON.stringify({frame,hz,seat,dx}));
        assert.ok(draw.stride>last.stride);
      }
      last=draw;
    }
    assert.ok(Math.abs(last.x-camera(m,seat).fighters[seat].x)<3);
  }
});

test('motion holds on stalls, converges at rest and never smooths impacts or round changes',()=>{
  const motion=new MotionView(),m=snapshot(),[p,q]=m.fighters;
  let now=0;
  function draw(){
    now+=1000/60;
    return motion.sample(m,now).fighters[0];
  }
  Object.assign(p,{pose:1,held:RIGHT});
  const start=draw().x;
  const projected=draw().x;
  assert.ok(projected>start&&projected<start+5);
  for(let i=0;i<40;i++)assert.equal(draw().x,projected);
  m.tick++;Object.assign(p,{pose:0,held:0});
  for(let i=0;i<10;i++)draw();
  assert.equal(draw().x,p.x);
  for(const change of [
    {pose:2,held:LEFT},{pose:4},{pose:3,y:15},{hit:151,hp:113},
    {x:48},{x:550},{x:q.x-64},{dir:-1},{fatigue:12},
  ]){
    motion.reset();
    Object.assign(p,{x:320,y:0,pose:1,held:RIGHT,hit:-1,dir:1,fatigue:0});
    draw();m.tick++;
    Object.assign(p,{x:313},change);
    const shown=draw();
    assert.equal(shown.x,p.x);
    assert.equal(shown.hp,p.hp);
    assert.equal(shown.pose,p.pose);
  }
  p.fatigue=0;
  m.round++;p.x+=15;
  assert.equal(draw().x,p.x);
  m.roundWinner=1;
  assert.equal(motion.sample(m,now+16),m);
  assert.equal(motion.last,null);
});

test('sparse checkpoints bracket early input without extending the server rollback window',()=>{
  const step=1000/Arena.rate;
  for(const at of [152,154,155]){
    const m=new Arena.Match(0,1),net=new Playback();
    m.tick=m.roundTick=150;
    m.fighters.forEach(f=>f.ack=0);
    net.ping=0;
    net.receive(replayFrame(m),0);
    net.input(RIGHT,(at-150)*step);
    for(let i=1;i<=12;i++){
      m.step();
      if(i%6===0)net.receive(replayFrame(m),i*step);
    }
    const drawn=net.sample(12*step);
    assert.equal(drawn.fighters[0].x,m.fighters[0].x+5*(163-Math.max(154,at)));
  }
});

test('a repeated tick while pushing keeps both bodies moving without changing their spacing',()=>{
  const motion=new MotionView(),m=snapshot(),[p,q]=m.fighters;
  Object.assign(p,{pose:1,held:RIGHT,x:400});
  q.x=464;
  motion.sample(m,0);
  const [a,b]=motion.sample(m,16.7).fighters;
  assert.ok(a.x>400&&a.x<402);
  assert.equal(b.x-a.x,64);
  assert.equal(q.x,464);
  q.hit=m.tick;
  assert.equal(motion.sample(m,33.3).fighters[0].x,400);
});

test('a stale opening snapshot cannot lock movement to the 10 Hz server cadence',()=>{
  const step=1000/Arena.rate;
  for(const delay of [250,620,800])for(const seat of [0,1]){
    const p=new Playback(),m=new Arena.Match(1,1),track=new MotionView();
    p.ping=120;
    p.receive(replayFrame(m,seat),delay+60);
    const first=6*Math.ceil(delay/(6*step))+6;
    let prev;
    for(let tick=1;tick<=215;tick++){
      m.step();
      if(tick===150)m.input(seat,keys(RIGHT,seat));
      if(tick>150&&tick%8===0)m.input(seat,keys(RIGHT,seat));
      const t=tick*step+60;
      if(tick>=first&&tick%6===0)p.receive(replayFrame(m,seat),t);
      if(tick<150)continue;
      const raw=p.sample(t);
      const shown=camera(track.sample(raw,t),seat).fighters[seat];
      if(prev){
        assert.equal(raw.tick,prev.tick+1);
        assert.ok(shown.x-prev.x>4&&shown.x-prev.x<6);
      }
      prev={x:shown.x,tick:raw.tick};
    }
  }
});

test('use the nearest consistent checkpoint if a late ack predates the last direction change',()=>{
  const step=1000/Arena.rate;
  for(const seat of [0,1]){
    const p=new Playback(),m=new Arena.Match(1,1);
    m.tick=m.roundTick=465;p.ping=0;
    m.fighters[seat].ack=39;
    m.input(seat,keys(LEFT,seat));
    p.receive(replayFrame(m,seat),0);
    p.input(keys(LEFT,seat),0);
    p.input(keys(RIGHT,seat),5*step);
    m.fighters[seat].ack=40;
    for(let i=0;i<6;i++)m.step();
    p.receive(replayFrame(m,seat,[[464,seat,keys(LEFT,seat),40]]),6*step);
    const before=camera(p.sample(11*step),seat).fighters[seat];
    for(let i=0;i<6;i++)m.step();
    // The late update was applied at 464, invalidating 465. Only 471 includes it.
    p.receive(replayFrame(m,seat),12*step);
    const after=camera(p.sample(12*step),seat).fighters[seat];
    assert.ok(after.x>=before.x-1);
    assert.equal(after.x,265-6+7*5);
  }
});

test('a late refresh before a reversal can be replayed across two overlapping edge windows',()=>{
  const step=1000/Arena.rate;
  for(const seat of [0,1]){
    const net=new Playback(),m=new Arena.Match(1,1);
    const back=keys(LEFT,seat),forward=keys(RIGHT,seat);
    m.tick=m.roundTick=249;
    m.fighters[seat].ack=10;
    m.input(seat,back);
    net.ping=0;
    net.receive(replayFrame(m,seat),0);
    net.input(back,0);
    net.input(back,5*step);
    net.input(0,6*step);
    net.input(forward,6*step);
    for(let i=0;i<6;i++)m.step();
    m.fighters[seat].ack=11;
    net.receive(replayFrame(m,seat,[[249,seat,back,11]]),6*step);
    const before=camera(net.sample(11*step),seat).fighters[seat];
    for(let i=0;i<6;i++)m.step();
    m.fighters[seat].ack=12;
    net.receive(replayFrame(m,seat,[[254,seat,back,12]]),12*step);
    const after=camera(net.sample(12*step),seat).fighters[seat];
    assert.equal(after.x-before.x,5);
  }
});

test('a one-window correction during a stride converges without reversing or moving the simulation',()=>{
  const motion=new MotionView(),m=snapshot(),p=m.fighters[0];
  Object.assign(p,{pose:1,held:RIGHT,x:350});
  let shown=motion.sample(m,0).fighters[0].x;
  p.x-=36;
  for(let i=1;i<=28;i++){
    m.tick++;
    const target=p.x+5;
    p.x=target;
    const next=motion.sample(m,i*1000/Arena.rate).fighters[0].x;
    assert.ok(next>shown&&next<=shown+5);
    assert.equal(p.x,target);
    shown=next;
  }
  assert.ok(Math.abs(shown-p.x)<.5);
});

test('performance label uses verified UDP latency and returns to reliable server RTT on loss',()=>{
  const {Meter}=require('../../../assets/games/arena/netcode.js');
  const m=new Meter(),play={};
  m.path='游戏专线';
  m.pong(99,0);
  m.sample(0,0,play);
  m.udp(22);
  assert.match(m.sample(1000,10,play).label,/UDP 中转.*22 ms/);
  m.udp(null);
  assert.match(m.sample(2000,10,play).label,/WebSocket 中转.*99 ms/);
});

test('UDP fallback shows one failure reason and the last IPv6 summary',t=>{
  const {Meter}=require('../../../assets/games/arena/netcode.js');
  global.PeerLink=require('../../../assets/games/shared/peer_link.js');
  t.after(()=>delete global.PeerLink);
  const meter=new Meter(), net=new Playback();
  meter.path='游戏专线';
  meter.udp(72);
  const peer={mode:'p2p',status:'公网穿透超时，已回退',lastFailure:'公网穿透超时',
    detail:'IPv6 候选 本端有 / 对方无'};
  meter.sample(0,0,net,peer);
  const report=meter.sample(1000,45,net,peer);
  assert.match(report.label,/UDP 中转.*72 ms/);
  assert.equal(report.details.match(/公网穿透超时/g).length,1);
  assert.ok(report.details.includes(peer.detail));
  peer.status='探测公网 P2P';
  assert.match(meter.sample(2000,45,net,peer).details,/上次 · 公网穿透超时/);
});

test('diagnostics isolate routes, expire latency, separate generation from receipt and reset corrections',()=>{
  const {Meter}=require('../../../assets/games/arena/netcode.js');
  const meter=new Meter(),play=new Playback();
  meter.path='游戏专线';
  play.state={replay:{}};
  meter.sample(0,0,play);
  meter.pong(500,5);
  for(let n=1;n<=20;n++)meter.udp(n,2.5,n*40);
  meter.receive({simUs:170,lockUs:120,readyUs:33000},100);
  meter.receive({simUs:220,lockUs:20,readyUs:66000},180);
  play.maxCorrection=23;play.corrections=4;
  const d=meter.sample(1000,15,play).details;
  for(const expected of ['均值  11 ms','P95  19 ms','峰值  20 ms','下行缺包  2.5%',
    '推演  0.22 ms','锁等待  0.12 ms','生成间隔峰值  33 ms','最大到达间隔  80 ms',
    '4.0 次/秒','23 单位'])assert.ok(d.includes(expected),expected);
  assert.match(meter.sample(2000,10,play).details,/0.0 次\/秒/);
  assert.match(meter.sample(11000,10,play).details,/均值  —/);
});

test('blaze reversal survives a checkpoint between retreat and throw on either seat',()=>{
  for(const seat of [0,1]){
    const m=new Arena.Match(0,0);
    m.roundTick=m.tick=170;
    m.input(seat,keys(LEFT,seat));m.step();
    m.input(seat,0);m.step();
    const state=replayFrame(m,seat);
    state.replay.blaze=m.fighters.map(p=>p.reversal);
    state.fighters.forEach(p=>delete p.reversal);
    const net=new Playback();
    net.receive(state,0);
    net.input(keys(RIGHT|ALT,seat),1);
    assert.equal(net.sample(16).fighters[seat].pose,Arena.blaze.WHEEL);
    delete state.replay.blaze;
    const old=new Playback();
    old.receive(state,0);
    old.input(UP|SKILL,1);
    assert.equal(old.sample(16).fighters[seat].pose,6);
  }
});

test('checkpoints continue the same fourth hit after clean or guarded punches without a second roll',()=>{
  for(const seed of [1,12345])for(const seat of [0,1])for(const guarded of [false,true]){
    const m=new Arena.Match(0,0,seed);
    m.roundTick=m.tick=180;
    m.fighters[0].x=401;m.fighters[1].x=guarded?473:488;
    for(let i=0;i<44;i++){
      m.input(seat,STRIKE);
      m.input(1-seat,guarded&&i<36?(seat?LEFT:RIGHT):0);
      m.step();
    }
    const raw=replayFrame(m,seat);
    raw.strikes=[m.strikeSeed,...m.fighters.flatMap(f=>[f.chain,f.linkUntil,f.blow])];
    delete raw.strikeSeed;
    for(const f of raw.fighters){delete f.chain;delete f.linkUntil;delete f.blow;}
    const packet=decode(raw);
    const play=new Playback();
    play.ping=0;play.receive(packet,0);
    const future=play.sample(185);
    const [a,b]=[future.fighters[seat],future.fighters[1-seat]];
    assert.deepEqual([a.chain,b.pose,b.hp],[seed===1?4:-4,seed===1?23:24,guarded?235:207]);
    const packed=decode({fightersV1:[Array(32).fill(0),Array(32).fill(0)],strikes:raw.strikes});
    assert.equal(packed.fighters[seat].chain,seed===1?3:-3);
    assert.equal(packed.strikeSeed,m.strikeSeed);
  }
});

test('Shen stride follows displayed travel during slow, pushing and blocked movement',()=>{
  for(const seat of [0,1]){
    const m=new Arena.Match(8,8),motion=new MotionView();
    m.tick=m.roundTick=160;
    const p=m.fighters[seat],o=m.fighters[1-seat],forward=seat?LEFT:RIGHT;
    p.chill=24;
    let last;
    for(let i=0;i<65;i++){
      if(i===33)o.x=p.x+p.dir*64;
      m.input(seat,forward);
      m.input(1-seat,i>=48?3-forward:0);
      m.step();
      const f=motion.sample(m,i*1000/60).fighters[seat];
      if(last){
        const travel=(f.x-last.x)*f.dir;
        assert.ok(Math.abs((f.stride-last.stride)*Arena.heroes[8].speed-Math.max(0,travel))<1e-6);
      }
      assert.equal(p.stride,undefined);
      last=f;
    }
  }
});
