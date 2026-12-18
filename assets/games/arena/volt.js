'use strict';
// The two pose atlases share a foot anchor. Effects use arena coordinates,
// so a rewind needs no particle history and the second seat can mirror them.
function arenaVolt(g,fx,glow){
  const {COUNTER,STAKE,JUDGMENT,Overload}=Arena.volt;
  const poses=new Image(),steps=new Image(),art=new Image();
  for(const sheet of [poses,steps,art])sheet.decoding='async';
  poses.src='volt-poses.webp';steps.src='volt-steps.webp';art.src='thunder.webp';
  // Warm the local textures off the frame loop. A missing optional sheet
  // falls back to the original atlas and procedural effects.
  for(const sheet of [poses,steps,art])sheet.decode?.().catch(()=>{});
  // x, y, width, height, stance centre, floor, forward gauntlet centre
  const cells=[
    [61,0,203,314,158,308,210,88],[331,34,280,276,473,302,568,140],
    [704,0,168,316,784,307,832,106],[1001,0,195,269,1090,254,1155,76],
    [21,320,278,301,137,612,268,398],[335,320,272,298,441,610,568,375],
    [630,374,276,242,765,605,862,468],[910,374,344,237,1036,601,1221,459],
    [20,625,272,312,153,931,187,655],[335,657,282,272,466,919,540,728],
    [633,694,273,241,744,923,874,778],[945,647,293,288,1070,927,1201,718],
    [26,1022,286,223,164,1237,207,1211],[346,938,267,311,475,1238,553,1054],
    [640,968,297,275,805,1234,787,1012],[953,1038,275,210,1089,1235,1186,1212],
    [42,29,318,382,198,405,282,156],[446,34,345,378,621,403,740,134],
    [850,20,399,334,997,340,1050,117],[8,516,409,299,178,801,375,623],
    [441,414,351,406,607,805,697,454],[834,529,417,287,989,803,1010,621],
    [39,840,356,407,215,1230,91,922],[446,856,361,390,614,1228,579,1055],
    [910,883,301,363,1026,1233,1019,1032]
  ];
  const slices=[[0,72,626,478],[688,0,507,620],[0,635,632,619],[634,637,620,617]];
  function stamp(k,x,y,w,h,opacity=1,angle=0){
    if(!art.complete||!art.naturalWidth||opacity<=0)return;
    g.save();g.translate(x,y);g.rotate(angle);g.globalAlpha*=Math.min(1,opacity);
    g.drawImage(art,...slices[k],-w/2,-h/2,w,h);g.restore();
  }
  function stroke(color,width){
    g.strokeStyle=color;g.lineWidth=width;g.stroke();
  }
  // Hold the branching pattern for two ticks. A wide corona, violet channel
  // and narrow hot centre share one path. No blur filter or screen readback.
  function arc(x,y,X,Y,seed,width=1,spread=12){
    const lean=fx.reduced(),n=lean?6:11;
    const a=X-x,b=Y-y,len=Math.hypot(a,b)||1;
    let dx=0,dy=0;
    g.beginPath();g.moveTo(x,y);
    for(let i=1;i<n;i++){
      const f=i/n,j=spread*(Math.sin(39*i+seed*4)+Math.cos(i*11.7-seed))*.62;
      dx=x+a*f-j*b/len;dy=y+b*f+j*a/len;
      g.lineTo(dx,dy);
      if(!lean&&i===4){
        g.lineTo(dx+a*.08+j,dy+b*.09+j);
        g.lineTo(dx+a*.19+j*1.9,dy+b*.14+j*1.4);
        g.moveTo(dx,dy);
      }
    }
    g.lineTo(X,Y);
    if(!lean)stroke('#8526ff55',10*width);
    stroke('#ce56ff',3.7*width);stroke('#fff3ff',1.45*width);
  }
  function ring(x,y,w,h,opacity,angle=0,color='#ffdf8b'){
    g.save();g.globalAlpha*=opacity;g.beginPath();
    g.ellipse(x,y,w,h,angle,0,2*Math.PI);
    stroke('#b04fff70',6);stroke(color,1.6);g.restore();
  }
  function sparks(x,y,age,span,angle){
    const u=Math.min(1,age/16);
    g.save();g.translate(x,y);g.globalAlpha*=1-u;
    for(let i=0;i<(fx.reduced()?6:17);i++){
      const a=angle+Math.sin(i*17)*span,r=(20+i%5*8)*(1+2.6*u);
      g.save();g.rotate(a);g.translate(r,0);g.beginPath();
      g.moveTo(0,-2);g.lineTo(12+(i%3)*10,0);g.lineTo(-5,2);g.closePath();
      g.fillStyle=i%3?'#fff7a9':'#ff9912';g.fill();g.restore();
    }
    g.restore();
  }
  function fracture(x,r,alpha,age){
    if(fx.reduced())return;
    g.save();g.translate(x,0);g.globalAlpha*=alpha;
    // Flatten the fissures into the floor plane, but keep the chips airborne.
    g.save();g.scale(1,.19);g.beginPath();
    for(let i=0;i<9;i++){
      const angle=i*2.4,dx=Math.cos(angle)*r,dy=Math.sin(angle)*r;
      g.moveTo(0,0);g.lineTo(.29*dx,.38*dy);
      g.lineTo(.58*dx+.1*dy,.45*dy-.1*dx);g.lineTo(dx,dy);
    }
    stroke('#130d2f',6);stroke('#edafff',2);g.restore();
    if(age<15){
      const u=age/15;
      for(let i=0;i<12;i++){
        const k=3+i%4;
        g.save();g.translate(Math.sin(i*31)*r*(.1+.86*u),-u*(1-u)*(87+i%5*54));
        g.rotate(u*8+i*23);g.beginPath();g.moveTo(-k,-2);g.lineTo(2,-k);g.lineTo(k,k);g.lineTo(-k,1);g.closePath();
        g.fillStyle='#362043';g.fill();stroke('#dca2ff',1);g.restore();
      }
    }
    g.restore();
  }
  function frame(p,result){
    const a=p.age;
    if(result)return result===1?13:15;
    switch(p.pose){
      case 0:return 0;
      case 1:return Math.floor((p.stride??a)/5)%2?17:1;
      case 2:case COUNTER:return 2;
      case 3:return 3;
      case 4:{
        const fourth=p.chain===4;
        if(a<(fourth?6:3))return fourth?p.route===2?6:22:p.chain===3?6:16;
        if(a>(fourth?18:10))return 16;
        if(!fourth)return [16,4,5,19][p.chain];
        return p.route===1?7:p.route===2?(a<9?20:8):9;
      }
      case 5:return a<2||a>15?3:18;
      case 6:return a<4?6:p.connected?(p.repeat>1?7:p.amped&&a<17?5:16):a<19?10:16;
      case 7:return p.blow===3?24:14;
      case 9:return a<4?6:a<8?20:a<17?8:16;
      case 10:return a<5||a>14?6:21;
      case 11:return a<8?23:a<18?11:16;
      case 13:return a<3?6:13;
      case STAKE:return a<7?22:a<18?12:6;
      case JUDGMENT:return a<13?13:a<23?22:12;
      case 8:case 16:case 24:return 15;
      case 23:return 24;
      default:return 14;
    }
  }
  function actor(p,tick,size,mirror,tint,result){
    let k=frame(p,result);
    if(k>=16&&(!steps.complete||!steps.naturalWidth))k=[0,1,3,7,8,6,0,6,14][k-16];
    const sheet=k>=16?steps:poses;
    if(!sheet.complete||!sheet.naturalWidth)return false;
    const [sx,sy,w,h,cx,base,fxX,fxY]=cells[k];
    const scale=size/(k>=16?385:302);
    const a=p.age,seed=tick>>1,over=p.buff===Overload,full=p.cells===3;
    const dash=p.pose===6&&a>=4&&a<19;
    const fourth=p.pose===4&&p.chain===4&&a>=6&&a<=18;
    const lunge=p.pose===4&&a>=3&&a<=16&&p.route!==3?Math.sin(Math.min(1,(a-2)/5)*Math.PI/2)*(fourth?24:14):0;
    const breath=p.pose===0?Math.sin(tick*.097)*1.7:p.pose===1?-4*Math.abs(Math.sin(a*.32)):0;
    const x=(fxX-cx)*scale+lunge,y=(fxY-base)*scale+breath;
    const sprite=mirror?tint(sheet):sheet;
    const draw=(offset,dy)=>g.drawImage(sprite,sx,sy,w,h,(sx-cx)*scale+lunge+offset,(sy-base)*scale+breath+dy,w*scale,h*scale);
    g.save();
    if(!result){
      if(dash||fourth&&p.route===3){
        const sign=dash?-1:1,tail=Math.min(1,(19-a)/6);
        g.save();
        for(let j=fx.reduced()?1:3;j>0;j--){
          g.globalAlpha=.52*tail/j;draw(sign*j*38,0);
        }
        g.globalCompositeOperation='lighter';g.globalAlpha=.7*tail;
        arc(0,-size*.32,sign*162,-size*.3,seed,1,14);
        arc(0,-size*.63,sign*129,-size*.64,seed+7,.7,9);g.restore();
      }
      if(over||p.pose===13){
        glow(0,-size*.51,size*.92,'#9426ff88');
        ring(0,0,86+6*Math.sin(tick*.19),14,.78);
        for(const s of [-1,1])arc(s*48,0,s*35,-size*.88,seed+s,.85,19);
      }
    }
    draw(0,0);
    if(result){g.restore();return true;}
    g.globalCompositeOperation='lighter';
    if(full||p.pose===11||p.pose===COUNTER||fourth||p.pose===4&&p.chain===3){
      glow(x,y,full?39:26,'#b844ffad');
      arc(x-22,y+9,x+13,y-12,seed,.7,7);
      if(full)arc(x-20,y-12,x+19,y+11,seed+6,.65,9);
    }
    if(fourth&&p.route===3){
      arc(-24,-4,134,-4,seed,.8,3);
      sparks(19,-3,a-6,.52,-.35);
    }
    if(p.pose===4&&p.chain===2&&a>=3&&a<9)
      stamp(3,x-27,y+12,79,54,(9-a)/10,-.38);
    if(fourth){
      const u=(a-6)/13;
      if(p.route===1){
        ring(x,y,16+u*20,42+u*43,1-u,.14);
        arc(x-88,y+3,x+32,y,seed,1.25,9);
      }else if(p.route===2){
        stamp(3,19,-size*.56,198,211,Math.min(1,2-2*u),.42-u*.72);
        arc(-43,-4,55,-size*(.81+u*.38),seed,1.3,20);
      }
    }
    if(over&&p.pose===4&&p.connected&&p.route!==3&&!p.shots.some(s=>s.kind===4)){
      const delay=a-(p.chain===4?6:3);
      if(delay>=0&&delay<8)stamp(0,x+delay*7,y,107,76,(8-delay)*.1);
    }
    if(p.pose===COUNTER&&!p.barrier){
      const bright=p.parry>0;
      ring(50,-size*.49,23,79,.93,.08,'#f3ddff');
      stamp(3,37,-size*.49,101,167,bright?1:.66);
      arc(42,-9,50,-size*.93,seed,bright?1.8:.8,11);
      if(bright)stamp(2,73,-size*.57,130,127,p.parry/12);
    }
    if(p.pose===11&&a<8){
      const r=18+a*4;glow(x,y,r,'#8735ffc4');stamp(2,x,y,r*2,r*2,.78,a*.37);
    }
    if(p.repeat===1||p.pose===6&&p.amped&&a>11&&a<16&&p.connected)
      stamp(0,79,-size*.6,115,79,.87);
    g.restore();return true;
  }
  // The seal is in stage space. Only its foreground glints cross a fighter.
  function seal(p,tick,front){
    const age=90-p.barrier,flash=p.parry/12,lean=fx.reduced();
    const rise=Math.min(1,(age+2)/8),fade=Math.min(1,p.barrier/8);
    const seed=tick>>1,turn=age*.028;
    g.save();g.translate(p.barrierX,-94+3*Math.cos(age*.13));
    g.globalAlpha*=fade;
    if(front){
      if(flash){
        stamp(2,0,14,124,128,flash);
        if(!lean)sparks(0,12,12-p.parry,3.14,turn);
      }
      g.restore();return;
    }
    glow(0,0,105+flash*39,'#882cff98');
    if(!lean){
      g.save();g.translate(0,93);g.scale(1,.17);
      glow(0,0,94,'#bf61ffcf');g.restore();
    }
    const scale=(.4+.6*rise)*(.8+.2*fade)*(1+.07*flash);
    g.scale(.59*scale,scale);
    g.beginPath();g.arc(0,0,88,0,Math.PI*2);g.fillStyle='#1c094b9c';g.fill();
    ring(0,0,88,88,.94,0,'#fce9ff');
    ring(0,0,70,70,.88,0,'#ffcf87');
    ring(0,0,41,41,.76,0,'#d29bff');
    g.save();g.rotate(turn);
    for(let i=0;i<8;i++){
      g.rotate(Math.PI/4);
      g.beginPath();g.moveTo(-7,-77);g.lineTo(0,-93);g.lineTo(7,-77);g.lineTo(0,-72);g.closePath();
      g.fillStyle=i%2?'#edafff':'#ffdc84';g.fill();
      if(!lean){
        g.beginPath();g.arc(0,0,80,.15,.62);stroke('#fff0c7',1.8);
        g.beginPath();g.moveTo(0,-67);g.lineTo(23,-23);g.lineTo(67,0);stroke('#c387ff',2.2);
      }
    }
    g.restore();
    if(!lean){
      g.save();g.rotate(-turn*1.7);
      for(let i=0;i<4;i++){
        g.rotate(Math.PI/2);
        arc(-67,-67,67,-67,seed+i,.75,10);
        arc(0,-69,0,-34,seed+7*i,.75,7);
      }
      g.restore();
    }
    // Central lightning sigil stays upright as the rings counter-rotate.
    g.beginPath();g.moveTo(5,-34);g.lineTo(-22,6);g.lineTo(-3,5);
    g.lineTo(-11,34);g.lineTo(23,-9);g.lineTo(6,-8);g.lineTo(17,-34);g.closePath();
    stroke('#ac47ff',9);g.fillStyle='#fff4bb';g.fill();stroke('#fff',1.6);
    if(age<10)ring(0,0,88+age*4,88+age*4,1-age/10);
    g.restore();
  }
  function field(p,tick,floor,front){
    const seed=tick>>1;
    g.save();g.translate(0,floor);
    if(p.barrier)seal(p,tick,front);
    if(!front){
      if(p.rod||p.detonate){
        const x=p.rodX,r=p.detonate?154:120;
        fracture(x,r,p.rod?Math.min(1,p.rod/10):p.detonate/15,p.rod?240-p.rod:15-p.detonate);
        ring(x,0,r,17,.9);ring(x,0,r-8,13,.54,0,'#bf77ff');
        g.save();g.translate(x,0);g.scale(1,.19);glow(0,0,r*1.2,'#aa4bffb0');g.restore();
        if(p.rod){
          const h=120*Math.min(1,(241-p.rod)/6,p.rod/10);
          stamp(1,x,-h*.49,96,h,.97);
          if(p.rod>228){
            const u=(240-p.rod)/12;
            ring(x,-8,30+u*108,12+u*18,1-u);
            for(const side of [-1,1])arc(x,-h*.7,x+side*r*u,-9,seed+side,1.5-u,15);
          }
          arc(x,-h,x+r*Math.sin(seed*.62),0,seed,.7,12);
        }else{
          stamp(2,x,-43,318,226,p.detonate/15);
          sparks(x,-14,15-p.detonate,1.47,-1.57);
        }
      }
      if(p.pose===13){
        const a=p.age;
        if(!fx.reduced()){
          stamp(3,p.x,-77,278,256,.51,Math.PI+a*.08);
          for(const side of [-1,1]){
            arc(p.x+side*119,-floor*.66,p.x+side*200,-84,seed+side,.96,24);
            arc(p.x+side*47,-42,p.x+side*150,-2,seed-side,1.15,15);
          }
        }
        glow(p.x,-85,192,'#932affb0');
        for(const s of [-1,1])arc(p.x+s*132,-floor-20,p.x+s*47,-42,seed+s*3,1.9,33);
        ring(p.x,0,51+a*7,9+a,1-a/18);
        sparks(p.x,-84,a,2.6,-1.57);
      }
      if(p.bolt){
        const n=p.bolt,x=p.aim;
        ring(x,0,85,17,.98,0,'#ffbf5c');
        if(n>13){
          ring(x,0,4+(n-13)*3.35,1+(n-13)*.65,.96,0,'#ff765d');
          arc(x,-floor,x,-floor+(37-n)*6,seed,1,19);
          glow(x,-3,68,'#ff474786');
        }else{
          g.globalAlpha=Math.min(1,n/6);
          const beam=g.createLinearGradient(x-99,0,x+99,0);
          for(const [u,color] of [[0,'#6e15ff00'],[.35,'#9e25ffaf'],[.5,'#ffedffec'],[.65,'#ab36ffbd'],[1,'#731bff00']])beam.addColorStop(u,color);
          g.fillStyle=beam;g.fillRect(x-99,-floor,198,floor);
          for(let i=-2;i<=2;i++)arc(x+i*49,-floor-12,x+i*19,-4,seed+i,i?1.9:5,28);
          if(!fx.reduced()){
            // Fork off the central channel, then split again near the ground.
            for(const side of [-1,1]){
              const k=side*seed;
              arc(x+side*31,-floor*.83,x+side*142,-floor*.42,k,1.3,24);
              arc(x+side*142,-floor*.42,x+side*112,-14,k+3,.93,16);
              arc(x+side*142,-floor*.42,x+side*207,-62,k-3,.63,13);
              arc(x,-7,x+side*(186-n*6),-4,k,.86,12);
            }
          }
          stamp(2,x,-47,297,251,1);
          ring(x,-4,97+(13-n)*6,24,.86);
          fracture(x,182,1,13-n);
        }
      }
    }else{
      if(p.bolt&&p.bolt<=13)sparks(p.aim,-31,13-p.bolt,1.75,-1.57);
      for(const s of p.shots){
        const w=[0,131,188,129,83,99][s.kind];
        g.save();g.translate(s.x-w*.22*s.dir,-75);g.scale(s.dir,1);
        g.globalCompositeOperation='lighter';
        arc(-w*1.4,7,0,-4,seed,1.23,14);
        if(!fx.reduced())ring(-w*.55,0,11,w*.32,.72,.12,'#f4bdff');
        g.globalCompositeOperation='source-over';stamp(0,0,0,w,w*.76);g.restore();
      }
    }
    g.restore();
  }
  function impact(p,attacker,x,y,size,tick){
    const age=tick-p.hit;
    if(p.hit<0||age<0||age>15)return;
    const heavy=p.blow===4||p.impact===Arena.Impact.critical||p.impact===Arena.Impact.ultimate;
    const u=age/16,s=attacker.x>x?-1:1;
    const high=p.blow===1||p.blow===2;
    const reach=heavy?137:p.blow?49:75;
    g.save();g.translate(x-22*s,y-size*(high ? .74 : .51));g.scale(s,1);
    g.globalAlpha=1-u;
    stamp(2,0,0,reach*(1+u),reach*(1+u),1,u*.39);
    if(heavy&&attacker.route===1&&p.blow===4){
      for(let i=-1;i<=1;i++)arc(17,0,180+u*56,i*58,(tick>>1)+i,1.6,14);
      ring(90,0,21+u*34,72+u*28,.92,.16);
      ring(49,0,12+u*23,46+u*44,.82,.16);
    }
    const rising=p.blow===4&&attacker.route===2;
    if(!fx.reduced()||heavy)sparks(0,0,age,heavy?1.19:.9,rising?-1.48:high?-.7:0);
    g.restore();
  }
  return {actor,field,impact,poses,steps};
}
