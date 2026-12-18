const test=require('node:test');
const assert=require('node:assert/strict');
const Arena=require('../../../assets/games/arena/rules.js');
const {camera,decode,Playback}=require('../../../assets/games/arena/netcode.js');
const L=1,R=2,BLOCK=4,HIT=16,A=32,UP=64,LOW=128,B=256,ULT=512;
function fight(distance=92,hero=0){
  const m=new Arena.Match(3,hero,878);
  m.tick=m.roundTick=150;
  m.fighters[0].x=500-distance/2;
  m.fighters[1].x=500+distance/2;
  return m;
}
function run(m,frames,key=0,other=0){
  while(frames--){m.input(0,key);m.input(1,other);m.step();}
}
test('jade direction is captured on tap and the four stages survive a change of side',()=>{
  for(const dir of [-1,1])for(const [route,key,end] of [[1,0,15],[2,dir===1?R:L,23],[3,UP,24]]){
    const m=fight(),[p,o]=m.fighters;
    if(dir<0)[p.x,o.x]=[o.x,p.x];
    m.input(0,key|HIT);m.input(0,0);m.step();
    assert.equal(p.route,route);
    run(m,15,HIT);
    assert.equal(o.damage,8);
    assert.equal(p.dir,route===2?-dir:dir);
    if(route===3)assert.equal(o.pose,Arena.frost.ICE_LIFT);
    run(m,13,HIT);
    if(route===3)assert.ok(p.y>0&&o.y>0);
    run(m,15,HIT);
    assert.deepEqual([o.maxHp-o.hp,o.pose,p.rage,p.chain,p.route],[40,end,80,4,route]);
    assert.equal(m.strikeSeed,878);
  }
});
test('block stops crossing, pursuit, echo and control, a whiff resets the route',()=>{
  for(const key of [R,UP,0]){
    const m=fight(70),[p,o]=m.fighters;
    run(m,16,HIT|key,BLOCK);
    assert.ok(p.x<o.x&&o.pose===2);
    if(key===UP)assert.equal(p.linkUntil,0);
    run(m,28,HIT,BLOCK);
    assert.ok(!p.rage&&!p.echo&&!o.lock&&o.blocked&&p.x<o.x);
  }
  const m=fight(300),[p]=m.fighters;
  run(m,13,HIT|UP);run(m,1,HIT);
  assert.deepEqual([p.route,p.chain],[1,1]);
});
test('jade interrupted during control protection cannot hit with chain zero',()=>{
  const m=fight(),[p,o]=m.fighters;
  Object.assign(p,{pose:4,chain:0,route:2,age:1,resist:54});
  run(m,5);
  assert.deepEqual([o.hp,p.rage],[o.maxHp,0]);
});
test('dash needs a second press after contact and never crosses a guard or a wall',()=>{
  for(const guard of [BLOCK,0])for(const wall of [false,true]){
    const m=fight(220),[p,o]=m.fighters;
    if(wall){o.x=952;p.x=732;}
    run(m,16,A,guard);
    assert.ok(p.x<o.x&&o.hp<o.maxHp);
    assert.equal(p.slip>0,!guard&&!wall);
    const hp=o.hp;
    run(m,1,0,guard);run(m,1,A,guard);
    assert.equal(p.x>o.x,!guard&&!wall);
    assert.equal(o.hp,hp);
    assert.equal(p.cool,168-17);
  }
});
test('swallows strike once each, follow a moving caster and only root on return',()=>{
  const m=fight(280),[p,o]=m.fighters;
  run(m,31,B);
  assert.deepEqual([o.maxHp-o.hp,o.gust],[20,0]);
  run(m,12,L);assert.ok(p.birdAge<0&&p.twinAge<0&&p.x<360);
  run(m,16,L);assert.ok(o.gust>0);
  assert.equal(o.maxHp-o.hp,20);
  const x=o.x;run(m,5,0,L);assert.equal(o.x,x);
  run(m,55);assert.deepEqual([p.birdX,p.twinX,o.gust],[-1,-1,0]);
  const blocked=fight(200);
  run(blocked,66,B,BLOCK);
  assert.equal(blocked.fighters[1].gust,0);
});
test('each return refreshes the next 30 movement steps without stacking',()=>{
  const m=fight(274),[,o]=m.fighters;
  run(m,43,B);
  assert.deepEqual([o.gust,o.hp],[30,245]);
  const x=o.x;
  run(m,5,0,L);
  assert.deepEqual([o.x,o.gust],[x,25]);
  run(m,1,0,L);
  assert.deepEqual([o.x,o.gust,o.hp],[x,30,245]);
  run(m,29,0,L|8);
  assert.deepEqual([o.x,o.y,o.gust,o.pose],[x,0,1,0]);
  run(m,1,0,L);
  assert.deepEqual([o.x,o.gust],[x,0]);
  run(m,1,0,L);
  assert.equal(o.x,x-5);
});
test('wind root keeps guard, normals, skills and rage usable but suppresses their movement',()=>{
  for(const [key,pose,ticks] of [[R,2,5],[L|HIT,4,5],[A,6,9],[UP|A,17,7],[B,11,9],[ULT,13,9]]){
    const m=fight(97),[p,o]=m.fighters;
    o.gust=30;o.rage=100;
    const x=o.x;
    run(m,ticks,0,key);
    assert.deepEqual([o.pose,o.x,o.y,o.gust,Arena.groundVelocity(o)],[pose,x,0,30-ticks,0]);
    if(key===ULT)assert.equal(o.rage,0);
    else if(key!==R)assert.ok(p.hp<p.maxHp);
    if(key===(UP|A))assert.ok(p.y>0);
  }
  const m=fight(95,3),[,o]=m.fighters;
  o.gust=30;
  const x=o.x;
  run(m,16,0,L|HIT);
  assert.deepEqual([o.route,o.chain,o.crossTick,o.x],[2,2,-1,x]);
  Object.assign(o,{pose:3,y:40,vy:-3});
  run(m,1,0,L);
  assert.deepEqual([o.x,o.y],[x,37]);
});
test('both birds can be intercepted, one counter, no late root',()=>{
  const m=fight(390,2),[p,o]=m.fighters;
  Object.assign(o,{pose:Arena.crag.ORBIT});
  run(m,62,B);
  assert.deepEqual([p.maxHp-p.hp,o.maxHp-o.hp,p.birdX,p.twinX,o.gust],[6,0,-1,-1,0]);
});
test('down + B shares B cooldown in both orders, lifts and opens the aerial follow-up',()=>{
  for(const key of [B,B|LOW]){
    const m=fight(),[p]=m.fighters;
    run(m,40,key);run(m,1,key^LOW);
    assert.deepEqual([p.pose,p.cool,p.altCool],[0,0,188]);
    run(m,188,key^LOW);
    assert.deepEqual([p.pose,p.altCool],[key===B?12:11,228]);
  }
  for(const distance of [72,165]){
    const m=fight(distance),[p,o]=m.fighters;
    run(m,16,B|LOW);run(m,18,HIT);
    assert.deepEqual([p.chain,p.route,o.pose,o.maxHp-o.hp],[4,3,24,41]);
  }
});
test('ultimate lasts 420 ticks, adds 40% movement and a single non-controlling echo',()=>{
  const m=fight(210),[p,o]=m.fighters;
  p.rage=100;run(m,1,ULT);run(m,14);
  const x=p.x;
  run(m,10,R);assert.equal(p.x-x,98);
  let t=0;
  while(!p.echo&&t++<40)run(m,1,HIT);
  assert.ok(t===34||t===35);
  assert.deepEqual([p.echo,o.damage,o.lock],[6,16,14]);
  run(m,5);
  assert.deepEqual([o.damage,o.maxHp-o.hp,o.age,o.lock,p.rage],[8,48,5,14,80]);
  run(m,p.buffLeft-1);
  assert.equal(p.buff,5);run(m,1);assert.equal(p.buff,0);
});
test('replay restores both birds in flight, mirrored view and old rooms preserve their own rules',()=>{
  const fields=['gust','route','slip','echo','birdDir','birdX','birdY','birdAge','birdHit','twinX','twinY','twinAge','twinHit','crossFrom','crossTick'];
  const m=fight(330,3);run(m,36,B,B);
  const state=structuredClone({...m,seat:1,
    strikes:[m.strikeSeed,...m.fighters.flatMap(f=>[f.chain,f.linkUntil,f.blow])],
    jade:m.fighters.map(f=>fields.map(k=>f[k])),
    replay:{draws:0,extra:m.fighters.flatMap(f=>[f.orbDamage,f.pressureUntil,f.pressed]),edges:[]}});
  for(const f of state.fighters){delete f.jadeKit;for(const k of fields)delete f[k];}
  const decoded=decode(state),mirror=camera(decoded,1);
  assert.equal(mirror.fighters[1].birdX,1000-m.fighters[1].birdX);
  assert.equal(mirror.fighters[0].twinX,1000-m.fighters[0].twinX);
  assert.equal(decode({...state,jade:[[0],[0]]}),null);
  const net=new Playback();net.ping=0;net.receive(decoded,0);
  const predicted=net.sample(135);
  assert.ok(predicted.tick>m.tick);run(m,predicted.tick-m.tick,B,B);
  for(const i of [0,1])for(const k of [...fields,'hp','pose'])
    assert.equal(predicted.fighters[i][k],m.fighters[i][k],k);
  const old=fight();old.fighters[0].jadeKit=false;
  run(old,1,A|LOW);assert.equal(old.fighters[0].pose,12);
  assert.equal(Arena.movesFor(old.fighters[0])[1].name,'风刃');
});

