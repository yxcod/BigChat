const test=require('node:test');
const assert=require('node:assert/strict');
const vm=require('node:vm');
const fs=require('node:fs');
const Arena=require('../../../assets/games/arena/rules.js');
const {decode,camera}=require('../../../assets/games/arena/netcode.js');
const {basic,skill,periodic,ultimate,critical}=Arena.Impact;

function fight(a,b,d=84){
  const m=new Arena.Match(a,b,1);
  m.tick=m.roundTick=150;m.fighters[1].x=m.fighters[0].x+d;
  return m;
}
function run(m,n,keys=0,guard=0){
  while(n--){m.input(0,keys);m.input(1,guard);m.step();}
  const o=m.fighters[1];
  return [o.damage,o.impact];
}
test('damage source survives mitigation, projectile travel and same-frame impacts',()=>{
  const plain=fight(2,0),boosted=fight(2,7);
  assert.deepEqual(run(plain,16,256),[22,skill]);
  Object.assign(boosted.fighters[1],{pose:15,lock:60,ward:60});
  assert.deepEqual(run(boosted,16,256),[31,critical]);
  const fury=fight(4,0,340);
  Object.assign(fury.fighters[0],{voltKit:false,buff:6,buffLeft:12});
  assert.deepEqual(run(fury,31,256),[28,critical]);
  assert.equal(fury.fighters[0].buff,0);
  const m=fight(7,0,70);
  Object.assign(m.fighters[0],{rage:100,markTicks:70,stacks:2});
  assert.deepEqual(run(m,48,512|128|16),[46,critical]);
  const burst=fight(6,0);
  burst.fighters[0].rage=100;
  assert.deepEqual(run(burst,8,512),[37,ultimate]);
});
test('a light fourth note is empowered even without marks, a field only crits on detonation',()=>{
  const m=fight(7,0,68);
  assert.deepEqual(run(m,1,16),[6,basic]);
  for(let i=0;i<2;i++){run(m,26);run(m,1,16);}
  run(m,26);m.fighters[0].stacks=0;
  assert.deepEqual(run(m,1,16),[11,critical]);
  const v=fight(7,0);
  assert.deepEqual(run(v,30,128|256),[5,periodic]);
  assert.deepEqual(run(v,90),[15,critical]);
  const fire=fight(0,1);
  Object.assign(fire.fighters[1],{pose:Arena.blaze.TRAPPED,lock:90,age:14});
  assert.deepEqual(run(fire,1),[3,periodic]);
});
test('optional hit types decode in server order for full and compact frames',()=>{
  const full=fight(6,4),pair=full.fighters;
  for(const packet of [{fighters:pair},{fightersV1:[Array(32).fill(0),Array(32).fill(0)]}]){
    const state=decode({...packet,impact:critical|(periodic<<4)});
    assert.deepEqual(camera(state,1).fighters.map(f=>f.impact),[critical,periodic]);
  }
  assert.equal(decode(full),full);
});
const code=fs.readFileSync(require.resolve('../../../assets/games/arena/numbers.js'),'utf8');
function record(){
  const letters=[],anchors=[];
  let depth=0,paths=0;
  const ctx=new Proxy({
    save(){depth++;},restore(){depth--;},
    translate(x,y){if(depth===1)anchors.push(x);},
    fillText(label){letters.push(label);},
    fill(path){if(path)paths++;},
    createLinearGradient(){return {addColorStop(){}};}
  },{get:(o,k)=>o[k]??(()=>{})});
  const numbers=vm.runInNewContext(code+'\narenaNumbers',{Arena,Path2D:class{}})(ctx);
  return (m,lean=false)=>{
    letters.length=anchors.length=paths=0;
    const before=JSON.stringify(m);
    numbers.draw(m.fighters,m.fighters.map(p=>[p.x,310]),m.tick,450,150,lean);
    assert.equal(JSON.stringify(m),before);assert.equal(depth,0);
    return {letters:[...letters],anchors:[...anchors],paths};
  };
}
test('repeated frames do not duplicate hits, corrections replace critical text and rolled-back hits disappear',()=>{
  const draw=record(),m=fight(0,2),o=m.fighters[1];
  Object.assign(o,{hit:m.tick,damage:12,impact:critical});
  const frame=draw(m);
  assert.deepEqual(frame.letters,['暴击']);assert.equal(frame.paths,3);
  assert.deepEqual(draw(m,true),frame);
  Object.assign(o,{blocked:true,damage:2});assert.deepEqual(draw(m).letters,['格挡']);
  o.damage=0;assert.deepEqual(draw(m).letters,['免疫']);
  o.hit=-1;assert.equal(draw(m).anchors.length,0);
});
test('wall trades and overlapping ticks stay separate, expire and never grow without bound',()=>{
  const draw=record(),m=fight(2,2);
  for(const [i,p] of m.fighters.entries())Object.assign(p,{x:48+64*i,hit:m.tick,damage:44,impact:critical});
  const hit=draw(m);
  assert.ok(hit.anchors[1]-hit.anchors[0]>150);
  m.tick+=50;assert.equal(draw(m).anchors.length,0);
  const o=m.fighters[1];o.impact=periodic;
  for(let i=0;i<12;i++){o.hit=++m.tick;assert.equal(draw(m).anchors.length,Math.min(i+1,4));}
  m.tick+=28;assert.equal(draw(m).anchors.length,0);
});
