const test=require('node:test');
const assert=require('node:assert/strict');
const Arena=require('../../../assets/games/arena/rules.js');
const {decode}=require('../../../assets/games/arena/netcode.js');
const {PULLED,VOLLEY,ORBIT,Rage}=Arena.crag;
const GUARD=4,JUMP=8,HIT=16,A=32,B=256,ULT=512;
function fight(distance=110,id=0,seed=1){
  const m=new Arena.Match(2,id,seed);
  m.roundTick=m.tick=Arena.countdown;
  m.fighters[1].x=m.fighters[0].x+distance;
  return m;
}
function run(m,n,a=0,b=0){
  while(n--){m.input(0,a);m.input(1,b);m.step();}
}
function rage(f,n=300){f.buff=Rage;f.buffLeft=n;}

test('all hammer routes retain their roll across a string and stop at the fourth hit',()=>{
  const routes=new Set();
  for(let seed=1;seed<=60;seed++){
    const m=fight(120,0,seed),[p,o]=m.fighters;
    run(m,1,HIT);
    const route=p.route;routes.add(route);
    run(m,80,HIT);
    assert.deepEqual([p.route,p.chain,p.rage,o.maxHp-o.hp,o.pose],
      [route,4,80,58,[null,Arena.blaze.REELING,14,Arena.blaze.KNOCKED][route]]);
    run(m,20,HIT);
    assert.equal(p.chain,1);
  }
  assert.equal(routes.size,3);
  const m=fight(74),[p,o]=m.fighters;
  run(m,81,HIT,GUARD);
  assert.deepEqual([p.chain,p.rage,o.pose,o.blocked,p.fatigue],[4,0,2,true,30]);
  const miss=fight(255);
  run(miss,26,HIT);
  assert.equal(miss.fighters[0].chain,1);
});
test('hammer normals hit once through 210 on either side, in all routes and both forms',()=>{
  for(const route of [1,2,3])for(const chain of [1,2,3,4])for(const dir of [1,-1])
  for(const powered of [false,true])for(const distance of [146,180,210,211]){
    const m=fight(distance),[p,o]=m.fighters;
    if(dir<0)[o.x,p.x]=[p.x,o.x];
    if(powered)rage(p);
    const start=chain===4?8:5;
    Object.assign(p,{pose:4,route,chain,dir,age:start-1});
    const damage=distance>210?0:powered?(chain===4?39:21):(chain===4?22:12);
    run(m,1);
    assert.equal(o.maxHp-o.hp,damage);
    run(m,6);
    assert.equal(o.maxHp-o.hp,damage);
  }
});
test('a target entering on the last active frame can be hit but recovery cannot hit',()=>{
  for(const chain of [1,4])for(const late of [0,1]){
    const m=fight(211),[p,o]=m.fighters;
    Object.assign(p,{pose:4,route:3,chain,age:(chain===4?8:5)-1});
    run(m,4+late);
    o.x=p.x+210;
    run(m,1);
    assert.equal(p.connected,!late);
  }
  const m=fight(180),[p,o]=m.fighters;
  run(m,10,HIT,GUARD);
  assert.ok(p.connected&&o.blocked);
});
test('air, rising and sweep only get the wider arcs in aligned hammer matches',()=>{
  for(const [key,damage,legacy] of [[JUMP,14,125],[64,16,105],[128,13,139]]){
    for(const aligned of [false,true])for(const extra of [0,1]){
      // Air attacks travel four units per tick before contact on tick two.
      const m=fight((aligned?179:legacy)+extra+(key===JUMP?8:0)),[p,o]=m.fighters;
      if(!aligned)p.cragReach=Arena.crag.legacyReach;
      run(m,1,key|HIT);
      run(m,key===JUMP?2:6);
      assert.equal(o.maxHp-o.hp,extra?0:damage);
    }
  }
});
test('pull has its own travel time then one full second to weave one attack before slam',()=>{
  for(const distance of [72,410,480]){
    const m=fight(distance),[p,o]=m.fighters;
    run(m,18,A);
    assert.deepEqual([o.pose,o.damage],[PULLED,8]);
    run(m,16);
    assert.deepEqual([o.x-p.x,o.pose,o.age,o.lock],[104,15,0,60]);
    run(m,4);run(m,24,HIT);
    assert.deepEqual([o.pose,o.damage,o.x-p.x],[15,12,104]);
    run(m,16,B);
    assert.deepEqual([o.damage,o.maxHp-o.hp],[44,64]);
    run(m,16);
    assert.deepEqual([o.pose,o.resist],[0,60]);
  }
  const m=fight(340);
  run(m,38,A);run(m,48,HIT);run(m,16,B);
  assert.equal(m.fighters[1].damage,22);
});
test('a guard stops ordinary hooks, charged hooks pierce it but not an active bell',()=>{
  for(const [powered,bell,pose,loss] of [[false,false,2,1],[true,false,15,8],[true,true,2,0]]){
    const m=fight(300,2),[p,o]=m.fighters;
    if(powered)rage(p,5);
    if(bell)rage(o);
    run(m,34,A,GUARD);
    assert.deepEqual([o.pose,o.maxHp-o.hp],[pose,loss]);
    if(pose===15)assert.equal(o.lock,90);
  }
});
test('hover freezes the caster, hits independently, both contacts launch even on guard',()=>{
  for(const block of [false,true])for(const mask of [0,1,2,3]){
    const m=fight(250),[p,o]=m.fighters;
    run(m,1,JUMP);run(m,13);run(m,1,B);
    const h=p.y;
    assert.equal(p.pose,VOLLEY);
    for(const [bit,n] of [[1,11],[2,13]]){
      o.x=p.x+((mask&bit)?250:480);
      run(m,n,0,block?GUARD:0);
      assert.equal(p.y,h);
    }
    assert.equal(o.maxHp-o.hp,((mask&1)?block?2:10:0)+((mask&2)?block?2:14:0));
    assert.equal(o.pose===14,mask===3);
    run(m,12);
    assert.ok(p.y<h);
  }
});
test('rage expires at 300 ticks, does not reset cooldowns and enhances only normal attacks',()=>{
  const m=fight(),[p,o]=m.fighters;
  p.rage=100;
  run(m,35,B);run(m,1,ULT);
  assert.deepEqual([p.buff,p.buffLeft,p.altCool],[Rage,300,325]);
  run(m,14);run(m,6,HIT);
  assert.equal(o.damage,21);
  run(m,279,B);assert.equal(p.buff,Rage);assert.notEqual(p.pose,ORBIT);
  run(m,1);assert.equal(p.buff,0);
  run(m,25,B);assert.equal(p.pose,11);
});
test('late orbit keeps all five pulses, can move, blocks every projectile, counters once',()=>{
  for(const id of [0,1,4]){
    const m=fight(138,id),[p,o]=m.fighters;
    rage(p,3);run(m,1,B);
    assert.equal(p.pose,ORBIT);
    const x=p.x;
    for(let i=0;i<2;i++){
      Object.assign(o,{orb:p.x+122,orbDir:-1,orbDamage:18,orbSlot:id===0?1:0,orbY:72});
      run(m,1,2);
      assert.equal(o.orb,-1);
    }
    assert.deepEqual([p.hp,p.x-x,p.buff,o.maxHp-o.hp],[295,4,0,11]);
    run(m,117);
    assert.deepEqual([o.maxHp-o.hp,p.pose,p.age],[31,ORBIT,119]);
    run(m,1);assert.equal(p.pose,0);
  }
  const m=fight(310),[p,o]=m.fighters;
  rage(p);run(m,38,A);run(m,120,B);
  assert.equal(o.maxHp-o.hp,8+4*10+5);
});
test('bell blocks ice rain and both air impacts while held, then guard returns to chip',()=>{
  const m=fight(100,1),[p,o]=m.fighters;
  rage(p,17);o.storm=46;o.zone=p.x;p.mark=90;
  run(m,1,GUARD);
  assert.deepEqual([p.hp,p.damage,p.pose,p.chill],[295,0,2,0]);
  run(m,15,GUARD);assert.equal(p.hp,295);
  run(m,15,GUARD);assert.equal(p.hp,294);
  const x=fight(250,2);rage(x.fighters[0]);
  run(x,1,GUARD,JUMP);run(x,13,GUARD);run(x,25,GUARD,B);
  assert.deepEqual([x.fighters[0].hp,x.fighters[0].pose],[295,2]);
});
test('hammer snapshot preserves rollback inputs and old rooms keep their moves',()=>{
  const f=[{id:2},{id:1}];
  const crag=[[3,0,1,521],[2,410,0,-1]];
  const v=decode({fighters:f,crag,strikes:[74,2,126,0,1,0,0]});
  assert.equal(v.fighters[0].cragKit,true);
  assert.equal(v.fighters[0].cragReach,145);
  const aligned=[[...crag[0],210],[...crag[1],0]];
  assert.deepEqual(decode({fighters:f,crag:aligned}).fighters.map(p=>p.cragReach),[210,0]);
  assert.equal(decode({fighters:f,crag:[aligned[0],crag[1]]}),null);
  assert.equal(decode({fighters:f,crag:[[...crag[0],999],aligned[1]]}),null);
  assert.deepEqual(v.fighters.map(p=>[p.route,p.destination,p.charged,p.reflect]),crag);
  assert.equal(decode({fighters:f,crag:[[]]}),null);
  assert.equal(Arena.movesFor(f[0])[0].name,'崩山');
});

test('two simultaneous hooks converge at the midpoint without passing each other',()=>{
  for(const reverse of [false,true]){
    const m=fight(470,2),[p,o]=m.fighters;
    if(reverse)[o.x,p.x]=[p.x,o.x];
    run(m,34,A,A);
    assert.deepEqual([p.pose,o.pose,p.x,o.x],[15,15,reverse?552:448,reverse?448:552]);
  }
});
