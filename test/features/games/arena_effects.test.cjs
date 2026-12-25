const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const Arena = require('../../../assets/games/arena/rules.js');
const sheets=['elements.webp','duel.webp','crowns.webp','solar.webp','pearl-ice.webp','rime.webp','phoenix.webp'];

const scripts = ['effects.js', 'jade.js','mengli.js','numbers.js','shen.js','ling.js','qian.js','monk.js','volt.js','crag.js', 'paint.js'].map(name =>
    fs.readFileSync(require.resolve('../../../assets/games/arena/' + name), 'utf8'));

test('Android WebView decode pressure does not block valid sheets or hide broken files', async () => {
  const warm=vm.runInNewContext(scripts.join('\n')+'\nprepareArenaImages',{
    Arena,window:{addEventListener(){}},
    document:{getElementById:()=>({getContext:()=>({setTransform(){}})})},
    innerWidth:780,innerHeight:366,devicePixelRatio:2,
    Image:class{async decode(){}},
  });
  let active=0,peak=0;
  const images=Array.from({length:10},(_,i)=>({
    src:'atlas-'+i+'.webp',complete:true,naturalWidth:1254,naturalHeight:1254,
    async decode(){
      peak=Math.max(peak,++active);
      await Promise.resolve();
      active--;
      throw new Error('EncodingError');
    },
  }));
  images[0].complete=false;
  const warming=warm(images);
  await new Promise(resolve=>setImmediate(resolve));
  images[0].complete=true;
  images[0].onload();
  await warming;
  assert.equal(peak,2);
  await assert.rejects(warm([{...images[1],naturalWidth:0}]),/atlas-1.webp/);
});

test('Shen idle uses the transparent animation source, separate from the draft poster',()=>{
  const file=Arena.heroes[8].file;
  assert.equal(file,'shen');
  const data=fs.readFileSync(require.resolve('../../../assets/games/arena/'+file+'.webp'));
  assert.equal(data.toString('ascii',12,16),'VP8X');
  assert.ok(data[20]&16,'alpha channel');
  assert.deepEqual([data.readUIntLE(24,3)+1,data.readUIntLE(27,3)+1],[1172,1342]);
});

// Execute the actual renderer with a recording context. Syntax checks alone
// cannot catch a missing variable in a spell that only runs on specific frames.
test('each cast, guard impact and fatigue frame draws both actors with finite coordinates', async () => {
  let draws = 0, depth = 0, lastDraw;
  const check = (...coords) => assert.ok(coords.every(Number.isFinite));
  const gradient = (...coords) => {
    check(...coords);
    return {addColorStop(offset) { assert.ok(offset >= 0 && offset <= 1); }};
  };
  const context = {
    save() { depth++; },
    restore() { assert.ok(depth > 0); depth--; },
    drawImage(image, ...coords) {
      check(...coords);
      if(sheets.includes(image.src))return;
      draws++; lastDraw = coords;
    },
    createLinearGradient: gradient,
    createRadialGradient: gradient,
    fillText() {}, strokeText() {},
  };
  for (const op of [
    'arc', 'ellipse', 'translate', 'rotate', 'transform', 'setTransform', 'scale',
    'beginPath', 'closePath', 'fill', 'moveTo', 'lineTo', 'stroke', 'clip',
    'fillRect', 'clearRect', 'quadraticCurveTo', 'bezierCurveTo',
  ]) context[op] = check;
  const canvas = {getContext: () => context};
  const art = vm.runInNewContext(scripts.join('\n') + '\nArenaArt', {
    Arena, tone() {}, window: {addEventListener() {}}, document: {getElementById: () => canvas, createElement: () => ({getContext:()=>({...context})})},
    innerWidth: 780, innerHeight: 366, devicePixelRatio: 2,
    Image: class {
      complete = true;
      naturalWidth = 1280;
      naturalHeight = 1280;
      async decode() {}
    },
  });
  await art.loaded;
  for (const id of Arena.heroes.keys()) {
    const m = new Arena.Match(id, (id + 1) % Arena.heroes.length);
    const [a, b] = m.fighters;
    if(id===10){
      for(const pose of [0,1,2,3,4,5,6,7,8,11,12,13,57,58,59,60]){
        Object.assign(a,{pose,route:1,chain:4,thread:100,dollX:714});
        for(let n=0;n<132;n+=3){a.age=n;art.draw(m,0,n*16,16);assert.equal(depth,0);}
      }
      continue;
    }
    if(id===9){
      for(const pose of [0,1,2,3,4,5,6,7,8,11,12,13,52,53,54]){
        Object.assign(a,{pose,route:1,chain:4,ringPower:1,kicks:9,bells:4});
        for(let n=0;n<143;n+=3){
          a.age=n;art.draw(m,0,n*16,16);assert.equal(depth,0);
        }
      }
      continue;
    }
    if(id===8){
      art.reset();
      m.tick=m.roundTick=160;
      a.wine=1;a.wineLeft=300;
      for(let tick=0;tick<96;tick++){
        m.input(0,tick===0?32:0);m.step();
        const before=structuredClone(a.blades);
        art.draw(m,0,m.tick*16,16);
        assert.deepEqual(a.blades,before);
        assert.equal(depth,0);
      }
      assert.equal(a.bladeMask,15);
      for(const pose of [0,1,4,6,13,45,46,47,48,49,50,51]){
        Object.assign(a,{pose,chain:4,route:3,wine:2});
        for(let n=0;n<62;n++){a.age=n;art.draw(m,0,n*16,16);assert.equal(depth,0);}
      }
      continue;
    }
    if(b.id===5)b.monkKit=false;
    if(id===5)a.monkKit=false;
    if(b.id===4)b.voltKit=false;
    art.reset();
    // The uniform running atlas remains active for pre-gauntlet rooms.
    if(id===4)a.voltKit=false;
    // The local sprite is drawn last. Check its upper-body centre across
    // several strides using the measured alpha centres of the running cels.
    const centres = [[66,72],[51,56],[69,73],[65,71],[73,74],[66,71],[71,74],[79,79]][id];
    const positions = [];
    const seen = new Set();
    for (let stride=0;stride<40;stride++) {
      Object.assign(a, {pose:1, age:15, stride});
      art.draw(m, 0, 16 * stride, 16);
      const [sx,sy,w,,x,,width] = lastDraw;
      const cel = sx/w;
      assert.equal(sy, 0);
      assert.ok(cel===2 || cel===3);
      seen.add(cel);
      positions.push(centres[cel-2]+128*x/width);
    }
    assert.equal(seen.size, 2);
    assert.ok(Math.max(...positions)-Math.min(...positions)<1);
    for (const pose of [...Arena.casts, 14, 15, 16]) {
      Object.assign(a, {pose, lock: 35, orb: pose === 6 ? 420 : -1});
      Object.assign(b, {hit: m.tick, pose: 2, blocked: true, damage: 2});
      for (const age of [0, 4, 10, 20]) {
        a.age = age;
        a.fatigue = pose === 16 ? 30 - age : 0;
        b.hit = m.tick - age;
        draws = 0;
        art.draw(m, 0, 16 * m.tick++, 16);
        // The double overhead pose clips a second raised arm from the same sheet.
        const ghosts=a.jadeKit&&pose===6&&age>1&&age<20?2:0;
        assert.equal(draws, a.cragKit&&pose===11&&age===10?3:2+ghosts);
        assert.equal(depth, 0);
      }
    }
  }
});

