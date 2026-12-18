const test=require('node:test');
const assert=require('node:assert/strict');
const A=require('../../../assets/games/arena/rules.js');
const HIT=16, SKILL=32, UP=64, LOW=128, ALT=256, ULT=512;
function duel(id,seat=0,other=0){
  const m=new A.Match(...(seat?[other,id]:[id,other]),581);
  m.roundTick=m.tick=120;
  m.fighters[0].x=400;
  m.fighters[1].x=494;
  const f=m.fighters[seat],o=m.fighters[1-seat];
  function run(n,key=0,enemy=0){
    while(n--){m.input(seat,key);m.input(1-seat,enemy);m.step();}
  }
  return {m,f,o,run};
}

test('Ling and Qian can spend the fifth hit worth of rage immediately after any confirmed fourth hit',()=>{
  for(const id of [9,10])for(const seat of [0,1])for(const delay of [0,10,15]){
    for(const modifier of [0,UP,LOW,seat?1:2]){
      const {m,f,o,run}=duel(id,seat);
      f.rage=20;
      run(id===9?52:59,HIT|modifier);
      const hp=o.hp;
      run(delay);
      assert.ok(f.canUlt&&A.captureLink(f,o));
      assert.equal(A.bot({fighters:[o,f],tick:m.tick},2),ULT);
      run(1,ULT);
      assert.deepEqual([f.rage,f.pose,o.pose,hp-o.hp],[0,id===9?A.ling.Petals:A.qian.Theatre,
        id===9?A.ling.Suspended:A.qian.Ensnared,6]);
      run(145,ULT);
      assert.deepEqual([hp-o.hp,f.y,o.y,f.rage],[id===9?90:80,0,0,0]);
      assert.ok(o.resist>0);
    }
  }
});

test('remote puppet can confirm a fourth hit from outside the usual cast distance',()=>{
  const {f,o,run}=duel(10);
  f.rage=20;f.x=100;o.x=552;f.dollX=444;f.thread=252;
  run(59,HIT);assert.ok(f.canUlt);
  run(1,ULT);
  assert.deepEqual([f.pose,o.pose,f.dollX,f.thread],[A.qian.Theatre,A.qian.Ensnared,-1,0]);
});

test('no capture from a block, a stale hit or an unrelated protected state',()=>{
  for(const id of [9,10]){
    const a=duel(id),n=id===9?52:59;
    a.f.rage=100;a.o.x=952;a.f.x=858;a.run(n,HIT,4);
    assert.ok(a.o.blocked&&!A.captureLink(a.f,a.o));
    a.run(1,ULT,4);
    assert.equal(a.f.rage,100);
    const b=duel(id);
    b.f.rage=20;b.run(n,HIT);b.run(16);
    assert.ok(!b.f.canUlt&&!A.captureLink(b.f,b.o));
    b.run(1,ULT);assert.equal(b.f.rage,100);
    b.run(100);assert.ok(b.f.canUlt);
    const c=duel(id);
    c.f.rage=100;c.o.resist=40;
    c.run(1,ULT);assert.equal(c.f.rage,100);
    c.run(40);assert.ok(c.f.canUlt);
  }
});

test('protection gained during a catch startup refunds 60, guarding does not',()=>{
  for(const id of [9,10]){
    const {f,o,run}=duel(id,0,7);f.rage=o.rage=100;
    run(1,ULT);run(1,0,ULT);run(15);
    assert.deepEqual([f.rage,o.pose],[60,13]);
    const b=duel(id);b.f.rage=100;b.run(17,ULT,4);
    assert.deepEqual([b.f.rage,b.o.pose],[0,2]);
  }
});

test('AI uses the wheel reversal, ranged counters, confirmed attacks and no unsafe opening drink',()=>{
  function decide(id,props,target,other=0){
    const {m,f,o}=duel(id,1,other);
    Object.assign(f,props);Object.assign(o,target);
    return A.bot(m,2);
  }
  const previous=Math.random;
  try{
    Math.random=()=>.4;
    assert.equal(decide(0,{x:720,held:2},{}),1|ALT);
    assert.equal(decide(1,{x:700},{}),SKILL);
    assert.equal(decide(2,{}, {pose:15}),ALT);
    assert.equal(decide(3,{slip:20},{}),SKILL);
    assert.equal(decide(4,{x:700,cells:3},{waves:[{x:600,dir:1}]},7),2|SKILL);
    assert.equal(decide(5,{karma:20},{}),HIT);
    assert.equal(decide(7,{pose:13},{}),HIT);
    assert.notEqual(decide(8,{x:870},{},2),ALT);
    assert.equal(decide(9,{}, {tether:65}),ALT);
    assert.equal(decide(10,{thread:123,dollX:300,x:770},{x:510}),ALT);
  }finally{Math.random=previous;}
});

test('post-control protection never turns a live melee attack into a chain-zero phantom hit',()=>{
  for(const [id,damage] of [[0,10],[1,8],[2,12],[3,7],[4,9],[5,10],[8,10],[9,9],[10,9]]){
    for(const seat of [0,1]){
      const {f,o,run}=duel(id,seat);
      f.resist=60;
      run(2,0,HIT);run(1,HIT);run(9);
      assert.deepEqual([f.maxHp-f.hp,f.chain,f.rage,o.maxHp-o.hp],[10,1,20,damage],
        A.heroes[id].name);
    }
  }
});
