'use strict';
// All effect timing comes from simulation ticks, so the animation can start
// mid-flight when the WebView receives a later authoritative frame.
function arenaEffects(g,glow){
  const tau=2*Math.PI;
  const impactOrigins=[null,null];
  const prism=['#ffdb67','#c3faff','#ffeb9b','#c4ffdf','#fbff81','#bffaff','#ffd3e7'];
  // One optional local atlas. Never join the sprite/stream readiness barrier.
  const atlas=new Image();
  atlas.decoding='async';
  atlas.fetchPriority='low';
  atlas.src='elements.webp';
  let painted=false,lean=0;
  atlas.decode().then(()=>{painted=true;},()=>{});
  const flame=0,bow=1,flare=2,lance=3,ice=4,mist=5,bolt=6,field=7,blast=8;
  const paths=[null,null];
  const clamp=t=>Math.min(1,Math.max(0,t));
  function budget(dt){
    // Shed secondary layers immediately after a long frame. Stay lean for
    // a full second of healthy frames to avoid toggling on borderline devices.
    if(dt>20)lean=60;
    else if(lean)lean--;
  }
  function tile(id,x,y,w,h,opacity=1,angle=0){
    if(opacity<=0||w<=0||h<=0)return;
    g.globalAlpha=clamp(opacity);
    const sx=(id%3)*256,sy=Math.floor(id/3)*256;
    if(angle){
      g.save();g.translate(x,y);g.rotate(angle);
      g.drawImage(atlas,sx,sy,256,256,-w/2,-h/2,w,h);g.restore();
    }else g.drawImage(atlas,sx,sy,256,256,x-w/2,y-h/2,w,h);
  }
  // Track the actual start and stop of the dash, including short hits at a wall.
  function inferno(p,i,tick,size){
    const a=p.age,start=tick-a;
    let path=paths[i];
    if(!path||path.start!==start||a<path.age){
      path=paths[i]={start,age:a,x:p.x,stop:null};
    }
    path.age=a;
    const run=Math.max(0,(p.x-path.x)*p.dir)*150/size;
    if(path.stop==null&&(p.connected||a>=17))path.stop=a;
    const rest=path.stop==null?0:a-path.stop;
    const fade=clamp(1-rest/17)*clamp((38-a)/10);
    const swell=clamp((a+1)/5),wobble=Math.sin(a*1.14);
    if(a<6)tile(flare,0,-39,130*swell,110*swell,1-a/6);
    if(!lean&&a>=4&&a<21){
      const u=(a-4)/17;
      tile(flare,-run,-26-29*u,112-52*u,88+60*u,(1-u)*.86);
    }
    if(run>0&&fade>0){
      const span=Math.min(run,360)*Math.sqrt(fade);
      tile(flame,22-span*.5,-71,span+70,fade*(124+12*wobble),fade);
      if(!lean){
        tile(flame,-span*.51,-14,span+42,54+8*wobble,.82*fade,-.045);
        tile(flame,21-span*.34,-91,span*.73+85,104-16*wobble,.66*fade,.15);
        for(let j=0;j<10;j++){
          const u=(a*.052+j*.381)%1;
          g.globalAlpha=(1-u)*fade;
          shard(4-span*u,-16-j%4*26-u*u*71,3+j%5,1+j%2,.42,j%2?'#ffce49':'#ff832a');
        }
      }
    }
    if(fade>0)tile(bow,17,-76,163*swell,194*swell+9*wobble,fade,.10*wobble);
  }
  function winter(a){
    const k=clamp((a+1)/9),fade=clamp((26-a)/16);
    tile(mist,6,-37,227*k,120,.78*fade,-a*.035);
    if(a<9)tile(lance,43,-74,91*k,58*k,1);
    if(!lean)for(let s=-1;s<=1;s+=2){
      const u=clamp((a-2+s)/6);
      tile(ice,-38+s*40,-42*u,77,94*u,fade*.92,s*.33);
    }
  }
  function thunder(a,radius){
    // The wave is at full reach by the first active tick.
    const k=clamp((a+1)/7),fade=clamp((30-a)/12);
    const pulse=Math.sin(a*.94),span=radius*k;
    tile(field,0,-5,span*2.2,(95+12*pulse)*k,fade);
    if(!lean)tile(field,0,-16,span*(1.15+.25*pulse),76,fade*.84,.04*pulse);
    if(a<8)tile(blast,0,-82,138*k,147*k,1-a/10,a*.12);
    for(let j=0;j<3;j++){
      const u=a-3-2*j;
      if(u<0||u>=16)continue;
      const side=j===0?0:j===1?1:-1;
      if(lean&&!side)continue;
      const strength=clamp((16-u)/8)*(u%5===4 ? .58 : 1);
      const x=side*span*.81,h=side?286:325;
      g.save();g.translate(x,0);
      if(Math.floor((u+j)/4)%2)g.scale(-1,1);
      tile(bolt,0,-h*.46,122+26*Math.sin(u*1.7),h,strength);
      if(!lean)tile(blast,0,-14,123+27*pulse,75,strength*.91,u*.075);
      g.restore();
    }
  }
  function paintedCast(p){
    return painted&&((p.id===0||p.id===1)&&p.pose===13||p.id===4&&p.pose===12);
  }
  function cast(p,i,tick,size,skill){
    if(!paintedCast(p))return false;
    g.save();
    g.scale(size/150,size/150);
    if(p.id===0)inferno(p,i,tick,size);
    else if(p.id===1)winter(p.age);
    else thunder(p.age,skill.power*150/size);
    g.restore();
    return true;
  }
  function frostShot(tick){
    const pulse=Math.sin(tick*.54);
    if(!lean){
      tile(mist,-78,0,175,66+12*pulse,.83,.06*pulse);
      for(let j=0;j<6;j++){
        const u=(tick*.0625+j*.383)%1;
        tile(lance,-u*138,(j%2?1:-1)*(12+u*24),13+j*2,7+j,1-u,-u+j);
      }
    }
    tile(lance,-13,0,111,60+5*pulse);
  }
  function frozen(p,size,tick){
    if(!painted||p.lock!==Arena.heroes[1].moves[3].control)return false;
    const u=clamp((p.age+1)/7),fade=clamp((p.lock-p.age)/11);
    g.save();g.scale(size/150,size/150);
    if(!lean)tile(mist,0,-24,204,68+10*Math.sin(tick*.2),fade*.8);
    tile(ice,0,-49*u,138,109*u,.87*fade);
    if(!lean&&fade<1)for(let j=0;j<6;j++){
      const side=j%2?1:-1;
      tile(lance,side*(28+(1-fade)*(43+j*6)),-52-j*8+(1-fade)**2*82,31,14,fade,side*(j+fade*2));
    }
    g.restore();
    return true;
  }
  function stroke(color,width){
    g.strokeStyle=color;g.lineWidth=width;g.stroke();
  }
  function arc(x,y,r,a,b,color,width){
    g.beginPath();g.arc(x,y,r,a,b);stroke(color,width);
  }
  function shard(x,y,w,h,angle,color){
    const dx=Math.cos(angle),dy=Math.sin(angle);
    g.fillStyle=color;g.beginPath();
    g.moveTo(x+dx*w,y+dy*w);g.lineTo(x-dy*h,y+dx*h);
    g.lineTo(x-dx*w*.68,y-dy*w*.68);g.lineTo(x+dy*h,y-dx*h);
    g.closePath();g.fill();
  }
  // The shield is a curved, translucent honeycomb. A hit briefly lights
  // individual facets and sends ripples out from the point of contact.
  function shield(p,size,tick){
    const age=tick-p.hit;
    const hit=p.blocked??(p.hit>=0&&!p.damage);
    const flash=hit?Math.max(0,1-age/15):0;
    g.save();
    g.scale(size/150,size/150);
    g.translate(-24,-76);
    const r=83+2*Math.sin(p.age*.14)-flash*6;
    const field=g.createRadialGradient(0,0,r*.48,0,0,r);
    field.addColorStop(0,'#0e54c800');
    field.addColorStop(.7,'#27bdff33');
    field.addColorStop(1,flash?'#83f9ffc0':'#30d5ff75');
    g.beginPath();g.arc(0,0,r,-.96,.96);
    g.quadraticCurveTo(17,0,r*Math.cos(.96),-r*Math.sin(.96));g.closePath();
    g.fillStyle=field;g.fill();
    g.save();g.clip();
    for(let row=-5;row<=5;row++){
      for(let col=0;col<4;col++){
        const x=34+col*15.6+(row%2?7.8:0),y=row*13.5;
        const k=Math.max(0,1-Math.abs(Math.hypot(x-r,y)-age*6)/21)*flash;
        g.beginPath();
        for(let i=0;i<6;i++)g.lineTo(x+8.6*Math.sin(i*tau/6),y+8.6*Math.cos(i*tau/6));
        g.closePath();stroke('#8affff4f',.9);
        if(k>0){g.globalAlpha=k*.8;g.fillStyle='#eaffff';g.fill();g.globalAlpha=1;}
      }
    }
    g.restore();
    g.globalCompositeOperation='lighter';
    arc(0,0,r,-.95,.95,'#37cfff6b',7+flash*6);
    arc(0,0,r,-.92,.92,'#a3fcff',2.3);
    const sweep=Math.sin(tick*.09)*.62;
    arc(0,0,r+5,sweep-.21,sweep+.21,'#ffffff',1.7);
    for(const sign of [-1,1]){
      shard(r*.6,sign*r*.79,8,2.5,sign*.66,'#b3fbff');
      if(flash)arc(0,0,r+11+10*(1-flash),sign*.55-.2,sign*.55+.2,'#85e9ffa0',2*flash);
    }
    g.restore();
  }
  // Hits carry no move ID. Require an unambiguous signature, including
  // a late ice projectile after the caster has returned to idle.
  function paintedHit(p,attacker){
    if(!painted||p.blocked)return false;
    const id=attacker.id;
    if(id!==0&&id!==1&&id!==4)return false;
    const damage=Arena.heroes[id].moves[id===4?2:3].damage;
    return p.damage===damage||(id===4&&p.damage===Math.floor(damage*1.5))||
      (p.buff===4&&paintedCast(attacker)&&p.damage===Math.ceil(damage/2));
  }
  // Keep the burst anchored at contact rather than dragging it with knockback.
  function impact(p,i,x,y,size,tick,attacker){
    const age=tick-p.hit;
    if(p.hit<0||age<0||age>=17)return;
    const block=p.blocked??!p.damage;
    if(impactOrigins[i]?.tick!==p.hit){
      impactOrigins[i]={tick:p.hit,x:x+size*p.dir*(block ? .36 : .2),y:y-size*(attacker.pose===10 ? .18 : .53),dir:p.dir};
    }
    const origin=impactOrigins[i],heavy=p.damage>=16;
    const color=block?'#36dfff':Arena.heroes[attacker.id].color;
    const light=block?'#b8fcff':prism[attacker.id];
    const f=age/17,out=1-f,pop=1-out*out;
    const scale=size/150*(block ? .76 : heavy ? 1.18 : .9);
    g.save();g.translate(origin.x,origin.y);g.scale(scale*origin.dir,scale);
    if(paintedHit(p,attacker)){
      const radius=98+pop*112;
      if(attacker.id===0){
        tile(flare,0,-14*pop,radius*1.17,radius,out);
      }else if(attacker.id===1){
        tile(mist,0,-10*pop,radius,radius*.78,out,-f*.65);
        if(!lean)for(let j=0;j<8;j++){
          const a=j*2.4,dist=pop*(62+j*8);
          tile(lance,Math.cos(a)*dist,Math.sin(a)*dist+f*f*45,39-j,16,out,a+f);
        }
      }else tile(blast,0,0,radius,radius,out,.35*f);
      g.restore();return;
    }
    g.globalCompositeOperation='lighter';
    g.globalAlpha=out*out;
    glow(0,0,block?50:68,color);
    for(let j=0;j<3;j++){
      const start=(p.hit%7)*.65+j*2.1;
      arc(0,0,12+pop*(42+6*j),start,start+1.65,light,3*out);
    }
    g.globalAlpha=out;
    for(let j=0;j<(block?12:18);j++){
      const a=j*2.4+p.hit*.63,dist=pop*(38+j*4);
      const dx=Math.cos(a)*dist,dy=Math.sin(a)*dist+f*f*34;
      shard(dx,dy,out*(j%3===0?30:12),out*(1.1+j%3),a,j%2?light:color);
    }
    if(age<9){
      const s=1-age/9;
      g.globalAlpha=s;
      for(let j=0;j<8;j++){
        const a=j*tau/8+.39;
        const length=(j%2?23:52)*s;
        shard(Math.cos(a)*length*.63,Math.sin(a)*length*.63,length,6*s,a,j%2?light:'#fffbea');
      }
    }
    g.restore();
  }
  function tired(p,size,tick){
    const k=p.fatigue/Arena.fatigueTicks;
    g.save();g.scale(size/150,size/150);
    // A draining amber arc also reads on a phone with sound muted.
    g.translate(0,-110);
    arc(0,0,18,0,tau,'#25132cd9',7);
    arc(0,0,18,-Math.PI/2,tau*k-Math.PI/2,'#ffb745',4);
    shard(0,-3,10,3.6,Math.PI/2,'#fff4ba');
    shard(0,9,3,3,0,'#fff4ba');
    for(let j=0;j<4;j++){
      const u=(tick/22+j*.25)%1;
      const x=(j%2?1:-1)*(28+u*22),y=-12+u*37;
      g.globalAlpha=Math.sin(u*Math.PI);
      g.beginPath();g.moveTo(x,y-9);g.quadraticCurveTo(x-8,y+6,x,y+6);
      g.quadraticCurveTo(x+8,y+6,x,y-9);g.fillStyle='#96eaff';g.fill();
      shard(x-1,y+2,2,1,1,'#fff');
    }
    g.restore();
  }
  function footwork(p,size,tick){
    if(p.y||![1,2,14,16].includes(p.pose))return;
    g.save();g.scale(size/150,size/150);
    const direction=p.pose===1?-1:1;
    for(let j=0;j<6;j++){
      const f=(tick/27+j*.17)%1;
      g.globalAlpha=(1-f)*.53;
      const x=direction*(20+f*(26+j*9)),y=-2-f*f*(6+j*1.5);
      g.beginPath();g.ellipse(x,y,7+13*f,2+3*f,-direction*.12,0,tau);
      g.fillStyle=j%2?'#f5bd80':'#9d6670';g.fill();
    }
    g.restore();
  }
  // Each element has its own projectile silhouette and tail.
  function projectile(p,floor,size,tick){
    const color=Arena.heroes[p.id].color,light=prism[p.id];
    const scale=(p.orbSlot===3?1.42:1)*Math.min(1,size/145);
    g.save();g.translate(p.orb,floor-size*.49);g.scale(scale*p.orbDir,scale);
    if(painted&&p.id===1&&p.orbSlot===3){
      frostShot(tick);g.restore();return;
    }
    g.globalCompositeOperation='lighter';
    const tail=g.createLinearGradient(-125,0,0,0);
    tail.addColorStop(0,color+'00');tail.addColorStop(.8,color+'aa');tail.addColorStop(1,light);
    for(let j=0;j<4;j++){
      const y=Math.sin(tick*.22+j*1.51)*20;
      g.beginPath();g.moveTo(-127+j*12,y);
      g.bezierCurveTo(-73,y*1.7,-40,-y*.7,7,y*.5);
      g.quadraticCurveTo(-38,y*.25,-127+j*12,y);
      g.fillStyle=tail;g.fill();
    }
    glow(0,0,46,color);
    const a=tick*.12;
    for(let i=0;i<6;i++){
      const theta=i*tau/6+a,r=20+Math.sin(tick*.24+i)*3;
      const x=r*Math.cos(theta),y=r*Math.sin(theta);
      if(p.id===1){
        shard(x,y,16,4,theta,i%2?color:light);
        shard(x*.9,y*.9,8,1.5,theta+1.1,'#efffff');
      }else if(p.id===4){
        g.beginPath();g.moveTo(x,y);g.lineTo(x-17,y-4);g.lineTo(x-28,y+6);
        g.lineTo(x-45,y);g.lineTo(x-67,y*1.3);stroke(i%2?light:color,2);
      }else if(p.id===6){
        g.beginPath();g.ellipse(x,y,10,4,theta+.7,0,tau);g.fillStyle=light;g.fill();
      }else if(p.id===5||p.id===3){
        arc(0,0,r+i*.7,theta,theta+.87,i%2?color:light,3);
        if(p.id===5)arc(x*1.4,y*1.4,3,0,tau,light,1);
      }else shard(x-10,y,24,4,.2*Math.sin(theta),i%2?color:light);
    }
    glow(0,0,21,light);arc(0,0,13,0,tau,'#fffcde',2);
    g.restore();
  }
  function crest(p,size,color,phase){
    const count=[8,6,8,5,6,4,8][p.id];
    const radius=size*(.4+.32*Math.min(1,phase*3));
    const light=prism[p.id];
    g.save();
    g.translate(0,-size*.54);
    g.rotate(phase*1.2);
    const haze=g.createRadialGradient(0,0,radius*.35,0,0,radius*1.15);
    haze.addColorStop(0,color+'00');haze.addColorStop(.75,color+'65');haze.addColorStop(1,color+'00');
    g.fillStyle=haze;g.fillRect(-radius*1.2,-radius*1.2,radius*2.4,radius*2.4);
    arc(0,0,radius*.84,0,tau,color,1.5);
    for(let i=0;i<count;i++){
      g.rotate(tau/count);
      arc(0,0,radius,-.25,.2,light,2);
      shard(radius,0,7,2,0,'#fff');
      if(p.id===1||p.id===2){
        shard(radius*.79,0,radius*.4,5,0,light);
        for(const sign of [-1,1])shard(radius*.94,sign*8,13,2,sign*.8,color);
      }else if(p.id===4){
        g.beginPath();g.moveTo(radius*.3,0);g.lineTo(radius*.83,14);
        g.lineTo(radius*.73,-6);g.lineTo(radius*1.16,4);stroke(light,3);
      }else{
        const twist=p.id===6?0:radius*.32;
        g.beginPath();g.moveTo(radius*.24,0);
        g.bezierCurveTo(radius*.68,32,radius*.87,24,radius*.98,-twist);
        g.quadraticCurveTo(radius*.71,-30-twist,radius*.24,0);
        g.fillStyle=color+'5c';g.fill();stroke(light+'ac',1.7);
      }
    }
    g.restore();
    // Luminous embers rise from the ground during the cast.
    for(let i=0;i<20;i++){
      const f=(phase*1.6+i*.17)%1;
      const x=Math.sin(i*4.1+f*.5)*radius*(.65+i%3*.15);
      shard(x,-size*f*1.6,2+f*9,1.7,1.57,i%2?color:light);
    }
  }
  function dash(p,size,color){
    const u=Math.min(1,p.age/16);
    const length=size*(.6+u*1.55);
    const tail=g.createLinearGradient(-length,0,40,0);
    tail.addColorStop(0,color+'00');tail.addColorStop(.77,color+'8f');tail.addColorStop(1,prism[p.id]);
    for(let j=0;j<7;j++){
      const y=-size*(.16+j*.095),x=-length*(.7+Math.sin(j*19)*.3);
      const dy=Math.sin(p.age*.38+j)*15;
      g.beginPath();g.moveTo(x,y+dy);
      g.bezierCurveTo(x*.5,y+dy,-45,y-23,56,y);
      g.quadraticCurveTo(-76,y-2,x,y+dy);
      g.fillStyle=tail;g.fill();
      if(p.id===4||p.id===2){
        g.beginPath();g.moveTo(x,y);g.lineTo(x*.68,y-7);g.lineTo(x*.56,y+6);
        g.lineTo(-16,y);stroke(tail,2);
      }
    }
  }
  function reset(){
    impactOrigins.fill(null);paths.fill(null);lean=0;
  }
  return {budget,paintedCast,paintedHit,cast,frozen,shield,impact,tired,footwork,projectile,dash,crest,reset};
}
