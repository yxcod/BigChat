const test = require('node:test');
const assert = require('node:assert/strict');
const Arena = require('../../../assets/games/arena/rules.js');
const {keys, camera, decode, Playback} = require('../../../assets/games/arena/netcode.js');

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
