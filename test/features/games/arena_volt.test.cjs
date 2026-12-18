const test=require('node:test');
const assert=require('node:assert/strict');
const Arena=require('../../../assets/games/arena/rules.js');
const {camera,decode,Playback}=require('../../../assets/games/arena/netcode.js');
const L=1,R=2,HIT=16,A=32,UP=64,LOW=128,B=256,ULT=512;
function fight(gap=100,enemy=0,seat=0){
  const m=new Arena.Match(...(seat?[enemy,4]:[4,enemy]),17);
  m.tick=m.roundTick=160;
  m.fighters[0].x=500-gap/2;m.fighters[1].x=500+gap/2;
  function run(frames,keys=0,other=0){
    while(frames--){m.input(seat,keys);m.input(1-seat,other);m.step();}
  }
  return {m,p:m.fighters[seat],o:m.fighters[1-seat],run};
}
test('volt fourth input selects straight, launch or retreat from either seat',()=>{
  for(const seat of [0,1])for(const route of [1,2,3]){
    const {p,o,run}=fight(100,0,seat),back=seat?R:L;
    run(1,HIT);run(16);run(1,HIT);run(16);run(1,HIT);run(15);
    assert.deepEqual([p.chain,p.cells,o.maxHp-o.hp],[3,3,31]);
    const x=p.x;
    if(route===3)run(4,back); // A slight lead on the joystick must not break the link.
    run(1,HIT|[0,0,UP,back][route]);run(16);
    assert.deepEqual([p.route,p.chain,o.blow,o.damage,p.rage],[route,4,4,[0,23,16,18][route],80]);
    if(route===1)assert.equal(o.lock,36);
    if(route===2)assert.ok(o.y>0);
    if(route===3)assert.ok(Math.abs(p.x-x)>120);
  }
});
test('guard advances the string but gives no cells or control, misses break it',()=>{
  const {p,o,run}=fight();
  run(59,HIT,R);
  assert.deepEqual([p.chain,p.cells,p.rage,o.blocked,o.lock],[4,0,0,true,0]);
  const far=fight(400);far.run(59,HIT);
  assert.deepEqual([far.p.chain,far.p.cells,far.o.damage],[1,0,0]);
});
test('cells decay five seconds after contact then one per second',()=>{
  const {p,run}=fight();run(38,HIT);run(299);assert.equal(p.cells,3);
  run(1);assert.equal(p.cells,2);run(120);assert.equal(p.cells,0);
});
test('charged dash extends range and hits twice, recovery shares the counter timer',()=>{
  const normal=fight(360);normal.run(27,A);assert.equal(normal.o.damage,0);
  const {p,o,run}=fight(360);p.cells=3;run(27,A);
  assert.deepEqual([p.cells,o.maxHp-o.hp,o.lock],[0,28,24]);
  run(1,L|A);assert.notEqual(p.pose,Arena.volt.COUNTER);assert.equal(p.cool,183);
});
test('counter catches a live fireball, only full charge sends it back',()=>{
  for(const charge of [0,3]){
    const {p,o,run}=fight(270);p.cells=charge;
    run(charge?20:26,L|A,LOW|A);
    assert.deepEqual([p.parry,p.cells,p.shots.length,o.orb],[12,charge?0:2,charge?1:0,-1]);
    run(18);
    assert.deepEqual([p.hp,o.maxHp-o.hp],[p.maxHp,charge?18:0]);
  }
});
test('thunder stake slows, shares the cannon timer, and detonates on fist contact',()=>{
  const {p,o,run}=fight(191);run(9,LOW|B);
  assert.deepEqual([p.rod,o.shock,o.damage],[240,2,3]);run(17);run(1,B);
  assert.equal(p.altCool,214);assert.notEqual(p.pose,11);
  run(9,A);assert.deepEqual([p.rod,p.detonate,o.lock],[0,15,30]);
  run(4);assert.equal(o.maxHp-o.hp,33);
  for(const cells of [0,3]){
    const m=fight(200);m.p.cells=cells;m.run(28,B);m.run(1,LOW|B);
    assert.deepEqual([m.o.damage,m.p.cells,m.p.rod],[cells?29:17,0,0]);
  }
});
test('overload extends jabs without double hits and expires after six seconds',()=>{
  for(const gap of [80,300]){
    const {p,o,run}=fight(gap);p.rage=100;run(1,ULT);run(18);
    assert.deepEqual([p.buff,p.cells],[Arena.volt.Overload,3]);
    run(1,HIT);run(25);assert.equal(o.maxHp-o.hp,gap===80?9:8);
    run(315);assert.equal(p.buff,Arena.volt.Overload);run(1);assert.equal(p.buff,0);
  }
});
test('judgment locks after both moves and gives 24 ticks to exit the warning',()=>{
  for(const seat of [0,1])for(const dodge of [false,true]){
    const {p,o,run}=fight(285,0,seat);p.rage=100;run(1,ULT);run(20);
    run(1,LOW|ULT,seat?R:L);
    assert.deepEqual([p.aim,p.bolt,p.buff,p.cells],[o.x,37,0,0]);
    run(23,0,dodge?(seat?R:L):0);assert.equal(o.hp,o.maxHp);
    run(1);assert.equal(o.maxHp-o.hp,dodge?0:51);
  }
});
test('snapshot mirrors both fists, predicts without mutating the seed and preserves legacy moves',()=>{
  const {m,run}=fight(560,4);
  m.fighters.forEach(f=>f.cells=3);
  run(1,L|A,R|A);run(8);
  run(12,B,B);
  const fields='shock route cells decay amped repeat rodX rod detonate aim bolt force parry barrierX barrier'.split(' ');
  const wire=structuredClone({...m,seat:1,
    strikes:[m.strikeSeed,...m.fighters.flatMap(f=>[f.chain,f.linkUntil,f.blow])],
    volt:m.fighters.map(f=>[...fields.map(k=>f[k]),...f.shots.flatMap(s=>[s.x,s.dir,s.kind,s.damage])]),
    replay:{draws:0,extra:m.fighters.flatMap(f=>[f.orbDamage,f.pressureUntil,f.pressed]),edges:[]}});
  for(const f of wire.fighters){delete f.voltKit;delete f.shots;for(const k of fields)delete f[k];}
  const decoded=decode(wire),mirror=camera(decoded,1);
  const seed=structuredClone(decoded.fighters[1].shots);
  assert.equal(mirror.fighters[1].barrierX,1000-m.fighters[1].barrierX);
  assert.equal(mirror.fighters[1].shots[0].x,1000-seed[0].x);
  assert.equal(mirror.fighters[1].shots[0].dir,1);
  assert.equal(decode({...wire,volt:[[0],[0]]}),null);
  const net=new Playback();net.ping=0;net.receive(decoded,0);
  const predicted=net.sample(135);assert.ok(predicted.tick>m.tick);run(predicted.tick-m.tick,B,B);
  for(const i of [0,1])for(const k of ['shots','barrier','barrierX'])
    assert.deepEqual(predicted.fighters[i][k],m.fighters[i][k]);
  assert.deepEqual(decoded.fighters[1].shots,seed);
  const old=fight();old.p.voltKit=false;old.run(1,LOW|A);
  assert.equal(old.p.pose,12);assert.equal(Arena.movesFor(old.p)[1].name,'电弧');
});