test('the leading hammer edge meets the hurtbox throughout the active window',()=>{
  const source=fs.readFileSync(require.resolve('../../../assets/games/arena/crag.js'),'utf8');
  const noop=()=>{},gradient=()=>({addColorStop:noop});
  const stack=[],edges=[];
  let x=0,scale=1;
  const ctx=new Proxy({
    save(){stack.push([x,scale]);},
    restore(){[x,scale]=stack.pop();},
    translate(dx){x+=dx*scale;},
    scale(s){scale*=s;},
    // Each hammer is painted as a unit circle under a uniform local scale.
    ellipse(cx,cy,rx,ry){if(!cx&&!cy&&rx===1&&ry===1)edges.push(x+scale);},
    createLinearGradient:gradient,createRadialGradient:gradient
  },{get:(obj,key)=>obj[key]??noop});
  const art=vm.runInNewContext(source+'\narenaHammers',{Arena})(ctx,{mineral:noop,reduced:()=>true});
  const [p,o]=new Arena.Match(2,0,1).fighters;
  function check(size,reach,start,end){
    o.x=p.x+reach;
    for(p.age=start;p.age<=end;p.age++){
      edges.length=0;
      art.draw(p,o,150+p.age,size,1,{naturalWidth:1254},0,.5,1,0,0);
      assert.equal(edges.length,2);
      assert.ok(Math.abs(Math.max(...edges)+Arena.crag.bodyRadius-reach)<1e-6,
        JSON.stringify({size,reach,p,edges}));
    }
  }
  for(const size of [125,175])for(const cragReach of [145,210])for(const buff of [0,Arena.crag.Rage]){
    Object.assign(p,{cragReach,buff,buffLeft:200});
    for(const route of [1,2,3])for(const chain of [1,2,3,4]){
      Object.assign(p,{pose:4,chain,route});
      const start=Arena.crag.firstFrame(chain);
      check(size,cragReach,start,start+Arena.crag.activeFrames-1);
    }
    for(const pose of [5,9,10]){
      p.pose=pose;
      const move=Arena.crag.variants[pose];
      check(size,Arena.crag.variantReach(p,move),move.start,move.end);
    }
  }
});

