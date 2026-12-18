'use strict';
// All effect timing comes from simulation ticks, so the animation can start
// mid-flight when the WebView receives a later authoritative frame.
function arenaEffects(g,glow){
  const tau=2*Math.PI;
  const impactOrigins=[null,null];
  const prism=['#ffdb67','#c3faff','#ffeb9b','#c4ffdf','#fbff81','#bffaff','#ffd3e7','#fff1a8','#bafff9'];
  // The new sheets are optional. Decode asynchronously and never wait on them
  // when joining a room, sampling input or entering the fight.
  function loadSheet(src){
    const img=new Image();
    img.decoding='async';
    img.fetchPriority='low';
    img.src=src;
    const sheet={img,ready:false};
    img.decode().then(()=>{sheet.ready=true;},()=>{});
    return sheet;
  }
  const elements=loadSheet('elements.webp'),duel=loadSheet('duel.webp'),crowns=loadSheet('crowns.webp');
  const sheets=[elements,duel,crowns];
  let lean=0;
  const flame=0,bow=1,flare=2,lance=3,ice=4,mist=5,bolt=6,field=7,blast=8;
  const blazeRing=9,fireball=10,fireArc=11,frostRing=12,snowball=13,iceArc=14,phoenix=15,seal=16,lotus=17;
  const sun=18,stone=19,gale=20,wind=21,storm=22,surf=23,pool=24,bloom=25,petals=26;
  const paths=[null,null],ultimates=[null,null];
  const clamp=t=>Math.min(1,Math.max(0,t));
  function budget(dt,bothCasting){
    // Shed secondary layers immediately after a long frame. Stay lean for
    // a full second of healthy frames to avoid toggling on borderline devices.
    if(dt>20)lean=60;
    else if(lean)lean--;
    if(bothCasting)lean=Math.max(lean,2);
  }
  function tile(id,x,y,w,h,opacity=1,angle=0){
    if(opacity<=0||w<=0||h<=0)return;
    g.globalAlpha=clamp(opacity);
    const atlas=sheets[Math.floor(id/9)].img;
    const sx=(id%3)*256,sy=(Math.floor(id/3)%3)*256;
    if(angle){
      g.save();g.translate(x,y);g.rotate(angle);
      g.drawImage(atlas,sx,sy,256,256,-w/2,-h/2,w,h);g.restore();
    }else g.drawImage(atlas,sx,sy,256,256,x-w/2,y-h/2,w,h);
  }
  // Crops in the source painting's coordinates. Keep the near half of
  // horizontal rings separate so the opponent stands inside them.
  const solar=loadSheet('solar.webp'),aftermath=[null,null];
  const {DRAGON,WHEEL,TRAPPED,ECLIPSE,LIFTED,eclipseHit,eclipseDuration}=Arena.blaze;
  const crops=[
    [5,0,398,399],[419,0,409,396],[835,90,419,245],
    [0,408,409,390],[448,405,352,392],[817,488,437,256],
    [0,802,322,445],[338,828,482,377],[834,860,420,317]
  ];
  function solarTile(id,x,y,w,h,opacity=1,angle=0,front=null){
    if(opacity<=0||w<=0||h<=0)return;
    if(!solar.ready){
      // Keep the attack and its range readable during asynchronous decode.
      if(front===true)return;
      g.globalAlpha=clamp(opacity);
      if(id===0||id===2||id===5){
        g.beginPath();g.ellipse(x,y,w*.44,h*.32,0,0,tau);stroke('#ffac25',6);stroke('#fff3ad',2);
      }else glow(x,y,Math.max(w,h)*.53,'#ff6817');
      return;
    }
    const [sx,sy,sw,sh]=crops[id],scale=solar.img.naturalWidth/1254;
    const t=front==null?0:id===2 ? .45:.58;
    const offset=front?t:0,part=front===false?t:1-offset;
    g.globalAlpha=clamp(opacity);
    if(angle){g.save();g.translate(x,y);g.rotate(angle);x=y=0;}
    g.drawImage(solar.img,sx*scale,(sy+sh*offset)*scale,sw*scale,sh*part*scale,
      x-w/2,y+h*(offset-.5),w,h*part);
    if(angle)g.restore();
  }
  function embers(a,width,height,strength){
    if(lean||strength<=0)return;
    for(let j=0;j<18;j++){
      const t=(a*.028+j*.381)%1,x=Math.sin(j*13.77+t*.6)*width;
      g.globalAlpha=Math.sin(t*Math.PI)*strength;
      shard(x,-t*height,2+j%7,1.2,1.42+x*.002,j%3?'#ffab16':'#fff1a8');
    }
  }
  function fireWheel(a,x,y,k){
    const d=(98+4*Math.sin(a*.5))*k;
    if(!lean)solarTile(0,x,y,d*1.13,d*1.13,.5,-a*.11);
    solarTile(0,x,y,d,d,1,a*.21);
  }
  function blazeActor(p,size,tick,front){
    const a=p.age;
    if(p.pose!==DRAGON&&p.pose!==WHEEL&&p.pose!==ECLIPSE)return;
    g.save();g.scale(size/150,size/150);
    if(p.pose===DRAGON){
      const k=clamp((a+1)/5),fade=clamp((26-a)/10);
      if(front){
        // Cel 15 raises the fist above the head. Keep the hot core on
        // the knuckles while the outer flame bends with the swing.
        const x=a<4?-9:48,y=a<4?-38:-131;
        if(a<22)solarTile(4,x,y-13,52*k,71*k,fade,.14*Math.sin(a*.65));
      }else if(a>=4&&a<27){
        const h=148+p.y*.74;
        solarTile(3,-1,-135+h*.45,149,h,fade,-.08);
        if(!lean)solarTile(3,-16,-99+h*.38,159,h*.87,.92*fade,.07);
        solarTile(5,-18,p.y*.73-9,157,62,clamp((16-a)/10));
        embers(a,74,174,fade);
      }
    }else if(p.pose===WHEEL){
      if(front&&a<9)fireWheel(a,29,-75,(a+1)/10);
      if(!front&&a<18)solarTile(3,21,-67,106,103,Math.sin(a*Math.PI/18),.76);
    }else if(!front){
      const k=clamp(a/9)*clamp((eclipseDuration-a)/13);
      solarTile(5,0,-8,196,77,k);
      if(!lean)solarTile(0,-7,-79,174,174,.55*k,-a*.057);
      embers(a,89,173,k);
    }else if(a<eclipseHit){
      solarTile(4,a<26?23:59,a<26?-147:-88,46,66,clamp(a/10));
    }
    g.restore();
  }
  // Anchor the impact at the victim's last sealed position. Only the
  // fading art persists after release. No callbacks or gameplay timers.
  function prison(target,caster,i,tick,size,floor,front,done,dt){
    let mark=aftermath[i];
    const active=caster.pose===ECLIPSE&&(!done||caster.age>=eclipseHit);
    if(active&&!front){
      const start=tick-caster.age;
      if(!mark||(!done&&mark.start!==start))
        mark=aftermath[i]={x:target.x,start,age:caster.age};
      if(caster.age<=eclipseHit)mark.x=target.x;
      mark.age=done?Math.max(caster.age,mark.age+dt*.06):caster.age;
    }else if(!active&&mark&&!front){
      mark.age=tick-mark.start;
      if(mark.age<eclipseDuration||done)mark=aftermath[i]=null;
    }
    if(mark&&mark.age>=120){if(!active)aftermath[i]=null;return;}
    if(!mark&&(done||target.pose!==TRAPPED))return;
    g.save();g.translate(mark?mark.x:target.x,floor);g.scale(size/150,size/150);
    if(!mark){
      const a=target.age,k=clamp((a+2)/7),pulse=Math.sin(a*.32);
      solarTile(5,0,-12,(192+pulse*9)*k,135+12*pulse,1,0,front);
      solarTile(2,0,-34-5*pulse,127*k,39,.95,0,front);
      if(!front)embers(a,92,143,k);
    }else{
      const a=mark.age,impact=a-eclipseHit;
      if(impact<5){
        const strength=clamp((5-impact)/5);
        solarTile(5,0,-15,216,121,strength,0,front);
        for(let j=0;j<3;j++){
          const u=clamp((a-3*j)/13),w=(187+16*Math.sin(a*.18+j))*u;
          const y=-15-(j*60+9)*(1-(1-u)**2)+3*Math.sin(a*.34+j);
          solarTile(2,0,y,w,54,u*strength,.028*Math.sin(a*.21+j),front);
        }
        if(!front){
          const t=clamp((a-22)/16),d=clamp(a/14)*(137+10*Math.sin(a*.27)+t*42);
          const y=-202+181*t*t;
          if(!lean)for(const s of [-1,1])
            solarTile(6,83*s,-100,47,218,.67*strength*clamp(a/9),s*.07);
          if(!lean)solarTile(0,0,y,d*1.14,d*1.14,.79*strength,-a*.09);
          solarTile(1,0,y,d,d,strength,a*.048);
          embers(a,123,256,strength);
        }
      }
      if(impact>=0){
        const k=clamp((impact+2)/7),fade=clamp((33-impact)/20);
        if(!front){
          solarTile(8,0,1,338+88*k,98+35*k,clamp((120-a)/48));
          solarTile(6,0,-149,178+18*Math.sin(a*.6),343,fade);
          solarTile(7,0,-68*k,299+205*k,219*k,clamp((24-impact)/16));
          embers(a,192,283,clamp((102-a)/41));
        }else{
          solarTile(5,0,-10,173+267*k,117,fade);
          if(impact<7)solarTile(7,0,-60,287,169,1-impact/7);
        }
      }
    }
    g.restore();
  }
  // No timers or particle objects. A single world-space anchor per seat
  // survives the recovery animation. Rewinds and cancelled casts drop it.
  function finisher(p,i,tick,size,floor){
    if(p.iceKit||p.cragKit||p.jadeKit)return;
    const active=p.pose===13;
    let mark=ultimates[i];
    if(active){
      if(!mark||mark.start!==tick-p.age||mark.id!==p.id){
        mark=ultimates[i]={id:p.id,start:tick-p.age,x:p.x,dir:p.dir};
      }
      mark.x=p.x;
    }else if(!mark)return;
    const a=tick-mark.start;
    if(p.id!==mark.id||a>=58||a<0||(!active&&a<38)){
      ultimates[i]=null;return;
    }
    if(!elements.ready||!(p.id<=1?duel.ready:crowns.ready))return;
    const rise=1-(1-clamp((a+1)/11))**2;
    const fade=clamp((58-a)/26),strength=rise*fade;
    const pulse=Math.sin(a*.26),drift=clamp((a-15)/43);
    g.save();g.translate(mark.x,floor);g.scale(size*mark.dir/150,size/150);
    switch(p.id){
      case 0:{
        // The wings lift out of the dash. The fading plumes stay at takeoff
        // and contact, even if the fighter moves away during the next attack.
        const lift=clamp((a-9)/32);
        tile(phoenix,-29-38*lift,-132-25*lift,318*rise,194*rise+18*pulse,
          strength*(1-.26*lift),-.10-.18*lift);
        tile(blazeRing,0,-12,248*rise,65+9*pulse,.84*strength);
        if(!lean&&a>12){
          const k=clamp((a-12)/8)*fade;
          tile(flare,52,-37-38*drift,108+43*drift,94+87*drift,.83*k);
        }
        break;
      }
      case 1:{
        const d=(205+28*drift)*rise;
        tile(seal,-12,-95-18*drift,d,d,strength,-a*.035);
        tile(lotus,0,-27,260*rise,103+14*pulse,.91*strength);
        if(!lean)tile(mist,-26+54*drift,-24,272,75,.84*strength);
        break;
      }
      case 2:{
        tile(sun,0,-85,240*rise,240*rise,strength,a*.025);
        for(let s=-1;s<=1;s+=2){
          const k=clamp((a-3-s)/7)*fade;
          tile(stone,s*(76+15*drift),-48*k,114,111*k,k,s*.2);
        }
        if(!lean)tile(sun,0,-7,287,64,.83*strength);
        break;
      }
      case 3:{
        tile(gale,0,-99-30*drift,(264+pulse*22)*rise,222*rise,strength,pulse*.07);
        if(!lean)for(let j=0;j<3;j++){
          const u=(a/21+j/3)%1;
          tile(wind,-29-54*u,-17-152*u,261-48*u,76,.95*strength*Math.sin(Math.PI*u),-.11-u*.35);
        }
        break;
      }
      case 4:{
        tile(storm,0,-90,234*rise,234*rise,strength,a*.07);
        tile(field,0,-7,308*rise,74,strength);
        if(!lean)for(let s=-1;s<=1;s+=2){
          const u=(a+4*s+9)%12;
          tile(bolt,s*(65+u*3),-122,102+u*2,267,strength*(1-u/12),s*.1);
        }
        break;
      }
      case 5:{
        tile(pool,0,-5,313*rise,80+19*pulse,strength);
        for(let s=-1;s<=1;s+=2){
          g.save();g.scale(s,1);
          const h=rise*(179+22*Math.sin(a*.22+s))-48*drift;
          tile(surf,-75-21*drift,-h*.45,152,h,strength,.12*drift);
          g.restore();
        }
        if(!lean)tile(mist,0,-26-57*drift,248,90,.6*strength);
        break;
      }
      case 6:{
        const range=Arena.heroes[p.id].moves[3].power*150/size;
        const reach=range*clamp((a+1)/7);
        tile(bloom,0,-59-20*drift,258*rise,158*rise,strength);
        // Blossom wakes expand to the actual wave boundary. Only scattered
        // petals linger after the active window.
        for(let s=-1;s<=1;s+=2){
          g.save();g.scale(s,1);
          tile(petals,reach*.75,-62,reach*.55,174,clamp((29-a)/11),-.22);
          if(!lean)tile(petals,reach*.42,-18,72,reach*.85,clamp((27-a)/10),1.52);
          g.restore();
        }
        if(!lean)for(let j=0;j<16;j++){
          const u=(a*.022+j*.37)%1,x=Math.sin(j*12.4+u)*reach*(1-drift*.4);
          g.globalAlpha=strength*Math.sin(u*Math.PI);
          g.fillStyle=j%2?'#fff2df':'#ff7fbe';
          g.beginPath();g.ellipse(x,-15-u*175,7,3,a*.11+j,0,tau);g.fill();
        }
        break;
      }
    }
    g.restore();
  }
  // Smaller moves share the same material palette but keep a separate silhouette.
  function elementalCast(p,skill,run,size){
    const a=p.age,cold=p.id===1,k=clamp((a+1)/6),fade=clamp((30-a)/12);
    const ball=cold?snowball:fireball,arcId=cold?iceArc:fireArc;
    const ring=cold?frostRing:blazeRing;
    if(skill.kind===Arena.Dash){
      const thrust=clamp((a-2)/4)*fade;
      const trail=Math.min(run,220)*fade;
      if(trail>0){
        tile(cold?mist:flame,-trail*.5,-62,trail+42,88+8*Math.sin(a),fade);
        if(!lean)tile(cold?ice:flame,-trail*.54,-14,trail,49,.79*fade);
      }
      tile(arcId,22,-73,90*k,154*k,fade,-.22+.32*thrust);
      tile(cold?lance:fireball,52,-80,cold?132*thrust:88*thrust,58*thrust,fade);
    }else if(skill.kind===Arena.Wave){
      const span=skill.power*k*150/size;
      const lift=clamp((a-2)/6)*fade;
      tile(ring,0,-23*lift,span*2.16,38+98*lift,fade);
      if(!lean){
        tile(cold?seal:fireArc,0,-64,129*k,129*k,.84*fade,a*.16);
        for(let s=-1;s<=1;s+=2){
          tile(cold?ice:flare,s*span*.77,-48*lift,span*.58,128*lift,fade,s*.22);
        }
      }
    }else{
      const power=clamp((a+1)/9);
      if(a<9)tile(ball,38,-77,65*power,65*power,1,a*.17);
      tile(arcId,24,-75,58*k,115*k,clamp((19-a)/10),a*.06-.55);
      if(!lean)tile(ring,0,-5,155*k,49,.68*clamp((22-a)/14));
    }
  }
  function missile(p,tick){
    const cold=p.id===1,pulse=Math.sin(tick*.53);
    tile(cold?mist:flame,-63,0,150,53+6*pulse,.9);
    if(!lean){
      tile(cold?iceArc:fireArc,-22,0,58,85,.88,tick*.24);
      for(let j=0;j<4;j++){
        const u=(tick/18+j*.31)%1;
        tile(cold?lance:fireball,-u*117,(j%2?1:-1)*(16+u*17),17,10,1-u,j+u);
      }
    }
    const d=64+pulse*5;
    tile(cold?snowball:fireball,-1,0,d,d,1,cold?tick*.093:pulse*.15);
  }
  function melee(p,size){
    if(p.pose===4&&p.chain)return true;
    if(p.id>1||!duel.ready||!elements.ready)return false;
    const a=p.age,rise=p.pose===9,low=p.pose===10;
    if(!rise&&!low&&p.pose!==4&&p.pose!==5)return false;
    const u=(a-1)/(rise?15:low?13:10);
    if(u<=0||u>=1)return true;
    const fade=Math.sin(u*Math.PI);
    const cold=p.id===1;
    const x=rise?50:low?50:62,y=rise?-19-123*u:low?-15:p.pose===4?-84:-59;
    const angle=rise ? .98-u*2.9 : low ? 1.41 : 1.1*u-.66;
    g.save();g.scale(size/150,size/150);
    tile(cold?iceArc:fireArc,x,y,low?42:rise?95:48,rise||low?141:76,.92*fade,angle);
    if(!lean)tile(cold?lance:flame,x+9,y,70,32,.83*fade,rise?-1.05:0);
    g.restore();
    return true;
  }
  // Track the actual start and stop of the dash, including short hits at a wall.
  function dashDistance(p,i,tick,size){
    const a=p.age,start=tick-a;
    let path=paths[i];
    if(!path||path.start!==start||a<path.age){
      path=paths[i]={start,age:a,x:p.x,stop:null};
    }
    path.age=a;
    return Math.max(0,(p.x-path.x)*p.dir)*150/size;
  }
  function inferno(p,i,tick,size){
    const a=p.age,run=dashDistance(p,i,tick,size),path=paths[i];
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
    if(!elements.ready)return false;
    if(p.pose===13)return p.id<2||crowns.ready;
    return (p.id<2&&duel.ready&&Arena.casts.includes(p.pose))||(p.id===4&&p.pose===12);
  }
  function cast(p,i,tick,size,skill){
    if(!paintedCast(p))return false;
    g.save();
    g.scale(size/150,size/150);
    if(p.id<2&&p.pose!==13){
      const run=skill.kind===Arena.Dash?dashDistance(p,i,tick,size):0;
      elementalCast(p,skill,run,size);
    }else if(p.id===0)inferno(p,i,tick,size);
    else if(p.id===1)winter(p.age);
    else if(p.pose===12)thunder(p.age,skill.power*150/size);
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
    if(duel.ready)tile(seal,-28,0,92,92,.86,tick*.14);
    tile(lance,-13,0,111,60+5*pulse);
  }
  function frozen(p,size,tick){
    if(!elements.ready||p.lock!==Arena.legacyIce[3].control)return false;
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
  // Keep a small indicator for the actual buff duration. This follows
  // the actor while the larger finisher art fades at its original position.
  function buff(p,size,tick){
    if(!crowns.ready||!elements.ready||p.id<2||p.id>5)return false;
    if(p.pose===13)return true;
    g.save();g.scale(size/150,size/150);
    const pulse=Math.sin(tick*.14),opacity=.52+.12*pulse;
    if(p.id===2)tile(sun,0,-56,137,137,opacity,tick*.023);
    if(p.id===3)tile(wind,-37,-57,142,54+10*pulse,opacity,.14);
    if(p.id===4)tile(field,0,-5,146,50+7*pulse,opacity+.15);
    if(p.id===5)tile(pool,0,-5,161,46+7*pulse,opacity+.19);
    g.restore();return true;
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
    if(p.id<2&&duel.ready){
      tile(p.id?iceArc:fireArc,54,0,64,154,.72+flash*.28);
      g.globalAlpha=1;
    }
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
    if(!elements.ready||p.blocked||!p.damage)return false;
    if(duel.ready&&attacker.id<2)return true;
    const id=attacker.id;
    if(id!==0&&id!==1&&id!==4)return false;
    const damage=Arena.movesFor(attacker)[id===4?2:3].damage;
    return p.damage===damage||(id===4&&p.damage===Math.floor(damage*1.5))||
      (p.buff===4&&paintedCast(attacker)&&p.damage===Math.ceil(damage/2));
  }
  // Small contact stars on hits one to three. Only a confirmed fourth
  // contact lights up the full horizontal burst or the floor fracture.
  function strikeImpact(p,i,x,y,size,age,attacker){
    const n=Math.abs(p.blow),slam=p.blow===-4||(attacker.jadeKit&&attacker.route===3&&n===4)||(attacker.cragKit&&attacker.route===3&&n===4);
    if(age>=(n===4?25:6))return;
    const dir=attacker.x<x?1:-1;
    if(impactOrigins[i]?.tick!==p.hit||impactOrigins[i].blow!==p.blow){
      const level=slam ? .09 : p.blow===2 ? .43 : n===3 ? .73 : n===4 ? .55 : .62;
      impactOrigins[i]={tick:p.hit,blow:p.blow,x:x-dir*size*(n===4&&!slam ? .035 : .14),y:y-size*level,dir};
    }
    const origin=impactOrigins[i];
    g.save();g.translate(origin.x,origin.y);g.scale(origin.dir*size/150,size/150);
    if(n===4){
      const u=clamp(age/13),fade=1-u*u;
      if(attacker.jadeKit){
        if(crowns.ready)tile(wind,0,0,168+72*u,slam?67:104,fade,.18);
        glow(0,0,62+31*u,'#22ffae88');
        if(!lean)for(let j=0;j<15;j++){
          const a=j*tau/15,r=16+u*(47+j%6*10);
          g.globalAlpha=fade;
          shard(r*Math.cos(a),r*Math.sin(a)*(slam?.5:1),16-9*u,2.6,a,j%3?'#baffdf':'#ffe482');
        }
      }else if(slam){
        solarTile(8,0,12,197+106*u,61+25*u,clamp((25-age)/15));
        solarTile(7,0,-21,131+115*u,96+24*u,fade);
        if(!lean){
          solarTile(3,-9,-58,60,153,clamp((9-age)/6),2.64);
          embers(age,103,106,fade);
        }
      }else{
        if(elements.ready)tile(flame,-41,2,109,45,fade*.84);
        solarTile(7,36,0,102+65*u,100+59*u,fade,Math.PI/2);
        if(!lean){
          solarTile(4,0,0,61,84,fade,-Math.PI/2);
          g.globalAlpha=fade*.8;
          for(let j=0;j<9;j++){
            const angle=(j-4)*.26;
            shard(34+u*90*Math.cos(angle),Math.sin(angle)*(33+u*71),18-12*u,1.8,angle,'#ffce48');
          }
        }
      }
    }
    const flash=clamp(1-age/(n===4?9:6));
    if(flash>0){
      g.globalAlpha=flash;
      for(let j=0;j<6;j++){
        const a=j*tau/6+p.blow*.27;
        const r=(j%2?12:21)*(n===4?2.2:.69+.11*n)*flash;
        shard(Math.cos(a)*r*.55,Math.sin(a)*r*.55,r,n===4?5:2.6,a,j%2?'#ffaa28':'#fff5c2');
      }
    }
    g.restore();
  }
  // Keep the burst anchored at contact rather than dragging it with knockback.
  function impact(p,i,x,y,size,tick,attacker){
    const age=tick-p.hit;
    if(attacker.iceKit&&p.hit>=0&&!p.blocked&&age>=0)return iceImpact(p,i,x,y,size,age,attacker);
    if(p.blow&&!p.blocked&&age>=0)return strikeImpact(p,i,x,y,size,age,attacker);
    if(p.hit<0||age<0||age>=17||(p.pose===LIFTED&&age>5))return;
    const block=p.blocked??!p.damage;
    if(impactOrigins[i]?.tick!==p.hit||impactOrigins[i].blow){
      impactOrigins[i]={tick:p.hit,x:x+size*p.dir*(block ? .36 : .2),y:y-size*(attacker.pose===10 ? .18 : .53),dir:p.dir};
    }
    const origin=impactOrigins[i],heavy=p.damage>=16;
    const color=block?'#36dfff':Arena.heroes[attacker.id].color;
    const light=block?'#b8fcff':prism[attacker.id];
    const f=age/17,out=1-f,pop=1-out*out;
    const scale=size/150*(block ? .76 : heavy ? 1.18 : .9);
    g.save();g.translate(origin.x,origin.y);g.scale(scale*origin.dir,scale);
    if(paintedHit(p,attacker)){
      const ultimate=attacker.id<2&&p.damage===Arena.movesFor(attacker)[3].damage;
      const radius=attacker.id===4||ultimate?98+pop*112:55+pop*54;
      if(attacker.id===0){
        tile(flare,0,-14*pop,radius*1.17,radius,out);
      }else if(attacker.id===1){
        if(duel.ready&&ultimate)tile(lotus,0,3,radius*1.28,radius*.85,out);
        tile(mist,0,-10*pop,radius,radius*.78,out,-f*.65);
        if(!lean)for(let j=0;j<(ultimate?6:4);j++){
          const a=j*2.4,dist=pop*(62+j*8)*(ultimate?1:.63);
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
    if(!p.id&&p.orbSlot===1){
      if(!lean&&elements.ready)tile(flame,-78,2,138,63,.88);
      fireWheel(tick,0,0,1);g.restore();return;
    }
    if(elements.ready&&duel.ready&&((p.id===1&&p.orbSlot===0)||(p.id===0&&p.orbSlot===2))){
      missile(p,tick);g.restore();return;
    }
    if(elements.ready&&p.id===1&&p.orbSlot===3){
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
    skids.fill(null);
    aftermath.fill(null);impactOrigins.fill(null);paths.fill(null);ultimates.fill(null);lean=0;
  }
  // Effects are sampled from the combat clock. No particle history to replay
  // after a correction, and no extra animation or network timers.
  const pearl=loadSheet('pearl-ice.webp');
  const iceTiles=[
    [16,10,293,291],[320,1,303,304],[700,0,179,303],
    [0,312,308,282],[315,312,308,274],[629,307,312,278],
    [15,602,285,321],[309,598,312,312],[628,657,312,188]
  ];
  const {FROZEN,ROOTED}=Arena.frost;
  const rime=loadSheet('rime.webp');
  const rimeCrops=[[46,9,162,319],[282,7,214,324],[10,377,241,84],[260,386,244,66]];
  const skids=[null,null],skidLife=Math.round(Arena.rate*.6);
  function frostSprite(id,x,y,w,h,alpha){
    if(!rime.ready||alpha<=0)return;
    const [sx,sy,sw,sh]=rimeCrops[id];
    g.globalAlpha=clamp(alpha);
    g.drawImage(rime.img,sx,sy,sw,sh,x-w/2,y-h/2,w,h);
  }
  // Store only the last six ground contacts, in camera space. Ignore duplicate
  // renders of a tick and never paint a bridge across a rollback or teleport.
  function rimeGround(p,i,tick,size,floor,done){
    let trail=skids[i];
    if(done||p.pose===FROZEN||p.pose===ROOTED||!p.hp){
      skids[i]=null;return;
    }
    if(trail&&(tick<trail.tick||tick-trail.tick>12||Math.abs(p.x-trail.x)>60))
      trail=skids[i]=null;
    const grounded=p.mark&&!p.y;
    if(!trail){
      if(!grounded)return;
      trail=skids[i]={x:p.x,tick,down:true,steps:[],drift:0};
    }
    const steps=trail.steps;
    while(steps.length&&tick-steps[0].tick>=skidLife)steps.shift();
    if(tick>trail.tick){
      const dx=p.x-trail.x;
      if(grounded&&trail.down&&Math.abs(dx)>.05){
        trail.drift=-Math.sign(dx);
        const last=steps[steps.length-1];
        if(!last||tick-last.tick>=6)
          steps.push({x:p.x,dir:trail.drift,tick,fade:clamp(p.mark/10)});
      }else trail.drift*=Math.pow(.89,tick-trail.tick);
      trail.tick=tick;trail.x=p.x;trail.down=!!grounded;
    }
    if(!grounded&&!steps.length){skids[i]=null;return;}
    g.save();g.translate(0,floor);
    for(const step of steps){
      const life=1-(tick-step.tick)/skidLife;
      g.save();g.translate(step.x,0);g.scale(step.dir,1);
      g.globalCompositeOperation='lighter';
      frostSprite(3,size*.75,Math.sin(step.tick)*2.8,size*1.14,size*.16,.36*life*step.fade);
      if(!lean){
        g.globalAlpha=life*step.fade*.9;
        for(let j=0;j<4;j++){
          const a=step.tick*1.83+j*4.5;
          shard(size*(.5+j*.19+.08*Math.cos(a)),4.5*Math.sin(a),
            2.8,1.16,Math.cos(a)*.42,j%2?'#66cfff':'#afefff');
        }
      }
      g.restore();
    }
    if(grounded){
      const k=clamp(p.mark/10);
      g.translate(p.x,0);
      for(const side of [-1,1])
        frostSprite(2,side*size*.205,0,size*.53,size*.112,k*.75);
      if(!lean&&Math.abs(trail.drift)>.25){
        g.scale(Math.sign(trail.drift),1);
        for(let j=0;j<6;j++){
          const u=((tick+j*7)%19)/19;
          g.globalAlpha=k*(1-u)*Math.abs(trail.drift);
          shard(size*(.22+u*(.32+j*.048)),-size*u*(1-u)*(.19+j*.055),
            2.5+j%3,1.15,j+u*4,j%2?'#8adfff':'#e7fcff');
        }
      }
    }
    g.restore();
  }
  function coldMist(p,i,s,tick,front){
    const k=clamp(p.mark/10),drift=(skids[i]?.drift||0)*p.dir;
    g.save();
    g.globalCompositeOperation='lighter';
    if(!front&&!lean&&Math.abs(drift)>.1){
      const u=(tick%55)/55;
      g.save();g.scale(Math.sign(drift),1);g.translate(s*.22,0);
      g.rotate(.24+.085*Math.sin(tick*.13));
      frostSprite(1,0,-s*(.36+u*.21),s*.33,s*.91,k*.62*Math.abs(drift)*Math.sin(u*Math.PI));
      g.restore();
    }
    for(const side of [-1,1]){
      const x=s*side*(front ? .185:.253);
      if(front){
        g.globalAlpha=k*.47;
        glow(x,-s*.045,s*.185,'#349df9');
      }
      if(lean&&front)continue;
      // Offset the two plumes so vapor keeps rising while the boots move.
      const u=(tick/46+(side+1)*.16+(front ? .5:0))%1;
      const h=s*(front ? .51:.86)*(.78+.44*u);
      g.save();g.translate(x+s*(u*.14*drift+.035*Math.sin(u*tau)),s*(.05-u*u*.2));
      g.rotate(drift*.43+side*.14);g.scale(side,1);
      frostSprite(front?1:0,0,-h*.47,s*(front ? .235:.295),h,
        k*(front ? .52:.82)*Math.sin(Math.PI*u));
      g.restore();
    }
    g.restore();
  }
  function iceTile(id,x,y,w,h,opacity=1,angle=0){
    if(opacity<=0||w<=0||h<=0)return;
    g.save();
    g.globalAlpha=clamp(opacity);
    if(pearl.ready){
      const [sx,sy,sw,sh]=iceTiles[id];
      g.translate(x,y);g.rotate(angle);
      g.drawImage(pearl.img,sx,sy,sw,sh,-w/2,-h/2,w,h);
    }else if(id===0||id===2||id===6){
      glow(x,y,w*.74,'#56faff');
      g.fillStyle='#c0faff';g.beginPath();g.ellipse(x,y,w*.32,h*.36,angle,0,tau);g.fill();
    }
    g.restore();
  }
  function sphere(x,y,d,t,alpha=1){
    g.save();
    g.globalAlpha=alpha;
    glow(x,y,d*.91,'#29cfff');
    iceTile(0,x,y,d,d,alpha,t*.047);
    if(!lean){
      g.globalCompositeOperation='lighter';
      glow(x-d*.21,y-d*.27,d*.16,'#bfffff');
      for(let j=0;j<3;j++){
        const a=t*.072+j*tau/3;
        iceTile(2,x+d*.56*Math.cos(a),y+d*.46*Math.sin(a),d*.12,d*.22,.9*alpha,a);
      }
    }
    g.restore();
  }
  function iceActor(p,other,size,tick,jump,front,i){
    const a=p.age,s=size;
    if(p.mark&&p.pose!==FROZEN&&p.pose!==ROOTED&&p.hp)coldMist(p,i,s,tick,front);
    if(front){
      if(p.pose===FROZEN||p.pose===ROOTED){
        const frozen=p.pose===FROZEN;
        const k=clamp(Math.min((a+2)/6,(p.lock-a)/7));
        iceTile(frozen?6:5,0,-s*(frozen ? .5:.14)*k,s*(frozen?1.27:.84),s*(frozen?1.21:.41)*k,frozen ? .72:.95);
        iceTile(7,0,-s*.12,s*1.3,s*.55,k*.7);
      }else if(p.chill&&!p.mark){
        iceTile(7,0,-s*.11,s*1.08,s*.58,.7);
      }
    }
    if(!p.iceKit||p.pose===8)return;
    if(p.pose===11){
      const k=clamp(Math.min((a+1)/7,(30-a)/9)),phase=a*.65;
      const rx=30+144*k,ry=s*(.1+.22*k),cy=-s*.43;
      // Project the two halves separately so the orbit passes behind her.
      g.save();g.translate(0,cy);g.scale(rx,ry);
      iceTile(3,0,0,2.32,2.32,k*(front ? .86:.62),front?-1.57:1.57);
      if(!lean)iceTile(3,0,0,2.02,1.45,k*.6,(front?-1.57:1.57)+.28*Math.sin(phase));
      g.restore();
      if(!front)iceTile(1,0,0,rx*2.2,ry*1.85,k*.9);
      for(let j=lean?1:4;j>=0;j--){
        const u=phase-j*.29;
        if((Math.sin(u)>0)!==front)continue;
        const x=rx*Math.cos(u),y=cy+ry*Math.sin(u);
        if(!j)sphere(x,y,s*.31,tick);
        else iceTile(0,x,y,s*.27,s*.27,.5-j*.085,u);
      }
      return;
    }
    if(!front)return;
    const bob=Math.sin(tick*.088)*s*.028;
    let x=-s*.26,y=-s*.685+bob,d=s*.255;
    if(p.pose===13||p.storm){
      if(p.pose===13&&a<9){
        const k=a/9;
        sphere(x*(1-k),y-s*.52*k,d+s*.36*k,tick);
      }
      if(p.pose===13||p.pose<4)return;
    }
    if(p.pose===4||p.pose===5||p.pose===9||p.pose===10){
      const n=p.chain||1,route=p.route||1,heavy=n===4;
      const start=heavy?6:p.pose===10?5:p.pose===9?4:3;
      const reach=route===3?155:130;
      const dist=Math.max(58,Math.min(reach,(other.x-p.x)*p.dir));
      const extend=clamp(a/start);
      const overShoulder=p.pose===4&&route===3&&n===2&&p.connected;
      const back=overShoulder?0:clamp((a-start-(heavy?6:3))/(heavy?11:8));
      const k=extend*(1-back),arc=Math.sin(k*Math.PI);
      let tx=dist,ty=-s*.52+(p.y-other.y)*jump;
      if(p.pose===10||p.pose===4&&((route===1&&n===2)||(route===2&&n===1)))ty=-s*.14;
      if(p.pose===9||p.pose===4&&route===2&&n===2)ty=-s*(.15+clamp((a-start+1)/5)*.7);
      if(p.pose===4&&route===2&&heavy)ty=-s*.08;
      if(p.pose===4&&route===3&&n===2)tx+=42;
      if(p.pose===4&&route===3&&n===3){
        const over=1-back;
        x+=(dist+56-x)*over;y-=s*.16*over;tx=dist-12;
      }
      if(p.pose===4&&route===3&&heavy)ty=-s*.19;
      x+=(tx-x)*k;
      y+=(ty-y)*k;
      if(route===3&&n===2)y-=arc*s*.67;
      if(route===2&&heavy)y-=arc*s*.68;
      if(route===1&&n===3)y-=arc*s*.38;
      d+=s*k*(heavy ? .18:.025);
      if(k>.18){
        const angle=route===2&&heavy?1.18:route===3&&n===3?Math.PI:ty<-.66*s?-.56:0;
        iceTile(8,x-40*Math.cos(angle),y-40*Math.sin(angle),100,d*1.25,k*.84,angle);
        if(n===3||heavy)iceTile(3,x,y,d*2.05,d*1.72,k*.75,a*.37);
      }
    }else if((p.pose===6||p.pose===12)&&a<9){
      const k=a/9;
      x+=(50-x)*k;y+=(-(p.pose===12?68:78)*jump-y)*k;
      y-=Math.sin(k*Math.PI)*s*(p.pose===12 ? .52:.12);
      d+=k*10;
      iceTile(1,x,y,d*1.55,d*1.55,k*.76,-a*.18);
    }else if(p.orb>=0)return;
    else if(p.pose===1||p.pose===3){x=-s*.34;y=-s*.57+bob;}
    else if(p.pose===2){x=s*.32;y=-s*.49;}
    else if(p.pose!==0&&p.pose!==6&&p.pose!==12){x=-s*.38;y=-s*.46+bob;}
    sphere(x,y,d,tick);
  }
  function iceFlight(p,floor,size,tick,jump){
    const skip=p.orbSlot===2,recall=skip&&p.returning;
    const catchUp=p.returning?clamp(1-Math.abs(p.orb-p.x)/65):0;
    const y=floor-p.orbY*jump-catchUp*(size*.68-p.orbY*jump),d=size*(recall ? .17:.32);
    g.save();g.translate(p.orb-catchUp*size*.26*p.dir,y);g.scale(p.orbDir,1);
    if(skip&&!recall&&p.orbY<37){
      const k=1-(p.orbY-14)/23;
      iceTile(4,0,floor-y-6,85,29,k);
    }
    const slope=skip&&!recall?Math.atan2(-p.orbVy*jump,7):0;
    g.rotate(slope);
    const tail=skip&&!recall?Math.min(2.9,.6+(p.orbY-14)/28):2.9;
    iceTile(8,-d*tail*.36,0,d*tail,d*1.15,recall ? .45:.95);
    if(!lean&&tail>2)iceTile(7,-d*1.24,0,d*2.8,d*1.19,.46);
    if(p.returning&&!skip)iceTile(1,0,0,d*1.69,d*1.69,.88,-tick*.09);
    sphere(0,0,d,tick,recall ? .62:1);
    g.restore();
  }
  function iceField(p,size,floor,tick,front){
    if(!p.storm)return;
    const age=Arena.frost.stormTicks-p.storm,k=clamp(Math.min((age+5)/12,p.storm/14));
    const x=p.zone,s=size,r=Arena.heroes[1].moves[3].power;
    if(!front){
      const t=clamp(age/21),cx=p.x+(x-p.x)*t,cy=floor-s*(1.15+.065*t);
      const d=s*(.73+.085*Math.sin(age*.14))*k;
      iceTile(7,x,floor-s*.86,r*2.85,s*2.4,k*.75);
      iceTile(1,cx,cy,d*1.94,d*1.94,k*.88,-age*.046);
      sphere(cx,cy,d,tick,k);
      iceTile(1,x,floor,r*2.35,s*.59,k*.97);
      iceTile(5,x,floor-s*.2,r*2.15,s*.71,k*.84);
    }
    // Each falling shard has an independent flight, contact and decay phase.
    for(let j=front?1:0;j<(lean?5:9);j+=2){
      const t=(age+j*11)%31;
      const lane=(j*109+Math.floor((age+j*11)/31)*17)%277-138;
      const h=s*(j%3===0 ? .71:.46),dx=x+lane;
      if(t<23){
        const u=t/23,px=dx+37*(1-u),py=floor-(floor-h*.8)*(1-u*(.62+.38*u))-h*.42;
        if(!lean&&!front)iceTile(8,px+7,py-h*.63,h*1.63,h*.44,k*.68,1.76);
        iceTile(2,px,py,h*.43,h,k*(front ? .8:1),.17);
      }else{
        const u=(t-23)/8;
        iceTile(4,dx,floor-12,58+u*55,45+u*42,k*(1-u));
      }
    }
    if(front)iceTile(7,x,floor-7,r*2.55,s*.44,k*.95);
  }
  function iceImpact(p,i,x,y,size,age,attacker){
    const heavy=p.blow===4,life=heavy?23:10;
    if(age>=life)return;
    if(impactOrigins[i]?.tick!==p.hit){
      const low=heavy&&attacker.route!==1||attacker.pose===10;
      impactOrigins[i]={tick:p.hit,x,y:y-size*(low ? .14:.51)};
    }
    const o=impactOrigins[i],u=age/life,k=1-u;
    const d=size*(heavy?1.22:.49)*(.75+.65*Math.sin(u*2.4));
    iceTile(4,o.x,o.y,d,d*.91,k);
    if(!heavy)return;
    if(attacker.route===1)iceTile(3,o.x,o.y,d*1.42,d,k*.87,Math.PI+u*1.8);
    else iceTile(5,o.x,o.y-d*.17,d*1.22,d*.8,k);
    if(!lean)for(let j=0;j<7;j++){
      const a=j*tau/7,r=size*(.24+.8*u);
      iceTile(2,o.x+r*Math.cos(a),o.y+r*Math.sin(a)+u*u*48,13,34,k,a-1.57);
    }
  }
  function mineral(...args){
    g.save();solarTile(...args);g.restore();
  }
  function windLayer(x,y,w,h,alpha,angle,spiral=false){
    if(!crowns.ready)return;
    g.save();tile(spiral?gale:wind,x,y,w,h,alpha,angle);g.restore();
  }
  return {wind:windLayer,mineral,reduced:()=>lean>0,rimeGround,iceActor,iceField,iceFlight,budget,blazeActor,prison,finisher,buff,melee,paintedCast,paintedHit,cast,frozen,shield,impact,tired,footwork,projectile,dash,crest,reset};
}
