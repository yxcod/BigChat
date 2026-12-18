const test=require('node:test');
const assert=require('node:assert/strict');
const Arena=require('../../../assets/games/arena/rules.js');
const {decode,camera,Playback}=require('../../../assets/games/arena/netcode.js');
const HIT=16,A=32,B=256,U=512,LOW=128,UP=64;
function duel(gap=94,side=0,id=0){
  const m=new Arena.Match(...(side?[id,9]:[9,id]),581);
  m.tick=m.roundTick=160;
  const p=m.fighters[side],o=m.fighters[1-side],hits=[];
  m.fighters[0].x=500-gap/2;m.fighters[1].x=500+gap/2;
  function run(n,key=0,enemy=0){
    while(n--){
      m.input(side,key);m.input(1-side,enemy);m.step();
      if(o.hit===m.tick)hits.push(o.damage);
    }
  }
  function charge(){p.bells=4;p.bellFade=180;}
  return {m,p,o,run,charge,hits};
}
test('Ling selects on kick two, confirms all four hits and can follow the launcher',()=>{
  for(const side of [0,1])for(const route of [1,2,3]){
    const {p,o,hits,run}=duel(94,side);
    run(15,HIT);run(1,HIT|[0,0,UP,LOW][route]);run(36,HIT);
    assert.deepEqual(hits,[9,10,11,[0,23,16,18][route]]);
    assert.deepEqual([p.route,p.bells,p.rage,o.pose],[route,4,80,[0,15,14,24][route]]);
    assert.equal((p.x>o.x)!==!!side,route===3);
    if(route===2){
      run(20,B);assert.equal(p.pose,Arena.ling.Plunge);
      run(21,B);assert.equal(p.y,0);assert.equal(hits.at(-1),18);
    }
  }
  const miss=duel(360);miss.run(52,HIT);assert.equal(miss.p.chain,1);
  const guard=duel(84);guard.run(52,HIT|2,2);assert.equal(guard.p.bells,0);
});
test('Ling pulls for 16 steps then binds movement only for 72, in either seat',()=>{
  for(const side of [0,1]){
    const {p,o,run}=duel(358,side);
    run(14,A);assert.equal(o.tether,88);
    run(16);assert.equal(Math.abs(p.x-o.x),84);assert.equal(o.tether,72);
    run(1,0,side?1:2);assert.equal(o.pose,2);
    run(1,0,HIT);assert.equal(o.pose,4);
    run(69,0,8);assert.deepEqual([o.tether,o.x,o.y],[1,o.pullTo,0]);
    run(2,0,8);assert.ok(o.y>0);assert.equal(o.tether,0);
  }
  const far=duel(362);far.run(14,A);assert.equal(far.o.tether,0);
});
test('Ling low trip shares pull cooldown and full bells defeat ordinary guard only',()=>{
  for(const key of [A,LOW|A])for(const power of [0,1]){
    const {p,o,run,charge}=duel(250);if(power)charge();
    run(14,key,2);
    assert.deepEqual([p.cool,p.ringPower,p.bells,o.blocked],[407,power,0,!power]);
    if(power)assert.ok(key===A?o.tether===88:o.pose===24);
    run(18,key^LOW);assert.equal(p.cool,389);assert.equal(p.pose,0);
  }
  const jump=duel(185);jump.run(14,LOW|A,8);assert.equal(jump.hits.length,0);
  const guard=duel(180,0,2);guard.charge();guard.o.buff=Arena.crag.Rage;guard.o.buffLeft=220;
  guard.run(14,A,2);assert.deepEqual([guard.hits,guard.o.tether],[[0],0]);
});
test('Ling five kicks reach 245, and tether plus full bells each add two',()=>{
  for(const tether of [0,1])for(const power of [0,1]){
    const {p,o,run,charge,hits}=duel(tether?332:245);
    if(tether){run(14,A);run(19);hits.length=0;}
    if(power)charge();
    run(47,B);
    assert.equal(p.kicks,5+2*tether+2*power);
    assert.deepEqual(hits,[...Array(p.kicks-1).fill(5),12+4*power]);
    assert.equal(o.tether,0);assert.equal(p.altCool,284);
    run(10,B|8);assert.notEqual(p.pose,Arena.ling.Plunge);
  }
  const air=duel(150);air.run(1,8);air.run(9);air.run(25,B);
  assert.deepEqual([air.hits,air.o.pose,air.p.y],[[5,5,5,5,14],24,0]);
  air.run(20,B);assert.equal(air.p.altCool,286);assert.notEqual(air.p.pose,11);
});
test('Ling charge decays after three seconds and then once per second',()=>{
  const {run,p,charge}=duel();charge();run(179);assert.equal(p.bells,4);
  run(1);assert.equal(p.bells,3);run(60);assert.equal(p.bells,2);
  run(120);assert.deepEqual([p.bells,p.bellFade],[0,0]);
});
test('Ling ultimate requires the initial catch, eight air impacts, then slam and optional burst',()=>{
  for(const powered of [0,1])for(const side of [0,1]){
    const {run,p,o,hits,charge}=duel(316,side);p.rage=100;if(powered)charge();
    run(15,U);assert.deepEqual([p.pose,o.pose],[Arena.ling.Petals,Arena.ling.Suspended]);
    run(37);assert.ok(p.y>0&&o.y>0);run(94);
    assert.deepEqual(hits,[6,...Array(8).fill(6),26,...powered?[10]:[]]);
    assert.deepEqual([o.pose,o.y,p.y,p.rage,p.bells],[24,0,0,0,0]);
    run(12);assert.equal(p.pose,0);
  }
  for(const [range,block] of [[395,0],[300,2]]){
    const {run,p,o}=duel(range);p.rage=100;run(15,U,block);
    assert.notEqual(o.pose,Arena.ling.Suspended);assert.equal(p.rage,0);
  }
});
test('Ling optional wire rows validate and mirror the pull destination',()=>{
  const packet={fighters:[{id:9},{id:0}],ling:[[0,0,3,4,173,1,7],[65,438]],strikes:[581,3,0,0,0,0,0]};
  const state=decode(packet);
  assert.equal(state.fighters[0].bells,4);assert.equal(state.fighters[0].kicks,7);
  assert.equal(camera(state,1).fighters[1].pullTo,562);assert.equal(state.fighters[1].pullTo,438);
  for(const ling of [null,[],[[0],[0,0]],[[0,0,0,5,0,1,5],[0,0]],[[0,0,0,0,0,0,5],[89,438]]])
    assert.equal(decode({...packet,ling}),null);
});
test('Ling rollback resumes mid-pull, mid-flurry and before the powered landing in either seat',()=>{
  for(const side of [0,1])for(const stage of ['pull','flurry','slam']){
    const {m,p,run,charge}=duel(310,side);
    if(stage==='slam'){charge();p.rage=100;run(1,U);run(134);}
    else{
      run(1,A);run(15);
      if(stage==='flurry'){run(17);run(1,B);run(10);}
    }
    const fields='tether pullTo route bells bellFade ringPower kicks'.split(' ');
    const wire=structuredClone({...m,seat:side,
      ling:m.fighters.map(f=>fields.slice(0,f.id===9?7:2).map(k=>f[k])),
      strikes:[m.strikeSeed,...m.fighters.flatMap(f=>[f.chain,f.linkUntil,f.blow])],
      replay:{draws:0,extra:m.fighters.flatMap(f=>[f.orbDamage,f.pressureUntil,f.pressed]),edges:[]}});
    for(const f of wire.fighters)for(const k of fields.slice(0,f.id===9?7:2))delete f[k];
    const state=decode(wire),net=new Playback();
    net.ping=0;net.receive(state,0);
    const predicted=net.sample(205);
    assert.ok(predicted.tick>m.tick);
    run(predicted.tick-m.tick);
    for(const [i,f] of m.fighters.entries()){
      for(const k of ['x','y','hp','pose','age',...fields.slice(0,f.id===9?7:2)])
        assert.equal(predicted.fighters[i][k],f[k],stage+' '+k);
    }
  }
});
