'use strict';
// Presentation only. All motion is sampled from ticks and checkpoint fields.
// No texture reads, asset requests, clocks or particle queues during a fight.
function arenaJade(g,fx,glow){
  const {sin,cos,PI,min,max,abs}=Math;
  const clamp=x=>min(1,max(0,x));
  const mint='#74ffcf',white='#f4ffeb',gold='#ffe49d';
  // Grip centres in the 4x4 jade atlas, relative to a 314-unit cel.
  const hands=[
    [124,124,210,125],[136,154,225,116],[106,139,246,111],[139,134,255,120],
    [155,77,180,67],[143,293,216,291],[153,116,210,114],[95,94,178,96],
    [100,92,198,131],[108,137,283,84],[129,132,205,128],[149,148,175,148],
    [233,91,268,87],[132,152,227,81],[151,293,207,294],[137,17,216,148]
  ];
  const forms=[[9,10,12,9],[2,3,10,9],[2,15,6,9]];
  const origin=[.45,.45,62/128,68/128,.46,.47,.46,.31,.45,.44,.45,.46,.43,.5,.4,.48];
  function shard(x,y,w,h,a,color){
    const dx=cos(a),dy=sin(a);
    g.fillStyle=color;g.beginPath();
    g.moveTo(x-dx*w,y-dy*w);g.lineTo(x+dy*h,y-dx*h);
    g.lineTo(x+dx*w,y+dy*w);g.lineTo(x-dy*h,y+dx*h);g.closePath();g.fill();
  }
  function blade(x,y,angle,power){
    g.save();g.translate(x,y);g.rotate(angle);
    g.strokeStyle='#754124';g.lineWidth=6;
    g.beginPath();g.arc(0,0,13,0,PI*2);g.stroke();
    g.lineWidth=3;g.strokeStyle=gold;g.stroke();
    for(let i=0;i<2;i++){
      if(i)g.rotate(PI);
      shard(34,0,33,10,0,'#073b38');
      shard(34,0,31,7,0,'#95ffe5');
      shard(37,2,25,4,-.07,'#05af8c');
      shard(37,-3,26,2,.095,white);
      shard(17,0,11,10,0,gold);shard(17,0,6,5,0,'#008574');
      if(!fx.reduced()){
        glow(51,0,18+power*11,'#45ffc696');
        shard(59,0,10,2,0,white);shard(59,0,3+power*5,1.6,1.57,white);
      }
    }
    g.restore();
  }
  function leaves(t,w,h,count,alpha){
    if(fx.reduced()||alpha<=0)return;
    g.save();
    for(let i=0;i<count;i++){
      const u=(i*.618+t*.037)%1,v=t*.21+i*15;
      const x=(u-.5)*w,y=-h*(.46+.42*sin(v*.5))+.13*h*cos(i*45);
      g.globalAlpha=alpha*sin(u*PI);
      shard(x,y,4+i%6,2+i%2,v,i%4?mint:gold);
      shard(x+1,y-1,4,1,v+.23,white);
    }
    g.restore();
  }
  // A taper with an opaque core over a translucent, curved wake.
  function ribbon(x,y,cx,cy,tx,ty,width,opacity){
    if(opacity<=0)return;
    g.save();g.globalAlpha=clamp(opacity);
    const fill=g.createLinearGradient(x,y,tx,ty);
    fill.addColorStop(0,'#00846100');fill.addColorStop(.42,'#00dd9b99');
    fill.addColorStop(.87,mint);fill.addColorStop(1,white);
    const dx=(ty-y)/165,dy=(x-tx)/165;
    for(let i=0;i<(fx.reduced()?2:4);i++){
      const s=i===0?width:i===1?2.7:1.3,h=i<2?0:i===2?width*.73:-width*.52;
      g.beginPath();g.moveTo(x,y+h);
      g.quadraticCurveTo(cx+dx*(s+h),cy+dy*(s+h),tx,ty);
      g.quadraticCurveTo(cx+dx*(h-s),cy+dy*(h-s),x,y+h);
      g.fillStyle=i?i===1?white:mint:fill;g.fill();
    }
    g.restore();
  }
  function wings(a,k){
    if(k<=0)return;
    g.save();g.translate(0,-78);g.globalAlpha=k;
    glow(0,0,149,'#22efb9b0');
    for(const side of [-1,1]){
      g.save();g.scale(side*(.55+.45*k),1);
      for(let i=11;i>=0;i-=fx.reduced()?2:1){
        const x=172-i*4,y=-117+i*15+16*sin(a*.3+i*.19);
        const fill=g.createLinearGradient(0,0,x,y);
        fill.addColorStop(0,'#005e4836');fill.addColorStop(.6,'#09ce8db9');fill.addColorStop(1,white);
        g.fillStyle=fill;g.strokeStyle='#99ffdacc';g.lineWidth=1;
        g.beginPath();g.moveTo(0,12);g.quadraticCurveTo(95,y+76,x,y);
        g.quadraticCurveTo(128,y+46,0,-12);g.fill();g.stroke();
      }
      g.restore();
    }
    g.restore();
  }
  function bird(x,y,dir,angle,t,back){
    g.save();g.translate(x,y);g.scale(dir,1);g.rotate(angle);
    const flap=sin(t*.45);
    glow(0,0,47,back?'#baffbbc2':'#00e29cca');
    ribbon(-113,flap*23,-64,-flap*24,4,0,15,.88);
    for(const side of [-1,1]){
      g.save();g.scale(1,side*(.83+flap*.27));
      for(let i=0;i<5;i++){
        const h=37-i*5;
        g.fillStyle=[white,mint,'#04ae7c','#abffe2',white][i];
        g.beginPath();g.moveTo(11,0);g.quadraticCurveTo(10,h*.72,-28-i*3,h-i*2);
        g.quadraticCurveTo(-9,h*.57,-4,0);g.fill();
      }
      shard(-23,6,20,2,-.29,white);g.restore();
    }
    shard(0,0,29,7,0,white);shard(6,1,16,3,0,'#008969');
    shard(17,-2,5,3,0,gold);g.restore();
  }
  function flight(p,floor,tick,jump){
    for(const b of ['bird','twin']){
      const x=p[b+'X'],y=p[b+'Y'],a=p[b+'Age'];
      if(x<0)continue;
      const dir=a>0?p.birdDir:x>p.x?-1:1;
      const angle=a>0?(b==='bird'?-1:1)*(a<13?.115:-.115):Math.atan2((y-p.y-72)*jump,abs(p.x-x));
      bird(x,floor-y*jump,dir,angle,tick+(b==='bird'?0:7),a<0);
    }
  }
  function gust(t,s){
    g.save();g.scale(s/150,s/150);
    const a=t*.24;
    for(let i=0;i<2;i++){
      const d=i?1:-1;
      ribbon(-59*d,-17,0,-10+sin(a)*24,59*d,-20-11*i,9,.65);
    }
    leaves(t,131,58,10,.83);g.restore();
  }
  // Travel only on the canvas. Keep the floor shadow and player marker
  // together with the sprite, even when the first received tick is mid-pass.
  function position(p,tick){
    const elapsed=tick-p.crossTick;
    if(p.crossTick<0||p.pose!==4||p.chain!==2||p.route!==2||!(elapsed>=0&&elapsed<5))return p.x;
    const t=(elapsed+1)/6;
    return p.crossFrom+(p.x-p.crossFrom)*t*t*(3-2*t);
  }
  function draw(p,o,tick,s,jump,img,frame,base,foot,lift,result){
    const a=p.age,n=p.chain,r=p.route,pose=result?-1:p.pose;
    const punch=pose===4&&n&&r,heavy=punch&&n===4;
    const start=Arena.jade.first(n),progress=clamp((a-start+2)/(heavy?12:7));
    const power=punch?sin(progress*PI):0;
    const elapsed=tick-p.crossTick;
    const passing=!result&&p.crossTick>=0&&elapsed>=0&&elapsed<20&&r===2&&n>=2;
    const rushing=passing&&elapsed<5&&n===2;
    const dash=pose===6;
    const haste=!result&&p.buff===5;
    const w=img.naturalWidth||img.width,h=img.naturalHeight||img.height;
    function cel(k,x,y,rot,opacity,armed,flip=false){
      g.save();g.translate(x,y);g.globalAlpha=opacity;
      if(flip)g.scale(-1,1);
      if(rot){g.translate(0,-s*.48);g.rotate(rot);g.translate(0,s*.48);}
      const x0=-s*(k===frame?base:origin[k]),y0=-s*(k===frame?foot:k===6?.83:.965);
      g.drawImage(img,k%4*w/4,(k>>2)*h/4,w/4,h/4,x0,y0,s,s);
      if(armed){
        const [u,v,i,j]=hands[k],spin=pose===12?a*.58:pose===2?.9:pose===4?(n%2?1:-1)*power*.54:0;
        g.translate(x0,y0);g.scale(s/314,s/314);
        blade(u,v,.26-spin,power);blade(i,j,k===15?-1.17:spin-.18,power);
      }
      g.restore();
    }
    let k=frame,rot=0,x=0,y=lift;
    if(punch){
      const active=forms[r-1][n-1];
      k=a<start?8:progress<1?active:10;
      rot=r===3&&n===4?.65*power:r===2&&n===2?.24*power:n===2?-.19*power:0;
      // Keep the bright edge at the contact plane on both phone aspect ratios.
      const tip=(hands[k][2]+63)/314-origin[k];
      const reach=min(Arena.jade.reach-32,max(59,abs(p.x-o.x)-17));
      x=clamp((a+.5)/start)*clamp((1-progress)*3)*min(s*.32,max(0,reach-s*tip));
    }else if(pose===6)k=a<3?1:a<15?3:10;
    else if(pose===12){k=a<4?1:a<13?15:10;rot=-.21;}
    else if(pose===13)k=a<4?11:15;
    else if(pose===5){k=a<2?6:9;rot=.36;}
    else if(pose===10&&a>=4&&a<15){k=9;y=s*.07;rot=.73;}
    g.save();
    if(haste){
      const t=420-p.buffLeft;
      if(t<58)fx.wind(0,-80,286,214,.53*clamp((58-t)/23),sin(t*.18)*.12,true);
      wings(t,clamp((t+1)/6)*clamp((33-t)/17));
      fx.wind(0,-9,222,48,.66,.06*sin(t*.27));
      leaves(t,269,208,19,.93);
      if(pose===1||punch){
        cel(k,-43,y,rot,.27,false);
        if(!fx.reduced())cel(k,-79,y,rot,.14,false);
      }
    }
    if(p.echo>0&&!result){
      const u=1-p.echo/6;
      cel(9,(o.x-p.x)*p.dir-115+41*u,-(o.y-p.y)*jump-29*(1-u),.12,.64,true);
      ribbon(-101,-104,22,-13,(o.x-p.x)*p.dir,-68,26,.85);
    }
    if(passing){
      const fade=clamp((20-elapsed)/12);
      const path=(p.crossFrom-position(p,tick))*p.dir;
      const tail=max(path,min(164,s*1.08)*clamp(elapsed/5));
      // Keep at least one readable running silhouette on slow WebViews.
      // Its direction is the incoming direction, before the auto-turn.
      cel(2,tail,-4,.13,.57*fade,false,true);
      if(!fx.reduced())cel(3,tail*.56,-8,.16,.39*fade,false,true);
      fx.wind(tail*.5,-33,tail+133,87,.78*fade,.08);
      ribbon(tail+74,-92,tail*.5,-18,-51,-61,17,fade);
      ribbon(tail+33,-22,tail*.54,-42,-48,-25,10,fade);
      leaves(tick,tail+151,104,15,fade);
    }
    if(dash){
      const phase=clamp((a-1)/4)*clamp((20-a)/6);
      const d=p.slip<0?1:-1;
      if(!fx.reduced()&&phase>0){
        cel(2,d*64,0,.08,.35*phase,false);cel(3,d*117,0,.13,.19*phase,false);
      }
      fx.wind(d*61,-29,304,94,.93*phase,.12*d);
      ribbon(d*212,-71,d*110,14,-d*67,-48,23,phase);
      ribbon(d*141,-16,d*40,-48,-d*62,-26,11,phase);
      leaves(tick,324,95,18,phase);
    }
    if(pose===12){
      const strength=clamp(a/5)*clamp((16-a)/6);
      fx.wind(0,-97,324,224,strength,-.14,true);
      leaves(tick,300,193,27,strength);
    }
    if(rushing)cel(elapsed<3?2:3,0,0,.18,1,true,true);
    else cel(k,x,y,rot,1,true);
    if(pose===12){
      for(let i=0;i<3;i++){
        const level=-(a*10+i*62)%186;
        const radius=105-level*.27;
        const strength=clamp(a/5)*clamp((16-a)/6)*sin(-level/186*PI);
        fx.wind(0,level,2*radius,65,strength,-.24);
        ribbon(-radius,level+23,0,level+44,radius,level-41,16,strength);
      }
    }
    if(punch&&power>0){
      const to=min(151,max(87,abs(o.x-p.x)));
      if(heavy){
        if(r===1){
          for(const d of [-1,1])ribbon(-30,-82+d*70,93,-83,to+52,-82-d*68,23,power);
        }else if(r===2){
          fx.wind(84,-77,268,127,power,.11);
          ribbon(-52,-117,81,8,to+63,-109,38,power);
          ribbon(-35,-54,78,-145,to+59,-69,11,power);
        }else{
          ribbon(-27,-167,79,-138,to,-9,36,power);
          fx.wind(to,-8,207,63,power,.04);
        }
        leaves(tick,299,158,19,power);
      }else if(r===3&&n===2){
        ribbon(31,-6,to,-37,to-18,-163,18,power);
      }else if(r===3&&n===3){
        ribbon(-48,33,65,-22,to,-67,18,power);
        fx.wind(41,-39,132,49,power,-.64);
      }else if(!(passing&&n===2)){
        const d=n===2?-1:1;
        ribbon(2,-81+d*30,to*.62,-81-d*22,to,-81,9,power*.89);
      }
    }
    g.restore();
  }
  return {draw,position,flight,gust};
}