test('returning swallow swaps both walls and mid-stage on holds or spaced taps',()=>{
  for(const dir of [1,-1])for(const x of [500,868,869,904,952])for(const tap of [false,true]){
    const m=fight(),[p,o]=m.fighters;
    o.x=dir===1?x:1000-x;p.x=o.x-dir*94;
    const forward=dir===1?R:L;
    for(let t=0;t<54;t++){
      run(m,1,forward|(!tap||t%16===0?HIT:0));
      assert.ok([p,o].every(f=>f.x>=48&&f.x<=952));
      if(o.hit===m.tick&&o.blow===2){
        assert.equal(p.crossTick,m.tick);
        assert.ok((p.crossFrom-p.x)*dir<0);
        assert.ok((p.x-o.x)*dir>=64);
        const q=camera(m,1).fighters[0];
        assert.equal(q.crossFrom,1000-p.crossFrom);
      }
    }
    assert.deepEqual([o.maxHp-o.hp,p.route,o.pose,p.dir],[40,2,23,-dir]);
  }
});
test('a wall block produces neither crossover nor ghosts',()=>{
  const m=fight(),[p,o]=m.fighters;
  p.x=874;o.x=952;
  run(m,18,R|HIT,BLOCK);
  assert.deepEqual([p.route,p.chain,p.crossTick,p.crossFrom,o.blocked],[2,2,-1,-1,true]);
  assert.ok(p.x<o.x);
});
