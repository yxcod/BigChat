'use strict';
const ArenaArt=(()=>{
  const canvas=document.getElementById('stage'),g=canvas.getContext('2d');
  const sprites=['blaze','frost'].map(name=>{
    const img=new Image();
    img.src=name+'.webp';
    return img;
  });
  let height,floor,size,jump,shake=0;
  const sparks=[];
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
  function frame(p,result){
    if(result===1)return 15;
    if(result===-1)return 14;
    switch(p.pose){
      case 1:return [2,3,2,1][Math.floor(p.age/5)%4];
      case 2:return 4;
      case 3:return p.age<3?5:6;
      case 4:return p.age<3?8:p.age<=7?9:10;
      case 5:return p.age<2?6:7;
      case 6:return p.age<(p.id?9:5)?11:p.age<21?12:10;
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
    sparks.length=0;lastHit.fill(-1);lastPose.fill(-1);shake=0;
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
  function actor(p,i,x,y,t,result,mirror,own,tick){
    const k=frame(p,result),image=sprites[p.id];
    // Ground and waist registration for each hand-drawn animation cel.
    const col=k%4,row=k>>2;
    const origin=[.45,.45,.45,.40,.46,.47,.46,.31,.45,.44,.45,.46,.43,.50,.40,.48][k];
    const foot=[.98,.98,.98,.98,.98,.98,.83,.87,.96,.96,.96,.96,.97,.97,.97,.97][k];
    const color=p.id?'#6bebff':'#ff782c';
    if(p.hit!==lastHit[i]){
      lastHit[i]=p.hit;
      if(p.hit>=0&&tick-p.hit<10){
        burst(x+28*p.dir,y-size*.54,p.damage?'#ffa535':'#59f9ff',p.damage?25:13);
        shake=p.damage>15?9:p.damage?5:1;
        tone(p.damage?125:670,p.damage?45:340,.14);
      }
    }
    if(lastPose[i]!==p.pose){
      lastPose[i]=p.pose;
      if(p.pose===6)tone(p.id?390:155,p.id?960:65,.26);
      else if(p.pose===9||p.pose===10)tone(p.pose===9?200:620,p.pose===9?920:120,.17);
      else if(p.pose===4||p.pose===5)tone(240,70,.07);
    }
    g.save();
    g.translate(x,y);g.scale(p.dir,1);
    if(p.pose===6&&!result){
      g.globalCompositeOperation='lighter';
      glow(0,-size*.48,size*.68,color+'95');
      if(k===12){
        for(let j=0;j<7;j++){
          g.fillStyle=color+'ab';
          g.beginPath();g.moveTo(-175-j*5,-38-j*17);
          g.lineTo(64,-70-j*9);g.lineTo(50,-62-j*9);g.fill();
        }
      }
      g.globalCompositeOperation='source-over';
    }
    if(image.complete&&image.naturalWidth){
      const w=image.naturalWidth/4,h=image.naturalHeight/4;
      g.save();
      const lift=k===0?Math.sin(t*.006)*1.6:0;
      if(!result&&p.pose===9&&p.age>=4&&p.age<=15){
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
        g.translate(Math.sin(p.age*Math.PI/16)*size*.055,0);
      }
      if(mirror)g.filter='hue-rotate(100deg)';
      g.drawImage(image,col*w,row*h,w,h,-size*origin,-size*foot+lift,size,size);
      g.restore();
      if(!result&&(p.pose===9||p.pose===10))trail(p,color);
    }
    if(p.pose===2&&!result){
      g.strokeStyle='#98ecff';g.lineWidth=4;g.shadowBlur=12;g.shadowColor='#28ceff';
      g.beginPath();g.arc(-size*.16,-size*.53,size*.52,-.84,.84);g.stroke();g.shadowBlur=0;
    }
    g.restore();
    if(!result && p.y<20 && own){
      g.fillStyle='#ffed76';g.strokeStyle='#28142e';g.lineWidth=2;
      const top=y-size-5+Math.sin(t*.006)*3;
      g.beginPath();g.moveTo(x-10,top-13);g.lineTo(x+10,top-13);g.lineTo(x,top);g.closePath();g.fill();g.stroke();
    }
    if(p.orb>=0&&!result){
      g.save();g.translate(p.orb,floor-size*.49);g.scale(p.orbDir,1);
      g.globalCompositeOperation='lighter';glow(0,0,54,'#00caff');
      for(let j=0;j<7;j++){
        g.fillStyle=j%2?'#90faffba':'#3cb5ff9e';
        g.beginPath();g.moveTo(-60-Math.random()*40,j*6-18);
        g.lineTo(10,0);g.lineTo(-12,j*8-24);g.fill();
      }
      g.rotate(t*.01);g.fillStyle='#d7ffff';g.fillRect(-14,-14,28,28);g.restore();
    }
    const age=tick-p.hit;
    if(p.hit>=0&&age<26&&!result){
      g.save();
      g.fillStyle=p.damage?'#ffe488':'#b5ffff';g.font='italic 900 28px sans-serif';
      g.textAlign='center';g.strokeStyle='#28132e';g.lineWidth=5;
      const text=p.damage?'-'+p.damage:'格挡',ty=Math.max(55,y-size*.82-1.55*age);
      g.strokeText(text,x,ty);g.fillText(text,x,ty);g.restore();
    }
  }
  function draw(state,prev,mix,seat,t,dt){
    g.clearRect(0,0,1000,height);
    g.save();
    if(shake>0){g.translate((Math.random()-.5)*shake,(Math.random()-.5)*shake);shake=Math.max(0,shake-dt*.03);}
    const winner=state.winnerSeat!==-2?state.winnerSeat:state.roundWinner;
    const done=winner!==-2;
    const xy=state.fighters.map((p,i)=>{
      const a=prev?.fighters[i]||p;
      const x=a.x+(p.x-a.x)*mix,y=done?0:a.y+(p.y-a.y)*mix;
      g.fillStyle='#07082099';g.beginPath();
      g.ellipse(x,floor+1,Math.max(1,size*.43-y*.13),11,0,0,Math.PI*2);g.fill();
      return [x,floor-y*jump];
    });
    for(const i of [1-seat,seat]){
      const p=state.fighters[i],result=done?(winner===i?1:-1):0;
      actor(p,i,...xy[i],t,result,i===1&&p.id===state.fighters[0].id,i===seat,state.tick);
    }
    g.globalCompositeOperation='lighter';
    const step=dt/16.67;
    for(let i=sparks.length-1;i>=0;i--){
      const s=sparks[i];
      s.x+=s.vx*step;s.y+=s.vy*step;s.vy+=.25*step;s.life-=.044*step;
      if(s.life<=0){sparks.splice(i,1);continue;}
      g.globalAlpha=s.life;g.strokeStyle=s.color;g.lineWidth=4*s.life;
      g.beginPath();g.moveTo(s.x,s.y);g.lineTo(s.x+s.vx*2.6,s.y+s.vy*2.6);g.stroke();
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
