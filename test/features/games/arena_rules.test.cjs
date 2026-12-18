const test = require('node:test');
const assert = require('node:assert/strict');
const {Match, bot, stopBot, heroes, countdown, endTick, intermission, rate} =
  require('../../../assets/games/arena/rules.js');

const LEFT = 1, RIGHT = 2, JUMP = 8, HIT = 16, SKILL = 32, UP = 64, LOW = 128, ALT = 256, ULT = 512;
function advance(m, ticks, a = 0, b = 0) {
  for (let i = 0; i < ticks && m.winnerSeat === -2; i++) {
    m.input(0, a);
    m.input(1, b);
    m.step();
  }
}

test('stopping the bot cancels pending inputs, active dashes and projectiles only', () => {
  for(const id of [0,1]){
    const m=new Match(4,id);
    const [player,cpu]=m.fighters;
    player.voltKit=false; // Legacy uppercut wave launches the test dummy.
    advance(m,countdown);
    advance(m,10,0,SKILL);
    assert.ok(id===0?cpu.x<735:cpu.orb>=0);
    m.input(1,HIT);
    assert.ok(cpu.buffered);
    const x=cpu.x,cool=cpu.cool;
    stopBot(m);
    assert.deepEqual([cpu.pressed,cpu.held,cpu.buffered,cpu.orb],[0,0,0,-1]);
    assert.equal(cpu.cool,cool);
    advance(m,50,RIGHT);
    advance(m,15);
    assert.ok(player.x>265);
    assert.equal(player.hp,player.maxHp);
    assert.equal(cpu.x,x);
    advance(m,8,LOW|SKILL);
    assert.ok(cpu.hp<cpu.maxHp);
    assert.equal(cpu.pose,14);
    stopBot(m);
    advance(m,2);
    assert.ok(cpu.y>0);
    assert.equal(cpu.pose,14);
  }
});

test('countdown, a brief jump attack between ticks, and guard', () => {
  const m = new Match(0, 1);
  const [a, b] = m.fighters;
  advance(m, countdown, HIT, SKILL);
  assert.deepEqual([a.hp, b.hp, a.x, b.x], [265, 280, 265, 735]);
  advance(m, 40, RIGHT, LEFT);
  m.input(0, JUMP | HIT);
  m.input(0, 0);
  advance(m, 4);
  assert.ok(a.y > 0);
  assert.equal(a.pose, 5);
  assert.equal(b.hp, 266);
  advance(m, 35);
  advance(m, 200, RIGHT | HIT, RIGHT);
  assert.equal(b.hp, 266-7*2); // The longer reach allows three more guarded hits.
  assert.equal(b.blocked, true);
  assert.equal(a.rage,0);
});

test('stick directions modify attacks, including a tap near the end of recovery', () => {
  for (const id of [0, 1]) {
    const m = new Match(id, 1-id);
    const [a, b] = m.fighters;
    advance(m, countdown);
    advance(m, 39, RIGHT, LEFT);
    advance(m, 1, UP);
    assert.equal(a.y, 0);
    m.input(0, UP | HIT);
    m.input(0, 0);
    advance(m, 6);
    assert.equal(a.pose, 9);
    assert.equal(b.hp, b.maxHp-16);
    assert.ok(b.y > 0);
    assert.equal(b.pose, 14);
    advance(m, 16);
    advance(m, 1, LOW | HIT);
    advance(m, 10);
    assert.equal(a.pose, 10);
    assert.equal(b.hp,b.maxHp-16); // The launch carried the target out of range.
    advance(m, 21);
    advance(m, 10, RIGHT);
    advance(m, 10, LOW | HIT);
    assert.equal(b.hp, b.maxHp-29);
  }
});