test('charged seal is stationary, reflects multiple live salvos and allows firing through it on both seats',()=>{
  for(const seat of [0,1]){
    const {p,o,run}=fight(312,7,seat);
    p.cells=3;o.rage=100;
    run(1,(seat?R:L)|A,ULT);
    const x=p.barrierX;
    assert.deepEqual([p.barrier,p.cells,p.cool],[90,0,210]);
    let returns=0;
    for(let i=1;i<90;i++){
      run(1,i===10?B:0,HIT);
      if(i===10)assert.equal(p.pose,11);
      if(p.parry===12)returns++;
      assert.equal(p.barrierX,x);
    }
    assert.deepEqual([returns,p.hp,o.maxHp-o.hp,p.barrier],[3,p.maxHp,15,1]);
    run(1);assert.deepEqual([p.barrier,p.barrierX],[0,0]);
    run(30,0,HIT);assert.ok(p.hp<p.maxHp);
  }
});
test('seal lets the other fighter cross and attack at close range, normal counter ends after 30 ticks',()=>{
  const {p,o,run}=fight(312);p.cells=3;
  run(1,L|A);const x=p.barrierX;
  run(64,0,L);
  assert.ok(o.x<x&&o.x>p.x&&p.barrier>0);
  assert.deepEqual([o.hp,o.shock,o.lock],[o.maxHp,0,0]);
  run(8,0,HIT);assert.ok(p.hp<p.maxHp&&p.barrier>0);
  const normal=fight();normal.run(1,L|A);normal.run(29);
  assert.equal(normal.p.pose,Arena.volt.COUNTER);normal.run(1);
  assert.deepEqual([normal.p.pose,normal.p.barrier],[0,0]);
});
test('a charged seal intercepts both flying swallows, ice and opposing fists but never loops returns',()=>{
  for(const id of [1,3,4]){
    const {p,o,run}=fight(350,id);p.cells=3;
    run(1,L|A,id===1?A:B);
    let returns=0;
    for(let i=0;i<55;i++){run(1);if(p.parry===12)returns++;}
    assert.deepEqual([returns,p.hp],[id===3?2:1,p.maxHp]);
    assert.ok(o.hp<o.maxHp);
  }
  const {p,o,run}=fight(380,4);p.cells=o.cells=3;
  run(1,L|A,R|A);run(10);run(1,B);run(49);
  assert.deepEqual([p.shots,o.shots,p.hp,o.hp],[[],[],p.maxHp,o.maxHp]);
});
test('stake stuns only on creation, then reduces walking to 40% without refreshing control',()=>{
  const {p,o,run}=fight(191);run(9,LOW|B);
  assert.deepEqual([o.lock,o.pose,o.damage,o.x],[30,15,3,p.rodX]);
  const x=o.x;
  run(29,0,L);assert.equal(o.x,x);
  run(10,0,L);
  assert.deepEqual([x-o.x,o.pose,o.maxHp-o.hp],[20,1,6]);
  const late=fight(325);late.run(9,LOW|B);late.run(30,0,L);
  assert.deepEqual([late.o.pose,late.o.damage,late.o.shock],[1,3,2]);
  const guard=fight(191);guard.run(9,LOW|B,R);
  assert.deepEqual([guard.o.pose,guard.o.lock,guard.o.shock],[2,0,0]);
});
test('judgment samples height on impact, doubles before the song reduction, and leaves armor intact',()=>{
  for(const mode of ['jump','land','song','ground']){
    const {p,o,run}=fight(285,mode==='song'?7:0);p.rage=o.rage=100;
    run(1,ULT,mode==='song'?ULT:0);
    run(11);run(1,0,mode==='land'?8:0);run(8);run(1,LOW|ULT);
    if(mode==='land')assert.ok(o.y>0);
    run(23);run(1,0,mode==='jump'?8:0);
    assert.equal(o.damage,mode==='jump'?102:mode==='song'?31:51,mode);
    if(mode==='song')assert.ok(o.pose===13&&o.y>0);
  }
});