test('mirror matches recolor only the opponent without canvas filters or per-frame readbacks',async()=>{
  const sources=[];
  let reads=0, tint, denied=false, jobs=0, closed=0, terminated=0;
  const palette=fs.readFileSync(require.resolve('../../../assets/games/arena/palette.js'),'utf8');
  class Worker {
    constructor(file){assert.equal(file,'palette.js');jobs++;}
    postMessage(data){
      const self={postMessage:sheet=>this.onmessage({data:sheet})};
      vm.runInNewContext(palette,{
        self,OffscreenCanvas,
        fetch:async url=>({blob:async()=>url}),
        createImageBitmap:async url=>({url,width:1254,height:1254,close:noop}),
      });
      self.onmessage({data});
    }
    terminate(){terminated++;}
  }
  class OffscreenCanvas{
    constructor(w,h){
      this.width=w;this.height=h;
      this.buffer=document.createElement('canvas').buffer;
    }
    getContext(){return this.buffer;}
    transferToImageBitmap(){return {buffer:this.buffer,close:()=>closed++};}
  }
  const noop=()=>{};
  const context=new Proxy({
    createLinearGradient:()=>({addColorStop:noop}),
    createRadialGradient:()=>({addColorStop:noop}),
    drawImage(source){if(!sheets.includes(source.src))sources.push(source);},
  },{get:(obj,key)=>obj[key]??noop});
  const document={
    getElementById:()=>({getContext:()=>context}),
    createElement(name){
      assert.equal(name,'canvas');
      const buffer={
        drawImage(source){this.original=source;},
        getImageData(){
          reads++;
          if(denied)throw Error('readback unavailable');
          return {data:new Uint8ClampedArray([255,0,0,127,12,34,56,0])};
        },
        putImageData({data}){tint=Array.from(data);},
        fillRect(){this.fallback=this.globalCompositeOperation;},
      };
      return {getContext:()=>buffer,buffer};
    },
  };
  const code=['effects.js','jade.js','mengli.js','numbers.js','shen.js','ling.js','qian.js','monk.js','volt.js','crag.js','paint.js'].map(file=>
    fs.readFileSync(require.resolve('../../../assets/games/arena/'+file),'utf8'));
  const art=vm.runInNewContext(code.join('\n')+'\nArenaArt',{
    Arena,document,tone:noop,window:{addEventListener:noop},Worker,OffscreenCanvas,
    innerWidth:780,innerHeight:366,devicePixelRatio:2,
    Image:class{complete=true;naturalWidth=1254;naturalHeight=1254;async decode(){}},
  });
  await art.loaded;
  function draw(a,b,seat){
    sources.length=0;
    art.draw(new Arena.Match(a,b),seat,0,16);
    return sources.slice();
  }
  const [other,own]=draw(0,1,0);
  assert.equal(reads,0);
  const [alternate,local]=draw(0,0,0);
  assert.equal(local,own);
  assert.equal(alternate,own); // Warmup never waits on the other thread.
  assert.equal(reads,0);
  await new Promise(resolve=>setImmediate(resolve));
  assert.deepEqual(tint,[0,100,0,127,12,34,56,0]);
  const [again,secondSeat]=draw(0,0,1);
  assert.notEqual(again,alternate);
  assert.equal(again.buffer.original.url,own.src);
  assert.equal(draw(0,0,0)[0],again);
  assert.equal(jobs,1);
  assert.equal(secondSeat,own);
  assert.equal(reads,1);
  assert.equal(draw(0,1,0)[0],other);
  denied=true;
  assert.equal(draw(1,1,1)[0],other);
  await new Promise(resolve=>setImmediate(resolve));
  const [fallback]=draw(1,1,1);
  assert.equal(fallback.buffer.original,other);
  assert.equal(fallback.buffer.fallback,'source-atop');
  // Casting poses have their own palette cache. Switching the base sheet
  // still releases the previous fighter bitmap.
  assert.equal(closed,0);
  assert.equal(terminated,2);
  assert.equal(draw(1,1,0)[0],fallback);
  assert.equal(reads,2);
  draw(2,2,0);
  await new Promise(resolve=>setImmediate(resolve));
  assert.equal(closed,1);
  assert.equal(terminated,3);
});