test('a sweep misses an airborne opponent, block stops a rising attack', () => {
  const m = new Match(0, 1);
  advance(m, countdown);
  advance(m, 39, RIGHT, LEFT);
  advance(m, 13, LOW | HIT, JUMP);
  assert.equal(m.fighters[1].hp, 280);
  advance(m, 32);
  advance(m, 14, UP | HIT, RIGHT);
  const [,b]=m.fighters;
  assert.deepEqual([b.hp,b.pose,b.y,b.blocked],[278,2,0,true]);
});

test('ice projectile and dash have distinct ranges, time wins one round only', () => {
  const m = new Match(0, 1);
  const [a, b] = m.fighters;
  advance(m, countdown);
  advance(m, 48, 0, SKILL);
  assert.equal(a.hp, 245);
  assert.equal(b.cool, 3*rate-47);
  advance(m, 55, RIGHT);
  advance(m, 23, SKILL);
  assert.equal(b.hp, 255);
  advance(m, endTick-m.tick);
  assert.deepEqual([m.roundWinner, m.winnerSeat], [0, -2]);
});

test('best of three keeps score, resets combat and freezes only after two wins', () => {
  for (const results of [[1, 1], [0, 1, 0], [1, 0, 1]]) {
    const m = new Match(0, 1);
    for (const [index, win] of results.entries()) {
      assert.equal(m.round, index + 1);
      assert.equal(m.roundTick, 0);
      assert.equal(m.winnerSeat, -2);
      assert.deepEqual(m.fighters.map(p => [p.id,p.hp,p.cool,p.held]), [[0,265,0,0],[1,280,0,0]]);
      advance(m, countdown);
      for (let i=0; i<700 && m.roundWinner === -2; i++) {
        const dx=m.fighters[1-win].x-m.fighters[win].x;
        const input=Math.abs(dx)>100?(dx>0?RIGHT:LEFT):HIT;
        advance(m, 1, win?0:input, win?input:0);
      }
      assert.equal(m.roundWinner, win);
      if (index < results.length-1) {
        const tick=m.tick;
        advance(m, intermission, HIT, SKILL);
        assert.equal(m.tick, tick+intermission);
      }
    }
    const winner=results.at(-1);
    assert.equal(m.winnerSeat, winner);
    assert.equal(m.score[winner], 2);
    const final=JSON.stringify(m);
    m.input(0, SKILL);
    m.step();
    assert.equal(JSON.stringify(m), final);
  }
});

test('stale input stops, simultaneous KO replays and unattended matches end', () => {
  const m = new Match(0, 0);
  advance(m, countdown);
  for (let i=0; i<1100 && m.roundWinner === -2; i++) {
    const close=m.fighters[1].x-m.fighters[0].x<=100;
    advance(m, 1, close?HIT:RIGHT, close?HIT:LEFT);
  }
  assert.deepEqual(m.fighters.map(p => p.hp), [0, 0]);
  assert.equal(m.roundWinner, -1);
  advance(m, intermission+countdown);
  assert.equal(m.round, 1);
  assert.deepEqual(m.score, [0, 0]);
  m.input(0, RIGHT);
  for (let i = 0; i < 60; i++) m.step();
  assert.equal(m.fighters[0].pose, 0);
  advance(m, 2*(endTick+intermission));
  assert.equal(m.winnerSeat, -1);
});

test('all CPU fighters can play a full match at each difficulty', () => {
  for (const hero of heroes.keys()) {
    for (const level of [0, 1, 2]) {
      const m = new Match((hero+1)%heroes.length, hero);
      const reaction = [25, 15, 8][level];
      while (m.winnerSeat === -2 && m.tick < 3*(endTick+intermission)) {
        advance(m, reaction, 0, bot(m, level));
      }
      assert.ok([-1, 1].includes(m.winnerSeat));
      assert.ok(m.fighters.every(p => p.hp >= 0 && p.hp <= p.maxHp));
    }
  }
});

function closeRange(id=0, rival=0) {
  const m = new Match(id,rival);
  advance(m,countdown);
  m.fighters[0].x=430;
  m.fighters[1].x=505;
  return m;
}

