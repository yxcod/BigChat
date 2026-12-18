'use strict';
// All thread curves, reflections and echoes are sampled locally from the
// displayed frame. No effect timers survive a rollback or a round change.
function arenaQian(g,fx,glow){
  const forms=new Image(),steps=new Image(),art=new Image();
  forms.src='qian-forms.webp';steps.src='qian-steps.webp';art.src='qian-fx.webp';
  const loaded=Promise.all([forms,steps,art].map(s=>s.decode()));
  const {Exchange,SilkNet,Theatre,Ensnared}=Arena.qian;
  const {sin,cos,PI,abs,min,max}=Math,cl=t=>min(1,max(0,t)),ease=t=>cl(t)**2*(3-2*cl(t));
  // Crop, pivot at feet, and pins on the two hands or wooden joints.
  const cells=[
    [12,0,248,311,157,308,232,76,220,132],
    [327,0,257,310,483,305,550,147,405,157],
    [645,2,287,307,795,306,911,97,737,119],
    [956,0,282,283,1090,272,1198,75,1021,94],
    [7,315,287,307,157,618,269,375,261,408],
    [323,315,271,307,469,618,556,326,390,337],
    [646,317,280,304,790,616,833,377,815,387],
    [965,323,256,294,1110,612,1191,428,1042,457],
    [5,625,309,308,160,928,110,732,53,814],
    [319,625,311,308,462,928,426,707,389,767],
    [638,627,304,306,787,928,748,710,716,776],
    [954,622,289,311,1104,928,1076,718,1169,675],
    [5,962,302,272,148,1226,106,1081,138,1187],
    [318,944,312,290,456,1226,433,1032,522,1050],
    [628,964,326,275,763,1226,715,1037,687,1079],
    [962,950,286,276,1084,1216,1089,1044,1030,1077]
  ];
  const tiles=[[3,2,407,377],[424,1,405,381],[842,1,410,363],
    [1,389,411,359],[422,461,411,201],[842,387,408,362],
    [1,765,404,483],[416,758,383,492],[819,777,432,449]];
  function stamp(i,x,y,w,h,r=0,opacity=1,light=false){
    if(opacity<=0||!art.naturalWidth)return;
    g.save();g.translate(x,y);g.rotate(r);
    g.globalAlpha*=cl(opacity);
    if(light)g.globalCompositeOperation='lighter';
    g.drawImage(art,...tiles[i],-w/2,-h/2,w,h);
    g.restore();
  }
  function body(sheet,k,s){
    const [x,y,w,h,c,b]=cells[k];
    g.drawImage(sheet,x,y,w,h,(x-c)*s,(y-b)*s,w*s,h*s);
  }
  function stance(p){
    switch(p.pose){
      case 1:return 1;
      case 2:case 16:return 6;
      case 3:case 5:return 3;
      case 4:
        if(p.age>14)return 0;
        if(p.chain===1)return p.age<3?6:4;
        if(p.chain===2)return p.age<3?6:2;
        if(p.chain===3)return p.age<3?4:5;
        if(p.route===3)return p.age<6?5:2;
        return p.route===2||!p.route&&p.age<7?5:4;
      case 6:case 12:case 11:return p.age<7?6:4;
      case 13:case Theatre:return p.age>104?4:5;
      case Exchange:return 6;
      case 0:return 0;
      default:return 7;
    }
  }
  function actor(p,tick,size,result,swap){
    const k=result?result>0?5:7:stance(p);
    const s=size/316;
    g.save();
    if(k===1){
      const f=Math.floor((p.stride??p.age)/4)%8,j=f%4;
      const x=[0,420,789,1170][j],w=[418,366,377,366][j];
      const y=f>=4?512:0,b=f>=4?997:492,c=[220,596,971,1346][j];
      const scale=size/505;
      g.drawImage(swap?swap(steps):steps,x,y,w,501,(x-c)*scale,(y-b)*scale,w*scale,501*scale);
    }else{
      if(k===0)g.scale(1,1+.006*sin(tick*.093));
      if(k===7){
        if(result<0||p.pose===8||p.pose===24)g.rotate(-1.22);
        else g.rotate(-.13*cl(1-p.age/9));
      }
      if(p.pose===Exchange)g.globalAlpha*=.32+.68*cl(abs(p.age-6)/6);
      body(swap?swap(forms):forms,k,s);
    }
    g.restore();
  }
  function mote(x,y,t,r,n,gold=false){
    g.save();g.globalCompositeOperation='lighter';
    for(let i=0;i<(fx.reduced()?4:n);i++){
      const u=(i*.618+t*.041)%1,a=i*2.4+t*.021,d=r*(.3+.7*u);
      g.globalAlpha=sin(u*PI)*.86;
      g.fillStyle=i%3?gold?'#ffd482':'#56ffed':'#fcfffc';
      g.beginPath();g.ellipse(x+d*cos(a),y+d*.58*sin(a)+r*u*(u-.65),1+i%4,1.1,a+u*3,0,PI*2);g.fill();
    }
    g.restore();
  }
  // A pair of filaments per hand. Running light follows the same quadratic
  // as the thread so the highlight stays attached during swaps and lunges.
  function silk(x,y,ex,ey,t,tension){
    const mx=(x+ex)*.5,my=(y+ey)*.5+(1-tension)*(26+8*sin(t*.12))+3*sin(t*.31);
    g.save();g.globalCompositeOperation='lighter';
    g.beginPath();g.moveTo(x,y);g.quadraticCurveTo(mx,my,ex,ey);
    g.strokeStyle='#3acfc737';g.lineWidth=2.6;g.stroke();
    g.strokeStyle=tension>.5?'#b1fffad9':'#a084d3b0';g.lineWidth=.85;g.stroke();
    if(!fx.reduced()){
      const v=(t%35)/35,u=1-v;
      glow(x*u*u+2*mx*u*v+ex*v*v,y*u*u+2*my*u*v+ey*v*v,5,'#8bffffed');
    }
    glow(ex,ey,4,'#ffeca4ee');g.restore();
  }
  function puppet(sheet,k,x,y,dir,s,angle,alpha=1,ghost=false){
    g.save();g.translate(x,y);g.scale(dir,1);g.rotate(angle);
    g.globalAlpha*=alpha;
    if(ghost)g.globalCompositeOperation='lighter';
    body(sheet,k,s);
    g.restore();
  }
  function portal(x,t,size){
    const op=sin(cl(t)*PI);
    stamp(5,x,-5,size*1.23,size*.36,0,op);
    stamp(0,x,-9,size*.82,size*.2,0,op);
    glow(x,-45,86,'#c482fc50');
    mote(x,-42,t*24,84,20,true);
  }
  function theatre(p,o,tick,floor,size,sheet){
    const a=p.age,x=o.x,s=size/275;
    const open=ease(a/14)*ease((131-a)/16);
    g.save();g.globalAlpha*=open;
    // Draw the proscenium behind the fighters and the heads-up display.
    for(const side of [1,-1]){
      g.save();g.translate(side>0?0:1000,-floor);g.scale(side,1);
      stamp(7,133,181,320,425,0,.94);g.restore();
    }
    const cx=max(164,min(836,x)),cy=-size*.96;
    glow(cx,cy,255,'#8e48f36e');
    stamp(0,cx,cy,399,399,-a*.006,.52);
    stamp(0,cx,cy,287,287,a*.013,.64);
    if(!fx.reduced())stamp(5,cx,cy,216,216,-a*.026,.57,true);
    stamp(6,x,-size*.5,164,200,0,.55,true);
    for(let i=0;i<3;i++){
      const side=(i===1?-1:1)*(x>770?-1:1),beat=[22,39,56][i];
      const lag=a<beat+12||i===2?a-beat:a-beat-51;
      const strike=cl(1-abs(lag)/10),fall=ease((a-100)/13);
      const dx=side*(128+27*i+sin(a*.11+i)*15)*(1-.56*strike);
      const px=x+dx*(1-fall)+side*58*fall;
      const py=(i===2?-117+strike*89:-12-26*i)+sin(a*.12+i)*9;
      const y=py*(1-fall)-sin(cl((a-90)/23)*PI)*94;
      const k=a>109?12:a>92?11:strike>.43?9:i===2?15:8;
      const alpha=i?(.69+.25*strike)*cl((116-a)/12):1;
      if(!alpha)continue;
      const hand=cells[stance(p)],pin=i===1?8:6;
      silk(p.x+p.dir*size*(hand[pin]-hand[4])/316,size*(hand[pin+1]-hand[5])/316,px,y-size*.57,tick+i*7,1);
      if(i&&!fx.reduced())stamp(5,px,y-size*.46,185,201,a*.046+i,.28*alpha,true);
      const scale=s*(i?.96:1.12),angle=i===2?-.47:0;
      if(i&&!fx.reduced())puppet(sheet,k,px+side*9,y-5,-side,scale,angle,.32,true);
      puppet(sheet,k,px,y,-side,scale,angle,alpha);
      if(i)glow(px,y-size*.52,64,i===2?'#69fff36b':'#bd62ff77');
      if(strike)stamp(4,(px+x)*.5,y-size*.47,196,81,side===1?PI:0,strike,true);
    }
    if(a>102){
      const u=cl((a-103)/10);
      stamp(1,x,0,120+310*u,32+73*u,0,cl((130-a)/13),true);
      if(a>=112){
        stamp(8,x,-94,360,241,0,.78*cl((131-a)/11));
        stamp(2,x,-53,280,212,.05*a,.53*cl((127-a)/13),true);
        mote(x,-90,a,196,42,true);
      }
    }
    g.restore();
  }
  function stage(p,o,tick,floor,size,jump,swap,live){
    const sheet=swap?swap(forms):forms;
    const a=p.age,d=p.dir,z=p.pose,home=p.x,dist=abs(o.x-home);
    const attack=z===4||z===5,heavy=attack&&p.chain===4;
    const cast=z===6||z===12,bind=z===11||z===13;
    const start=heavy?7:4;
    const phase=cl(a/start)*cl((start+11-a)/7);
    const lift=-p.y*jump;
    g.save();g.translate(0,floor);
    if(z===Theatre){theatre(p,o,tick,floor,size,sheet);g.restore();return;}
    const pass=ease((dist-125)/89);
    const idle=max(42,min(958,home+d*(165*pass-80)));
    let x=idle,y=-24*sin(PI*pass),k=8,dir=d,angle=0;
    if(z===1&&!p.thread){
      const stride=tick*.21;
      y-=abs(sin(stride))*8;
      angle=.035*sin(stride);
      k=cos(stride)>.42?10:8;
    }
    if(p.thread){
      const u=attack||bind?1:ease(p.thread/13);
      x=idle+(p.dollX-idle)*u;y=0;
      dir=x<o.x?1:-1;
      if(cast&&a<14){x=home+d*min(abs(p.dollX-home),38+a*25);k=15;dir=d;y=-6-15*sin(PI*a/14);}
      else if(p.thread<=13&&!attack&&!bind)k=15;
    }
    if(attack){
      const range=(p.thread?151:174)+(z===4?10*max(0,p.chain-1):0);
      // Hits move the defender immediately. Keep the fist at the impact
      // point instead of teleporting behind a pushed opponent during hit stop.
      const pushed=heavy&&p.route===1&&p.connected&&!o.blocked&&o.pose===15;
      const target=pushed?o.x-d*92:o.x;
      const canReach=p.connected||(p.thread?abs(p.dollX-target)<=range:dist<=range&&d*(target-home)>=0);
      const sweep=heavy&&p.route===3&&canReach;
      if(sweep){
        const flank=max(42,min(958,o.x+d*78));
        if(abs(flank-o.x)>54){
          x+=(flank-x)*ease(a/6)*ease((20-a)/6);
          dir=x<o.x?1:-1;
        }
      }
      const reach=heavy&&p.route===2?43:69;
      const aim=target-dir*reach;
      const lunge=ease(phase);
      if(canReach)x+=(aim-x)*lunge;
      else x+=dir*min(29,max(0,abs(x-o.x)-134))*lunge;
      y=y*(1-lunge)+lift-15*sin(lunge*PI);
      if(!fx.reduced()&&abs(aim-x)>34&&canReach&&a>0&&a<=start){
        stamp(4,x-dir*58,y-87,155,44,dir===1?0:PI,.45,true);
        puppet(sheet,10,x-dir*23,y,dir,size/253,angle,.28,true);
      }
      k=a<start-1?10:a>start+8?8:heavy?[12,13,11,14][p.route]:p.chain===3?11:p.chain===2?13:9;
      if(k===11)y-=phase*20;
      angle=(k===11?-.065:.045)*phase;
    }
    if(bind&&!p.thread){
      const target=max(38,min(962,home+d*min(dist+69,z===13?435:292)));
      x+=(target-x)*ease(a/10)*(z===13?1:ease((29-a)/9));
    }
    if(bind)dir=x<o.x?1:-1;
    if(z===Exchange){
      k=10;portal(home,a/18,size);portal(x,a/18,size);
      stamp(4,(x+home)/2,-size*.42,abs(x-home)+60,82,0,sin(PI*a/18)*.83,true);
    }
    const h=stance(p),pins=cells[h],joints=cells[k],s=size/253;
    const tension=attack?phase:cast||bind||z===Exchange?1:.12;
    const pulsing=sin(tick*.082)*2;
    if(!attack&&!cast)y+=pulsing;
    // Open the brass seals in opposite directions before the first binding hit.
    if(z===13){
      const u=ease(a/15)*ease((34-a)/14);
      stamp(0,home,-size*.61,size*1.64,size*1.64,a*.037,.59*u);
      stamp(5,home,-size*.61,size*1.25,size*1.25,-a*.06,.54*u,true);
      stamp(7,home,-size*.83,220,314,0,.44*u);
      mote(home,-size*.65,tick,size*.81,18,true);
    }
    g.fillStyle='#07092275';g.beginPath();g.ellipse(x,1,size*.46,10,0,0,PI*2);g.fill();
    if(cast&&a<17){
      stamp(4,x-d*77,y-48,274,87,d===1?0:PI,.99,true);
      if(!fx.reduced())for(let j=1;j<=3;j++)puppet(sheet,k,x-d*j*28,y,d,s,0,.23/j,true);
      mote(x,-28,tick,79,15,true);
    }
    if(bind||z===Exchange||p.thread)stamp(0,x,0,121,25,0,.69);
    if(!fx.reduced())glow(x,y-size*.53,85,'#2ae6c032');
    puppet(sheet,k,x,y,dir,s,angle,z===Exchange?.45+.55*cl(abs(a-6)/6):1);
    for(let i=0;i<4;i++){
      const j=i<2?6:8;
      const px=h===1?(i<2?.25:.21):(pins[j]-pins[4])/316;
      const py=h===1?(i<2?-.85:-.65):(pins[j+1]-pins[5])/316;
      const hx=home+d*(px*size+(i%2?3:-4)),hy=lift+py*size;
      if(!(i%2)&&tension>.5)glow(hx,hy,9,'#85ffdcbe');
      const u=(joints[j]-joints[4])*s+(i%2?6:-5),v=(joints[j+1]-joints[5])*s;
      silk(hx,hy,x+dir*(u*cos(angle)-v*sin(angle)),y+v*cos(angle)+u*sin(angle),tick+i*7,tension);
    }
    if(attack&&live>=start-1&&live<start+11){
      const u=cl((live-start+1)/12),power=sin(PI*u)**.55;
      g.save();g.translate(x,y);g.scale(dir,1);
      if(k===12||k===14){
        stamp(k===12?8:3,68,-27,194,115,k===14?-.4:0,power,true);
        stamp(1,54,-4,120+134*u,44,0,.84*power,true);
      }else if(k===11)stamp(3,56,-117,155,208,PI-u*1.45,power,true);
      else{
        stamp(4,66,-101,176,71,0,power,true);
        if(heavy)stamp(1,96,-98,65,138,0,power,true);
        else if(p.chain===2)stamp(3,63,-83,135,77,.61-u*1.1,.67*power,true);
      }
      g.restore();
    }
    if(bind){
      const t=cl(a/12),cx=home+d*min(dist,227);
      const goal=p.thread?(home+x)/2:cx;
      stamp(6,goal,-76,(p.thread?abs(x-home):155)*t,164*t,0,.83*cl((29-a)/13),true);
    }
    g.restore();
  }
  function contact(p,a,x,y,size,tick){
    if(p.pose===SilkNet||p.pose===Ensnared){
      const t=p.age,net=p.pose===SilkNet;
      g.save();g.translate(x,y-size*.47);
      stamp(6,0,0,size*.92,size*1.15,0,net?.76:.37,true);
      for(let i=-2;i<=2;i++)silk(-53,i*26,51,-i*26,tick+i+5,1);
      mote(0,0,t,86,9);g.restore();
    }
    const n=tick-p.hit;
    if(p.hit<0||n<0||n>=12)return;
    const big=abs(p.blow)===4||p.damage>=22;
    const r=(big?147:84)+n*3,alpha=cl((12-n)/8);
    g.save();g.translate(x,y-size*(p.blow===4&&a.route===3?.21:.54));
    stamp(p.blocked?0:2,0,0,r,r,n*.04,alpha*(p.blocked?.37:.68));
    stamp(1,0,0,r*.81,r*.77,-n*.06,alpha*.4,true);
    mote(0,0,n,r*.53,big?22:9,true);g.restore();
  }
  function label(p){
    if(p.pose===4&&p.chain===4)return ['沉钟坠','排山掌','挑天肘','回丝扫'][p.route];
    if(p.pose===Theatre&&p.age<21)return '万象戏台';
    return ({6:'出傀',12:'出傀',11:'罗网',[Exchange]:'移形换影',13:'万象戏台'})[p.pose];
  }
  return {actor,stage,contact,label,forms,steps,loaded};
}