test('local elemental layers follow combat ticks without blocking readiness or changing simulation', async()=>{
  const tiles=[];
  const poses=new Set();
  let depth=0,atlases=0,finish;
  const pending=new Promise(resolve=>{finish=resolve;});
  const gradient={addColorStop(){}};
  const ctx=new Proxy({
    save(){depth++;},restore(){assert.ok(depth>0);depth--;},
    createLinearGradient:()=>gradient,createRadialGradient:()=>gradient,
    drawImage(image,...coords){
      assert.ok(coords.every(Number.isFinite));
      if(image.src==='strikes.webp'){
        const [x,y,w,h]=coords;
        assert.ok(x>=0&&y>=0&&x+w<=1254&&y+h<=1254);
        poses.add(x+','+y);
      }
      const sheet=sheets.indexOf(image.src);
      if(sheet<0)return;
      const [x,y,w,h]=coords;
      if(sheet===6){
        assert.ok(w>0&&h>0&&x>=0&&y>=0&&x+w<=image.naturalWidth&&y+h<=image.naturalHeight);
        tiles.push(49+Number(x>0));
        return;
      }
      if(sheet===5){
        assert.ok(w>0&&h>0&&x>=0&&y>=0&&x+w<=512&&y+h<=512);
        tiles.push(45+Number(x>=256)+2*Number(y>=330));
        return;
      }
      if(sheet===4){
        assert.ok(w>0&&h>0&&x>=0&&y>=0&&x+w<=942&&y+h<=942);
        tiles.push(36+Math.floor((x+w/2)/314)+3*Math.floor((y+h/2)/314));
        return;
      }
      if(sheet===3){
        assert.ok(w>0&&h>0&&x>=0&&y>=0&&x+w<=1254&&y+h<=1254);
        tiles.push(27+Math.floor((x+w/2)/418)+3*Math.floor((y+h/2)/418));
        return;
      }
      assert.equal(w,256);assert.equal(h,256);
      assert.ok(x>=0&&y>=0&&x<=512&&y<=512);
      tiles.push(sheet*9+(x+3*y)/256);
    },
  },{get:(obj,key)=>obj[key]??(()=>{})});
  const code=['effects.js','jade.js','mengli.js','numbers.js','shen.js','ling.js','qian.js','monk.js','volt.js','crag.js','paint.js'].map(file=>
    fs.readFileSync(require.resolve('../../../assets/games/arena/'+file),'utf8'));
  const art=vm.runInNewContext(code.join('\n')+'\nArenaArt',{
    Arena,document:{getElementById:()=>({getContext:()=>ctx})},tone(){},
    window:{addEventListener(){}},innerWidth:852,innerHeight:393,devicePixelRatio:2,
    Image:class{
      complete=true;naturalWidth=1254;naturalHeight=1254;
      decode(){
        if(sheets.includes(this.src)){atlases++;return pending;}
        return Promise.resolve();
      }
    },
  });
  await art.loaded;
  function draw(m,dt=16){
    const before=JSON.stringify(m);
    tiles.length=0;
    art.draw(m,0,m.tick*1000/60,dt);
    assert.equal(JSON.stringify(m),before);
    assert.equal(depth,0);
    assert.ok(tiles.filter(t=>t<36).length<=24);
    assert.ok(tiles.length<=44,'combined atlas budget '+tiles.length);
    return tiles.slice();
  }
  const wave=new Arena.Match(4,1);
  Object.assign(wave.fighters[0],{voltKit:false,pose:12,age:10});
  assert.deepEqual(draw(wave),[]);
  finish();await pending;
  const full=draw(wave);
  assert.ok(full.includes(6)&&full.includes(7)&&full.includes(8));
  const lean=draw(wave,33);
  assert.ok(lean.includes(7)&&lean.length<full.length);
  for(let f=0;f<60;f++)draw(wave);
  assert.deepEqual(draw(wave),full);

  for(const id of [0,1,4]){
    art.reset();
    const m=new Arena.Match(id,2);
    m.roundTick=m.tick=200;
    const [caster,victim]=m.fighters;
    if(id===5)caster.monkKit=false;
    if(id===4)caster.voltKit=false; // Original elemental atlas in mixed-version rooms.
    caster.rage=100;
    caster.x=id===4?400:210;
    victim.x=id===4?570:id===1?896:650;
    m.input(0,id===4?160:512);
    const seen=new Set();
    for(let f=0;f<155;f++){
      m.step();
      const layers=draw(m);
      for(const tile of layers)seen.add(tile);
      if(id===1&&f===40)assert.ok(caster.pose===0&&layers.includes(38));
      if(id===1&&f===70)assert.ok(victim.pose===0&&victim.chill&&layers.includes(37));
      if(f===154)assert.deepEqual(layers.filter(t=>t!==36&&t!==38),[]);
    }
    assert.ok(victim.hp<victim.maxHp);
    for(const tile of (id===0?[0,1,2]:id===1?[36,37,38,41,43]:[6,7,8]))assert.ok(seen.has(tile));
  }
  art.reset();
  const guard=new Arena.Match(1,2);
  guard.tick=100;
  Object.assign(guard.fighters[1],{pose:2,blocked:true,damage:5,hit:99});
  assert.ok(draw(guard).includes(36));
  Object.assign(guard.fighters[0],{pose:6,age:10,orbSlot:0,orb:490});
  assert.ok(draw(guard).includes(44));
  assert.ok(!draw(guard).includes(17));
  assert.equal(atlases,6);

  // Returning pearl: vapor follows the target, heel marks stay on the
  // floor. No chest sigil, whirlpool or moving trail during a jump.
  for(const dir of [-1,1]){
    art.reset();
    const cold=new Arena.Match(1,2);
    const victim=cold.fighters[1];
    cold.tick=203;
    Object.assign(victim,{x:500,dir,mark:90});
    const still=draw(cold);
    assert.ok(still.includes(45)&&still.includes(46)&&still.includes(47));
    for(const tile of [37,43,48])assert.ok(!still.includes(tile));
    for(let i=0;i<45;i++){
      cold.tick++;victim.mark--;victim.x+=dir;
      const step=draw(cold);
      assert.deepEqual(draw(cold),step);
      const tracks=step.filter(t=>t===48).length;
      assert.ok(tracks>0&&tracks<=6);
    }
    victim.y=70;
    for(let i=0;i<36;i++){
      cold.tick++;victim.mark--;victim.x-=dir;
      const air=draw(cold);
      assert.ok(!air.includes(47));
      if(i===35)assert.ok(!air.includes(48));
    }
    victim.y=0;cold.tick++;draw(cold);
    victim.x+=dir;cold.tick++;
    assert.ok(draw(cold).includes(48));
    cold.tick--;victim.mark=0;
    assert.ok(!draw(cold).some(t=>t>=45));
    victim.mark=60;draw(cold);
    cold.tick++;victim.x-=dir;
    assert.ok(draw(cold).includes(48));
    victim.pose=Arena.frost.FROZEN;victim.lock=72;victim.age=8;victim.mark=0;
    const frozen=draw(cold);
    assert.ok(frozen.includes(42)&&!frozen.some(t=>t>=45));
  }
  art.reset();
  for(const seed of [1,12345])for(const block of [false,true]){
    art.reset();
    const m=new Arena.Match(0,2,seed);
    m.tick=m.roundTick=180;
    m.fighters[1].x=m.fighters[0].x+85;
    for(let i=0;i<90;i++){
      m.input(0,i<55?16:0);
      m.input(1,block&&i>=48?2:0);
      m.step();
      const layers=draw(m);
      if(i<54)assert.deepEqual(layers,[]);
      if(i===54){
        if(block)assert.ok(!layers.some(id=>id>=27));
        else assert.ok(layers.includes(34));
      }
    }
  }
  assert.equal(poses.size,9);
  for(const dt of [16,33]){
    art.reset();
    const combo=new Arena.Match(0,2);
    combo.tick=combo.roundTick=180;
    const [a,b]=combo.fighters;
    a.rage=100;
    combo.input(0,1);combo.step();combo.input(0,258);
    const seen=new Set();
    for(let n=0;n<205;n++){
      combo.step();
      combo.input(0,b.pose===Arena.blaze.TRAPPED&&b.age===9?512:0);
      for(const tile of draw(combo,dt))seen.add(tile);
    }
    for(const id of [27,28,29,32,33,34,35])assert.ok(seen.has(id),'missing layer '+id);
    assert.deepEqual(draw(combo),[]);
    combo.input(0,96);
    for(let i=0;i<10;i++)combo.step();
    const upper=draw(combo,dt);
    assert.ok(upper.includes(30)&&upper.includes(31));
  }

  // Exercise the actual hammer renderer with and without the slow-frame
  // budget. Every draw must leave both combat state and canvas depth intact.
  for(const dt of [16,33]){
    const m=new Arena.Match(2,0,17);
    m.tick=m.roundTick=200;
    const [p,o]=m.fighters;
    p.x=380;o.x=500;
    art.reset();
    for(const route of [1,2,3])for(const chain of [1,2,3,4]){
      Object.assign(p,{pose:4,route,chain});
      for(const age of [1,5,8,12,16,21]){
        p.age=age;m.tick++;
        const frames=draw(m,dt);
        if(chain===4&&age===12)assert.ok(frames.includes([0,29,30,35][route]));
      }
    }
    for(const pose of [Arena.crag.VOLLEY,Arena.crag.ORBIT,2,11,6]){
      const wild=pose===Arena.crag.ORBIT||pose===2;
      Object.assign(p,{pose,chain:0,y:pose===Arena.crag.VOLLEY?120:0,
        buff:wild?Arena.crag.Rage:0,buffLeft:wild?225:0,reflect:m.tick+6});
      for(const age of [0,6,11,15,21,24,26,29]){
        p.age=age;m.tick++;
        const frames=draw(m,dt);
        if(pose===Arena.crag.VOLLEY&&age===24)assert.ok(frames.includes(35));
        if(pose===Arena.crag.ORBIT)assert.ok(frames.includes(29));
      }
    }
  }
  // Advance real attacks, including the first 20 ticks after recovery.
  // A player can walk out of their own visual tail and attack normally.
  for(const [id,signature] of [15,41,32,20,22,23,25].entries()){
    art.reset();
    const m=new Arena.Match(id,id===2?0:2);
    m.roundTick=m.tick=200;
    const [p]=m.fighters;
    if(id===5)p.monkKit=false;
    if(id===4)p.voltKit=false; // Pre-gauntlet finisher.
    p.rage=100;
    m.input(0,512);
    for(let a=0;a<=60;a++){
      if(a===1)m.input(0,0);
      if(a===38)m.input(0,2);
      m.step();
      const tiles=draw(m);
      if(a===15||a===44)assert.ok(tiles.includes(signature),id+' at '+a);
      if(a===44)assert.equal(p.pose,1);
      if(a>=58)assert.ok(!tiles.includes(signature)||id===2||id===1&&p.storm>0);
    }
  }
  for(const id of [0,1]){
    const m=new Arena.Match(id,2);
    const p=m.fighters[0];
    // Pre-pearl rooms retain the original frost layers.
    p.iceKit=false;
    for(const pose of [2,4,5,6,9,10,11,12]){
      art.reset();
      Object.assign(p,{pose,age:6});
      assert.ok(draw(m).some(t=>t>=9&&t<=14),id+' pose '+pose);
    }
    p.pose=13;
    draw(m);
    m.tick+=38;
    p.pose=0;
    assert.ok(draw(m).length>0);
    art.reset();
    assert.deepEqual(draw(m),[]);
  }
  for(const id of Arena.heroes.keys()){
    art.reset();
    const m=new Arena.Match(id,(id+1)%7);
    m.roundTick=m.tick=200;
    for(const seat of [0,1]){
      m.fighters[seat].rage=100;
      m.input(seat,512);
    }
    for(let f=0;f<120;f++){
      m.step();
      draw(m);
    }
  }
});

