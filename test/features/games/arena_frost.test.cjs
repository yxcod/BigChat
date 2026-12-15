const test=require('node:test');
const assert=require('node:assert/strict');
const Arena=require('../../../assets/games/arena/rules.js');
const {decode,camera,Playback}=require('../../../assets/games/arena/netcode.js');
const {FROZEN,ROOTED,ICE_LIFT}=Arena.frost;
const {REELING,KNOCKED}=Arena.blaze;
const LEFT=1,RIGHT=2,HIT=16,SKILL=32,LOW=128,ALT=256,ULT=512;
function duel(seed=1,dist=470,id=0){
  const m=new Arena.Match(1,id,seed);
  m.tick=m.roundTick=180;
  m.fighters[1].x=m.fighters[0].x+dist;
  return m;
}
function run(m,n=1,a=0,b=0){
  while(n--){m.input(0,a);m.input(1,b);m.step();}
}

test('one deterministic 50/25/25 roll per frost string, no reroll on contact or block',()=>{
  for(const [seed,route,final] of [[1,1,REELING],[8192,2,KNOCKED],[12345,3,ROOTED]]){
    for(const block of [true,false]){
      const m=duel(seed,73);
      const [a,b]=m.fighters;
      const attack=n=>run(m,n,HIT,block?RIGHT:0);
      attack(4);
      const roll=m.strikeSeed;
      assert.equal(a.route,route);
      attack(16);
      if(!block&&route===2)assert.equal(b.pose,ICE_LIFT);
      const before=b.x;
      attack(16);
      if(!block&&route===3)assert.ok(b.x<before);
      attack(19);
      assert.equal(m.strikeSeed,roll);
      assert.equal(a.chain,4);
      assert.equal(a.rage,block?0:80);
      assert.equal(b.pose,block?2:final);
      if(block)assert.equal(b.blow,0);
      else assert.equal(b.maxHp-b.hp,45);
    }
  }
  const counts=[0,0,0,0],m=duel(231);
  for(let i=0;i<12000;i++){
    m.resetRound(1,0);m.roundTick=180;run(m,1,HIT);
    counts[m.fighters[0].route]++;
  }
  counts.slice(1).forEach((v,i)=>assert.ok(Math.abs(v/12000-[.5,.25,.25][i])<.015));
});

test('pierce once, return without damage, slow exactly 90 ticks then restore speed',()=>{
  for(const id of [0,2,3]){
    const m=duel(1,470,id),[a,b]=m.fighters;
    run(m,1,SKILL);run(m,45);
    assert.ok(a.orb>b.x&&!a.returning);
    assert.equal(b.maxHp-b.hp,18);
    const hit=b.hit,x=b.x;
    for(let i=0;i<60&&!b.mark;i++)run(m);
    assert.equal(b.mark,90);
    assert.equal(b.hit,hit);
    assert.equal(b.maxHp-b.hp,18);
    run(m,90,0,LEFT);
    assert.equal(a.orb,-1);
    assert.equal(b.mark,0);
    assert.equal(x-b.x,Arena.heroes[id].speed*18);
    run(m,1,0,LEFT);
    assert.equal(x-b.x,Arena.heroes[id].speed*19);
  }
});

test('decreasing bounce heights, damage once per rebound, cosmetic recall and shared primary timer',()=>{
  const m=duel(),[a,b]=m.fighters;
  const peaks=[],hits=[];
  run(m,1,LOW|SKILL);
  for(let i=0;i<130;i++){
    run(m,1,SKILL);
    if(a.orb>=0&&a.bounces&&!a.returning)
      peaks[a.bounces-1]=Math.max(peaks[a.bounces-1]||0,a.orbY);
    if(b.hit===m.tick)hits.push(a.bounces);
    assert.equal(b.mark,0);
    assert.equal(b.chill,0);
  }
  assert.deepEqual(peaks,[92,59,42,29,20]);
  assert.deepEqual(hits,[3,4]);
  assert.equal(b.maxHp-b.hp,16);
  assert.equal(a.cool,50);
  assert.equal(a.orb,-1);
  assert.equal(a.orbSlot,2);
  run(m,50,SKILL);
  assert.equal(a.pose,6);
  run(m,130,LOW|SKILL);
  assert.equal(a.orbSlot,0);
});

test('ring repels on both sides and respects guard',()=>{
  for(const reverse of [false,true])for(const block of [false,true]){
    const m=duel(1,110),[a,b]=m.fighters;
    if(reverse)[a.x,b.x]=[b.x,a.x];
    run(m,25,ALT,block?(reverse?LEFT:RIGHT):0);
    assert.equal(b.maxHp-b.hp,block?2:16);
    assert.equal(b.pose,block?2:REELING);
    assert.ok(block||Math.abs(a.x-b.x)>=180);
  }
});

test('storm is 8 damage pulses, slows without stunning and freezes only on return mark',()=>{
  for(const timing of ['none','before','during','bounce']){
    const m=duel(),[a,b]=m.fighters;
    a.rage=100;
    if(timing!=='none'){
      run(m,1,timing==='bounce'?LOW|SKILL:SKILL);
      run(m,timing==='before'?83:42);
    }
    run(m,1,ULT);run(m,9);
    assert.equal(a.storm,120);
    let frozen=0,pulses=0;
    for(let i=0;i<120;i++){
      if(b.pose===FROZEN)frozen++;
      if(b.damage===5&&b.hit===m.tick)pulses++;
      assert.equal(b.chill,1);
      run(m);
    }
    assert.equal(pulses,8);
    assert.equal(frozen,timing==='before'||timing==='during'?72:0);
    assert.equal(a.storm,0);
    assert.equal(b.chill,0);
    assert.equal(b.maxHp-b.hp,40+(timing==='bounce'?16:timing==='none'?0:18));
  }
  const m=duel(),[a,b]=m.fighters;
  a.rage=100;run(m,1,ULT);run(m,9);
  const x=b.x;run(m,60,0,LEFT);
  assert.equal(x-b.x,60);
  b.x=a.x+80;
  run(m,60);
  assert.equal(b.maxHp-b.hp,25);
});

test('pearl checkpoints restore every in-flight field and mirror only the battlefield',()=>{
  const fields=['route','orbY','orbVy','bounces','touched','returning','mark','chill','storm','zone','iced'];
  for(const button of [SKILL,LOW|SKILL])for(const seat of [0,1]){
    const m=duel(8192,470,1);
    const [a]=m.fighters;
    a.rage=100;
    run(m,1,button);run(m,33);run(m,1,ULT);run(m,22);
    const state=structuredClone({...m,seat,
      strikes:[m.strikeSeed,...m.fighters.flatMap(f=>[f.chain,f.linkUntil,f.blow])],
      ice:m.fighters.map(f=>fields.map(k=>f[k])),
      replay:{draws:0,extra:m.fighters.flatMap(f=>[f.orbDamage,f.pressureUntil,f.pressed]),edges:[]}});
    for(const f of state.fighters){
      delete f.iceKit;
      for(const key of fields)delete f[key];
    }
    const decoded=decode(state);
    assert.equal(camera(decoded,1).fighters[0].zone,1000-a.zone);
    assert.equal(decode({...state,ice:[[]]}),null);
    const net=new Playback();net.ping=0;
    net.receive(decoded,0);
    const predicted=net.sample(135);
    assert.ok(predicted.tick>state.tick);
    run(m,predicted.tick-state.tick);
    for(const i of [0,1])for(const key of [...fields,'orb','pose','hp'])
      assert.equal(predicted.fighters[i][key],m.fighters[i][key],key);
  }
});