test('only damaging grounded normals build rage, independent of projectile landing pose', () => {
  for (const key of [HIT|UP,HIT|LOW,JUMP|HIT,SKILL,ALT,SKILL|LOW]) {
    const m=closeRange();
    advance(m,15,key);
    assert.ok(m.fighters[1].hp<m.fighters[1].maxHp);
    assert.equal(m.fighters[0].rage,0);
  }
  const guard=closeRange();
  advance(guard,9,HIT,RIGHT);
  assert.equal(guard.fighters[0].rage,0);
  const miss=new Match(1,0);
  advance(miss,countdown+15,HIT);
  assert.equal(miss.fighters[0].rage,0);
  advance(miss,20);
  advance(miss,30,SKILL);
  advance(miss,20,HIT);
  assert.equal(miss.fighters[1].hp,245);
  assert.equal(miss.fighters[0].rage,0);
});

test('rage caps at five normals and a held premature ultimate cannot auto-fire', () => {
  const m=closeRange();
  const [a,b]=m.fighters;
  for(let n=1;n<=6;n++){
    a.x=b.x-76;
    advance(m,16,HIT|ULT);
    assert.equal(a.rage,Math.min(100,n*20));
    assert.equal(a.canUlt,n>=5);
  }
  advance(m,1);
  m.input(0,ULT);m.input(0,0);
  advance(m,1);
  assert.deepEqual([a.rage,a.canUlt,a.pose],[0,false,13]);
  advance(m,40,ULT);
  assert.equal(b.hp,265-(10+11+13+24+10+11)-60);
  assert.equal(a.rage,0);
});

test('control costs 15 rage, interrupts input and never chains through recovery protection', () => {
  for(const [key,pose] of [[ALT,15],[UP|HIT,14]]){
    const m=closeRange();
    const [a,b]=m.fighters;
    a.rage=100;
    advance(m,8,0,key);
    assert.deepEqual([a.rage,a.pose,a.canUlt],[85,pose,false]);
    advance(m,8,JUMP|ULT|HIT);
    assert.equal(a.pose,pose);
    advance(m,24);
    b.x=a.x+70;
    advance(m,8,0,ALT===key?UP|HIT:ALT);
    assert.ok(a.resist>0);
    assert.equal(a.rage,85);
    assert.ok(![14,15].includes(a.pose));
  }
});

test('all eleven heroes share the primary button cooldown across directional variants', () => {
  assert.equal(heroes.length,11);
  for(const hero of heroes.keys()){
    const moves=hero===5?[[SKILL,35],[LEFT|SKILL,36]]:[[SKILL,6],[LOW|SKILL,hero===3||hero===4||hero===7||hero===8?6:12]];
    if(hero===4)moves.push([LEFT|SKILL,31]);
    if(hero===0)moves.push([UP|SKILL,17]);
    const duration=heroes[hero].moves[0].cooldown;
    for(const [first,start] of moves)for(const [next,end] of moves){
      const m=new Match(hero,1),f=m.fighters[0];
      advance(m,countdown);
      advance(m,1,first);
      // Shen starts sober (Ghost). The drink below changes the next cast to four blades.
      assert.deepEqual([f.pose,f.cool,f.altCool],[hero===8?48:start,duration,0]);
      const recovery=hero===5?48:40;
      advance(m,recovery);
      advance(m,1,next);
      assert.deepEqual([f.pose,f.cool],[next&LEFT?1:0,duration-recovery-1]);
      advance(m,1,ALT);
      assert.deepEqual([f.pose,f.cool,f.altCool],[hero===8?45:11,duration-recovery-2,heroes[hero].moves[1].cooldown]);
      advance(m,duration-recovery-4);
      advance(m,1,next);
      assert.deepEqual([f.pose,f.cool],[next&LEFT?1:0,1]);
      advance(m,1,next);
      assert.deepEqual([f.pose,f.cool],[end,duration]);
    }
  }
});

