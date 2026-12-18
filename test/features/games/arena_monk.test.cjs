const test=require('node:test');
const assert=require('node:assert/strict');
const Arena=require('../../../assets/games/arena/rules.js');
const {camera,decode,Playback}=require('../../../assets/games/arena/netcode.js');
const L=1,R=2,JUMP=8,HIT=16,A=32,LOW=128,B=256,ULT=512;
const {YIELD,TRANSFER,DIVE,RETURN,GATHER,RIPOSTE,HEAVEN,Golden}=Arena.monk;
function fight(gap=94,enemy=0,side=0){
  const m=new Arena.Match(...(side?[enemy,5]:[5,enemy]),324);
  m.tick=m.roundTick=160;
  m.fighters[0].x=500-gap/2;m.fighters[1].x=500+gap/2;
  function run(n,key=0,other=0){
    while(n--){m.input(side,key);m.input(1-side,other);m.step();}
  }
  return {m,p:m.fighters[side],o:m.fighters[1-side],run};
}
test('monk: confirmed palms, tap, reverse throw and both stages of held release on either side',()=>{
  for(const side of [0,1])for(const route of [1,2,3,4]){
    const {p,o,run}=fight(98,0,side);
    for(let j=0;j<3;j++){run(1,HIT);run(18);}
    assert.deepEqual([p.chain,o.maxHp-o.hp,p.rage],[3,34,60]);
    run([0,1,1,18,37][route],HIT|(route===2?(side?R:L):0));
    run(10);
    assert.deepEqual([p.route,p.chain,o.maxHp-o.hp,o.blow,p.rage],[route,4,[0,60,52,62,69][route],4,80]);
    if(route===2)assert.ok((side?p.x<o.x:p.x>o.x)&&o.pose===24&&o.lock===48);
    if(route===4)assert.ok(o.y>0&&o.pose===14);
  }
});
test('holding from the opener gives a straight finish, misses never grant a fourth palm',()=>{
  const s=fight();s.run(67,HIT);
  assert.deepEqual([s.p.route,s.o.damage,s.o.lock],[1,26,42]);
  const miss=fight(250);miss.run(90,HIT);
  assert.equal(miss.p.chain,1);assert.equal(miss.p.rage,0);
});
test('fully charged palm breaks ordinary guard and can be interrupted during windup',()=>{
  for(const block of [true,false]){
    const {p,o,run}=fight(72);
    run(55,HIT);run(2);run(2,HIT);
    assert.equal(p.pose,GATHER);
    run(block?45:7,HIT,block?R:HIT);
    if(block)assert.deepEqual([o.blocked,o.damage,o.lock,o.pose],[false,18,30,15]);
    else assert.ok(p.hp<p.maxHp&&o.maxHp-o.hp===34);
  }
});
test('perfect retreat is a single-use window, grants zen and supports a fresh karma strike',()=>{
  const {p,o,run}=fight();
  run(4,L,HIT);
  assert.deepEqual([p.hp,p.zen,p.rest,p.karma,p.redirect],[290,1,72,30,15]);
  run(1,HIT);run(4);
  assert.deepEqual([p.pose,p.karma,o.damage,o.lock,p.cool],[RETURN,0,20,30,0]);
  const late=fight(76);late.run(16,L);late.run(4,L,HIT);
  assert.ok(late.p.blocked&&late.p.hp<290&&late.p.zen===0);
  const held=fight(76);held.run(4,L,HIT);held.run(12,L);held.run(5,L,HIT);
  assert.ok(held.p.blocked&&held.p.zen===1&&held.p.hp<290);
});
test('counter scales by incoming strength, transfers exchange sides, and air dive uses the same cooldown',()=>{
  for(const key of [A,L|A]){
    const {p,o,run}=fight();p.zen=3;run(1,key,HIT);
    assert.deepEqual([p.pose,p.cool,p.zen],[key===A?YIELD:TRANSFER,300,0]);
    run(4);assert.deepEqual([p.pose,o.damage,o.lock],[RIPOSTE,key===A?21:20,48]);
    assert.equal(p.x>o.x,key!==A);assert.equal(o.pose,key===A?15:24);
    run(25);run(1,A|JUMP);assert.notEqual(p.pose,DIVE);
  }
  const air=fight(161);air.run(1,JUMP);air.run(11);air.run(1,A);
  assert.equal(air.p.pose,DIVE);air.run(18);
  assert.deepEqual([air.o.damage,air.o.pose,air.o.lock],[24,24,36]);
});
test('active parry reflects one incoming fireball and ends immediately, no passive gain',()=>{
  const {p,o,run}=fight(300);
  run(22,A,LOW|A);
  assert.equal(p.pose,RIPOSTE);assert.ok(p.mirrorX>=0);
  run(16);assert.deepEqual([p.hp,p.zen,o.damage,o.orb,p.mirrorX],[290,0,18,-1,-1]);
});
test('beads immobilize without silencing attacks and recall once with optional explosion',()=>{
  for(const zen of [0,3]){
    const {p,o,run}=fight(300);p.zen=zen;
    run(20,B);const duration=zen?96:72;
    assert.deepEqual([o.gust,o.damage,p.zen],[duration,16,0]);
    const x=o.x;run(5,L,L|JUMP);assert.equal(o.x,x);assert.equal(o.y,0);
    run(1,0,HIT);assert.equal(o.pose,4);
    run(duration-6);
    assert.deepEqual([o.gust,o.maxHp-o.hp],[0,zen?37:25]);
    run(20);assert.equal(o.maxHp-o.hp,zen?37:25);
  }
});
test('golden form lasts 360 ticks, halves incoming palms, prevents flinch and amplifies outgoing damage',()=>{
  const {p,o,run}=fight();
  p.rage=100;run(1,ULT);run(24);run(4,0,HIT);
  assert.deepEqual([p.buff,p.zen,p.hp,p.pose],[Golden,3,284,0]);
  run(5,HIT);assert.equal(o.damage,13);
  run(326);assert.equal(p.buff,Golden);run(1);assert.equal(p.buff,0);
});
test('heaven palm fixes a ground warning for 36 ticks and can be avoided',()=>{
  for(const dodge of [false,true]){
    const {p,o,run}=fight(275,3);
    p.rage=100;run(1,ULT);run(25);run(1,ULT|LOW);
    assert.deepEqual([p.pose,p.buff,p.palm,p.palmX,p.zen],[HEAVEN,0,49,o.x,0]);
    run(35,0,dodge?L:0);assert.equal(o.hp,o.maxHp);
    run(1);
    assert.equal(o.damage,dodge?0:64);
    if(!dodge)assert.deepEqual([o.pose,o.lock],[24,60]);
  }
});
test('mirrored and replayed snapshots retain live beads, original knockback and perfect timers',()=>{
  const {p,m,run}=fight(430);
  run(11,B);
  const fields='gust route zen fadeZen perfect rest karma borrow redirect focus bead beadDir range beadPower cage mirrorX mirrorDir mirrorDamage palmX palm palmPower'.split(' ');
  const wire=structuredClone({...m,seat:0,
    strikes:[m.strikeSeed,...m.fighters.flatMap(f=>[f.chain,f.linkUntil,f.blow])],
    monk:[fields.map(k=>p[k]),[0]],
    replay:{draws:0,extra:m.fighters.flatMap(f=>[f.orbDamage,f.pressureUntil,f.pressed]),edges:[]}});
  delete wire.fighters[0].monkKit;
  for(const k of fields)delete wire.fighters[0][k];
  const state=decode(wire),mirrored=camera(state,1);
  assert.equal(mirrored.fighters[0].bead,1000-p.bead);
  assert.equal(mirrored.fighters[0].beadDir,-1);
  assert.equal(decode({...wire,monk:[[0],[0]]}),null);
  const net=new Playback();net.ping=0;net.receive(state,0);
  const predicted=net.sample(142);assert.ok(predicted.tick>m.tick);
  run(predicted.tick-m.tick,B);
  for(const k of fields)assert.equal(predicted.fighters[0][k],p[k],k);
  const old=fight();old.p.monkKit=false;old.run(1,A);
  assert.equal(old.p.pose,6);assert.equal(old.p.cool,195);
});