test('a confirmed Jade pass travels first, then keeps its ghost in reduced rendering',()=>{
  const code=fs.readFileSync(require.resolve('../../../assets/games/arena/jade.js'),'utf8');
  const factory=vm.runInNewContext(code+'\narenaJade',{Arena});
  const m=new Arena.Match(3,0,1),[p,o]=m.fighters;
  m.tick=m.roundTick=150;p.x=380;o.x=500;
  const frames=[];
  for(let i=0;i<37;i++){
    m.input(0,18);m.step();
    frames.push(structuredClone(m));
  }
  for(const reduced of [true,false]){
    let count=0;
    const noop=()=>{};
    const ctx=new Proxy({drawImage(){count++},createLinearGradient:()=>({addColorStop:noop})},
      {get:(obj,k)=>obj[k]??noop});
    const art=factory(ctx,{wind:noop,reduced:()=>reduced},noop);
    let prev=frames[13].fighters[0].x;
    for(let i=14;i<=19;i++){
      const f=frames[i],x=art.position(f.fighters[0],f.tick);
      assert.ok(x>prev);prev=x;
    }
    for(const i of [13,16,21,27,35]){
      const f=frames[i];count=0;
      art.draw(...f.fighters,f.tick,152,.9,{width:1254,height:1254},9,.44,.96,0,0);
      assert.equal(count,i>=14&&i<34?(reduced?2:3):1);
    }
  }
});

