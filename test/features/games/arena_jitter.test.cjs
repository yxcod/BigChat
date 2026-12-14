'use strict';
const test=require('node:test'),assert=require('node:assert/strict');
const Arena=require('../../../assets/games/arena/rules.js');
const GamePlayout=require('../../../assets/games/shared/playout.js');
const {Playback,MotionView}=require('../../../assets/games/arena/netcode.js');
const step=1000/60;
function frame(m,seat=0){
  const extra=m.fighters.flatMap(f=>[f.orbDamage,f.pressureUntil,f.pressed]);
  return structuredClone({...m,seat,replay:{draws:m.draws,extra,edges:[]}});
}
test('playout rises under bursts, slews back and resets on route changes',()=>{
  const b=new GamePlayout(step);
  b.observe(0,0,{route:'udp',rtt:60});
  assert.ok(b.delay>=25&&b.delay<=35);
  b.observe(155,2,{route:'udp',rtt:150});
  for(let i=0;i<40;i++)b.advance(155+i*step);
  assert.ok(b.delay>=70&&b.delay<=96);
  for(let i=1;i<=200;i++){
    const now=850+2*i*step;
    b.observe(now,2+i*2,{route:'udp',rtt:60});
    const before=b.delay;
    assert.ok(b.advance(now)>=before-1.5);
  }
  assert.ok(b.delay<=35);
  for(const route of ['lan','p2p','udp','ws']){
    b.observe(8000,500,{route,rtt:30});
    assert.equal(b.delay<=16,route==='lan');
  }
});
test('only opponent positions lag, hits and final results bypass history',()=>{
  for(const seat of [0,1]){
    const m=new Arena.Match(0,1),p=new Playback(),motion=new MotionView();
    p.ping=60;m.tick=m.roundTick=180;
    m.input(0,2);m.input(1,1);
    p.receive(frame(m,seat),0);
    const state=p.sample(40),other=1-seat;
    const shown=motion.sample(state,40,p);
    assert.equal(shown.fighters[seat].x,state.fighters[seat].x);
    assert.ok(Math.abs(shown.fighters[other].x-state.fighters[other].x)>5);
    for(const pose of [4,5,6,7,13,14,15]){
      const corrected=structuredClone(state);
      Object.assign(corrected.fighters[other],{pose,hit:state.tick,hp:10,x:400});
      assert.equal(motion.sample(corrected,55,p).fighters[other].x,400);
    }
    const result={...state,winnerSeat:seat,score:seat?[0,2]:[2,0]};
    p.receive(result,80);
    assert.deepEqual(motion.sample(p.sample(80),80,p),result);
  }
});

// Seeded downlink, independent duplicate and reordering, a 400 ms outage,
// repeated turns and a final authoritative snapshot. Distances in world units.
function trace(rtt,loss,spikes,Net={Playback,MotionView}){
  const sim=new Arena.Match(0,1),p=new Net.Playback(),motion=new Net.MotionView();
  let seed=915,seq=0,received=0,missing=0;
  const rand=()=>((seed=(Math.imul(seed,1664525)+1013904223)>>>0)/4294967296);
  const queue=[];
  sim.tick=sim.roundTick=180;
  sim.fighters[1].x=780;
  p.ping=rtt;
  for(let i=0;i<1200;i++){
    const cycle=i%60;
    const mask=cycle<8?1:cycle<48?2:cycle<52?1:0;
    if(i%6===0||[8,48,52].includes(cycle)){
      sim.input(1,mask);sim.fighters[1].ack=++seq;
    }
    if(i%2===0){
      const latency=spikes&&i%120<10?[150,220,300][Math.floor(i/120)%3]:rtt;
      if(rand()<loss){missing++;}
      else if(!spikes||i<500||i>=524){
        const packet={time:i*step+latency/2+rand()*5,state:frame(sim)};
        queue.push(packet);
        if(i%16===0)queue.push({...packet,time:packet.time+53});
      }
    }
    sim.step();
  }
  queue.sort((a,b)=>a.time-b.time);
  let last,peak=0,large=0,maxBuffer=0;
  for(let i=0;i<1200;i++){
    const now=i*step;
    while(queue[0]?.time<=now){
      const packet=queue.shift();
      if(p.receive(packet.state,packet.time,{route:'udp',rtt}))received++;
    }
    if(!p.state)continue;
    const state=p.sample(now),view=motion.sample(state,now,p);
    const x=view.fighters[1].x;
    assert.ok(x>=48&&x<=952);
    assert.equal(view.fighters[0].x,state.fighters[0].x);
    maxBuffer=Math.max(maxBuffer,p.buffer?.delay??0);
    if(last!=null){
      const distance=Math.abs(x-last);
      peak=Math.max(peak,distance);
      if(distance>8)large++;
    }
    last=x;
  }
  assert.ok(received<=600-missing);
  const end={...frame(sim),winnerSeat:1,score:[1,2]};
  p.receive(end,21000);
  assert.deepEqual(p.sample(21100),end);
  return {peak,large,received,missing,maxBuffer};
}
for(const [rtt,loss,spikes] of [[30,0,false],[60,0,false],[60,.01,true],[60,.03,true],[60,.05,true]]){
  test('remote reversals at '+rtt+'ms, loss '+loss,()=>{
    const stats=trace(rtt,loss,spikes);
    console.log({rtt,loss,...stats});
    assert.ok(stats.peak<25);
    if(spikes)assert.ok(stats.maxBuffer>=70);
  });
}
