'use strict';
// Animation uses displayed frames. Only the fading trail keeps local history.
// No per-particle network state, timers or reads from the screen.
function arenaShen(g,fx,glow){
  const forms=new Image(),arts=new Image(),art=new Image(),strideArt=new Image();
  strideArt.src='shen-walk.webp';
  forms.src='shen-forms.webp';arts.src='shen-arts.webp';art.src='shen-fx.webp';
  const edge=new Image();edge.src='shen-edge.webp';
  const loaded=Promise.all([forms,arts,art,strideArt,edge].map(a=>a.decode()));
  const {Drink,Lean,DrawBack,Ghost,CrossCut,Moon,Split}=Arena.shen;
  // Trimmed atlas rectangles, ankle baseline, hip anchor and nominal standing height.
  const cells=[
    [0,0,314,315,150,309,320],[319,27,291,287,465,305,311],[612,0,314,290,791,273,310],[929,0,325,315,1090,307,311],
    [0,321,310,290,137,602,307],[310,318,279,294,432,604,313],[590,352,318,260,721,601,306],[910,350,344,259,1041,599,300],
    [0,662,302,254,124,905,305],[303,615,298,303,452,904,308],[608,684,334,230,739,902,307],[954,608,300,313,1087,895,319],
    [0,949,289,305,157,1234,318],[290,1002,309,249,466,1222,310],[590,1013,404,220,764,1217,305],[951,931,303,161,1114,1237,318],
    [51,10,294,405,211,402,390],[430,48,345,367,620,402,375],[898,0,282,412,1057,402,390],
    [8,424,344,401,202,816,389],[361,500,508,300,567,780,382],[872,415,382,389,1040,780,402],
    [19,831,309,423,194,1240,390],[344,1056,456,197,582,1210,390],[800,835,454,410,1012,1222,398]
  ];
  const tau=Math.PI*2,cl=x=>Math.min(1,Math.max(0,x)),amber='#ffb934',jade='#6fffea';
  function cel(i,size,alpha=1,swap=null){
    const image=i<16?forms:arts;
    if(!image.naturalWidth)return;
    const [x,y,w,h,c,b,l]=cells[i],s=size/l;
    g.save();g.globalAlpha*=alpha;
    const sheet=swap?swap(image):image;
    g.drawImage(sheet,x,y,w,h,(x-c)*s,(y-b)*s,w*s,h*s);
    if(i===15)g.drawImage(sheet,995,1092,259,162,(995-c)*s,(1092-b)*s,259*s,162*s);
    g.restore();
  }
  function stamp(i,x,y,w,h,angle=0,a=1){
    if(!art.naturalWidth||a<=0)return;
    g.save();g.translate(x,y);g.rotate(angle);g.globalAlpha*=cl(a);
    g.drawImage(art,i%2?626:0,i<2?0:612,622,i<2?611:642,-w/2,-h/2,w,h);g.restore();
  }
  function streak(x,y,length,angle,c,opacity){
    g.save();g.translate(x,y);g.rotate(angle);g.globalAlpha*=cl(opacity);
    const r=length/2;
    for(const [width,color] of [[13,c+'45'],[5,c],[2,'#fffde5']]){
      g.fillStyle=color;g.beginPath();g.moveTo(-r,0);g.quadraticCurveTo(0,-width,r,0);
      g.quadraticCurveTo(0,width,-r,0);g.fill();
    }
    g.restore();
  }
  function spray(x,y,time,radius,color,n){
    if(fx.reduced())return;
    g.save();g.translate(x,y);
    for(let i=0;i<n;i++){
      const t=(time*.031+i*.618)%1,theta=i*2.4,d=radius*(.26+.74*t);
      g.save();g.translate(Math.cos(theta)*d,Math.sin(theta)*d*.64+radius*t*(t-.6));
      g.rotate(theta+t*2);g.globalAlpha*=Math.sin(t*Math.PI);
      g.fillStyle=i%6?i%3?color:'#fffbd0':'#fc5835';
      g.beginPath();g.ellipse(0,0,i%6?2+i%4:9,i%6?1.4:3,0,0,tau);g.fill();g.restore();
    }
    g.restore();
  }
  function frame(p,result){
    const a=p.age;
    if(result)return result===1?22:23;
    switch(p.pose){
      case 0:return -1;
      case 1:return 1;
      case 2:return 5;
      case 3:return 2;
      case 4:{
        const last=p.chain===4,n=a-(last?7:4);
        if(n<0)return p.chain===2&&p.route===3?12:last?10:0;
        if(n>9)return last?18:0;
        return p.chain===1?4:p.route===3?[0,4,13,14,15][p.chain]:
          p.route===2?[0,8,9,10,11][p.chain]:[0,4,n<2?5:6,6,7][p.chain];
      }
      case 6:return a<4?10:a<8?5:a<19?9:0;
      case Ghost:return a<4?p.y?21:10:a<17?20:0;
      case Drink:return a<5?22:a<30?16:22;
      case Lean:return a<3?12:a<22?13:10;
      case DrawBack:return a<3?13:a<13?9:0;
      case CrossCut:return a<3?12:a<12?15:18;
      case 13:return a<11?19:a<24?24:18;
      case Moon:return a<4?17:a<18?20:3;
      case Split:return a>=57?22:a<9?14:a<18?9:a<26?24:a<35?15:18;
      case 8:case 24:return 23;
      case 16:return 10;
      default:return 3;
    }
  }
  // Each strip shares its endpoints with its neighbours. The wind reaches
  // the loose ends later than the roots, which stay fixed to the figure.
  function wind(sheet,left,right,top,bottom,time,sway){
    const count=fx.reduced()?4:8,step=(right-left)/count;
    let offset=0;
    for(let j=1;j<=count;j++){
      const u=j/count,x=right-step*j;
      const next=sway*u*(.5+.5*u)*(.75*Math.sin(time-3.6*u)+.25*Math.sin(time*1.73-6*u));
      g.save();
      g.transform(1,(offset-next)/step,0,1,x,top+next);
      g.drawImage(sheet,x,top,step+2,bottom-top,0,0,step+2,bottom-top);
      g.restore();
      offset=next;
    }
  }
  function idle(sheet,size,tick){
    const s=size*.973/1342;
    // Breathe around the soles, with less than one pixel of chest travel.
    g.save();g.scale(s,s*(1+.004*Math.sin(tick*.045)));g.translate(-567,-1321);
    // Leave the face, sword hand, waist knot and boots outside the wind.
    g.drawImage(sheet,408,0,764,1342,408,0,764,1342);
    g.drawImage(sheet,0,319,411,304,0,319,411,304);
    g.drawImage(sheet,216,620,195,722,216,620,195,722);
    const gust=.36*Math.sin(tick*.039);
    wind(sheet,128,408,0,322,tick*.098+gust,42);
    wind(sheet,0,216,620,1342,tick*.081+gust-1.2,42);
    g.restore();
  }
  // Trace the pieces in the original 1254 px cel. The coat, tassels and
  // trailing sword are in front of both legs, so the knees can pass underneath.
  const coat=[0,0,1254,0,1254,642,992,642,941,610,923,622,917,655,
    887,708,850,769,819,816,802,837,758,875,739,937,715,935,704,927,
    667,915,628,901,595,929,571,956,536,950,503,964,484,1003,
    441,988,412,978,290,1003,242,1033,0,1211];
  const thigh=[815,629,904,622,951,675,978,689,988,743,1012,788,
    1085,866,1060,917,1020,969,957,992,895,944,821,879,787,784];
  const shin=[915,877,989,838,1052,855,1067,875,1059,915,1093,941,
    1067,992,1109,1112,1101,1149,1043,1174,1009,1132,953,1035,
    924,1022,900,962];
  const shoe=[1018,1113,1081,1094,1112,1113,1113,1144,1254,1168,
    1254,1254,991,1254,1007,1165];
  // Cut out the articulated pieces once per palette. Far-leg shading makes
  // the crossing step readable. Trails reuse these same seven draws.
  const rigs=new WeakMap();
  function walkingRig(sheet){
    if(rigs.has(sheet))return rigs.get(sheet);
    function piece(outline,x,y,w,h,shade=false){
      const canvas=document.createElement('canvas');
      canvas.width=Math.ceil(w/2);canvas.height=Math.ceil(h/2);
      const ctx=canvas.getContext('2d');
      ctx.scale(canvas.width/w,canvas.height/h);ctx.translate(-x,-y);
      ctx.beginPath();ctx.moveTo(outline[0],outline[1]);
      for(let i=2;i<outline.length;i+=2)ctx.lineTo(outline[i],outline[i+1]);
      ctx.closePath();ctx.clip();
      ctx.drawImage(sheet,x,y,w,h,x,y,w,h);
      if(shade){
        ctx.globalCompositeOperation='source-atop';
        ctx.fillStyle='rgba(7,13,36,.38)';ctx.fillRect(x,y,w,h);
      }
      return ()=>g.drawImage(canvas,x,y,w,h);
    }
    function limbs(shade){
      return {thigh:piece(thigh,780,620,310,375,shade),
        shin:piece(shin,894,835,220,341,shade),shoe:piece(shoe,990,1090,264,164,shade)};
    }
    const rig={body:piece(coat,0,0,1254,1212),far:limbs(true),near:limbs(false)};
    rigs.set(sheet,rig);
    return rig;
  }
  // One planted boot moves backwards locally by the exact distance the
  // fighter advances. The other swings through with matching contact speed.
  function leg(limb,phase,hip){
    const support=phase<.5,u=support?phase*2:phase*2-1;
    const reach=support ? .5-u : 2*u*u*(3-2*u)-u-.5;
    const lift=support?0:110*Math.sin(Math.PI*u)**2*(1+.24*Math.cos(Math.PI*u));
    const dx=reach*500,dy=494-lift;
    // Two rigid links. Select the forward-facing knee intersection.
    const upper=305,lower=259,d=Math.hypot(dx,dy);
    const along=(upper*upper-lower*lower+d*d)/(2*d);
    const bend=Math.sqrt(Math.max(0,upper*upper-along*along));
    const kx=(dx*along+dy*bend)/d,ky=(dy*along-dx*bend)/d;
    g.save();g.translate(hip,646);
    g.save();g.translate(dx-1060,dy-1140);
    limb.shoe();g.restore();
    g.save();g.translate(kx,ky);
    g.rotate(Math.atan2(dy-ky,dx-kx)-Math.atan2(245,73));
    g.translate(-987,-895);limb.shin();g.restore();
    g.save();g.rotate(Math.atan2(ky,kx)-Math.atan2(249,177));
    g.translate(-810,-646);limb.thigh();g.restore();
    g.restore();
  }
  function walk(size,stride,swap){
    if(!strideArt.naturalWidth)return;
    const rig=walkingRig(swap?swap(strideArt):strideArt);
    const s=size*.96/1224,phase=(stride*Arena.heroes[8].speed/(1000*s))%1;
    g.save();g.scale(s,s);g.translate(-773,-1224);
    leg(rig.far,phase,820);
    leg(rig.near,(phase+.5)%1,786);
    rig.body();
    g.restore();
  }
  // Local samples of the displayed path include retreats and vertical jumps.
  // Skip corrections and keep at most four silhouettes per seat.
  const paths=[[],[]];
  function reset(){for(const path of paths)path.length=0;}
  function trail(p,i,tick,size,jump,swap,k){
    const path=paths[i],last=path[path.length-1];
    if(last&&(tick<last.tick||last.dir!==p.dir||Math.abs(p.x-last.x)>64||Math.abs(p.y-last.y)>80))
      path.length=0;
    while(path.length&&tick-path[0].tick>=16)path.shift();
    const moving=p.pose===1||p.pose===2||p.pose===3;
    if(moving&&(!path.length||tick-last.tick>=4)){
      path.push({tick,x:p.x,y:p.y,dir:p.dir,k,stride:p.stride??p.age});
    }
    for(let j=0;j<path.length;j++){
      const sample=path[j],age=tick-sample.tick;
      if(age<=0||fx.reduced()&&age>8)continue;
      const dx=(sample.x-p.x)*p.dir,dy=(p.y-sample.y)*jump;
      const opacity=.55*(1-age/16)*cl(Math.hypot(dx,dy)/14);
      if(opacity<.02)continue;
      g.save();g.translate(dx,dy);g.globalAlpha*=opacity;
      if(sample.k===1)walk(size,sample.stride,swap);
      else cel(sample.k,size,1,swap);
      g.restore();
    }
  }
  let vapor;
  function mist(tick,size,front){
    if(!vapor){
      vapor=g.createRadialGradient(0,0,0,0,0,1);
      vapor.addColorStop(0,'#e1ffff');
      vapor.addColorStop(.43,'#a2efff80');
      vapor.addColorStop(1,'#88e7ff00');
    }
    g.save();g.scale(size,size);g.fillStyle=vapor;
    const count=fx.reduced()?4:8;
    for(let j=0;j<count;j++){
      const u=(tick/86+j*.618)%1,angle=u*4.7+j*2.4;
      const side=j%2?1:-1;
      const x=side*(.26+.11*Math.sin(angle))*(front?.83:1);
      g.save();g.translate(x,-.02-u*.93);
      g.globalAlpha*=Math.sin(u*Math.PI)*(front?.27:.62);
      g.rotate(side*(.33+.59*Math.sin(angle)));
      const radius=.24+.1*u;
      g.scale(radius*(.52+.12*Math.cos(angle)),radius);
      g.fillRect(-1,-1,2,2);
      g.restore();
    }
    g.restore();
  }
  // Guard, point and sweep direction in the original shen-forms sheet.
  // Use the cel transform itself so lunges, jumps and both facings stay aligned.
  const bladesByCel={
    4:[237,418,305,416,0], 5:[477,374,557,459,0],
    6:[809,526,905,542,1], 7:[1186,439,1250,437,0],
    9:[520,660,597,619,-1], 10:[809,879,906,893,0],
    11:[1166,647,1226,614,-1], 13:[486,1050,596,1060,0],
    14:[907,1133,990,1134,0], 15:[1044,1030,954,1065,-1]
  };
  // Atlas rows: tide thrust/sweep, gold thrust/sweep, two spectral blades.
  // The guard is (0,0) and the steel ends at (100,0) in sword space.
  function swordLight(p,k,size,target,tick,liveAge){
    const blade=bladesByCel[k];
    if(!blade||!edge.naturalWidth)return;
    const [gx,gy,tx,ty,sweep]=blade;
    const [,,,,cx,cy,height]=cells[k],s=size/height;
    const finisher=p.chain===4,gold=p.wine===2;
    // During hit-stop the grip stays on the frozen cel, but the fan keeps opening.
    const age=liveAge-(finisher?7:4);
    const arc=p.chain===3?0:sweep;
    const scale=s*Math.hypot(tx-gx,ty-gy)/100;
    g.save();g.translate((gx-cx)*s,(gy-cy)*s);
    g.rotate(Math.atan2(ty-gy,tx-gx));g.scale(scale,scale*(arc||1));
    // The raised second stroke is still winding up. Keep its edge clean.
    if(k===5){
      streak(50,0,101,0,gold?amber:jade,.52);
      glow(94,0,17,gold?'#ffd77dba':'#80ffffba');
      g.restore();return;
    }
    const start=k===6&&p.chain===2?2:0;
    const t=cl((age-start)/(10-start));
    const col=Math.min(7,Math.floor(t*8)),row=(gold?2:0)+(arc?1:0);
    const reduced=fx.reduced();
    const count=finisher?(reduced?2:4):p.wine===1&&!reduced?2:0;
    g.drawImage(edge,col*256,row*256,256,256,-62,arc?-218:-160,320,320);
    if(count){
      const spread=Math.sin(Math.PI*t);
      const focus=145+54*cl(t*2);
      for(let j=count;j>0;j--){
        g.save();
        g.globalCompositeOperation='lighter';
        g.globalAlpha*=spread*(finisher?.93-.078*j:.52);
        if(arc){
          g.rotate(-j*(finisher?.37:.34)*spread);
          g.drawImage(edge,gold?256:0,1024,256,80,-15,-26,213-j*12,52);
        }else{
          g.translate(focus,0);
          g.rotate((j%2?1:-1)*Math.ceil(j/2)*(finisher?.26:.25)*spread);
          g.drawImage(edge,gold?256:0,1024,256,80,-focus-21,-28,focus+30,56);
        }
        g.restore();
      }
    }
    if(finisher&&!reduced)glow(100,0,46,gold?'#ff9e3780':'#41faff7c');
    // Break the light at the steel point only on contact, including guard.
    const n=tick-target?.hit;
    if(p.connected&&target?.hit>=0&&n>=0&&n<8&&p.bladeHit!==target.hit){
      const guard=target.blocked,color=guard?'#a6ceff':gold?'#ffb432':'#53fff3';
      const strength=guard?.62:finisher?1.28:1;
      g.translate(100,0);
      g.globalAlpha*=1-n/8;
      glow(0,0,68*strength,color+'bd');
      g.globalCompositeOperation='lighter';
      for(let j=0;j<(reduced?4:finisher?26:13);j++){
        const a=j*2.4,d=(12+n*(6+j%6))*strength;
        g.fillStyle=j%3?color:'#ffffff';
        g.beginPath();
        g.ellipse(Math.cos(a)*d,Math.sin(a)*d,.9+(gold?11:6)*strength,1.9,a,0,tau);
        g.fill();
      }
    }
    g.restore();
  }
  function actor(p,tick,size,result,base,swap,i,jump,target,liveAge=p.age){
    const a=p.age,k=frame(p,result),c=p.wine?amber:jade;
    const t=tick-p.shadowTick;
    g.save();
    if(!result&&p.wine){
      trail(p,i,tick,size,jump,swap,k);
      mist(tick,size,false);
    }else paths[i].length=0;
    if(!result&&p.pose===6)surge(a,size);
    if(!result&&p.shadowTick&&t>=0&&t<13){
      g.save();g.scale(-1,1);
      for(let i=1;i<=3;i++){
        g.translate(-45,0);cel(14,size,(1-t/13)*.22);
      }
      g.restore();
    }
    if(!result&&[Ghost,Moon].includes(p.pose)&&a>=4&&a<18){
      for(let j=1;j<=(fx.reduced()?1:3);j++){
        g.save();g.translate(-34*j,0);cel(k,size,(4-j)*.105);g.restore();
      }
      streak(35,-size*.46,285,.01,p.pose===Moon?amber:c,1-Math.abs(a-9)/11);
    }
    if(k===-1){
      const s=size*.973/1342;
      idle(swap?swap(base):base,size,tick);
      const glint=(tick%148)/42;
      if(!p.wine&&glint<1&&!fx.reduced()){
        const x=(284+300*glint)*s,y=(-572+426*glint)*s;
        streak(x,y,22,-.58,jade,Math.sin(glint*Math.PI));
        glow(x,y,9,'#ebffff77');
      }
    }else if(k===1){
      walk(size,p.stride??a,swap);
    }else{
      if(p.pose===Split&&a>=35)g.scale(-1,1);
      if(p.pose===7)g.rotate(-.12*Math.sin(a*.39));
      if(p.pose===Drink&&k===16)g.rotate(-.047*Math.sin((a-5)*Math.PI/25));
      if(p.pose===Lean&&k===13)g.translate(0,4*Math.sin((a-3)*.17));
      if(p.pose===Split&&a<35)g.translate(-20*Math.sin(a*.18),-9*Math.sin(a*.36)**2);
      if(p.pose===Ghost&&p.y&&a>=4)g.rotate(.31);
      if(p.pose===4&&a>=4&&a<14)g.translate(10*Math.sin((a-4)*.31),0);
      // The backhand cel points left. After crossing, face the strike target.
      if(p.pose===4&&k===15)g.scale(-1,1);
      cel(k,size,1,swap);
      if(!result&&p.pose===4)swordLight(p,k,size,target,tick,liveAge);
    }
    g.restore();
    if(result)return;
    if(p.wine)mist(tick,size,true);
    if(p.pose===13&&a>=4&&a<22){
      const u=cl((a-4)/8);
      g.save();g.globalAlpha*=cl((22-a)/8);
      glow(40,-80,86,'#6fffea68');spray(30,-95,tick,100,jade,19);
      stamp(1,20,-91,115+80*u,103+72*u,-1.4+u*1.65,.68);
      g.restore();
    }
    if(p.pose===Drink){
      const op=cl(a/9)*cl((35-a)/5);
      g.save();g.globalAlpha*=op;glow(23,-size*.89,30,'#ffba42b5');
      spray(16,-size*.86,tick,42,amber,15);
      stamp(2,-10,-21,173,48,-.15,.42);
      if(a>=25)stamp(3,0,-62,75,75,0,.44);
      g.restore();
    }
    if(p.pose===Lean&&a<21)stamp(2,-36,-27,150,48,.16,.64);
    if(p.pose===CrossCut||p.pose===DrawBack){
      const n=a-3;
      if(n<0||n>13)return;
      const up=p.pose===DrawBack||p.route===2&&p.chain!==3;
      const angle=up?-.95:p.chain===2?.65:p.chain===3?.18:-.06;
      const y=up?-99:p.chain===3?-42:-74;
      g.save();g.globalAlpha*=cl((13-n)/8);
      stamp(2,75,y,165,up?190:105,angle-.46+n*.052,.92);
      stamp(2,66,y,145,up?230:124,angle-.24+n*.065,.38);
      streak(104,y,201,angle,amber,.89);
      spray(121,y,n,82,amber,22);g.restore();
    }
  }
  // A silver ridge, shaded bevels, jade guard and a short silk knot.
  // Local +x is always the direction of flight.
  function jian(ghost){
    function facet(c,...pts){
      g.fillStyle=c;g.beginPath();g.moveTo(pts[0],pts[1]);
      for(let j=2;j<pts.length;j+=2)g.lineTo(pts[j],pts[j+1]);
      g.closePath();g.fill();
    }
    facet('#05528f',-20,-5,26,-3,41,0,26,4,-20,5);
    facet('#8cffff',-20,-4,27,-2,41,0,-20,1);
    facet('#18b8e0',-20,0,41,0,25,3,-20,4);
    facet('#ffffff',-20,-1.6,41,0,-20,1);
    facet('#104c80',-38,-2,-17,-3,-17,3,-38,2);
    facet('#e7ffff',-36,-1,-19,-1,-19,1,-36,1);
    facet('#155480',-23,0,-17,-11,-13,-12,-16,0,-13,12,-17,11);
    facet(ghost?'#8cffff':'#ffe799',-22,0,-15,-10,-18,0,-15,10);
    if(ghost)return;
    facet('#fdfacf',-41,0,-36,-4,-32,0,-36,4);
    facet('#e5ffff',-23,0,-18,-4,-13,0,-18,4);
    facet('#00a6ce',-21,0,-18,-3,-15,0,-18,3);
  }
  function droplets(t,count,length){
    if(fx.reduced())return;
    for(let i=0;i<count;i++){
      const u=(t*.043+i*.618)%1,y=(i%2?1:-1)*(6+u*(9+i%6*4));
      g.fillStyle=i%3?'#edffffde':'#47d9ffe0';
      g.beginPath();g.ellipse(-19-length*u,y+12*u*u,1.4+i%4,1.1+i%3*.4,-y*.009,0,tau);g.fill();
    }
  }
  function wake(b,tick){
    const length=Math.min(165,Math.hypot(b.vx,b.vy)*b.age/16);
    if(length<4)return;
    const gradient=g.createLinearGradient(-length-20,0,7,0);
    gradient.addColorStop(0,'#1079cc00');gradient.addColorStop(.55,'#119ee89c');
    gradient.addColorStop(1,'#93ffffec');
    g.fillStyle=gradient;
    g.beginPath();g.moveTo(10,0);
    g.bezierCurveTo(-35,-25,-length*.78,5,-length-20,-19);
    g.quadraticCurveTo(-length*.8,12,-length-20,16);
    g.bezierCurveTo(-length*.6,6,-27,29,10,0);g.fill();
    for(const side of [-1,1]){
      const wave=side*11*Math.sin(tick*.32+b.slot);
      g.beginPath();g.moveTo(14,0);
      g.bezierCurveTo(-14,side*27+wave,-length*.74,-side*17,-length-17,side*21+wave);
      g.bezierCurveTo(-length*.65,-side*8,-18,side*35+wave,14,0);
      g.fillStyle=side>0?'#87ffffd9':'#ebffffeb';g.fill();
    }
    if(fx.reduced())return;
    for(let i=1;i<=2;i++){
      g.save();g.translate(-length*i*.32,Math.sin(tick*.25+i)*5);
      g.globalAlpha*=(3-i)*.22;jian(true);g.restore();
    }
    // A breaking crest travels with the sword, tapering into clear foam.
    g.save();g.globalAlpha*=.64;
    stamp(1,-length*.46-23,0,length*.98,46+7*Math.sin(tick*.25),Math.PI,.82);
    g.restore();
    droplets(tick+b.slot,21,length);
  }
  function waterBlades(p,o,tick,floor,size,jump){
    for(const b of p.blades){
      const flying=b.age>=0,appear=cl((b.age+12+b.slot*9)/6);
      const upright=-Math.PI/2+(1.5-b.slot)*p.dir*.21;
      const aim=Math.atan2((b.y-o.y-76)*jump,o.x-b.x);
      const turn=cl((b.age+5)/5);
      const delta=Math.atan2(Math.sin(aim-upright),Math.cos(aim-upright));
      const angle=flying?Math.atan2(-b.vy*jump,b.vx):upright+delta*turn*turn;
      // Keep the suspended swords clear of the HUD even on a jump cast.
      const y=Math.min(floor-52,Math.min(190,b.y)*size/150+Math.max(0,b.y-190)*jump);
      g.save();g.translate(b.x,-y+(flying?0:10*(1-appear)+2*Math.sin(tick*.14+b.slot)));
      g.rotate(angle);g.globalAlpha*=appear;
      const scale=(flying?1:.78+.08*Math.cos(b.age*.17))*Math.min(1.1,size/148);
      g.scale(scale,scale);
      if(flying)wake(b,tick);
      else{
        g.fillStyle='#89ffff64';g.beginPath();g.ellipse(-13,0,4,17+2*Math.sin(tick*.19),0,0,tau);g.fill();
        if(!fx.reduced())droplets(tick+b.slot,5,20);
      }
      g.save();g.scale(1.7,.76);glow(0,0,37,'#14dcffcc');g.restore();
      jian(false);glow(29,0,8,'#eeffffea');g.restore();
    }
  }
  function surge(age,size){
    if(age<3||age>18)return;
    const t=cl((age-3)/10),alpha=cl((19-age)/9);
    g.save();g.scale(size/150,size/150);g.globalAlpha*=alpha;
    const x=52+Math.sin(t*Math.PI)*49,y=-43-134*t;
    glow(x,y,50,'#3cfcffad');
    stamp(1,53,-84,138+50*t,143+51*t,.55-2.7*t,.82);
    if(!fx.reduced())stamp(1,52,-93,145,204,.17-2.5*t,.51);
    g.translate(x,y);g.rotate(-.62-t*1.6);droplets(age,18,78);g.restore();
  }
  function scene(p,o,tick,floor,size,front,jump){
    const a=p.age;
    g.save();g.translate(0,floor);
    if(front&&p.blades?.length)waterBlades(p,o,tick,floor,size,jump);
    if(!front&&p.waveLeft){
      g.save();g.translate(p.waveX,0);g.scale(p.waveDir,1);
      const t=28-p.waveLeft;
      glow(-23,-76,127,'#54ffe27f');
      for(let i=2;i>=0;i--)stamp(1,-58-i*24,-78,180-i*16,188+i*23,-.22+i*.13,i?.29:.97);
      streak(-91,-55,237,-.08,jade,.87);spray(-42,-84,t,120,jade,35);g.restore();
    }
    if(!front&&(p.recut||p.pose===CrossCut)){
      g.save();g.translate(p.originX,0);g.scale(p.originX<o.x?1:-1,1);
      cel(p.recut?20:9,size,p.recut?.28:.56);g.restore();
      if(!p.recut)streak(o.x,-80,245,.54,amber,1-a/15);
    }
    // A separate cel follows the throw across the cut and meets the raised hand.
    if(front&&arts.naturalWidth&&(p.pose===Moon||p.pose===Split&&a<57)){
      const split=p.pose===Split;
      const u=split?cl((a+5)/62):cl(a/5)*.08;
      const direction=split?-p.dir:p.dir;
      const x=split?p.originX+(p.x-p.originX)*u+direction*37:p.originX+direction*46;
      const y=-size*(1-.13*u)-Math.sin(Math.PI*u)*floor*.35;
      g.save();g.translate(x,y);g.rotate(u*tau*2);
      g.drawImage(arts,701,0,88,48,-19,-10,38,20);g.restore();
      spray(x,y,a,18,amber,8);
    }
    if(p.pose===Split){
      const x=Math.max(159,Math.min(841,o.x)),y=-floor*.52;
      const cut=cl((a-47)/7),op=cl((62-a)/10),d=Math.min(306,floor*.94)*(.78+.22*cl(a/10));
      g.globalAlpha*=op;
      if(!front){
        glow(x,y,d*.74,'#ff9c2860');
        for(const side of [-1,1]){
          g.save();g.translate(x+side*cut*20,y+side*cut*19);g.rotate(-.48);
          g.beginPath();g.moveTo(-d,0);g.lineTo(d,0);g.lineTo(d,d*side);g.lineTo(-d,d*side);g.closePath();g.clip();
          stamp(0,0,0,d,d,.48,.95);g.restore();
        }
        spray(x,y,a,d*.7,amber,55);
        if(!fx.reduced())stamp(2,x,-9,d*1.27,47,.015,.64);
        for(let j=0;j<3;j++){
          const l=(a-5-j*9)/14;
          if(l<0||l>=1)continue;
          const dir=j===1?-1:1;
          g.save();g.translate(o.x+dir*(l-.5)*338,-Math.sin(l*Math.PI)*(j===1?89:30));
          g.scale(dir,1);cel([20,11,24][j],size,.73*Math.sin(l*Math.PI));g.restore();
        }
      }else{
        for(let j=0;j<3;j++){
          const n=a-9-j*9;
          if(n>=0&&n<14)streak(o.x,-88,360,[.44,-.94,.08][j],amber,cl((14-n)/8));
        }
        if(a>=46){
          streak(x,y,705,-.48,amber,cl((61-a)/9));
          streak(x,y+9,510,-.48,'#ff7029',.55);
          stamp(3,o.x,-80,200,168,.06,cl((59-a)/10));
          spray(o.x,-80,a-46,190,amber,52);
        }
      }
    }
    g.restore();
  }
  function impact(p,a,x,y,size,tick){
    const n=tick-p.hit;
    if(p.hit<0||n<0||n>12)return;
    // Normal contacts are rendered in sword space, never at a fixed torso height.
    if(a.bladeHit!==p.hit&&(p.blow||p.blocked&&a.pose===4&&a.connected))return;
    const big=Math.abs(p.blow)===4||p.damage>=26;
    g.save();g.translate(x,y-size*.49);g.globalAlpha*=cl((12-n)/8);
    if(a.bladeHit===p.hit){
      const empowered=p.impact===Arena.Impact.critical;
      const r=(empowered?110:64)+n*2;
      glow(0,0,r,'#66faffb8');
      stamp(1,0,0,r*1.5,r*1.25,n*.18,.86);
      for(let i=0;i<(fx.reduced()?5:empowered?27:13);i++){
        const angle=i*2.399,d=(n+1)*(.04+.01*(i%6))*r;
        g.fillStyle=i%2?'#e9ffff':'#44dcff';
        g.beginPath();g.ellipse(Math.cos(angle)*d,Math.sin(angle)*d+n*n*.19,4+i%6,2,angle,0,tau);g.fill();
      }
      if(empowered)streak(0,0,223,-.72,jade,1);
      g.restore();return;
    }
    stamp(3,0,0,big?159:89,big?132:75,n*.028,p.blocked?.42:.83);
    streak(0,0,big?174:96,-.68,p.blocked?jade:amber,.88);
    spray(0,0,n,big?100:58,a.wine?amber:jade,big?19:8);g.restore();
  }
  function label(p){
    if(p.pose===4&&p.chain===4)return ['','清风问路','燕起长空','醉里回身'][p.route];
    return ({6:'沧浪四剑',[Drink]:'举杯邀月',[Lean]:'醉卧流云',[DrawBack]:'流云反撩',[Ghost]:'醉影留痕',
      [CrossCut]:'回身斩',[Moon]:'醉斩明月',[Split]:'醉斩明月'})[p.pose];
  }
  return {actor,impact,scene,loaded,label,forms,arts,strideArt,reset};
}