test('blaze wave and flying wheel share the second button in both directions',()=>{
  const duration=heroes[0].moves[1].cooldown;
  for(const wheelFirst of [false,true]){
    const m=new Match(0,1),f=m.fighters[0];
    advance(m,countdown);
    function cast(wheel){
      if(wheel)m.input(0,LEFT);
      advance(m,1,wheel?RIGHT|ALT:ALT);
    }
    cast(wheelFirst);
    assert.deepEqual([f.pose,f.cool,f.altCool],[wheelFirst?18:11,0,duration]);
    advance(m,40);
    cast(!wheelFirst);
    assert.ok(f.pose===0||f.pose===1);
    assert.equal(f.altCool,duration-41);
    advance(m,duration-42);
    cast(!wheelFirst);
    assert.deepEqual([f.pose,f.altCool],[wheelFirst?11:18,duration]);
  }
});

test('ultimates apply damage, long control, rage, speed, burst or capped healing', () => {
  for(const id of heroes.keys()){
    const m=closeRange(id);
    const [a,b]=m.fighters;
    a.hp-=35;a.rage=100;
    advance(m,1,ULT);
    assert.deepEqual([a.rage,a.pose],[0,13]);
    advance(m,11);
    if(id===0)assert.deepEqual([b.hp,b.pose],[205,14]);
    if(id===1)assert.ok(b.pose===0&&b.chill&&!b.mark&&a.storm);
    if(id===6)assert.ok(b.pose===15&&b.lock>=78);
    if(id===2){
      advance(m,30);advance(m,8,0,UP|HIT);
      // A raging Crag has no passive armor. Only an active block is invincible.
      assert.deepEqual([a.pose,a.hp],[14,a.maxHp-35-16]);
    }
    if(id===3){
      advance(m,30);
      const x=a.x;
      advance(m,1,RIGHT);
      assert.equal(a.x,x+10);
    }
    if(id===4){
      advance(m,30);advance(m,5,HIT);
      assert.deepEqual([a.buff,a.cells,b.damage],[12,3,9]);
    }
    advance(m,450);
    if(id===5)assert.equal(a.hp,a.maxHp-35);
    assert.equal(a.buffLeft,0);
    assert.equal(a.buff,0);
  }
});

test('timeout compares health percentages, even between the heaviest and lightest',()=>{
  const m=new Match(2,4);
  m.fighters[0].hp-=90;m.fighters[1].hp-=20;
  advance(m,endTick);
  assert.equal(m.roundWinner,1);
  assert.equal(endTick-countdown,90*rate);
});

test('relative retreat switches sides and never blocks while attacking or in the air',()=>{
  const m=closeRange();
  const [a,b]=m.fighters;
  advance(m,10,LEFT,RIGHT);
  assert.deepEqual([a.x,a.pose,b.x,b.pose],[420,2,515,2]);
  [a.x,b.x]=[b.x,a.x];
  advance(m,1,LEFT,RIGHT);
  assert.deepEqual([a.pose,b.pose],[1,1]);
  advance(m,1,RIGHT,LEFT);
  assert.deepEqual([a.pose,b.pose],[2,2]);
  advance(m,1,RIGHT|HIT,LEFT|JUMP);
  assert.deepEqual([a.pose,b.pose],[4,3]);
  advance(m,2,RIGHT,LEFT);
  assert.equal(b.pose,3);
});

