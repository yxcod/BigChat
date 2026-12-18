const test=require('node:test');
const assert=require('node:assert/strict');
const Arena=require('../../../assets/games/arena/rules.js');
const {decode,camera,Playback}=require('../../../assets/games/arena/netcode.js');
const HIT=16,A=32,B=256,U=512,LOW=128,UP=64;
function duel(gap=94,side=0,id=0){
  const m=new Arena.Match(...(side?[id,10]:[10,id]),581);
  m.tick=m.roundTick=160;
  const p=m.fighters[side],o=m.fighters[1-side],hits=[];
  m.fighters[0].x=500-gap/2;m.fighters[1].x=500+gap/2;
  function run(n,key=0,enemy=0){
    while(n--){
      m.input(side,key);m.input(1-side,enemy);m.step();
      if(o.hit===m.tick)hits.push(o.damage);
    }
  }
  return {m,p,o,run,hits};
}
const {Theatre,Ensnared,SilkNet,Exchange}=Arena.qian;
test('Qianji confirms four contacts and selects the ender relative to either seat',()=>{
  for(const side of [0,1])for(const route of [0,1,2,3]){
    const {p,o,hits,run}=duel(174,side);
    run(49,HIT);run(13,HIT|[0,side?1:2,UP,LOW][route]);
    assert.deepEqual(hits,[9,10,11,[24,22,17,18][route]]);
    assert.deepEqual([p.route,p.rage,o.pose],[route,80,[24,15,14,24][route]]);
  }
  const miss=duel(175);miss.run(59,HIT);assert.equal(miss.p.chain,1);
  const guard=duel(70);guard.run(59,HIT,4);
  assert.equal(guard.o.blocked,true);assert.equal(guard.p.rage,0);
  assert.equal(guard.o.pose,2);assert.equal(guard.hits.length,4);
});
test('The puppet crosses even at point blank and attacks only at the deployed position',()=>{
  for(const gap of [64,300,388]){
    const {p,hits,run}=duel(gap);
    const home=p.x;
    run(24,A);
    assert.deepEqual(hits,[15]);assert.equal(p.dollX,home+344);
    run(10,HIT);assert.equal(p.x,home);
    assert.equal(hits.length,gap===64?1:2);
    run(218);assert.deepEqual([p.thread,p.dollX],[0,-1]);
    run(12,HIT);assert.equal(hits.length,2);
  }
});
test('Snares last 54 simulation frames, flanking grants damage, guard stops control',()=>{
  for(const flank of [true,false]){
    const {o,hits,run}=duel(flank?285:210);
    if(flank)run(25,A);
    run(13,B);assert.equal(hits.at(-1),flank?21:15);
    const at=o.x;
    run(53,0,1);assert.equal(o.pose,SilkNet);assert.equal(o.x,at);
    run(1,0,1);assert.notEqual(o.pose,SilkNet);
  }
  const blocked=duel(120);blocked.run(14,B,4);assert.equal(blocked.o.pose,2);
});
test('Exchange swaps only after wind-up and spends the net cooldown',()=>{
  for(const side of [0,1]){
    const {p,o,run,hits}=duel(239,side);
    run(26,A);const {x,dollX}=p;
    run(6,LOW|B);assert.deepEqual([p.pose,p.x],[Exchange,x]);
    run(1);assert.deepEqual([p.x,p.dollX],[dollX,x]);assert.equal(p.dir,Math.sign(o.x-p.x));
    run(27,B);assert.equal(p.altCool,387);assert.deepEqual(hits,[15]);
  }
});
test('Theatre requires a confirmed starter, deals 80 once, then releases both fighters',()=>{
  for(const side of [0,1]){
    const {p,o,hits,run}=duel(340,side);p.rage=100;
    run(16,U);assert.deepEqual([p.pose,o.pose],[Theatre,Ensnared]);
    run(113,0,A);assert.deepEqual(hits,[6,9,9,9,9,9,29]);
    assert.equal(o.pose,24);run(53);assert.equal(p.pose,0);assert.equal(o.pose,0);
  }
  for(const [gap,guard] of [[381,0],[210,4]]){
    const {p,o,run}=duel(gap);p.rage=100;run(20,U,guard);
    assert.notEqual(o.pose,Ensnared);assert.equal(p.rage,0);
  }
});
test('Optional puppet rows validate timer, position and mirror without mutating the source',()=>{
  const packet={fighters:[{id:10},{id:0}],qian:[[1,176,729],[]],strikes:[581,3,0,0,0,0,0]};
  const state=decode(packet);
  assert.equal(camera(state,1).fighters[0].dollX,271);assert.equal(state.fighters[0].dollX,729);
  for(const qian of [null,[],[[0,0,0],[]],[[4,0,-1],[]],[[1,253,323],[]],[[3,15,12],[]],[[3,15,98],[0]]])
    assert.equal(decode({...packet,qian}),null);
});
test('Rollback replays mid-swap, snare and the last theatre strike in both seats',()=>{
  for(const side of [0,1])for(const stage of ['exchange','net','slam']){
    const {m,p,run}=duel(250,side);
    if(stage==='slam'){p.rage=100;run(1,U);run(123);}
    else{run(27,A);run(stage==='exchange'?3:10,stage==='exchange'?LOW|B:B);}
    const fields=['route','thread','dollX'];
    const wire=structuredClone({...m,seat:side,
      qian:m.fighters.map(f=>f.id===10?fields.map(k=>f[k]):[]),
      strikes:[m.strikeSeed,...m.fighters.flatMap(f=>[f.chain,f.linkUntil,f.blow])],
      replay:{draws:0,extra:m.fighters.flatMap(f=>[f.orbDamage,f.pressureUntil,f.pressed]),edges:[]}});
    for(const key of fields)delete wire.fighters[side][key];
    const net=new Playback();net.ping=0;net.receive(decode(wire),0);
    const predicted=net.sample(205);
    assert.ok(predicted.tick>m.tick);
    run(predicted.tick-m.tick);
    for(const [i,f] of m.fighters.entries())
      for(const k of ['x','y','hp','pose','age',...(i===side?fields:[])])
        assert.equal(predicted.fighters[i][k],f[k],stage+' '+k);
  }
});
