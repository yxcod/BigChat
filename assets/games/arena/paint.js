'use strict';
const ArenaArt=(()=>{
  const {DRAGON,WHEEL,TRAPPED,ECLIPSE,SEALED,LIFTED,eclipseDuration}=Arena.blaze;
  const canvas=document.getElementById('stage'),g=canvas.getContext('2d');
  const sprites=Arena.heroes.map(({file:name})=>{
    const img=new Image();
    img.src=name+'.webp';
    return img;
  });
  // Never read back pixels or create a full bitmap on the input thread.
  // Show the normal sprite during warmup, then swap the opponent only.
  let alternate;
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
    if(alternate?.source===image)return alternate.sheet;
    alternate?.worker?.terminate();
    alternate?.sheet.close?.();
    const entry=alternate={source:image,sheet:image,worker:null};
    function finish(bitmap){
      entry.worker?.terminate();entry.worker=null;
      if(alternate===entry)entry.sheet=bitmap||tint(image);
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
  const fx=arenaEffects(g,glow);
  const sounds=[new Map(),new Map()];
  function once(i,key,tick){
    const prev=sounds[i].get(key);
    if(prev!=null&&Math.abs(tick-prev)<=8)return false;
    sounds[i].set(key,tick);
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
  const runAnchors=[[63,69],[54,59],[63,67],[62,68],[66,67],[61,66],[65,68]];
  const strideTicks=6;
  function frame(p,result){
    if(result===1)return 15;
    if(result===-1)return 14;
    switch(p.pose){
      case DRAGON:return p.age<4?5:p.age<22?15:p.age<32?6:5;
      case WHEEL:return p.age<8?11:p.age<21?12:10;
      case ECLIPSE:return p.age<6?11:p.age<26?15:p.age<41?12:5;
      case TRAPPED:case SEALED:case LIFTED:return 13;
      case 1:return 2+Math.floor((p.stride??p.age)/strideTicks)%2;
      case 2:return 4;
      case 3:return p.age<3?5:6;
      case 4:return p.age<3?8:p.age<=7?9:10;
      case 5:return p.age<2?6:7;
      case 6:case 11:case 12:case 13:{
        const kind=Arena.heroes[p.id].moves[Arena.casts.indexOf(p.pose)].kind;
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
    sounds.forEach(s=>s.clear());
    fx.reset();sparks.length=0;lastHit.fill(-1);lastPose.fill(-1);shake=0;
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
  function actor(p,i,x,y,t,result,mirror,own,tick,attacker){
    const k=frame(p,result),image=sprites[p.id];
    // Ground and waist registration for each hand-drawn animation cel.
    const col=k%4,row=k>>2;
    const running=k===2||k===3;
    const origin=running?runAnchors[p.id][k-2]/128:[.45,.45,0,0,.46,.47,.46,.31,.45,.44,.45,.46,.43,.50,.40,.48][k];
    const foot=[.98,.98,.98,.98,.98,.98,.83,.87,.96,.96,.96,.96,.97,.97,.97,.97][k];
    const hero=Arena.heroes[p.id],color=hero.color;
    const skill=hero.moves[Arena.casts.indexOf(p.pose)];
    if(p.hit!==lastHit[i]){
      lastHit[i]=p.hit;
      if(p.hit>=0&&tick-p.hit<10&&once(i,'hit',p.hit)){
        const blocked=p.blocked??!p.damage;
        if(!fx.paintedHit(p,attacker))burst(x+28*p.dir,y-size*.54,blocked?'#63daff':'#ffb342',blocked?6:13);
        shake=Math.max(shake,blocked?1:p.damage>15?8:4);
        if(blocked){tone(1020,570,.09);tone(630,285,.16);}
        else tone(125,45,.14);
      }
    }
    const changed=lastPose[i]!==p.pose;
    lastPose[i]=p.pose;
    if(changed&&once(i,p.pose,tick-p.age)){
      if(p.pose===ECLIPSE){
        tone(120,720,.55);tone(54,180,.63);
      }else if(p.pose===DRAGON)tone(140,950,.29);
      else if(p.pose===WHEEL)tone(710,160,.37);
      else if(p.pose===13){
        if(!fx.paintedCast(p))burst(x,y-size*.45,color,45);
        shake=9;
        tone(95,590,.3);tone(330,60,.56);
      }else if(skill)tone(skill.kind===Arena.Bolt?390:155,skill.kind===Arena.Wave?80:880,.26);
      else if(p.pose===16)tone(360,85,.34);
      else if(p.pose===14)tone(145,520,.28);
      else if(p.pose===15)tone(940,455,.32);
      else if(p.pose===9||p.pose===10)tone(p.pose===9?200:620,p.pose===9?920:120,.17);
      else if(p.pose===4||p.pose===5)tone(240,70,.07);
    }
    g.save();
    g.translate(x,y);g.scale(p.dir,1);
    if(!result)fx.footwork(p,size,tick);
    if(!result)fx.blazeActor(p,size,tick,false);
    if(!result&&p.buffLeft&&!fx.buff(p,size,tick))aura(p,color,t);
    if(!result&&skill&&!fx.cast(p,i,tick,size,skill))castEffect(p,skill,color,t);
    if(image.complete&&image.naturalWidth){
      const w=image.naturalWidth/4,h=image.naturalHeight/4;
      g.save();
      const lift=running?-size*.015*Math.sin(Math.PI*(p.stride??p.age)/strideTicks)**2:
        k===0?Math.sin(t*.006)*1.6:0;
      if(!result&&p.pose===2){
        const recoil=p.blocked&&p.hit>=0?Math.max(0,1-(tick-p.hit)/9):0;
        g.translate(-9*recoil,Math.sin(p.age*.34)*1.8);
      }else if(!result&&p.pose===DRAGON&&k===15){
        g.translate(size*.09,0);g.rotate(.09);
      }else if(!result&&p.pose===ECLIPSE&&k===12){
        g.rotate(.25);
      }else if(!result&&(p.pose===14||p.pose===15||p.pose===LIFTED)){
        g.translate(0,-size*.48);
        g.rotate(p.pose===15?.12*Math.sin(p.age*.32):-.76*Math.sin(Math.PI*p.age/p.lock));
        g.translate(0,size*.48);
      }else if(!result&&p.pose===9&&p.age>=4&&p.age<=15){
        const rise=Math.sin(Math.PI*(p.age-3)/13);
        g.translate(size*.12*rise,-size*.125*rise);
        if(p.id){
          g.translate(0,-size*.38);
          g.rotate(-.45-.27*rise);
          g.translate(0,size*.38);
        }
      }else if(!result&&p.pose===10&&k===7){
        g.translate(0,size*.12);
        g.rotate(.23);
      }else if(!result&&p.pose===4){
        g.translate(Math.sin(p.age*Math.PI/hero.tempo)*size*.055,0);
      }
      const sheet=mirror?opponentAtlas(image):image;
      g.drawImage(sheet,col*w,row*h,w,h,-size*origin,-size*foot+lift,size,size);
      g.restore();
      if(!result&&!fx.melee(p,size)&&(p.pose===9||p.pose===10))trail(p,color);
    }
    if(!result)fx.blazeActor(p,size,tick,true);
    if(!result&&p.pose===15&&!fx.frozen(p,size,tick))dizzy(t);
    if(p.pose===2&&!result)fx.shield(p,size,tick);
    if(p.pose===16&&!result)fx.tired(p,size,tick);
    g.restore();
    if(!result && p.y<20 && own && p.pose!==15 && p.pose!==TRAPPED && p.pose!==SEALED && !p.fatigue){
      g.fillStyle='#ffed76';g.strokeStyle='#28142e';g.lineWidth=2;
      const top=y-size-5+Math.sin(t*.006)*3;
      g.beginPath();g.moveTo(x-10,top-13);g.lineTo(x+10,top-13);g.lineTo(x,top);g.closePath();g.fill();g.stroke();
    }
    if(p.orb>=0&&!result)fx.projectile(p,floor,size,tick);
  }
  function damageNumber(p,x,y,tick){
    const age=tick-p.hit;
    if(p.hit<0||age<0||age>=25)return;
    const blocked=p.blocked??!p.damage;
    g.save();
    const scale=Math.min(1,size/140)*(1+.25*Math.max(0,1-age/7));
    const tx=Math.max(55,Math.min(945,x-(p.pose===LIFTED?106:28)*p.dir));
    g.translate(tx,Math.max(height*(p.pose===LIFTED ? .33 : .26),y-size*.96-1.65*age));
    g.scale(scale,scale);
    g.globalAlpha=Math.min(1,(25-age)/7);
    g.fillStyle=blocked?'#affaff':p.damage>=20?'#ffb94e':'#ffebab';
    g.font=blocked?'italic 900 21px sans-serif':'italic 900 28px sans-serif';
    g.textAlign='center';g.strokeStyle='#171029';g.lineJoin='round';g.lineWidth=5;
    const label=(blocked?'格挡 ':'')+(p.damage?'-'+p.damage:'');
    g.strokeText(label,0,0);g.fillText(label,0,0);g.restore();
  }
  function draw(state,seat,t,dt){
    fx.budget(dt,state.fighters[0].pose===13&&state.fighters[1].pose===13);
    g.clearRect(0,0,1000,height);
    g.save();
    if(shake>0){g.translate((Math.random()-.5)*shake,(Math.random()-.5)*shake);shake=Math.max(0,shake-dt*.03);}
    const winner=state.winnerSeat!==-2?state.winnerSeat:state.roundWinner;
    const done=winner!==-2;
    if(!done){
      let dim=0;
      for(const p of state.fighters){
        if(p.pose===13)dim=Math.max(dim,Math.min(1,(p.age+2)/6,(38-p.age)/14));
        if(p.pose===ECLIPSE)dim=Math.max(dim,Math.min(1,p.age/9,(eclipseDuration-p.age)/14));
      }
      if(dim>0){
        g.globalAlpha=dim;g.fillStyle='#05042489';g.fillRect(-10,-10,1020,height+20);
        g.globalAlpha=1;
      }
    }
    const xy=state.fighters.map(p=>{
      const x=p.x,y=done?0:p.y;
      g.fillStyle='#07082099';g.beginPath();
      g.ellipse(x,floor+1,Math.max(1,size*.43-y*.13),11,0,0,Math.PI*2);g.fill();
      // Leave room for the raised fist and the lifted opponent below the HUD.
      const rise=(p.pose===DRAGON||p.pose===LIFTED) ? .78 : 1;
      return [x,floor-y*jump*rise];
    });
    if(!done)for(let i=0;i<2;i++)fx.finisher(state.fighters[i],i,state.tick,size,floor);
    for(let i=0;i<2;i++)fx.prison(state.fighters[i],state.fighters[1-i],i,state.tick,size,floor,false,done,dt);
    for(const i of [1-seat,seat]){
      const p=state.fighters[i],result=done?(winner===i?1:-1):0;
      actor(p,i,...xy[i],t,result,i!==seat&&p.id===state.fighters[seat].id,i===seat,state.tick,state.fighters[1-i]);
    }
    for(let i=0;i<2;i++)fx.prison(state.fighters[i],state.fighters[1-i],i,state.tick,size,floor,true,done,dt);
    if(!done)state.fighters.forEach((p,i)=>{
      fx.impact(p,i,...xy[i],size,state.tick,state.fighters[1-i]);
      damageNumber(p,...xy[i],state.tick);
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
        const combo=p.pose===DRAGON?'烈焰升龙拳':p.pose===WHEEL?'焰轮囚阵':p.pose===ECLIPSE?'焰狱坠日':'';
        if(p.pose!==13&&p.pose!==12&&!combo)return;
        const hero=Arena.heroes[p.id],ult=p.pose===13||p.pose===ECLIPSE;
        let x=i===seat?290:710;
        const target=state.fighters[1-i];
        if(p.pose===DRAGON)x=p.x<500?745:255;
        if(p.pose===ECLIPSE)x=target.x<500?710:290;
        const y=height*.273;
        g.globalAlpha=Math.min(1,Math.max(0,((p.pose===ECLIPSE?eclipseDuration:ult?38:30)-p.age)/7));
        g.save();g.translate(x,y);g.transform(1,0,-.25,1,0,0);
        const band=g.createLinearGradient(-125,0,125,0);
        band.addColorStop(0,'transparent');band.addColorStop(.5,'#110c27');band.addColorStop(1,'transparent');
        g.fillStyle=band;g.fillRect(-125,-30,250,43);
        g.fillStyle=hero.color;g.fillRect(-71,10,142,2);
        g.fillStyle=ult?'#fff0a3':'#e1fffc';g.textAlign='center';g.font='900 26px sans-serif';
        g.fillText((ult?'奥义  ':'秘技  ')+(combo||hero.moves[ult?3:2].name),0,0);g.restore();
      });
    }
    g.globalAlpha=.7;
    for(let i=0;i<27;i++){
      const x=(i*211+t*.018)%1000,y=height-(i*113+t*.029)%height;
      g.fillStyle='#ffae46';g.fillRect(x,y,2,3);
    }
    g.restore();
  }
  return {draw,reset,loaded:Promise.all(sprites.map(s=>s.decode()))};
})();
