const test=require('node:test');
const assert=require('node:assert/strict');
const Arena=require('../../../assets/games/arena/rules.js');
const {decode,camera,Playback}=require('../../../assets/games/arena/netcode.js');
const {Drink,Lean,DrawBack,Ghost,CrossCut,Moon,Split}=Arena.shen;
const HIT=16,A=32,B=256,U=512,LOW=128,UP=64;
function battle(gap=95,id=0,side=0,wine=0){
  const m=new Arena.Match(...(side?[id,8]:[8,id]),581);
  m.tick=m.roundTick=160;
  const p=m.fighters[side],o=m.fighters[1-side];
  m.fighters[0].x=500-gap/2;m.fighters[1].x=500+gap/2;
  p.wine=wine;p.wineLeft=wine?300:0;
  function run(n,key=0,enemy=0){
    while(n--){m.input(side,key);m.input(1-side,enemy);m.step();}
  }
  return {m,p,o,run};
}
test('Shen selects route on stroke two, continues through guard, crosses only on contact',()=>{
  for(const side of [0,1])for(const route of [1,2,3]){
    const {p,o,run}=battle(94,0,side,1);
    run(17,HIT);run(1,HIT|(route===1?0:route===2?UP:side?2:1));run(44,HIT);
    assert.deepEqual([p.chain,p.route,o.maxHp-o.hp,p.rage],[4,route,[0,61,52,57][route],80]);
    assert.equal((p.x>o.x)!==!!side,route===3);
    if(route===2){
      assert.ok(p.y&&o.y);
      run(1,A);run(7);
      assert.equal(p.blades.length,4);assert.ok(p.cool);
      run(90);assert.equal(p.bladeMask,15);assert.equal(o.maxHp-o.hp,92);
    }
  }
  const b=battle(85,0,0,1);b.run(61,17,2);
  assert.equal(b.p.chain,4);assert.ok(b.p.x<b.o.x&&b.o.blocked);assert.equal(b.p.rage,0);
  const miss=battle(300);miss.run(61,HIT);assert.equal(miss.p.chain,1);
});
test('drinking is interruptible, edge-triggered and decays through both levels',()=>{
  const w=battle();w.run(1,B);w.run(4,0,HIT);w.run(32);assert.equal(w.p.wine,0);
  const {p,run}=battle();run(33,B);assert.deepEqual([p.pose,p.wine],[Drink,0]);
  run(1,B);assert.deepEqual([p.wine,p.wineLeft],[1,480]);run(151,B);assert.equal(p.wine,1);
  run(1);run(34,B);assert.deepEqual([p.wine,p.wineLeft],[2,300]);
  run(300);assert.deepEqual([p.wine,p.wineLeft],[1,240]);run(240);assert.equal(p.wine,0);
});
test('second drink starts 15 seconds on completion, leaving the counter independent',()=>{
  for(const side of [0,1]){
    const {p,run}=battle(480,0,side);
    run(1,B);run(149);assert.equal(p.altCool,1);
    run(1,B);assert.equal(p.pose,Drink);
    run(32);assert.deepEqual([p.wine,p.altCool],[1,118]);
    run(1);assert.deepEqual([p.wine,p.altCool,p.secretCool],[2,900,0]);
    run(1,LOW|B);assert.deepEqual([p.pose,p.altCool,p.secretCool],[Lean,899,150]);
    run(148);run(1,LOW|B);assert.notEqual(p.pose,Lean);
    run(1);run(1,LOW|B);assert.deepEqual([p.pose,p.altCool,p.secretCool],[Lean,748,150]);
    run(747);assert.deepEqual([p.wine,p.altCool,p.secretCool],[0,1,0]);
    run(1,B);assert.deepEqual([p.pose,p.altCool],[Drink,150]);
  }
  const {p,run}=battle(90);
  run(1,B);run(149);run(1,B);run(5,0,HIT);run(28);
  assert.deepEqual([p.wine,p.altCool],[1,117]);
});
test('shadow dash and optional second cut share cooldown and can be blocked',()=>{
  for(const block of [0,2]){
    const {p,o,run}=battle(220);run(1,A);assert.equal(p.pose,Ghost);
    run(11,2|A,block);assert.equal(p.x>o.x,!block);assert.equal(!!p.recut,!block);
    run(1);run(1,A);run(6);assert.equal(p.cool,221);
    if(!block)assert.deepEqual([p.pose,o.maxHp-o.hp],[CrossCut,35]);
  }
  const held=battle(210);held.run(50,A|2);
  assert.equal(held.o.maxHp-held.o.hp,16);assert.equal(held.p.recut,0);
});
test('drunken lean counters high strikes and loses to low attacks and grabs',()=>{
  for(const [id,key] of [[0,HIT],[0,HIT|LOW],[2,A]]){
    const {p,o,run}=battle(90,id,0,2);
    run(1,B|LOW);assert.equal(p.pose,Lean);run(15,0,key);
    assert.deepEqual([p.altCool,p.secretCool],[0,135]);
    if(key===HIT)assert.deepEqual([p.pose,p.hp,o.damage],[DrawBack,235,26]);
    else {run(4);assert.ok(p.hp<235);}
  }
});
test('moon trigger consumes both meters, requires confirmed opening, then knocks down once',()=>{
  for(const [range,guard] of [[240,0],[150,2],[600,0]]){
    const {p,o,run}=battle(range,0,0,2);p.rage=100;
    run(1,U|LOW,guard);assert.deepEqual([p.rage,p.wine,p.pose],[0,0,Moon]);
    run(20,0,guard);assert.equal(p.pose===Split,!guard&&range<300);
    run(45,0,guard);
    if(guard||range>300)assert.ok(o.hp>=263);
    else assert.deepEqual([o.maxHp-o.hp,o.pose,o.lock],[73,24,54]);
  }
  const s=battle();s.p.rage=100;s.run(1,U|LOW);assert.equal(s.p.rage,100);
});
test('river wave preserves wine, can be caught by a thunder barrier',()=>{
  for(const reflect of [false,true]){
    const {p,o,run}=battle(350,4,0,1);
    p.rage=100;if(reflect){o.barrier=90;o.barrierX=o.x-100;}
    run(1,U);run(38);assert.deepEqual([p.wine,p.waveLeft,o.maxHp-o.hp],[1,0,reflect?0:52]);
  }
});
test('Shen replay and mirrored wave use deterministic integer state',()=>{
  const {m,p,run}=battle(466,0,0,1);p.rage=100;run(18,U);
  const keys='route wine wineLeft recut originX shadowTick waveX waveDir waveLeft'.split(' ');
  const wire=structuredClone({...m,seat:0,shen:[keys.map(k=>p[k]),[]],
    strikes:[m.strikeSeed,...m.fighters.flatMap(f=>[f.chain,f.linkUntil,f.blow])],
    replay:{draws:0,extra:m.fighters.flatMap(f=>[f.orbDamage,f.pressureUntil,f.pressed]),edges:[]}});
  for(const k of keys)delete wire.fighters[0][k];
  const state=decode(wire),mirrored=camera(state,1);
  assert.equal(mirrored.fighters[0].waveX,1000-p.waveX);
  assert.equal(mirrored.fighters[0].waveDir,-1);
  assert.equal(decode({...wire,shen:[[],[]]}),null);
  const net=new Playback();net.ping=0;net.receive(state,0);
  const predicted=net.sample(142);assert.ok(predicted.tick>m.tick);
  run(predicted.tick-m.tick,U);
  for(const k of keys)assert.equal(predicted.fighters[0][k],p[k],k);
});
test('both seats earn full rage, drink twice and land Moon at the opening distance after a quick release',()=>{
  for(const side of [0,1]){
    const {m,p,o,run}=battle(470,0,side);
    const forward=side?1:2;
    run(62,forward);run(61,HIT);run(47); // four-hit string
    run(14,forward);run(7,HIT);run(22);
    run(180,3-forward);
    assert.deepEqual([p.rage,Math.abs(o.x-p.x)],[100,470]);
    run(1,B);run(150);run(1,B);run(36);
    assert.ok(p.canUlt&&p.wine===2);
    const hp=o.hp;
    run(1,LOW);
    m.input(side,LOW|U);
    run(1); // release both controls before the simulation advances
    assert.deepEqual([p.pose,p.wine,p.rage,p.altCool],[Moon,0,0,895]);
    run(19);assert.equal(p.pose,Split);
    run(60);assert.deepEqual([hp-o.hp,o.pose],[73,24]);
  }
});
test('Moon blade reaches 483 and still whiffs at 484, neutral ultimate keeps both drinks',()=>{
  for(const gap of [483,484]){
    const {p,o,run}=battle(gap,0,0,2);
    p.rage=100;run(1,LOW|U);run(80);
    assert.equal(o.maxHp-o.hp,gap===483?73:0);
  }
  const {p,run}=battle(470,0,0,2);
  p.rage=100;run(1,U);
  assert.deepEqual([p.pose,p.wine],[13,2]);
});
test('wine locks in four separate launches, only a clean fourth contact is empowered',()=>{
  for(const side of [0,1])for(const wine of [1,2])for(const gap of [64,470,900]){
    const {m,p,o,run}=battle(gap,0,side,wine);
    const origin=p.x;
    p.wineLeft=2;
    run(1,A|(gap===64?0:side?1:2));
    const castX=p.x;
    assert.equal(Math.abs(castX-origin),gap===64?0:6);
    run(6);
    assert.equal(p.wine,wine-1);
    assert.equal(p.blades.length,4);
    assert.equal(new Set(p.blades.map(b=>b.x)).size,4);
    const launches=[],damage=[];
    for(let n=0;n<94;n++){
      run(1);
      for(const b of p.blades)if(b.age===0)launches.push([b.slot,n]);
      if(o.hit===m.tick){
        damage.push(o.damage);
        assert.equal(o.impact,damage.length===4?Arena.Impact.critical:Arena.Impact.skill);
      }
    }
    assert.deepEqual(launches,[[0,11],[1,20],[2,29],[3,38]]);
    assert.deepEqual(damage,[7,7,7,19]);
    assert.equal(p.x,castX);
    assert.equal(p.bladeMask,15);
    assert.deepEqual(p.blades,[]);
  }
});
test('guarding one blade or dodging the volley prevents the fourth bonus',()=>{
  const a=battle(470,0,0,1);
  a.run(1,A);a.run(41,0,2);a.run(60);
  assert.deepEqual([a.p.bladeMask,a.o.maxHp-a.o.hp,a.o.damage],[14,22,7]);
  const b=battle(470,0,0,2);
  b.run(1,A);b.run(27);b.run(1,0,8);b.run(80);
  assert.equal(b.p.bladeMask,0);
  assert.equal(b.o.hp,b.o.maxHp);
});
test('water blades respect lightning reflection, hammer orbit and solo pause',()=>{
  const a=battle(470,4,0,1);
  a.o.barrier=95;a.o.barrierX=600;
  a.run(1,A);a.run(99);
  assert.deepEqual([a.p.maxHp-a.p.hp,a.o.hp,a.p.bladeMask],[28,a.o.maxHp,0]);
  const b=battle(470,2,0,1);
  b.o.pose=Arena.crag.ORBIT;
  b.run(1,A);b.run(99);
  assert.deepEqual([b.p.maxHp-b.p.hp,b.o.hp,b.p.bladeMask],[6,b.o.maxHp,0]);
  const c=battle(470,0,1,1);
  c.run(1,A);c.run(28);
  Arena.stopBot(c.m);c.run(90);
  assert.deepEqual(c.p.blades,[]);
  assert.equal(c.o.hp,c.o.maxHp);
});
test('compact snapshots and rollback retain in-flight swords and mirror only horizontal coordinates',()=>{
  const {m,p,run}=battle(470,0,0,2);run(1,A);run(41);
  const fields='route wine wineLeft recut originX shadowTick waveX waveDir waveLeft bladeMask bladeHit'.split(' ');
  const row=fields.map(k=>p[k]).concat(p.blades.flatMap(b=>[b.slot,b.age,b.x,b.y,b.vx,b.vy]));
  const wire=structuredClone({...m,seat:0,shen:[row,[]],
    strikes:[m.strikeSeed,...m.fighters.flatMap(f=>[f.chain,f.linkUntil,f.blow])],
    replay:{draws:0,extra:m.fighters.flatMap(f=>[f.orbDamage,f.pressureUntil,f.pressed]),edges:[]}});
  for(const k of [...fields,'blades'])delete wire.fighters[0][k];
  const state=decode(wire);
  assert.equal(state.fighters[0].bladeMask,1);
  assert.deepEqual(state.fighters[0].blades,p.blades);
  assert.deepEqual(camera(state,1).fighters[0].blades,p.blades.map(b=>({...b,x:1000-b.x,vx:-b.vx})));
  assert.equal(decode({...wire,shen:[row.slice(0,-1),[]]}),null);
  const seed=structuredClone(state.fighters[0].blades);
  const net=new Playback();net.ping=0;net.receive(state,0);
  const predicted=net.sample(185);
  assert.ok(predicted.tick>m.tick);
  run(predicted.tick-m.tick);
  assert.deepEqual(predicted.fighters[0].blades,p.blades);
  assert.equal(predicted.fighters[0].bladeMask,p.bladeMask);
  assert.deepEqual(state.fighters[0].blades,seed);
});