function edgeDuel(){
  const m=closeRange();
  m.fighters[0].x=880;
  m.fighters[1].x=952;
  return m;
}
test('four blocked hits give the defender 30 ticks to counter despite buffered input or full rage',()=>{
  const m=edgeDuel(),[a,b]=m.fighters;
  a.rage=100;
  for(let n=1;n<=4;n++){
    advance(m,n===1?4:n===4?19:16,HIT,RIGHT);
    assert.equal(b.hp,b.maxHp-2*n);
    assert.equal(a.pressure,n%4);
    assert.equal(a.fatigue,n===4?30:0);
  }
  assert.equal(a.canUlt,false);
  advance(m,4,ULT|JUMP|ALT,HIT);
  assert.equal(a.hp,a.maxHp-10);
  assert.equal(b.rage,20);
  advance(m,25,LEFT|JUMP|HIT|SKILL);
  assert.deepEqual([a.fatigue,a.pose,a.y,a.rage,a.cool,a.altCool],[1,16,0,100,0,0]);
  advance(m,1,HIT);
  assert.deepEqual([a.fatigue,a.pose],[0,4]);
});

test('pressure counts separate contacts only, expires and resets on a clean hit or a new round',()=>{
  const m=edgeDuel(),[a,b]=m.fighters;
  advance(m,4,HIT,RIGHT);
  advance(m,45,0,RIGHT);
  assert.equal(a.pressure,1);
  advance(m,1,0,RIGHT);
  assert.equal(a.pressure,0);
  advance(m,8,ALT,RIGHT);
  assert.deepEqual([a.pressure,b.pose,b.damage],[1,2,3]);
  advance(m,25,0,RIGHT);
  advance(m,4,HIT);
  assert.equal(a.pressure,0);
  advance(m,16,HIT,RIGHT);
  assert.equal(a.pressure,1);
  advance(m,4,0,HIT);
  assert.equal(a.pressure,0);
  a.x=300;
  advance(m,80,HIT,RIGHT);
  assert.equal(a.pressure,0);
  a.x=880;
  advance(m,95,HIT,RIGHT);
  m.roundTick=endTick-1;
  advance(m,intermission+1);
  assert.ok(m.fighters.every(f=>!f.pressure&&!f.fatigue&&!f.blocked));
});

test('guarded projectile deals chip once and can end a round without awarding rage',()=>{
  const m=new Match(1,0);
  const [a,b]=m.fighters;
  advance(m,countdown);
  advance(m,65,SKILL,RIGHT);
  assert.deepEqual([a.rage,a.pressure,b.damage,b.blocked],[0,1,3,true]);
  advance(m,150,RIGHT,RIGHT);
  b.hp=1;
  advance(m,8,HIT,RIGHT);
  assert.deepEqual([a.rage,b.hp,m.roundWinner],[0,0,0]);
});

test('blaze uppercut carries both fighters, lands once and shares the dash cooldown',()=>{
  for(const seat of [0,1]){
    const m=new Match(0,0),a=m.fighters[seat],b=m.fighters[1-seat];
    advance(m,countdown);
    a.x=b.x-96*a.dir;
    m.input(seat,UP|SKILL);m.input(seat,0);
    advance(m,10);
    assert.equal(a.pose,17);
    assert.equal(b.pose,22);
    assert.equal(b.hp,b.maxHp-30);
    assert.equal(b.y,a.y+28);
    assert.equal(a.vy,b.vy);
    assert.equal(a.cool,171);
    advance(m,30);
    assert.deepEqual([a.y,b.y,b.hp],[0,0,b.maxHp-30]);
    advance(m,1,SKILL,SKILL);
    assert.equal(a.pose,0);
  }
  const miss=new Match(0,1);
  advance(miss,countdown);
  advance(miss,16,UP|SKILL);
  assert.ok(miss.fighters[0].y>0);
  assert.equal(miss.fighters[1].hp,heroes[1].hp);
});

test('wheel reversal requires a fresh forward + alt after retreat and works after crossing sides',()=>{
  for(const delay of [0,8,17]){
    const m=new Match(0,2);
    advance(m,countdown);
    const [a,b]=m.fighters;
    a.x=773;b.x=311;
    m.input(0,RIGHT);m.input(0,0);
    advance(m,delay);
    m.input(0,LEFT|ALT);m.input(0,0);
    m.step();
    assert.equal(a.pose,delay<=16?18:11);
    assert.equal(a.altCool,heroes[0].moves[1].cooldown);
    advance(m,12);
    assert.equal(a.orb>=0,delay<=16);
    if(a.orb>=0)assert.equal(a.orbDir,-1);
  }
});

