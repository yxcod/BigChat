const test=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs'),vm=require('node:vm');
const Arena=require('../../../assets/games/arena/rules.js');
const read=name=>fs.readFileSync(require.resolve('../../../assets/games/arena/'+name));
const source=read('sfx_index.js')+'\n'+read('sfx.js')+'\n;({arenaCues,arenaAudio,ArenaSfxIndex})';
const {arenaCues,ArenaSfxIndex}=vm.runInNewContext(source,{Arena});

function scene(hero,enemy=0,gap=80){
  const m=new Arena.Match(hero,enemy,1),[a,b]=m.fighters;
  m.tick=m.roundTick=160;a.x=350;b.x=a.x+gap;
  const tracks=[];
  const cues=arenaCues((name,gain,rate,pan)=>{
    assert.ok(ArenaSfxIndex[name],name);
    assert.ok(gain>0&&gain<1&&rate>0&&rate<2&&Math.abs(pan)<=.36);
    tracks.push(name);
  });
  function advance(n,keys,guard=0){
    for(let i=0;i<n;i++){
      m.input(0,keys);m.input(1,guard);m.step();cues.frame(m);
      const count=tracks.length;
      cues.frame(m);assert.equal(tracks.length,count,'duplicate display frame');
    }
  }
  return {a,b,m,cues,tracks,advance};
}

test('offline PCM index has valid, separate, non-silent clips',()=>{
  const data=read('sfx.wav');
  assert.equal(data.toString('ascii',8,12),'WAVE');
  assert.equal(data.readUInt16LE(22),1);
  const rate=data.readUInt32LE(24);
  assert.equal(data.readUInt32LE(40),data.length-44);
  let last=0;
  for(const [start,seconds] of Object.values(ArenaSfxIndex)){
    const from=44+2*Math.round(start*rate),to=from+2*Math.round(seconds*rate);
    assert.ok(from>last&&to<=data.length);
    assert.ok(data.subarray(from,to).some(n=>n));
    assert.equal(data.readInt16LE(to-2),0);
    last=to;
  }
});

test('each hero has a distinct material on contact and a separate windup on misses',()=>{
  const materials=['ember','ice','iron','pierce','spark','ironPalm','petal','pulse'];
  for(const [id,accent] of materials.entries()){
    const hit=scene(id),miss=scene(id,0,735);
    hit.advance(12,16);miss.advance(12,16);
    assert.ok(hit.tracks.includes(accent),id);
    assert.ok(miss.tracks.length>0);
    assert.ok(!miss.tracks.includes(accent));
    assert.ok(!hit.tracks.includes('heavy'));
  }
});
test('every hero has distinct skill one, skill two and ultimate releases',()=>{
  for(let id=0;id<8;id++){
    const groups=[32,256,512].map(keys=>{
      const s=scene(id,0,400);s.a.rage=100;s.advance(1,keys);
      assert.ok(s.tracks.length>0);
      return s.tracks.join();
    });
    assert.equal(new Set(groups).size,3,id);
  }
});
test('guard, invulnerability and burning never play full hit or critical layers',()=>{
  for(const immune of [true,false]){
    const s=scene(0,2);
    if(immune)Object.assign(s.b,{buff:9,buffLeft:180});
    s.advance(8,16,2);
    assert.ok(s.tracks.includes(immune?'bell':'guard'));
    assert.ok(!s.tracks.includes('ember'));
  }
  const s=scene(0,1,240);
  Object.assign(s.b,{pose:Arena.blaze.TRAPPED,lock:90,age:14});
  s.advance(31,0);
  assert.deepEqual(s.tracks,['ember','ember','ember']);
});
test('only the fourth fist thunders, rollback does not repeat it, a new round can',()=>{
  const s=scene(0,1,67);
  s.advance(59,16);
  assert.equal(s.tracks.filter(k=>k==='heavy').length,1);
  const count=s.tracks.length;
  s.b.hit--;s.cues.frame(s.m);s.b.hit++;s.cues.frame(s.m);
  assert.equal(s.tracks.length,count);
  s.cues.reset();s.cues.frame(s.m);
  assert.equal(s.tracks.filter(k=>k==='heavy').length,2);
});
test('hammer lands twice, a stunned smash has a separate fracture, salvo reserves phoenix for release',()=>{
  const air=scene(2,0,180);
  air.a.y=66;air.a.vy=8;air.advance(31,256);
  assert.equal(air.tracks.filter(x=>x==='stone').length,2);
  const smash=scene(2);
  Object.assign(smash.b,{pose:15,lock:60});smash.advance(18,256);
  for(const name of ['stone','iron','rupture'])assert.ok(smash.tracks.includes(name));
  const song=scene(7,0,201);song.a.rage=100;
  song.advance(65,512|16);
  assert.ok(!song.tracks.includes('phoenix'));
  assert.equal(song.tracks.filter(n=>n==='pulse').length,2);
  song.advance(66,128|16);
  assert.ok(song.tracks.includes('phoenix'));
});
test('single local decode, bounded voices, mute and background silence immediately',async()=>{
  let fetched=0,live=0;
  class Context{
    state='running';
    createGain(){return {gain:{},connect(){}};}
    createWaveShaper(){return {connect(){}};}
    createBufferSource(){return {playbackRate:{},connect(){},start(){live++;},stop(){live--;}};}
    async decodeAudioData(){return {};}
  }
  const {arenaAudio}=vm.runInNewContext(source,{Arena,window:{AudioContext:Context},
    fetch:async url=>{assert.equal(url,'sfx.wav');fetched++;return {ok:true,arrayBuffer:()=>read('sfx.wav')};}});
  const sound=arenaAudio();
  sound.enable(false);sound.unlock();assert.equal(fetched,0);
  sound.enable(true);sound.unlock();await new Promise(resolve=>setImmediate(resolve));
  for(let i=0;i<100;i++)sound.ui('select');
  assert.equal(live,18);
  sound.show(false);sound.ui('win');assert.equal(live,0);
  sound.show(true);sound.ui('select');assert.equal(live,1);
  sound.enable(false);assert.equal(live,0);assert.equal(fetched,1);
});

test('volt reflects with a bell and plays distant thunder once at the strike, never on warning',()=>{
  const counter=scene(4,0,270);
  counter.a.cells=3;
  counter.advance(1,33,160);
  assert.ok(counter.tracks.includes('bell'));
  counter.tracks.length=0;
  counter.advance(27,0,160);
  assert.equal(counter.tracks.filter(n=>n==='bell').length,1);
  const {a,m,tracks,cues,advance}=scene(4,0,250);
  a.rage=100;advance(1,512);advance(20,0);advance(1,640);advance(23,0);
  assert.ok(tracks.includes('induction'));
  assert.equal(tracks.includes('skyfall'),false);
  const warning=structuredClone(m);
  advance(1,0);cues.frame(warning);cues.frame(m);
  assert.equal(tracks.filter(n=>n==='skyfall').length,1);
});
