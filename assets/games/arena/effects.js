'use strict';
// All effect timing comes from simulation ticks, so the animation can start
// mid-flight when the WebView receives a later authoritative frame.
function arenaEffects(g,glow){
  const tau=2*Math.PI;
  const impactOrigins=[null,null];
  const prism=['#ffdb67','#c3faff','#ffeb9b','#c4ffdf','#fbff81','#bffaff','#ffd3e7'];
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
  return {shield,impact,tired,footwork,projectile,dash,crest,reset:()=>impactOrigins.fill(null)};
}
