const test=require('node:test');
const assert=require('node:assert/strict');
const Arena=require('../../../assets/games/arena/rules.js');
const {decode,camera}=require('../../../assets/games/arena/netcode.js');
const L=1,R=2,HIT=16,A=32,LOW=128,B=256,ULT=512;
function fight(distance=68,id=0){
  const m=new Arena.Match(7,id,43);
  m.tick=m.roundTick=150;
  m.fighters[0].x=220;m.fighters[1].x=220+distance;
  return m;
}
function run(m,ticks,key=0,other=0){
  while(ticks--){m.input(0,key);m.input(1,other);m.step();}
}
test('ground strums require release, even across repeated input, packet gaps or other buttons',()=>{
  const m=fight(),[p,o]=m.fighters;
  run(m,64,HIT);
  assert.deepEqual([o.hp,p.phrase,p.stacks,p.rage],[259,1,1,20]);
  for(let i=0;i<32;i++)m.step();
  run(m,1,HIT);
  p.cool=90;
  run(m,30,A|HIT);
  assert.equal(o.hp,259);
  run(m,1);run(m,1,HIT);
  assert.equal(o.hp,253);
});
test('the next tap can buffer once, no earlier than the 27-tick strum interval',()=>{
  const m=fight(),[p,o]=m.fighters;
  run(m,1,HIT);run(m,21);
  m.input(0,HIT);m.input(0,0);
  run(m,5);
  assert.deepEqual([p.phrase,o.hp],[1,259]);
  run(m,1);
  assert.deepEqual([p.phrase,o.hp],[2,253]);
  run(m,30);
  assert.equal(o.hp,253);
});
test('holding through the end of song cannot fire a stray ground strum',()=>{
  const m=fight(300),[p,o]=m.fighters;
  p.rage=100;
  run(m,1,ULT|HIT);run(m,280,HIT);
  assert.deepEqual([p.phrase,p.rage,p.pose,o.hp],[0,0,0,169]);
  run(m,1);run(m,1,HIT);
  assert.equal(p.phrase,1);
});
test('bot releases and presses again for each ground strum',()=>{
  const m=new Arena.Match(0,7,43);
  m.tick=m.roundTick=150;
  let mask=0;
  for(let t=0;t<94;t++){
    if(t%15===0)mask=Arena.bot(m,1);
    run(m,1,0,mask);
  }
  assert.equal(m.fighters[1].phrase,4);
});
test('Mengli strums are ranged, cycle on misses, and consume exactly four marks',()=>{
  const m=fight(),[p,o]=m.fighters;
  for(const [i,damage] of [6,6,7,21].entries()){
    if(i)run(m,26);
    run(m,1,HIT);
    assert.deepEqual([p.phrase,p.stacks,o.damage],[i+1,(i+1)%4,damage]);
  }
  assert.deepEqual([p.rage,o.pose,o.lock,o.hp],[80,15,30,225]);
  run(m,30);assert.equal(o.pose,0);
  const far=fight(720);
  for(let t=0;t<82;t++)run(far,1,t%27?0:HIT);
  assert.equal(far.fighters[0].phrase,4);
  assert.equal(far.fighters[0].rage,0);
  assert.equal(far.fighters[1].hp,265);
  run(m,1,HIT);run(m,119);assert.equal(p.stacks,1);
  run(m,1);assert.equal(p.stacks,0);
});
test('four ordinary blocks exhaust Mengli, guarded airborne salvos detonate twice without fatigue',()=>{
  const n=fight(135);
  for(let t=0;t<94;t++)run(n,1,t%27?0:HIT,R);
  assert.ok(n.fighters[0].fatigue>0);
  assert.equal(n.fighters[0].stacks,0);
  const m=fight(280),[p,o]=m.fighters;
  p.rage=100;
  const stuns=[];
  for(let i=0;i<240;i++){
    run(m,1,HIT|(i?0:ULT),R);
    assert.deepEqual([p.pose,p.fatigue,p.pressure,p.rage],[13,0,0,0]);
    if(o.pose===15&&!o.age)stuns.push([o.damage,o.lock]);
  }
  assert.deepEqual(stuns,[[11,60],[11,60]]);
  run(m,1);assert.equal(p.pose,0);
});
test('delayed ultimate shots retain block marks after landing without touching pressure',()=>{
  const m=fight(500),[p,o]=m.fighters;
  p.rage=100;run(m,1,ULT);run(m,238);run(m,1,HIT);
  assert.equal(p.waves[0].kind,5);
  run(m,1);assert.equal(p.land,18);
  run(m,25,0,R);
  assert.deepEqual([p.stacks,p.pressure,p.fatigue,o.damage],[1,0,0,1]);
});
test('healing is stationary, capped, and halved for opponents. Dissonance pulses four times',()=>{
  const m=fight(),[p,o]=m.fighters;
  p.hp=o.hp=200;run(m,120,B);
  assert.deepEqual([p.hp,o.hp],[224,212]);
  run(m,1,LOW|B);assert.equal(p.fieldLeft,0);
  const a=fight(),[x,y]=a.fighters;
  x.hp=249;y.hp=264;run(a,120,B);assert.deepEqual([x.hp,y.hp],[250,265]);
  const b=fight(),[c,d]=b.fighters;
  run(b,1,LOW|B);run(b,119);
  assert.deepEqual([c.altCool,c.stacks,d.pose,d.hp,d.lock],[361,0,15,235,30]);
  const v=fight(),[player,enemy]=v.fighters;
  player.hp=enemy.hp=200;run(v,1,B);run(v,119,R,R);
  assert.equal(player.fieldX,220);
  assert.ok(player.hp<224&&enemy.hp<212);
});
test('back + ward captures the departure point and bursts after 30 ticks with shared cooldown',()=>{
  const m=fight(),[p,o]=m.fighters;
  run(m,1,L|A);
  assert.deepEqual([p.echoX,p.x,p.ward,p.cool,o.hp],[220,92,60,240,265]);
  run(m,29);assert.equal(o.hp,265);
  run(m,1,A);assert.deepEqual([o.hp,p.stacks,p.cool],[253,1,210]);
  run(m,30);assert.equal(p.ward,0);
  const v=fight(),[x,y]=v.fighters;
  run(v,1,A);
  assert.deepEqual([y.x,y.hp,x.stacks],[400,253,1]);
  run(v,8);y.x=x.x+68;run(v,4,0,HIT);
  assert.equal(x.damage,7);
});
test('both landings push once, and the 48th frame consumes three marks on point-blank release',()=>{
  for(const early of [true,false]){
    const m=fight(),[p,o]=m.fighters;
    p.rage=100;run(m,1,ULT);
    run(m,early?47:239,early?HIT|LOW:0);
    assert.equal(p.pose,13);assert.equal(o.hp,265);
    p.stacks=3;p.markTicks=99;
    run(m,1,early?HIT|LOW:0);
    assert.deepEqual([p.land,p.y,p.pose,p.fatigue,o.x,o.hp],[18,0,0,0,400,early?214:253]);
    assert.equal(p.stacks,early?0:3);
    assert.equal(o.damage,early?51:12);
    assert.equal(o.pose,early?14:7);
    run(m,17);assert.equal(o.hp,early?214:253);
  }
});
test('charge cancels on release and hovering takes reduced damage without interruption',()=>{
  const m=fight(),[p]=m.fighters;
  p.rage=100;run(m,1,ULT);run(m,32,LOW|HIT,HIT);
  assert.equal(p.pose,13);assert.equal(p.hp,250-3-4);
  assert.equal(p.x,220);assert.equal(p.charge,32);
  run(m,1);assert.equal(p.charge,0);
  run(m,1,HIT);assert.equal(p.shotWait,30);
});
test('music snapshots mirror world objects, reject truncated waves and preserve prediction seeds',()=>{
  const m=fight(520),row=[2,300,56,220,27,370,98,1,0,0,0,2,95,278,1,2,592];
  const packet={fighters:m.fighters,music:[row,[]]};
  const state=decode(packet),other=camera(state,1).fighters[0];
  assert.deepEqual([other.fieldX,other.echoX,other.waves[0].x,other.waves[0].dir],[630,780,722,-1]);
  Object.assign(m.fighters[0],state.fighters[0]);run(m,4);
  assert.equal(state.fighters[0].waves[0].x,278);
  assert.equal(decode({...packet,music:[row.slice(0,-1),[]]}),null);
});