test('Mengli ward wraps both sides of the actor for 60 ticks, including reduced effects',()=>{
  const source=fs.readFileSync(require.resolve('../../../assets/games/arena/mengli.js'),'utf8');
  const music=vm.runInNewContext(source+'\narenaMusic',{Image:class{}});
  const noop=()=>{},gradient=()=>({addColorStop:noop});
  for(const reduced of [false,true]){
    let depth=0,ellipses=0;
    const ctx=new Proxy({
      save(){depth++;},restore(){assert.ok(--depth>=0);},
      createLinearGradient:gradient,createRadialGradient:gradient,
      ellipse(...args){assert.ok(args.every(Number.isFinite));ellipses++;},
    },{get:(obj,k)=>obj[k]??noop});
    const fx=music(ctx,{reduced:()=>reduced,mineral:noop},noop);
    const m=new Arena.Match(7,0,12);
    m.tick=m.roundTick=150;
    for(let i=0;i<=60;i++){
      m.input(0,i?2:32);m.step();
      const before=JSON.stringify(m);
      for(const front of [true,false]){
        ellipses=0;
        fx.scene(...m.fighters,m.tick,153,320,.92,front,{});
        assert.equal(ellipses>0,i<60);
        assert.equal(depth,0);
      }
      assert.equal(JSON.stringify(m),before);
    }
  }
});