function trapMatch(range=95,defense=0,before=()=>{}){
  const m=new Match(0,2);
  advance(m,countdown);
  const [a,b]=m.fighters;
  a.rage=100;b.x=a.x+range;
  before(b);
  advance(m,3,LEFT,defense);
  advance(m,1,RIGHT|ALT,defense);
  for(let n=0;n<70&&b.hit<0;n++)advance(m,1,0,defense);
  return m;
}
test('a trapped fighter stays anchored for 90 ticks with five damage pulses, then regains control',()=>{
  const m=trapMatch(470),[a,b]=m.fighters;
  assert.equal(a.pose,0);
  assert.equal(b.pose,19);
  const x=b.x;
  for(let age=1;age<90;age++){
    advance(m,1,0,RIGHT|JUMP|HIT);
    assert.deepEqual([b.pose,b.x,b.y,b.hp],[19,x,0,b.maxHp-10-3*Math.floor(age/15)]);
  }
  advance(m,1,0,RIGHT);
  assert.notEqual(b.pose,19);
  advance(m,1,ULT);
  assert.equal(a.pose,13);
});

test('guard, armor and control resistance prevent imprisonment and its burn',()=>{
  for(const m of [trapMatch(145,RIGHT),trapMatch(125,0,b=>{b.buff=4;b.buffLeft=240;}),
      trapMatch(125,0,b=>{b.resist=120;})]){
    const [,b]=m.fighters,hp=b.hp;
    assert.notEqual(b.pose,19);
    assert.ok(b.hp<b.maxHp);
    advance(m,100);
    assert.equal(b.hp,hp);
  }
});

test('eclipse consumes a confirmed prison even during wheel recovery and replaces remaining pulses',()=>{
  for(const delay of [0,15,89]){
    const m=trapMatch(),[a,b]=m.fighters;
    advance(m,delay);
    assert.equal(a.canUlt,true);
    const hp=b.hp;
    advance(m,1,ULT);
    assert.deepEqual([a.rage,a.pose,b.pose],[0,20,21]);
    advance(m,36,ULT);
    assert.equal(b.hp,hp);
    advance(m,1);
    assert.equal(b.hp,hp-80);
    advance(m,80);
    assert.equal(b.hp,hp-80);
  }
  const m=trapMatch(),[a,b]=m.fighters;
  a.rage=99;
  advance(m,1,ULT);
  assert.equal(b.pose,19);
  assert.equal(a.rage,99);
  b.hp=3;
  advance(m,14);
  assert.equal(m.roundWinner,0);
  advance(m,intermission);
  assert.deepEqual(m.fighters.map(f=>[f.pose,f.reversal,f.orb]),[[0,0,-1],[0,0,-1]]);
});

test('Chixiao chooses one branch per string, with identical tap and hold timing on both seats',()=>{
  for(const [seed,branch] of [[1,1],[12345,-1]])for(const seat of [0,1])for(const tap of [false,true]){
    const m=new Match(0,0,seed);
    advance(m,countdown);
    const a=m.fighters[seat],b=m.fighters[1-seat];
    a.x=b.x-a.dir*108;
    const hits=[];
    let branchSeed;
    for(let i=0;i<=54;i++){
      const key=!tap||i%16===0?HIT:0;
      advance(m,1,seat?0:key,seat?key:0);
      branchSeed??=m.strikeSeed;
      assert.equal(m.strikeSeed,branchSeed);
      if(b.hit===m.tick)hits.push([i,b.blow,b.damage]);
    }
    assert.deepEqual(hits,[[3,branch,10],[19,2*branch,11],[35,3*branch,13],[54,4*branch,24]]);
    assert.deepEqual([a.rage,b.hp,b.lock,b.pose],[80,207,branch>0?24:32,branch>0?23:24]);
    const x=b.x;
    advance(m,b.lock);
    assert.equal(b.pose,0);
    assert.equal(b.x,branch>0?x+55*a.dir:x);
  }
});

