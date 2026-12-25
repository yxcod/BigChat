'use strict';
// Android WebView can reject decode() under pressure even for a loaded,
// drawable WebP. Keep requests parallel, but warm only two atlases at once.
async function prepareArenaImages(images){
  let next=0;
  async function warm(){
    while(next<images.length){
      const img=images[next++];
      try{
        await img.decode();
      }catch(error){
        // Wait for the actual load outcome if decoding was cancelled early.
        if(!img.complete)await new Promise(resolve=>{
          img.onload=img.onerror=()=>{img.onload=img.onerror=null;resolve();};
        });
        if(!img.naturalWidth||!img.naturalHeight){
          throw new Error('Cannot load '+img.src.split('/').pop()+': '+error);
        }
      }
    }
  }
  await Promise.all([warm(),warm()]);
}
const ArenaArt=(()=>{
  const {DRAGON,WHEEL,TRAPPED,ECLIPSE,SEALED,LIFTED,REELING,KNOCKED,eclipseDuration}=Arena.blaze;
  const canvas=document.getElementById('stage'),g=canvas.getContext('2d');
  const sprites=Arena.heroes.map(({file:name})=>{
    // Ling and Qian draw exclusively from their own animation sheets.
    if(name.startsWith('pick_'))return null;
    const img=new Image();
    img.src=name+'.webp';
    return img;
  });
  // Never read back pixels or create a full bitmap on the input thread.
  // Show the normal sprite during warmup, then swap the opponent only.
  const strikes=new Image(),alternates=[];
  const poses=new Image();
  poses.decoding='async';poses.fetchPriority='low';poses.src='pearl-poses.webp';
  let poseReady=false;
  poses.decode().then(()=>{poseReady=true;},()=>{});
  const {FROZEN,ROOTED,ICE_LIFT}=Arena.frost;
  strikes.decoding='async';strikes.fetchPriority='low';strikes.src='strikes.webp';
  let strikeReady=false;
  strikes.decode().then(()=>{strikeReady=true;},()=>{});
  function tint(image){
    const sheet=document.createElement('canvas');
    sheet.width=image.naturalWidth;
    sheet.height=image.naturalHeight;
    const ctx=sheet.getContext('2d');
    if(!ctx)return image;
    ctx.drawImage(image,0,0);
    ctx.globalCompositeOperation='source-atop';
    ctx.fillStyle='rgba(0,104,77,.48)';
    ctx.fillRect(0,0,sheet.width,sheet.height);
    return sheet;
  }
  function opponentAtlas(image){
    const index=image===qian.forms?10:image===qian.steps?11:image===ling.forms?8:image===ling.steps?9:image===shen.strideArt?7:image===shen.forms?5:image===shen.arts?6:image===volt.poses?3:image===volt.steps?4:image===poses?2:image===strikes?1:0,alternate=alternates[index];
    if(alternate?.source===image)return alternate.sheet;
    alternate?.worker?.terminate();
    alternate?.sheet.close?.();
    const entry=alternates[index]={source:image,sheet:image,worker:null};
    function finish(bitmap){
      entry.worker?.terminate();entry.worker=null;
      if(alternates[index]===entry)entry.sheet=bitmap||tint(image);
      else bitmap?.close();
    }
    if(typeof Worker==='undefined'||typeof OffscreenCanvas==='undefined'){
      finish();
    }else try{
      const worker=entry.worker=new Worker('palette.js');
      worker.onmessage=({data})=>finish(data);
      worker.onerror=()=>finish();
      worker.postMessage(image.src);
    }catch{finish();}
    return entry.sheet;
  }
  let height,floor,size,jump,shake=0;
  const sparks=[];
  const numbers=arenaNumbers(g);
  const fx=arenaEffects(g,glow);
  const hammers=arenaHammers(g,fx);
  const music=arenaMusic(g,fx,glow);
  const jade=arenaJade(g,fx,glow);
  const volt=arenaVolt(g,fx,glow);
  const qian=arenaQian(g,fx,glow);
  const ling=arenaLing(g,fx,glow);
  const shen=arenaShen(g,fx,glow);
  const monk=arenaMonk(g,fx,glow);
  const legacyTide=new Image();legacyTide.src='tide.webp';
  const {Rage,ORBIT,VOLLEY,PULLED}=Arena.crag;
  const visualEvents=[new Map(),new Map()];
  function once(i,key,tick){
    const prev=visualEvents[i].get(key);
    if(prev!=null&&Math.abs(tick-prev)<=8)return false;
    visualEvents[i].set(key,tick);
    return true;
  }
  const lastHit=[-1,-1],lastPose=[-1,-1];
  function resize(){
    const dpr=Math.min(devicePixelRatio,1.75);
    canvas.width=Math.round(innerWidth*dpr);
    canvas.height=Math.round(innerHeight*dpr);
    height=1000*canvas.height/Math.max(1,canvas.width);
    floor=height*.69;
    size=Math.min(175,height*.33);
    jump=Math.min(1.05,height/525);
    g.setTransform(canvas.width/1000,0,0,canvas.width/1000,0,0);
  }
  resize();
  window.addEventListener('resize',resize);
  // Upper-body anchors in 128ths of a cel, measured per fighter. Cel 1 is
  // a crouch, not a passing stride. Keep a common ground line for both feet.
  const runAnchors=[[63,69],[54,59],[63,67],[62,68],[66,67],[61,66],[65,68],[76,76]];
  const strideTicks=6;
  // Crops, waist anchors and foot baselines from the separate punch atlas.
  const punches=[
    [28,4,366,405,179,402],[428,96,420,312,613,400],[878,8,340,401,1031,401],
    [0,458,439,360,175,807],[449,425,345,394,602,809],[847,426,375,393,1009,808],
    [50,836,332,416,201,1241],[425,823,359,425,596,1241],[806,931,425,317,996,1239]
  ];
  const pearlCels=[
    [54,1,320,412,231,404],[441,2,360,409,631,402],[836,56,409,352,1021,396],
    [20,415,390,416,221,820],[422,414,352,416,604,820],[850,410,368,371,1024,765],
    [49,831,328,418,222,1243],[421,831,380,420,627,1243],[809,854,437,397,1020,1239]
  ];
  const forms=[[1,2,3,8],[2,4,5,2],[1,3,6,8]];
  function pearlCel(p){
    if(!p.iceKit||!poseReady)return null;
    const a=p.age;
    let frame;
    switch(p.pose){
      case 0:frame=p.orb>=0?6:0;break;
      case 4:{
        const heavy=p.chain===4;
        frame=a<(heavy?5:2)?(heavy&&p.route===2?7:6):
          a<(heavy?17:11)?forms[(p.route||1)-1][(p.chain||1)-1]:6;
        break;
      }
      case 5:frame=5;break;
      case 6:frame=a<5?6:a<19?1:6;break;
      case 9:frame=a<4?2:a<16?4:6;break;
      case 10:frame=a<4?6:a<17?2:0;break;
      case 11:frame=a<4?6:a<21?(a%9<5?3:1):6;break;
      case 12:frame=a<7?4:a<19?2:6;break;
      case 13:frame=a<4?6:a<26?7:4;break;
      default:return null;
    }
    return pearlCels[frame];
  }
  function strikeCel(p){
    if(p.id!==0||p.pose!==4||!p.chain||!strikeReady)return null;
    const n=Math.abs(p.chain);
    if(n===4){
      if(p.age<6)return p.chain<0?punches[7]:null;
      if(p.age>17)return null;
      return punches[p.chain<0?8:3];
    }
    return p.age>=3&&p.age<10?punches[p.chain<0?n+3:n-1]:null;
  }
  function frame(p,result){
    if(result===1)return 15;
    if(result===-1)return 14;
    if(p.id===7){
      if(p.pose===4)return p.age<16?7+(p.phrase||1):0;
      if(p.pose===13)return p.charge?11:p.shotWait>22?7:15;
      if(Arena.casts.includes(p.pose))return 12;
    }
    switch(p.pose){
      case DRAGON:return p.age<4?5:p.age<22?15:p.age<32?6:5;
      case WHEEL:return p.age<8?11:p.age<21?12:10;
      case ECLIPSE:return p.age<6?11:p.age<26?15:p.age<41?12:5;
      case PULLED:case FROZEN:case ROOTED:case ICE_LIFT:case TRAPPED:case SEALED:case LIFTED:case REELING:case KNOCKED:return 13;
      case 1:return 2+Math.floor((p.stride??p.age)/strideTicks)%2;
      case 2:return 4;
      case 3:return p.age<3?5:6;
      case 4:return Math.abs(p.chain)===4?(p.age<6?11:p.age<=17?9:10):p.age<3?8:p.age<=7?9:10;
      case 5:return p.age<2?6:7;
      case 6:case 11:case 12:case 13:{
        const kind=Arena.movesFor(p)[Arena.casts.indexOf(p.pose)].kind;
        if(kind>Arena.Wave)return p.age<6?11:15;
        if(kind===Arena.Wave)return p.age<6?5:p.age<22?12:10;
        return p.age<(kind===Arena.Bolt?9:5)?11:p.age<21?12:10;
      }
      case 14:case 15:return 13;
      case 16:return 14;
      case 7:return 13;
      case 8:return 14;
      case 9:return p.age<4?5:p.age<=15?(p.id?7:15):10;
      case 10:return p.age>=5&&p.age<=13?7:5;
      default:return 0;
    }
  }
  function glow(x,y,r,color){
    const gradient=g.createRadialGradient(x,y,0,x,y,r);
    gradient.addColorStop(0,color);gradient.addColorStop(1,'transparent');
    g.fillStyle=gradient;g.fillRect(x-r,y-r,r*2,r*2);
  }
  function burst(x,y,color,count){
    for(let i=0;i<count;i++){
      const a=Math.random()*Math.PI*2,s=1.5+Math.random()*8;
      sparks.push({x,y,vx:s*Math.cos(a),vy:s*Math.sin(a)-1,life:1,color:i%3?color:'#fffce5'});
    }
  }
  function reset(){
    freeze=null;finishAge=0;finishTick=null;
    visualEvents.forEach(s=>s.clear());
    numbers.reset();fx.reset();shen.reset();sparks.length=0;lastHit.fill(-1);lastPose.fill(-1);shake=0;
  }
  // A rising crescent follows the fist/heel. The low sweep skims the floor.
  function trail(p,color){
    const rising=p.pose===9;
    const progress=(p.age-3)/(rising?13:12);
    if(progress<=0||progress>=1)return;
    g.save();
    g.globalAlpha=Math.sin(Math.PI*progress);
    g.globalCompositeOperation='lighter';
    g.scale(size,size);
    for(let i=0;i<3;i++){
      const radius=.64-.055*i;
      g.lineWidth=i===0?.065:.017;
      g.strokeStyle=i===1?'#fff9d6':color+'bc';
      g.beginPath();
      if(rising){
        const end=.64-2.48*progress;
        g.arc(.04,-.52,radius,end+1.4,end,true);
      }else{
        g.ellipse(.18,-.10,radius,.115,0,Math.PI*(1.18-progress),Math.PI*(.33-progress),true);
      }
      g.stroke();
    }
    g.restore();
  }
  function ring(rx,ry,offset,color,width){
    g.lineWidth=width;g.strokeStyle=color;
    g.beginPath();g.ellipse(0,offset,rx,ry,0,0,2*Math.PI);g.stroke();
  }
  // The effects run off simulation age, including for late network snapshots.
  function castEffect(p,skill,color,t){
    const phase=p.age/(p.pose===13?38:30);
    const amount=Math.sin(phase*Math.PI);
    g.save();
    g.globalCompositeOperation='lighter';
    glow(0,-size*.55,size*.75,color+'88');
    g.globalAlpha=amount;
    if(p.pose===13)fx.crest(p,size,color,phase);
    if(skill.kind===Arena.Dash){
      fx.dash(p,size,color);
    }else if(skill.kind===Arena.Wave){
      for(let j=0;j<3;j++){
        const k=Math.min(1,Math.max(0,(p.age-j*2)/12));
        ring(skill.power*k,10+k*29,-5-j*8,j===1?'#fff8cf':color,6-j);
      }
      for(let j=0;j<24;j++){
        const a=j*Math.PI/12;
        const x=skill.power*Math.min(1,p.age/8)*Math.cos(a);
        const y=32*Math.sin(a);
        g.save();g.translate(x,y-phase*size*.58);
        g.rotate(a+t*.004);
        g.fillStyle=j%4?color:'#fffadd';
        if(p.id===6){g.beginPath();g.ellipse(0,0,5,10,0,0,Math.PI*2);g.fill();}
        else g.fillRect(-2,-8,4,16);
        g.restore();
      }
    }else if(skill.kind===Arena.Bolt){
      glow(size*.42,-size*.53,size*.45,color);
    }
    g.restore();
  }
  function aura(p,color,t){
    g.save();
    g.globalCompositeOperation='lighter';
    ring(size*.42,12,-2,color,3);
    glow(0,-size*.48,size*.65,color+'60');
    if(p.buff===4)ring(size*.45,size*.55,-size*.52,color+'cc',4);
    for(let j=0;j<7;j++){
      const a=t*.005+j*3.3,k=(t*.001+j/7)%1;
      const x=Math.cos(a)*size*.36,y=-size*k;
      g.fillStyle=color;g.globalAlpha=Math.sin(k*Math.PI);
      if(p.buff===7){
        g.fillRect(x-7,y-2,14,4);g.fillRect(x-2,y-7,4,14);
      }else if(p.buff===6){
        g.lineWidth=3;g.strokeStyle=j%2?color:'#fffb97';
        g.beginPath();g.moveTo(x,y);g.lineTo(x-8,y-13);g.lineTo(x+3,y-11);g.lineTo(x-5,y-26);g.stroke();
      }else g.fillRect(x,y,p.buff===5?-42:4,4);
    }
    g.restore();
  }
  function dizzy(t){
    g.save();
    for(let j=0;j<3;j++){
      const a=t*.007+2*Math.PI*j/3;
      const x=size*.25*Math.cos(a),y=-size+.055*size*Math.sin(a);
      g.beginPath();
      for(let n=0;n<10;n++){
        const b=a+n*Math.PI/5,r=n%2?5:12;
        g.lineTo(x+Math.sin(b)*r,y+Math.cos(b)*r);
      }
      g.closePath();g.strokeStyle='#9c4711';g.lineWidth=2;g.stroke();
      g.fillStyle='#fff473';g.fill();
    }
    g.restore();
  }
  function actor(p,i,x,y,t,result,mirror,own,tick,attacker,liveAge){
    if(!result&&(p.pose===Arena.ling.Suspended||p.pose===Arena.qian.Ensnared||p.pose===Arena.qian.SilkNet)){
      // Let every fighter (including custom atlases) use its own hit reaction.
      p={...p,pose:7,age:Math.min(7,Math.max(0,tick-p.hit))};
    }
    const k=frame(p,result),image=p.id===5&&!p.monkKit?legacyTide:sprites[p.id];
    // Ground and waist registration for each hand-drawn animation cel.
    const col=k%4,row=k>>2;
    const running=k===2||k===3;
    const origin=running&&p.id<8?runAnchors[p.id][k-2]/128:[.45,.45,0,0,.46,.47,.46,.31,.45,.44,.45,.46,.43,.50,.40,.48][k];
    const foot=[.98,.98,.98,.98,.98,.98,.83,.87,.96,.96,.96,.96,.97,.97,.97,.97][k];
    const hero=Arena.heroes[p.id],color=hero.color;
    const skill=Arena.movesFor(p)[Arena.casts.indexOf(p.pose)];
    if(p.hit!==lastHit[i]){
      lastHit[i]=p.hit;
      if(p.hit>=0&&tick-p.hit<10&&once(i,'hit',p.hit)){
        const blocked=p.blocked??!p.damage;
        const n=Math.abs(p.blow||0);
        if(!attacker.voltKit&&!n&&!fx.paintedHit(p,attacker))burst(x+28*p.dir,y-size*.54,blocked?'#63daff':'#ffb342',blocked?6:13);
        shake=Math.max(shake,n===4?11:n?n:blocked?1:p.damage>15?8:4);
        if((attacker.voltKit||attacker.monkKit||attacker.id>=8)&&!blocked&&(p.impact===Arena.Impact.critical||p.impact===Arena.Impact.ultimate))
          shake=Math.max(shake,p.damage>=35?14:10);
        if(attacker.cragKit&&!blocked&&(n===4||p.damage>=22))
          shake=Math.max(shake,p.damage>=40?13:9);
      }
    }
    if(!result&&p.id===7&&p.land&&once(i,'land',tick+p.land))shake=9;
    const changed=lastPose[i]!==p.pose;
    lastPose[i]=p.pose;
    if(changed&&p.pose===13&&once(i,p.pose,tick-p.age)){
      if(p.id===7)shake=6;
      else if(p.jadeKit||p.iceKit)shake=5;
      else{
        if(!fx.paintedCast(p))burst(x,y-size*.45,color,45);
        shake=9;
      }
    }
    g.save();
    g.translate(x,y);g.scale(p.dir,1);
    if(!result&&attacker.pose===Arena.ling.Petals&&p.pose===7){
      const side=Math.floor((attacker.age-19)/10)%2?-1:1;
      g.translate(0,-size*.47);
      g.rotate(-side*(.20+.43*Math.max(0,1-p.age/7)));
      g.translate(0,size*.47);
    }
    if(!result&&p.cragKit){
      const slam=p.pose===11&&p.age>=15&&p.age<19;
      const fall=p.pose===VOLLEY&&((p.age>=11&&p.age<14)||(p.age>=24&&p.age<27));
      if((slam||fall)&&once(i,fall&&p.age>=24?'fall2':'hammer',tick-p.age)){
        shake=Math.max(shake,slam?9:5);
      }
    }
    if(!result&&!p.mark&&!p.wine)fx.footwork(p,size,tick);
    if(!result)fx.blazeActor(p,size,tick,false);
    if(!result&&!p.monkKit&&!p.voltKit&&!p.jadeKit&&!p.cragKit&&p.buffLeft&&!fx.buff(p,size,tick))aura(p,color,t);
    if(!result)fx.iceActor(p,attacker,size,tick,jump,false,i);
    if(!result&&!p.monkKit&&!p.voltKit&&!p.jadeKit&&!p.iceKit&&!p.cragKit&&p.id<7&&skill&&!fx.cast(p,i,tick,size,skill))castEffect(p,skill,color,t);
    if(p.id===10){
      qian.actor(p,tick,size,result,mirror?opponentAtlas:null);
    }else if(p.id===9){
      ling.actor(p,attacker,tick,size,result,mirror?opponentAtlas:null,jump,liveAge);
    }else if(p.id===8){
      shen.actor(p,tick,size,result,image,mirror?opponentAtlas:null,i,jump,attacker,liveAge);
    }else if(image.complete&&image.naturalWidth){
      const w=image.naturalWidth/4,h=image.naturalHeight/4;
      g.save();
      const lift=running?-size*.015*Math.sin(Math.PI*(p.stride??p.age)/strideTicks)**2:
        k===0?Math.sin(t*.006)*1.6:0;
      if(!result&&p.pose===2){
        const recoil=p.blocked&&p.hit>=0?Math.max(0,1-(tick-p.hit)/9):0;
        g.translate(-9*recoil,Math.sin(p.age*.34)*1.8);
      }else if(!result&&p.pose===KNOCKED){
        const fall=Math.min(1,.78+p.age/11,(p.lock-p.age)/7);
        g.translate(-size*.12*fall,size*(.055*fall-.055*Math.sin(fall*Math.PI)));
        g.translate(0,-size*.45);g.rotate(-1.27*fall);g.translate(0,size*.45);
      }else if(!result&&p.pose===REELING){
        const recoil=Math.min(1,(p.lock-p.age)/10);
        g.translate(0,-size*.45);g.rotate(-.31*recoil);g.translate(0,size*.45);
      }else if(!result&&p.pose===7&&p.blow){
        const recoil=Math.min(1,(8-p.age)/5);
        g.translate(0,-size*.36);
        g.rotate((p.blow===2 ? .24 : -.12)*Math.max(0,recoil));g.translate(0,size*.36);
        if(p.blow===2)g.translate(0,-size*.068*Math.max(0,recoil));
      }else if(!result&&p.pose===DRAGON&&k===15){
        g.translate(size*.09,0);g.rotate(.09);
      }else if(!result&&p.pose===ECLIPSE&&k===12){
        g.rotate(.25);
      }else if(!result&&(p.pose===14||p.pose===15||p.pose===LIFTED||p.pose===ICE_LIFT)){
        g.translate(0,-size*.48);
        g.rotate(p.pose===15?.12*Math.sin(p.age*.32):-.76*Math.sin(Math.PI*p.age/p.lock));
        g.translate(0,size*.48);
      }else if(!result&&!p.monkKit&&!p.voltKit&&!p.cragKit&&!p.iceKit&&p.pose===9&&p.age>=4&&p.age<=15){
        const rise=Math.sin(Math.PI*(p.age-3)/13);
        g.translate(size*.12*rise,-size*.125*rise);
        if(p.id){
          g.translate(0,-size*.38);
          g.rotate(-.45-.27*rise);
          g.translate(0,size*.38);
        }
      }else if(!result&&!p.monkKit&&!p.voltKit&&!p.jadeKit&&!p.cragKit&&!p.iceKit&&p.pose===10&&k===7){
        g.translate(0,size*.12);
        g.rotate(.23);
      }else if(!result&&!p.monkKit&&!p.voltKit&&p.id!==7&&!p.jadeKit&&!p.cragKit&&p.pose===4){
        g.translate(Math.sin(p.age*Math.PI/(Math.abs(p.chain)===4?26:hero.tempo))*size*.055,0);
      }
      const cel=!result&&strikeCel(p);
      const casting=!result&&pearlCel(p);
      if(p.monkKit){
        monk.actor(p,mirror?opponentAtlas(image):image,tick,size,result);
      }else if(p.voltKit&&volt.actor(p,tick,size,mirror,opponentAtlas,result)){
        // The gauntlets and their lightning are part of this pose.
      }else if(p.id===7){
        music.actor(p,size,tick,mirror?opponentAtlas(image):image,k,lift,result);
      }else if(p.jadeKit){
        jade.draw(p,attacker,tick,size,jump,mirror?opponentAtlas(image):image,k,origin,foot,lift,result);
      }else if(p.cragKit){
        hammers.draw(p,attacker,tick,size,jump,mirror?opponentAtlas(image):image,k,origin,foot,lift,result);
      }else if(casting){
        const [sx,sy,sw,sh,cx,base]=casting,scale=size/425;
        const pursuit=p.pose===4&&p.route===2&&p.chain===3;
        const dy=pursuit?-size*.4*Math.sin(Math.PI*p.age/16):lift;
        const lean=p.pose===4||skill?Math.sin(Math.min(1,p.age/15)*Math.PI):0;
        g.translate(size*.06*lean,dy);g.rotate(.05*lean);
        g.drawImage(mirror?opponentAtlas(poses):poses,sx,sy,sw,sh,
          (sx-cx)*scale,(sy-base)*scale,sw*scale,sh*scale);
      }else if(cel){
        const [sx,sy,sw,sh,cx,base]=cel,scale=size/425;
        // Extend the punch cel through the extra ten arena units of active reach.
        const start=Math.abs(p.chain)===4?6:3;
        const extension=p.age<start?0:10*Math.max(0,Math.min(1,(start+7-p.age)/3));
        const lunge=(Math.abs(p.chain)===3?size*.14:0)+extension;
        if(p.chain===-3)g.rotate(.145);
        g.drawImage(mirror?opponentAtlas(strikes):strikes,sx,sy,sw,sh,
          (sx-cx)*scale+lunge,(sy-base)*scale,sw*scale,sh*scale);
      }else{
        const sheet=mirror?opponentAtlas(image):image;
        g.drawImage(sheet,col*w,row*h,w,h,-size*origin,-size*foot+lift,size,size);
      }
      g.restore();
      if(!result&&!p.monkKit&&!p.voltKit&&!p.jadeKit&&!p.cragKit&&!p.iceKit&&!fx.melee(p,size)&&(p.pose===9||p.pose===10))trail(p,color);
    }
    if(!result)fx.blazeActor(p,size,tick,true);
    if(!result)fx.iceActor(p,attacker,size,tick,jump,true,i);
    if(!result&&p.pose===15&&!fx.frozen(p,size,tick))dizzy(t);
    if(p.gust&&!result&&!attacker.monkKit)jade.gust(tick,size);
    if(p.pose===2&&!result&&!p.perfect&&!p.redirect&&p.buff!==Rage)fx.shield(p,size,tick);
    if(p.pose===16&&!result)fx.tired(p,size,tick);
    g.restore();
    if(!result && !(p.iceKit&&p.pose===4&&p.route===2&&p.chain===3) && p.y<20 && own && p.pose!==15 && p.pose!==TRAPPED && p.pose!==SEALED && p.pose!==KNOCKED && !p.fatigue){
      g.fillStyle='#ffed76';g.strokeStyle='#28142e';g.lineWidth=2;
      const top=y-size*(p.buff===Rage?1.53:p.cragKit&&p.pose===11?1.42:1)-5+Math.sin(t*.006)*3;
      g.beginPath();g.moveTo(x-10,top-13);g.lineTo(x+10,top-13);g.lineTo(x,top);g.closePath();g.fill();g.stroke();
    }
    if(p.jadeKit&&!result)jade.flight(p,floor,tick,jump);
    if(p.orb>=0&&!result){
      if(p.iceKit)fx.iceFlight(p,floor,size,tick,jump);
      else fx.projectile(p,floor,size,tick);
    }
  }
  // Hold just the two rendered poses. The input queue, match clock, HUD,
  // effects and network playback continue advancing through impact.
  let freeze=null,finishAge=0,finishTick=null;
  function contactFrame(pair,tick){
    if(freeze){
      const p=pair[freeze.seat];
      if(p.hit===freeze.hit&&p.blow===freeze.blow&&tick>=p.hit&&tick<freeze.end&&
          pair.every((f,i)=>f.pose===freeze.pair[i].pose&&f.hit===freeze.pair[i].hit))
        return freeze.pair;
      freeze=null;
    }
    for(let i=0;i<2;i++){
      const p=pair[i];
      const attacker=pair[1-i];
      const slam=attacker.cragKit&&attacker.pose===11&&attacker.connected&&p.damage>=22;
      const resonant=attacker.id===7&&p.damage>=16||(attacker.voltKit||attacker.monkKit||attacker.id>=8)&&!p.blow&&
        (p.impact===Arena.Impact.critical||p.impact===Arena.Impact.ultimate);
      if((!p.blow&&!slam&&!resonant)||p.blocked)continue;
      const hold=attacker.jadeKit?[0,1,1,2,3]:[0,2,2,3,6];
      const end=p.hit+(resonant?(p.damage>=24?5:3):slam?(p.damage===44?6:4):hold[Math.abs(p.blow)]);
      if(tick<p.hit||tick>=end)continue;
      freeze={seat:i,hit:p.hit,blow:p.blow,end,pair:pair.map(f=>({...f}))};
      return freeze.pair;
    }
    return pair;
  }
  function draw(state,seat,t,dt){
    fx.budget(dt,state.fighters.every(p=>p.pose===13||p.storm));
    g.clearRect(0,0,1000,height);
    g.save();
    if(shake>0){g.translate((Math.random()-.5)*shake,(Math.random()-.5)*shake);shake=Math.max(0,shake-dt*.03);}
    const winner=state.winnerSeat!==-2?state.winnerSeat:state.roundWinner;
    const ko=winner!==-2&&state.fighters.some(p=>!p.hp&&Math.abs(p.blow)===4);
    if(winner===-2){finishAge=0;finishTick=null;}
    else{finishTick??=state.tick;finishAge+=dt*.06;}
    const done=winner!==-2&&(!ko||finishAge>22);
    const tick=ko?Math.max(...state.fighters.map(f=>f.hit))+Math.floor(finishAge):state.tick;
    const pair=done?state.fighters:contactFrame(state.fighters,tick);
    if(!done){
      let dim=0;
      for(const p of state.fighters){
        if(p.monkKit&&(p.buff===Arena.monk.Golden||p.palm))dim=Math.max(dim,p.palm?Math.min(1,p.palm/9):Math.min(.77,p.buffLeft/20));
        if(p.voltKit&&(p.buff===Arena.volt.Overload||p.bolt))
          dim=Math.max(dim,p.bolt?Math.min(1,p.bolt/8):Math.min(.65,p.buffLeft/24));
        if(p.buff===Rage)dim=Math.max(dim,Math.min(.58,p.buffLeft/20));
        if(p.storm)dim=Math.max(dim,Math.min(1,p.storm/14));
        if(p.id===7&&(p.pose===13||p.land||p.waves.some(w=>w.kind===6)))
          dim=Math.max(dim,p.pose===13?Math.min(1,(p.age+2)/10):p.land/18);
        else if(p.jadeKit&&p.buffLeft)dim=Math.max(dim,Math.min(.8,(p.buffLeft-387)/17));
        else if(p.pose===13)dim=Math.max(dim,Math.min(1,(p.age+2)/6,(38-p.age)/14));
        if(p.pose===Arena.qian.Theatre)dim=Math.max(dim,Math.min(.94,(p.age+5)/12,(131-p.age)/14));
        if(p.pose===Arena.ling.Petals)dim=Math.max(dim,Math.min(1,(p.age+4)/12,(142-p.age)/14));
        if(p.pose===Arena.shen.Split)dim=Math.max(dim,Math.min(1,(62-p.age)/10));
        if(p.pose===ECLIPSE)dim=Math.max(dim,Math.min(1,p.age/9,(eclipseDuration-p.age)/14));
      }
      if(dim>0){
        g.globalAlpha=dim;g.fillStyle='#05042489';g.fillRect(-10,-10,1020,height+20);
        g.globalAlpha=1;
      }
    }
    const xy=pair.map((p,i)=>{
      let x=p.jadeKit&&!done?jade.position(p,tick):p.x,y=done?0:p.y;
      const monkThrow=pair[1-i];
      if(!done&&monkThrow.monkKit&&p.pose===KNOCKED&&p.lock===48&&p.age<14){
        // The actual swap has resolved. Display the victim's arc over the shoulder.
        const u=p.age/14;
        x+=(monkThrow.x-p.x)*(1+Math.cos(Math.PI*u))*.77;
        y+=Math.sin(Math.PI*u)*105;
      }
      g.fillStyle='#07082099';g.beginPath();
      g.ellipse(x,floor+1,Math.max(1,size*.43-y*.13),11,0,0,Math.PI*2);g.fill();
      // Leave room for the raised fist and the lifted opponent below the HUD.
      const rise=(p.pose===DRAGON||p.pose===LIFTED) ? .78 : 1;
      return [x,floor-y*jump*rise];
    });
    if(!done)for(const p of state.fighters)if(p.storm)fx.iceField(p,size,floor,tick,false);
    for(let i=0;i<2;i++)fx.rimeGround(pair[i],i,tick,size,floor,done);
    if(!done)for(let i=0;i<2;i++){
      if(pair[i].id===10)qian.stage(pair[i],pair[1-i],tick,floor,size,jump,i!==seat&&pair[seat].id===10?opponentAtlas:null,state.fighters[i].age);
      else if(pair[i].id===9)ling.scene(pair[i],pair[1-i],tick,floor,size,false,jump);
      else if(pair[i].id===8)shen.scene(pair[i],pair[1-i],tick,floor,size,false);
      else if(pair[i].id===7)music.scene(pair[i],pair[1-i],tick,size,floor,jump,false,sprites[7]);
      else if(pair[i].monkKit)monk.scene(pair[i],pair[1-i],tick,floor,size,jump,false);
      else if(pair[i].voltKit)volt.field(pair[i],tick,floor,false);
      else fx.finisher(state.fighters[i],i,state.tick,size,floor);
    }
    for(let i=0;i<2;i++)fx.prison(state.fighters[i],state.fighters[1-i],i,state.tick,size,floor,false,done,dt);
    for(const i of [1-seat,seat]){
      const p=pair[i],result=done?(winner===i?1:-1):0;
      actor(p,i,...xy[i],t,result,i!==seat&&p.id===pair[seat].id,i===seat,tick,pair[1-i],state.fighters[i].age);
    }
    for(let i=0;i<2;i++)fx.prison(state.fighters[i],state.fighters[1-i],i,state.tick,size,floor,true,done,dt);
    if(!done)for(const p of state.fighters)if(p.storm)fx.iceField(p,size,floor,tick,true);
    if(!done)pair.forEach((p,i)=>{
      if(p.id===9)ling.scene(p,pair[1-i],tick,floor,size,true,jump);
      if(p.id===8)shen.scene(p,pair[1-i],tick,floor,size,true,jump);
      if(p.id===7)music.scene(p,pair[1-i],tick,size,floor,jump,true,sprites[7]);
      if(p.monkKit)monk.scene(p,pair[1-i],tick,floor,size,jump,true);
      if(p.voltKit)volt.field(p,tick,floor,true);
      if(pair[1-i].id===10)qian.contact(p,pair[1-i],...xy[i],size,tick);
      else if(pair[1-i].id===9)ling.impact(p,pair[1-i],...xy[i],size,tick);
      else if(pair[1-i].id===8)shen.impact(p,pair[1-i],...xy[i],size,tick);
      else if(pair[1-i].monkKit)monk.impact(p,...xy[i],size,tick);
      else if(pair[1-i].voltKit&&!p.blocked)volt.impact(p,pair[1-i],...xy[i],size,tick);
      else fx.impact(p,i,...xy[i],size,tick,pair[1-i]);
    });
    g.globalCompositeOperation='lighter';
    const step=dt/16.67;
    for(let i=sparks.length-1;i>=0;i--){
      const s=sparks[i];
      s.x+=s.vx*step;s.y+=s.vy*step;s.vy+=.25*step;s.life-=.044*step;
      if(s.life<=0){sparks.splice(i,1);continue;}
      g.globalAlpha=s.life;g.strokeStyle=s.color;g.lineWidth=4*s.life;
      g.beginPath();g.moveTo(s.x,s.y);g.lineTo(s.x+s.vx*2.6,s.y+s.vy*2.6);g.stroke();
    }
    if(!done){
      g.globalCompositeOperation='source-over';
      state.fighters.forEach((p,i)=>{
        const combo=p.id===10?qian.label(p):p.id===9?ling.label(p):p.id===8?shen.label(p):p.monkKit?monk.label(p):p.voltKit&&p.pose===4&&p.chain===4?Arena.volt.names[p.route]:
          p.pose===Arena.volt.COUNTER?(p.barrier?'霹雳雷阵':'霹雳回身'):p.pose===Arena.volt.STAKE?'引雷桩':p.pose===Arena.volt.JUDGMENT?'天罚落雷':
          p.id===7&&p.charge?'凤凰绝响':p.echoLeft&&p.pose===6?'余音遁影':p.jadeKit&&p.pose===4&&p.chain===4?Arena.jade.names[p.route]:
          p.cragKit&&p.pose===4&&p.chain===4?['','横扫千军','潜龙升岳','双星坠岳'][p.route]:
          p.pose===VOLLEY?'飞星连坠':p.pose===ORBIT?'镇岳回轮':p.iceKit&&p.pose===4&&p.chain===4?['','霜轮回旋','冰川升坠','飞雪折返'][p.route]:p.pose===DRAGON?'烈焰升龙拳':p.pose===WHEEL?'焰轮囚阵':p.pose===ECLIPSE?'焰狱坠日':'';
        if(p.cragKit&&(p.pose===12||p.age>=30))return;
        if(p.pose!==13&&p.pose!==12&&!combo)return;
        const ult=p.pose===Arena.qian.Theatre||p.pose===Arena.ling.Petals||p.pose===Arena.shen.Split||p.pose===Arena.shen.Moon||p.pose===13||p.pose===ECLIPSE||p.pose===Arena.volt.JUDGMENT||p.pose===Arena.monk.HEAVEN;
        let x=i===seat?290:710;
        const target=state.fighters[1-i];
        if(p.jadeKit||p.id===7)x=p.x<500?745:255;
        if(p.iceKit)x=p.pose===4?(i===seat?428:572):target.x<500?710:290;
        if(p.cragKit){
          // Leave the airborne silhouette and hit count unobstructed.
          const left=p.x<500;
          x=left?820:180;
          if(p.pose===4)x=i===seat?452:548;
          else if(Math.abs(x-target.x)<132)x=left?592:408;
        }
        if(p.pose===DRAGON)x=p.x<500?745:255;
        if(p.pose===ECLIPSE||p.voltKit||p.monkKit||p.id>=8)x=target.x<500?710:290;
        if(p.id===8&&p.pose===6)x=p.x<500?710:290;
        const y=height*.273;
        g.globalAlpha=Math.min(1,Math.max(0,p.charge?1:((p.pose===ECLIPSE?eclipseDuration:ult?38:30)-p.age)/7));
        g.save();g.translate(x,y);g.transform(1,0,-.25,1,0,0);
        const band=g.createLinearGradient(-125,0,125,0);
        band.addColorStop(0,'transparent');band.addColorStop(.5,'#110c27');band.addColorStop(1,'transparent');
        g.fillStyle=band;g.fillRect(-125,-30,250,43);
        g.fillStyle=Arena.heroes[p.id].color;g.fillRect(-71,10,142,2);
        g.fillStyle=ult?'#fff0a3':'#e1fffc';g.textAlign='center';g.font='900 26px sans-serif';
        g.fillText((ult?'绝技  ':p.pose===4?'':'秘技  ')+(combo||Arena.movesFor(p)[ult?3:2].name),0,0);g.restore();
      });
    }
    g.globalCompositeOperation='source-over';
    g.globalAlpha=1;
    // The final snapshot can stop advancing while the K.O. banner plays.
    numbers.draw(state.fighters,xy,finishTick==null?tick:finishTick+Math.floor(finishAge),height,size,fx.reduced());
    g.globalAlpha=.7;
    for(let i=0;i<27;i++){
      const x=(i*211+t*.018)%1000,y=height-(i*113+t*.029)%height;
      g.fillStyle='#ffae46';g.fillRect(x,y,2,3);
    }
    g.restore();
  }
  const loaded=prepareArenaImages([...sprites.filter(Boolean),...qian.sheets,...ling.sheets,...shen.sheets]);
  return {draw,reset,loaded};
})();