test('Shen keeps flat boots and a trailing blade, with local wind and independent path samples',()=>{
  const source=fs.readFileSync(require.resolve('../../../assets/games/arena/shen.js'),'utf8');
  let pieces=0;
  const noop=()=>{};
  const document={createElement(tag){
    assert.equal(tag,'canvas');pieces++;
    const layer={};
    const ctx={
      scale:noop,translate:noop,beginPath:noop,moveTo:noop,lineTo:noop,closePath:noop,clip:noop,
      drawImage(source){layer.src=source.src;},
      fillRect(){layer.shaded=true;},
    };
    layer.getContext=()=>ctx;
    return layer;
  }};
  const create=vm.runInNewContext(source+'\narenaShen',{
    Arena,document,Image:class {naturalWidth=1280;async decode(){}},
  });
  const stack=[],images=[];
  let transform=[];
  const g={
    globalAlpha:1,
    save(){stack.push([transform,this.globalAlpha]);transform=transform.slice();},
    restore(){[transform,this.globalAlpha]=stack.pop();},
    createRadialGradient(){return {addColorStop(){}};},fillRect(){},
    drawImage(sheet,...crop){images.push({sheet:sheet.src,shaded:!!sheet.shaded,crop,transform,alpha:this.globalAlpha});},
  };
  for(const op of ['translate','rotate','scale','transform'])g[op]=(...args)=>transform.push([op,...args]);
  const shen=create(g,{reduced:()=>false},()=>{});
  const p=new Arena.Match(8,8).fighters[0];
  function draw(tick,pose,wine,seat=0){
    images.length=0;
    shen.actor({...p,pose,wine,age:tick,stride:tick},tick,150,0,{},null,seat,1);
    assert.equal(stack.length,0);
    return images.filter(i=>i.alpha<1);
  }
  const angles=[[],[],[],[]],plants=[null,null];
  let torso;
  for(let tick=1;tick<=42;tick++){
    p.x+=6;
    assert.equal(draw(tick,1,0).length,0);
    const [farFoot,farShin,farThigh,nearFoot,nearShin,nearThigh,body]=images;
    torso??=body;
    assert.equal(body.sheet,'shen-walk.webp');
    assert.deepEqual(body,torso);
    // Knees must bend independently of hip rotation on both sides.
    [farThigh,farShin,nearThigh,nearShin].forEach(({transform},i)=>{
      angles[i].push(transform.find(op=>op[0]==='rotate')[1]);
    });
    const soles=[farFoot,nearFoot];
    assert.notEqual(farFoot.shaded,nearFoot.shaded);
    let supported=false;
    soles.forEach(({crop,transform},i)=>{
      assert.ok(transform.every(op=>op[0]!=='rotate'&&op[0]!=='transform'));
      const scale=transform[0][1];
      const translations=transform.filter(op=>op[0]==='translate');
      const y=translations.reduce((v,op)=>v+op[2],1224); // sole baseline before transparent padding
      assert.ok(y<=0);
      if(y<-.001){plants[i]=null;return;}
      supported=true;
      const x=p.x+scale*translations.reduce((v,op)=>v+op[1],crop[0]);
      if(plants[i]!==null)assert.ok(Math.abs(x-plants[i])<1e-6);
      plants[i]=x;
    });
    assert.ok(supported);
  }
  const range=a=>Math.max(...a)-Math.min(...a);
  for(const i of [0,2]){
    assert.ok(range(angles[i])>.7);
    assert.ok(range(angles[i+1])>.7);
    assert.ok(range(angles[i].map((angle,j)=>angle-angles[i+1][j]))>.6);
  }
  for(let tick=43;tick<=61;tick++){
    p.x+=6;
    const echoes=draw(tick,1,1);
    if(tick>=47)assert.ok(echoes.length>0&&echoes.length<=4*7);
    assert.ok(echoes.every(e=>e.transform[0][1]<0));
    assert.deepEqual(images.at(-1),torso);
  }
  assert.equal(pieces,7); // All strides and afterimages share the same cutouts.
  assert.equal(draw(62,3,2,1).length,0);
  p.y=45;
  assert.ok(draw(66,3,2,1).some(e=>e.transform[0][2]===45));
  assert.equal(draw(67,3,0,1).length,0);
  p.y=0;
  assert.equal(draw(78,0,1).length,0);
  // Both sober and drunk: no body rotation, only subtle vertical breathing.
  // Wind changes independently in the ponytail and lower coat.
  function idle(tick,wine){
    draw(tick,0,wine);
    const body=images[0].transform;
    const [,sx,sy]=body.find(op=>op[0]==='scale');
    assert.ok(!body.some(op=>op[0]==='rotate'));
    assert.ok(Math.abs(sy/sx-1)<.0041);
    const wind=images.filter(i=>i.transform.at(-1)[0]==='transform');
    return [sx,sy,...[0,620].map(y=>wind.filter(i=>i.crop[1]===y).at(-1).transform.at(-1)[6])];
  }
  for(const wine of [0,1]){
    const a=idle(86,wine),b=idle(115,wine);
    assert.equal(a[0],b[0]);
    for(const i of [1,2,3])assert.notEqual(a[i],b[i]);
  }
  shen.reset();
  assert.equal(draw(79,1,1).length,0);
});

