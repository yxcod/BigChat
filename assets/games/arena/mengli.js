'use strict';
// Only the simulation owns timing and collision. All particles are sampled
// from the current tick, so replays and rollbacks cannot duplicate emitters.
function arenaMusic(g,fx,glow){
  const phoenix=new Image(),pi=Math.PI,tau=2*pi;
  phoenix.decoding='async';
  // Fade the border once per texture, outside the render loop. The two
  // transparent glows share a narrow strip in the source atlas.
  const birds=[];
  phoenix.fetchPriority='low';
  phoenix.onload=()=>{
    if(!document.createElement)return;
    for(const side of [0,1]){
      const c=document.createElement('canvas'),ctx=c.getContext('2d');
      if(!ctx)return;
      const W=phoenix.naturalWidth,H=phoenix.naturalHeight;
      const w=c.width=Math.floor(W*(side ? .518 : .475)),h=c.height=Math.floor(H*(side ? .83 : 1));
      ctx.drawImage(phoenix,side?W-w:0,0,w,h,0,0,w,h);
      ctx.globalCompositeOperation='destination-in';
      for(const mask of [ctx.createLinearGradient(0,0,w,0),ctx.createLinearGradient(0,0,0,h)]){
        mask.addColorStop(0,'transparent');mask.addColorStop(.09,'#fff');
        mask.addColorStop(.91,'#fff');mask.addColorStop(1,'transparent');
        ctx.fillStyle=mask;ctx.fillRect(0,0,w,h);
      }
      birds[side]=c;
    }
  };
  phoenix.src='phoenix.webp';
  const gold='#ffcf56',white='#fff7c7',scarlet='#ff3c24';
  function bird(side,x,y,w,h,alpha){
    if(!phoenix.complete||!phoenix.naturalWidth)return;
    const W=phoenix.naturalWidth,H=phoenix.naturalHeight;
    g.save();g.globalAlpha=alpha;
    if(birds[+side])g.drawImage(birds[+side],x-w/2,y-h/2,w,h);
    else g.drawImage(phoenix,side?W*.482:0,0,W*(side ? .518 : .475),H*(side ? .83 : 1),x-w/2,y-h/2,w,h);
    g.restore();
  }
  function ellipse(x,y,w,h,color,width=1,angle=0){
    g.beginPath();g.ellipse(x,y,w,h,angle,0,tau);
    g.strokeStyle=color;g.lineWidth=width;g.stroke();
  }
  function gem(x,y,s,c){
    g.beginPath();g.moveTo(x,y-s);g.lineTo(x+s*.55,y);g.lineTo(x,y+s);g.lineTo(x-s*.55,y);
    g.closePath();g.fillStyle=c;g.fill();
  }
  function note(x,y,s,t,c){
    g.save();g.translate(x,y);g.rotate(.18+.21*Math.sin(t));g.scale(s,s);
    g.fillStyle=c;g.strokeStyle='#5a152f';g.lineWidth=1;
    g.beginPath();g.ellipse(-2,1,4,2.9,-.4,0,tau);g.stroke();g.fill();
    g.beginPath();g.moveTo(0,1);g.lineTo(0,-14);g.quadraticCurveTo(10,-11,7,-5);
    g.lineTo(2,-9);g.lineTo(2,0);g.fill();g.restore();
  }
  function plume(x,y,len,angle,c){
    g.save();g.translate(x,y);g.rotate(angle);g.scale(len/34,len/34);
    g.fillStyle=c;g.beginPath();g.moveTo(0,0);g.quadraticCurveTo(15,-14,34,-5);
    g.quadraticCurveTo(15,-5,8,1);g.lineTo(13,-4);g.closePath();g.fill();
    g.strokeStyle=white;g.lineWidth=.9;g.beginPath();g.moveTo(-4,3);g.quadraticCurveTo(11,-7,30,-6);
    g.stroke();g.restore();
  }
  function shock(x,y,k,r){
    if(k<0||k>=1)return;
    g.save();g.translate(x,y);
    const width=r*(1-(1-k)**3);
    fx.mineral(5,0,-5,40+width*2,110,1-k);
    fx.mineral(7,0,-31,120+width,148,(1-k)*.84);
    g.globalAlpha=1-k;
    ellipse(0,0,width,width*.18,white,3);
    const n=fx.reduced()?8:18;
    for(let i=0;i<n;i++){
      const a=tau*i/n;
      plume(Math.cos(a)*width,-(30+(i*31%97))*Math.sin(k*2.4)+18*Math.sin(a),10+i%5*4,a+k, i%2?gold:scarlet);
    }
    g.restore();
  }
  function field(p,t){
    const c=p.offense?'#ff4772':'#68ffe1',light=p.offense?'#ffdc92':'#f3ffd2';
    const k=(120-p.fieldLeft)%30/30;
    g.save();g.translate(p.fieldX,0);
    g.globalAlpha=Math.min(1,p.fieldLeft/10,(125-p.fieldLeft)/10);
    g.save();g.scale(1,.24);
    glow(0,0,174,p.offense?'#fa124eb5':'#0ef4b9ac');
    ellipse(0,0,155,155,c,4);ellipse(0,0,145,145,light,1.7);
    ellipse(0,0,80+64*k,80+64*k,c,2);
    g.rotate(t*.022);
    for(let i=0;i<12;i++){
      g.rotate(pi/6);
      g.beginPath();g.moveTo(0,18);g.quadraticCurveTo(54,73,0,139);
      g.quadraticCurveTo(-54,73,0,18);g.strokeStyle=c;g.lineWidth=1.7;g.stroke();
      gem(0,149,9,light);
    }
    g.restore();
    for(let i=0;i<12;i++){
      const a=t*.036+i*pi/6,u=(t+i*47)%63/63,x=143*Math.cos(a),y=30*Math.sin(a);
      if(i%2)note(x,y-15+5*Math.cos(a*3),.86,t*.16+i,light);
      if(!fx.reduced()){
        gem(x,y-u*90,4*Math.sin(u*pi),c);
        glow(x,y-6,23,c+'62');
      }
    }
    g.restore();
  }
  function halo(x,y,r,t,charge){
    g.save();g.translate(x,y);g.rotate(t*.012);
    ellipse(0,0,r,r,'#ff9b4077',3);
    ellipse(0,0,r-5,r-5,'#fff085bd',1);
    for(let j=0;j<16;j++){
      g.rotate(pi/8);gem(r-2,0,j%2?4:8,j%2?gold:white);
      if(!(j%2))ellipse(r*.73,0,r*.27,r*.089,'#ffb8409e',1);
    }
    if(charge){
      g.beginPath();g.arc(0,0,r+3,-pi*.5-t*.012,tau*charge-pi*.5-t*.012);
      g.strokeStyle=white;g.lineWidth=4;g.stroke();
    }
    g.restore();
  }
  function ascent(p,t,size,y){
    const q=p.charge/48,u=Math.min(1,(p.age+2)/16),b=Math.sin(t*.166);
    g.save();g.translate(p.x,y);
    glow(0,-size*.54,size*1.25,'#ff6938ac');
    halo(0,-size*.54,size*(.69+.16*q)*u,t,q);
    if(!fx.reduced()){
      fx.mineral(6,0,-size*.61,123+86*q,size*2,.4+.16*b);
      fx.mineral(0,0,-size*.55,size*1.6,size*1.6,.46,t*.021);
    }
    const w=size*(2.43+.12*b+.54*q)*u;
    bird(false,0,-size*.56,w,size*(1.84-.07*b+.16*q)*u,.81+.1*q);
    if(q){
      const focus=size*.33*p.dir;
      glow(focus,-size*.53,20+q*78,'#ff701691');
      fx.mineral(0,focus,-size*.53,138*q,138*q,.9,t*.17);
      for(let i=0;i<9;i++){
        const a=i*tau/9+t*.13,r=25+86*(1-q);
        gem(focus+Math.cos(a)*r,-size*.53+Math.sin(a)*r,3+5*q,white);
      }
    }
    const n=fx.reduced()?8:22;
    for(let i=0;i<n;i++){
      const a=t*.036+tau*i/n,k=(t+i*19)%71/71;
      plume(Math.cos(a)*size*(.42+k*.83),size*(.17-k*1.5),10+19*Math.sin(pi*k),a-k*4,i%2?gold:scarlet);
    }
    g.restore();
    fx.mineral(2,p.x,-6,241,61,.9);
  }
  function wave(w,t,size){
    const k=w.kind,heavy=k>=4,ultimate=k===5,giant=k===6;
    const pulse=Math.sin(.26*t),scale=size/150;
    const travel=(k>=5?960:610)-w.left;
    g.save();g.translate(w.x,-size*(giant ? .63 : ultimate ? .54+.18*Math.max(0,1-travel/300):.5));
    g.scale(w.dir*scale,scale);
    const r=giant?109:heavy?50:34;
    glow(0,0,1.45*r,heavy?'#ff430fc0':'#ff9732a0');
    const len=giant?265:heavy?121:73;
    const grad=g.createLinearGradient(-len,0,18,0);
    grad.addColorStop(0,'#ff4e0a00');grad.addColorStop(.7,heavy?'#ff5723c0':'#ffa226c0');grad.addColorStop(1,white);
    for(let j=-1;j<=1;j++){
      const dy=Math.sin(.26*t+j*.7)*r*.39;
      g.beginPath();g.moveTo(14,j*r*.26);
      g.bezierCurveTo(-len*.36,dy,-len*.52,-dy+j*r*.67,-len,dy+j*r*.43);
      g.quadraticCurveTo(-len*.44,-dy,14,j*r*.26+5);
      g.fillStyle=grad;g.fill();
    }
    if(giant){
      fx.mineral(7,-38,0,259,145,.58,-.12);
      bird(true,-64,-6,272,189+pulse*17,1);
      ellipse(18,0,29,74+6*pulse,'#fff082ba',2);
      ellipse(31,0,20,53,'#fffcc3c5',1.5);
    }else{
      if(k===4)bird(false,-16,0,109,85,.98);
      if(ultimate){
        bird(true,-30,0,125,75+9*pulse,.96);
        fx.mineral(0,3,0,78,78,.83,t*.17);
      }
      if(k===3)for(let s of [-1,1])ellipse(0,0,13,r,white,2.5,s*(t*.12));
      for(let j=0;j<(k===2||ultimate?2:1);j++){
        g.save();g.translate(-j*17,0);g.rotate(k===2?(j?-.34:.34):0);
        g.beginPath();g.moveTo(-14,-r);g.quadraticCurveTo(51,0,-14,r);
        g.quadraticCurveTo(25,0,-14,-r);g.fillStyle=gold;g.fill();
        g.strokeStyle=white;g.lineWidth=1.7;g.stroke();g.restore();
      }
      if(!heavy)note(-8,6,1.05,t*.2,white);
    }
    if(!fx.reduced())for(let i=0;i<(giant?19:7);i++){
      const u=(t+i*17)%33/33;
      gem(10-len*u,Math.sin(i*17+t*.09)*r*(u+.35),5*(1-u),white);
    }
    g.restore();
  }
  function actor(p,size,t,sheet,k,lift,result){
    const w=(sheet.naturalWidth||sheet.width)/4,h=(sheet.naturalHeight||sheet.height)/4;
    const air=!result&&p.pose===13;
    const dy=air?4*Math.sin(t*.14):lift;
    const pluck=!result&&p.pose===4?Math.sin(Math.min(1,p.age/13)*pi):0;
    g.save();g.translate(pluck*3,dy);g.rotate(.026*pluck);
    const origin=k===2||k===3?76:65;
    const base=k<4 ? .946 : k<8 ? .978 : k<12 ? .95 : .96;
    g.drawImage(sheet,k%4*w,(k>>2)*h,w,h,-size*origin/128,-size*base,size,size);
    if(!result&&(pluck||air||p.pose===6||p.pose===11||p.pose===12)){
      const x=size*.14,y=-size*.48;
      glow(x,y,21+pluck*13,'#ffd747d7');
      gem(x,y,7+pluck*7,white);
      if(air||pluck)note(x+14,y-4*Math.cos(t*.23),.82,t*.2,white);
    }
    g.restore();
  }
  // The rear stave is painted below the actor and the near arc above it.
  // Use local coordinates so both halves follow jumps and knockback.
  function ward(p,y,size,front){
    const age=60-p.ward,lean=fx.reduced(),beat=Math.sin(age*.31);
    const open=Math.min(1,(age+2)/8),fade=Math.min(1,p.ward/9);
    const scale=size/150*(.68+.32*open+.035*beat);
    g.save();g.translate(p.x,y-size*.46);g.scale(scale,scale);
    g.globalAlpha=fade;
    if(!front){
      // Clear centre, warm reflective edge. Keep the face and instrument distinct.
      const shell=g.createRadialGradient(0,0,26,0,0,85);
      shell.addColorStop(0,'#99163a00');shell.addColorStop(.58,'#b3224960');
      shell.addColorStop(.9,'#ff903c66');shell.addColorStop(.98,'#fff2acba');
      shell.addColorStop(1,'#ffbf4c00');
      g.fillStyle=shell;g.beginPath();g.arc(0,0,85,0,tau);g.fill();
      if(!lean){
        for(let i=0;i<3;i++){
          const a=age*.043+i*tau/3;
          g.beginPath();g.arc(0,0,87,a,a+1.36);
          g.lineWidth=1.3;g.strokeStyle='#fff5adbf';g.stroke();
          gem(87*Math.cos(a),87*Math.sin(a),5,white);
        }
      }
    }
    for(const dir of [-1,1]){
      const tilt=dir*(.35+.1*Math.sin(age*.09)),a0=front?0:pi;
      const speed=dir>0 ? .114 : -.083;
      g.save();g.rotate(tilt);g.translate(0,dir*11);
      const r=dir>0?95:86,h=dir>0?26:21;
      const silk=g.createLinearGradient(-r,0,r,0);
      silk.addColorStop(0,'#ffb444ac');silk.addColorStop(.3,'#ed3e3b78');
      silk.addColorStop(.52,'#b8204024');silk.addColorStop(.77,'#ea3f438a');
      silk.addColorStop(1,'#ffb340c9');
      g.beginPath();g.ellipse(0,0,r,h,0,a0,a0+pi);
      g.strokeStyle=silk;g.lineWidth=15;g.stroke();
      for(const line of (lean?[-1,1]:[-1,0,1])){
        g.beginPath();g.ellipse(0,4.2*line,r,h,0,a0,a0+pi);
        g.strokeStyle=line===dir?'#fff8bade':'#ffc55994';
        g.lineWidth=line===dir?1.55:.8;g.stroke();
      }
      const count=dir>0?7:5;
      for(let i=0;i<count;i++){
        const a=age*speed+tau*(i+.31)/count,z=Math.sin(a);
        if((z>=0)!==front)continue;
        const x=r*Math.cos(a),v=h*z,amp=1+.23*z+.07*Math.cos(age*.28+i);
        g.save();g.translate(x,v);g.rotate(-tilt);
        if(!lean){
          glow(0,0,19*amp,'#ffac1ce6');
          const tail=a-speed*2;
          gem(r*(Math.cos(tail)-Math.cos(a)),h*(Math.sin(tail)-z),3.6,white);
        }
        g.scale(amp,amp);
        if(i%3===1){
          g.rotate(-.13);g.fillStyle='#fff5a9';g.strokeStyle='#872038';g.lineWidth=1.1;
          g.beginPath();g.moveTo(-6,5);g.lineTo(-6,-9);g.lineTo(7,-12);
          g.lineTo(7,3);g.lineTo(5,3);g.lineTo(5,-7);g.lineTo(-4,-5);g.lineTo(-4,5);
          g.closePath();g.stroke();g.fill();
          for(const side of [-1,1]){
            g.beginPath();g.ellipse(side*6.5-1.5,side<0?6:4,4,3,-.5,0,tau);g.stroke();g.fill();
          }
        }else note(0,5,1.07,age*.17+i,white);
        g.restore();
      }
      g.restore();
    }
    if(front&&!lean){
      for(let i=0;i<16;i++){
        const u=(age+i*19)%43/43,side=i%2?1:-1;
        const x=side*(60+16*Math.sin(i+u*4)),v=71-u*145;
        if(i%4===0)plume(x,v,15*Math.sin(pi*u),u*4+i,gold);
        else gem(x,v,4*Math.sin(pi*u),i%3?white:gold);
      }
    }
    g.restore();
  }
  function scene(p,o,t,size,floor,jump,front,image){
    g.save();g.translate(0,floor);
    const y=-p.y*jump;
    if(!front){
      if(p.fieldLeft)field(p,t);
      if(p.pose===13)ascent(p,t,size,y);
      if(p.echoLeft&&image.complete&&image.naturalWidth){
        g.save();g.translate(p.echoX,0);g.scale(p.dir,1);g.globalCompositeOperation='lighter';
        g.globalAlpha=.56;actor(p,size,t,image,12,0,true);g.restore();
        halo(p.echoX,-size*.47,54+p.echoLeft*.55,t,1-p.echoLeft/31);
      }
    }else{
      if(p.land)shock(p.x,0,(18-p.land)/18,165);
      if(p.ward>42&&!p.echoLeft)shock(p.x,0,(60-p.ward)/18,155);
      if(p.ward<=30&&p.ward>12&&p.echoX)shock(p.echoX,0,(30-p.ward)/18,140);
      for(const w of p.waves)wave(w,t,size);
      const age=t-o.hit;
      if(o.hit>=0&&age>=0&&age<17&&o.damage>=16&&!o.blocked){
        const u=age/17,dy=-o.y*jump-size*.53;
        g.save();g.translate(o.x,dy);
        fx.mineral(7,0,0,137+132*u,132+62*u,1-u);
        g.globalAlpha=1-u;
        for(let i=0;i<12;i++){
          const a=i*pi/6+t*.024,r=24+u*(68+18*(i%3));
          plume(Math.cos(a)*r,Math.sin(a)*r,25-10*u,a,i%2?gold:scarlet);
        }
        g.restore();
      }
      if(p.stacks){
        const h=-o.y*jump-size-13;
        for(let i=0;i<4;i++){
          const x=o.x+(i-1.5)*14,y=h+(i-1.5)**2*2.5;
          gem(x,y,9,'#4a1329');
          if(i<p.stacks){
            glow(x,y,14,p.stacks===3?'#ff671bc4':'#ffc152ad');
            gem(x,y,6+(p.stacks===3?1.8*Math.sin(t*.4):0),white);
          }else gem(x,y,5,'#c68a66');
        }
      }
    }
    if(p.ward)ward(p,y,size,front);
    else if(p.pose===13){
      for(let i=0;i<10;i++){
        const a=t*.102+tau*i/10;
        if((Math.sin(a)>0)!==front)continue;
        const x=p.x+Math.cos(a)*size*.54,h=y-size*.44+Math.sin(a)*size*.21+Math.cos(2*a)*14;
        glow(x,h,15,'#ffc35794');note(x,h,1,t*.17+i,white);
      }
    }
    g.restore();
  }
  return {scene,actor};
}