test('guard advances either string, but never grants rage or applies heavy control',()=>{
  for(const [seed,branch] of [[1,1],[12345,-1]])for(const seat of [0,1]){
    // Each bit indicates whether the corresponding punch was guarded.
    for(let mask=0;mask<16;mask++){
      const m=new Match(0,0,seed),a=m.fighters[seat],b=m.fighters[1-seat];
      advance(m,countdown);
      a.x=seat?120:880;
      b.x=seat?48:952;
      let rage=0;
      for(let i=0;i<4;i++){
        const block=mask&(1<<i),defense=block?(seat?LEFT:RIGHT):0;
        advance(m,[4,16,16,19][i],seat?defense:HIT,seat?HIT:defense);
        if(!block)rage+=20;
        assert.equal(b.hit,m.tick);
        assert.deepEqual([a.chain,a.rage,b.blow],[branch*(i+1),rage,block?0:a.chain]);
        if(block)assert.deepEqual([b.pose,b.damage,b.lock,b.resist],[2,2,0,0]);
      }
      assert.equal(a.linkUntil,0);
      assert.equal(a.fatigue,mask===15?30:0);
      if(mask&8){
        advance(m,1,seat?HIT:0,seat?0:HIT);
        assert.equal(b.pose,4);
      }else assert.deepEqual([b.damage,b.pose],[24,branch>0?23:24]);
    }
  }
});

test('a gap, miss, intervening skill or received hit breaks the string',()=>{
  for(const reason of ['timeout','miss','skill','hit']){
    const m=closeRange(0,1),[a,b]=m.fighters;
    advance(m,4,HIT);
    assert.ok(a.linkUntil>m.tick);
    if(reason==='timeout')advance(m,31);
    if(reason==='miss'){
      b.x=900;
      advance(m,12);advance(m,1,HIT);advance(m,16);
    }
    if(reason==='skill'){advance(m,12);advance(m,1,ALT);advance(m,31);}
    if(reason==='hit'){advance(m,8);advance(m,4,0,HIT);advance(m,10);}
    assert.equal(a.linkUntil,0,reason);
    b.x=a.x+77;
    advance(m,4,HIT);
    assert.equal(Math.abs(b.blow),1,reason);
  }
});

test('only an unguarded fourth punch earns the heavy hit and control respects immunity',()=>{
  for(const defense of ['guard','whiff','armor','resist']){
    const m=closeRange(0,2),[a,b]=m.fighters;
    advance(m,49,HIT);
    assert.equal(a.rage,60);
    const hp=b.hp;
    if(defense==='whiff')b.x=910;
    if(defense==='armor'){b.buff=4;b.buffLeft=50;}
    if(defense==='resist')b.resist=55;
    advance(m,12,HIT,defense==='guard'?RIGHT:0);
    assert.ok(![23,24].includes(b.pose));
    const damage={guard:2,whiff:0,armor:12,resist:24}[defense];
    assert.equal(b.hp,hp-damage);
    assert.equal(a.rage,damage>=10?80:60);
    assert.equal(a.linkUntil,0);
  }
});

test('fixed stream of ten thousand starters approaches the 70/30 split',()=>{
  const m=new Match(0,1,87621);
  let straight=0;
  for(let i=0;i<10000;i++){
    m.resetRound(0,1);
    m.roundTick=countdown;
    advance(m,1,HIT);
    if(m.fighters[0].chain===1)straight++;
  }
  assert.ok(straight>6800&&straight<7200);
  console.log('Chixiao starters: A',straight,'C',10000-straight);
});