test('Shen registers blade light to each sword cel and reserves the full fan for hit four',()=>{
  const src=fs.readFileSync(require.resolve('../../../assets/games/arena/shen.js'),'utf8');
  const create=vm.runInNewContext(src+'\narenaShen',{
    Arena,Image:class {naturalWidth=2048;async decode(){}},
  });
  let reduced=false,ops=[],sparks=0;
  const stack=[],draws=[],noop=()=>{};
  const ctx={globalAlpha:1,
    save(){stack.push([ops,this.globalAlpha]);ops=ops.slice();},
    restore(){[ops,this.globalAlpha]=stack.pop();},
    createRadialGradient:()=>({addColorStop:noop}),fillRect:noop,
    drawImage(sheet,...rect){if(sheet.src==='shen-edge.webp')draws.push({ops,rect});},
    translate(x,y){ops.push([x,y]);},rotate(a){ops.push(a);},scale(x,y){ops.push([x,y]);},
    beginPath:noop,fill:noop,ellipse(){sparks++;},
  };
  const art=create(ctx,{reduced:()=>reduced},noop);
  const [p,target]=new Arena.Match(8,0,15).fighters;
  function draw(route,chain,wine,age=chain===4?12:9){
    draws.length=sparks=0;
    Object.assign(p,{pose:4,route,chain,wine,age});
    art.actor(p,50,150,0,{},null,0,1,target);
    assert.equal(stack.length,0);
    return draws[0];
  }
  for(const [route,chain,dx,dy,length,tipX,tipY,arc] of [
    [1,1,100,-184,307,68,-2,0], [1,2,88,-75,306,96,16,1],
    [1,3,88,-75,306,96,16,0], [1,4,145,-160,300,64,-2,0],
    [2,2,68,-244,308,77,-41,-1], [2,3,70,-23,307,97,14,0],
    [2,4,79,-248,319,60,-33,-1], [3,2,20,-172,310,110,10,0],
    [3,3,143,-84,305,83,1,0], [3,4,-70,-207,318,-90,35,-1],
  ]){
    for(const wine of [0,1,2]){
      const {ops,rect}=draw(route,chain,wine);
      const [[x,y],angle,[sx,sy]]=ops.slice(-3);
      const s=150/length;
      assert.ok(Math.hypot(x-dx*s,y-dy*s)<1e-6, JSON.stringify({route,chain,wine,x,y,dx,dy,s}));
      assert.ok(Math.hypot(100*sx*Math.cos(angle)-tipX*s,100*sx*Math.sin(angle)-tipY*s)<1e-6);
      assert.equal(Math.sign(sy),arc||1);
      assert.equal(rect[1],(wine===2?512:0)+(arc?256:0));
      assert.equal(draws.length,1+(chain===4?4:wine===1?2:0));
      for(const {rect} of draws.slice(1))assert.equal(rect[0],wine===2?256:0);
    }
  }
  assert.equal(draw(1,1,0,3),undefined);
  assert.equal(draw(1,4,2,17),undefined);
  // Impact holds the fourth pose for six ticks, including the peak light frame.
  const frozen=draw(1,4,2,7);
  draws.length=0;
  art.actor(p,55,150,0,{},null,0,1,target,12);
  assert.deepEqual(draws[0].ops,frozen.ops);
  assert.equal(draws[0].rect[0],4*256);
  assert.equal(draws.length,5);
  reduced=true;
  draw(1,1,1);assert.equal(draws.length,1);
  draw(1,4,2);assert.equal(draws.length,3);
  assert.equal(sparks,0);
  p.connected=true;target.hit=48;
  draw(1,4,2);assert.equal(sparks,4);
  target.hit=39;draw(1,4,2);assert.equal(sparks,0);
});

test('Ling full charge lights both bells and boots, clears on spend or decay and never changes the match',()=>{
  const src=fs.readFileSync(require.resolve('../../../assets/games/arena/ling.js'),'utf8');
  const create=vm.runInNewContext(src+'\narenaLing',{Arena,Image:class {naturalWidth=1254;async decode(){}}});
  let reduced=false;
  const stack=[],noop=()=>{};
  let pos,arcs,winds,stamps;
  const ctx={globalAlpha:1,
    save(){stack.push([pos,this.globalAlpha]);},
    restore(){[pos,this.globalAlpha]=stack.pop();},
    translate(x,y){pos=[pos[0]+x,pos[1]+y];},
    createLinearGradient(){winds.push(pos);return {addColorStop:noop};},
    drawImage(image,x,y){if(image.src==='ling-fx.webp')stamps.push([x,y,pos]);},
    arc(){arcs.push(pos);},
    scale:noop,rotate:noop,beginPath:noop,moveTo:noop,lineTo:noop,bezierCurveTo:noop,
    quadraticCurveTo:noop,fill:noop,stroke:noop,fillRect:noop,ellipse:noop,
  };
  const art=create(ctx,{reduced:()=>reduced},noop);
  const m=new Arena.Match(9,0,581),[p,o]=m.fighters;
  m.tick=m.roundTick=160;p.x=453;o.x=547;
  function step(n,key=0){while(n--){m.input(0,key);m.input(1,0);m.step();}}
  function render(){
    pos=[0,0];arcs=[];winds=[];stamps=[];
    const before=structuredClone(m.fighters);
    art.scene(p,o,m.tick,320,160,false,1);
    art.actor(p,o,m.tick,160,0,null,1,p.age);
    assert.deepEqual(m.fighters,before);
    assert.equal(stack.length,0);
  }
  step(48,16);assert.equal(p.bells,3);render();
  assert.equal(arcs.length+winds.length,0);
  step(4,16);assert.equal(p.bells,4);step(22);
  for(reduced of [false,true]){
    render();
    assert.equal(winds.length,2);
    assert.ok(winds[0][0]<0&&winds[1][0]>0);
    // Only the two bell sprites remain. The old waist and floor stamps are gone.
    assert.deepEqual(stamps.map(s=>s.slice(0,2)),[[56,762],[56,762]]);
    for(const [,,point] of stamps)assert.ok(arcs.some(a=>a[0]===point[0]&&a[1]===point[1]));
  }
  const standing=winds;
  step(1,8);step(4,16);render();assert.notDeepEqual(winds,standing);
  step(40);step(1,32);render();
  assert.equal(p.bells,0);assert.equal(arcs.length+winds.length,0);
  step(34);p.bells=4;p.bellFade=1;step(1);render();
  assert.equal(p.bells,3);assert.equal(arcs.length+winds.length,0);
});
