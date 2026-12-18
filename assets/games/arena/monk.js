'use strict';
// Wuyou. Every moving layer is driven by the displayed simulation tick. No
// particle history or timers survive a rollback, a replay or a round reset.
function arenaMonk(g,fx,glow){
  const {YIELD,TRANSFER,DIVE,RETURN,GATHER,RIPOSTE,HEAVEN,Golden}=Arena.monk;
  const art=new Image();art.decoding='async';art.src='dharma.webp';
  art.decode?.().catch(()=>{});
  const tau=2*Math.PI;
  // Hand-trimmed atlas rectangles in 670-unit artwork coordinates, followed
  // by foot anchor and palm position. The reclining poses have lower anchors.
  const cells=[
    [12,4,132,161,78,161,103,45],[185,4,127,161,243,161,275,79],
    [354,5,120,160,409,161,445,64],[525,0,110,125,578,118,612,50],
    [4,171,154,158,76,324,144,196],[175,172,158,157,240,324,314,202],
    [333,181,151,147,406,323,418,251],[487,180,179,148,566,322,645,203],
    [3,337,155,157,79,489,136,366],[169,338,145,155,240,486,282,378],
    [318,338,164,154,392,487,465,364],[487,341,183,152,558,488,616,370],
    [34,500,89,170,75,666,97,554],[174,495,132,175,237,666,229,506],
    [343,539,142,130,400,662,462,655],[508,507,150,162,577,663,623,551]
  ];
  const icons=[[0,0,332,324],[349,0,285,327],[0,331,330,339],[335,330,335,340]];
  function stamp(i,x,y,w,h,alpha=1,angle=0){
    if(!art.naturalWidth||alpha<=0)return;
    const [u,v,a,b]=icons[i],s=art.naturalWidth/670;
    g.save();g.translate(x,y);g.rotate(angle);g.globalAlpha*=Math.min(1,alpha);
    g.drawImage(art,u*s,v*s,a*s,b*s,-w/2,-h/2,w,h);g.restore();
  }
  function ring(x,y,w,h,color,width=2){
    g.beginPath();g.ellipse(x,y,w,h,0,0,tau);g.strokeStyle=color;g.lineWidth=width;g.stroke();
  }
  function dot(x,y,r,color){
    g.beginPath();g.arc(x,y,r,0,tau);g.fillStyle=color;g.fill();
  }
  function bead(x,y,r,lit){
    dot(x,y,r+1,'#371318');dot(x,y,r,lit?'#ffa620':'#763119');
    dot(x+.18*r,y+.21*r,.79*r,lit?'#c45811':'#361621');
    dot(x-.31*r,y-.31*r,.34*r,lit?'#fff9b0':'#e99853');
    ring(x,y,r*.98,r*.98,lit?'#fff2a5':'#d4863b',1.3);
  }
  function petals(x,y,w,h,t){
    if(fx.reduced())return;
    g.save();g.translate(x,y);
    for(let i=0;i<23;i++){
      const u=(t+i*31)%86/86;
      g.save();g.translate(w*Math.sin(17*i+u*.9),-h*u);
      g.rotate(i+5*u);g.globalAlpha*=Math.sin(Math.PI*u);
      g.beginPath();g.moveTo(-6,0);g.quadraticCurveTo(-1,-6,7,0);
      g.quadraticCurveTo(0,4,-6,0);g.fillStyle=i%3?'#ffce5c':'#fff5c3';g.fill();g.restore();
    }
    g.restore();
  }
  function yinYang(x,y,r,t){
    g.save();g.translate(x,y);g.rotate(t*.083);
    ring(0,0,r+5,r+5,'#ffdf83');ring(0,0,r+10,r+10,'#fff2bc75',1);
    dot(0,0,r,'#151324ed');
    g.beginPath();g.arc(0,0,r,-Math.PI/2,Math.PI/2);
    g.arc(0,r/2,r/2,Math.PI/2,-Math.PI/2);
    g.arc(0,-r/2,r/2,Math.PI/2,-Math.PI/2,true);
    g.fillStyle='#fff1cc';g.fill();
    dot(0,-r/2,r*.14,'#fff6de');dot(0,r/2,r*.14,'#241a26');
    for(let i=0;i<2;i++){
      g.rotate(Math.PI);g.beginPath();g.moveTo(r,0);
      g.bezierCurveTo(r*1.67,-r*.8,0,-r*1.65,-r*.91,-r*.83);
      g.bezierCurveTo(0,-r*1.24,r*.94,-r*.34,r,0);
      g.fillStyle=i?'#ffedc8dd':'#171320da';g.fill();
      if(!fx.reduced())for(let j=0;j<13;j++)
        dot((r+7+j%4)*Math.cos(j*.18),-(r+7+j%5)*Math.sin(j*.18),1+j%3,g.fillStyle);
    }
    g.restore();
  }
  function cel(p,result){
    const n=p.age;
    if(result)return result===1?12:15;
    switch(p.pose){
      case 0:return 0;
      case 1:return Math.floor((p.stride??n)/6)%2?1:0;
      case 2:return 2;
      case 3:return 3;
      case 4:
        if(n<(p.chain===4?7:4))return p.chain===4&&p.route===2?2:9;
        if(n>(p.chain===4?19:11))return 0;
        return p.chain===4?(p.route===2?8:p.route===1?7:10):[0,4,5,6][p.chain];
      case 5:return n<3?3:6;
      case 9:return n<5?6:13;
      case 10:return 6;
      case 11:return n<6?12:n<19?11:0;
      case 13:return 12;
      case YIELD:case TRANSFER:return n<4?0:2;
      case DIVE:return p.y?n<6?3:6:14;
      case RETURN:return n<3?9:10;
      case GATHER:return 9;
      case RIPOSTE:return n<5?8:7;
      case HEAVEN:return n<27?13:n<34?9:14;
      default:return 15;
    }
  }
  function actor(p,img,tick,size,result){
    const k=cel(p,result),[u,v,w,h,cx,base,hx,hy]=cells[k],n=p.age;
    const s=img.width?img.width/670:img.naturalWidth/670,scale=size/158;
    const guard=p.pose===YIELD||p.pose===TRANSFER||p.perfect;
    const palm=p.pose===4&&p.chain===4&&p.route!==2&&n>=7&&n<=20;
    const lunge=(p.pose===4||p.pose===RETURN)?(palm?24:13)*Math.sin(Math.PI*Math.min(1,n/(palm?22:15))):0;
    const x=(hx-cx)*scale+lunge,y=(hy-base)*scale;
    g.save();
    if(!result){
      if(guard||p.redirect||p.pose===4&&p.route===2){
        g.save();g.globalAlpha*=.66;g.scale(1,.23);yinYang(0,-6,85,tick);g.restore();
      }
      if(p.buff===Golden)glow(0,-size*.56,size*.85,'#ffbe3a99');
      if(p.pose===GATHER){
        const u=n/36;glow(-40,-76,60+u*81,'#ff982589');
        stamp(2,-32,-81,55+u*140,55+u*140,.6,n*.06);
      }
      if(p.pose===1)g.translate(0,-4*Math.abs(Math.sin(n*.28)));
      if(!p.pose||guard)g.scale(1,1+.014*Math.sin(tick*.103));
      if(p.pose===DIVE&&p.y&&n>=6){g.translate(0,-size*.4);g.rotate(.36);g.translate(0,size*.4);}
    }
    g.drawImage(img,u*s,v*s,w*s,h*s,(u-cx)*scale+lunge,(v-base)*scale,w*scale,h*scale);
    if(result){g.restore();return;}
    if(guard||p.redirect){
      const r=p.redirect?31+(15-p.redirect)*1.4:guard&&p.perfect?24:38;
      g.save();g.globalAlpha*=p.redirect?Math.min(.67,p.redirect/8):.59;
      yinYang(55,-size*.51,r,tick);g.restore();
      if(p.redirect&&!fx.reduced()){
        for(let i=0;i<14;i++){
          const a=i*2.4+tick*.15,b=35+(15-p.redirect)*4;
          dot(50+Math.cos(a)*b,-size*.51+Math.sin(a)*b,1+i%3,'#ffda73');
        }
      }
    }
    if(p.zen)for(let i=0;i<p.zen;i++){
      const a=tick*.056+i*tau/3,bx=-size*.4+Math.cos(a)*16,by=-size*.69+Math.sin(a)*33;
      glow(bx,by,21,'#ffb323ad');bead(bx,by,7,true);
    }
    if(p.pose===4&&p.route===2&&n>=4&&n<=20){
      g.save();g.globalAlpha*=Math.min(1,(21-n)/6);g.translate(26,-size*.52);g.rotate(-n*.19);
      for(let i=0;i<2;i++){
        g.rotate(Math.PI);g.beginPath();g.moveTo(-89,0);
        g.bezierCurveTo(-59,-96,79,-118,120,9);g.bezierCurveTo(62,-74,-5,-81,-89,0);
        g.fillStyle=i?'#fff7ddcb':'#160e26d9';g.fill();g.strokeStyle='#ffdb83';g.lineWidth=1.5;g.stroke();
      }
      g.restore();
    }
    if(p.pose===GATHER){
      glow(x,y,32+1.1*n,'#ffe386cc');
      for(let i=0;i<9;i++){
        const a=i*2.4+n*.07,r=(i*23+144-n*4)%78;
        dot(x+Math.cos(a)*r,y+Math.sin(a)*r,2.3,'#fff3b8');
      }
    }
    if(p.pose===4&&n>=4&&n<12&&p.chain<4){
      g.save();g.globalAlpha*=(12-n)/10;
      g.beginPath();g.moveTo(-55,y+30);g.quadraticCurveTo(0,y-27,x+8,y);
      g.quadraticCurveTo(0,y-11,-55,y+30);g.fillStyle='#ffe394';g.fill();g.restore();
    }
    if(palm||p.pose===RETURN&&n>2||p.pose===RIPOSTE&&n>4||p.buff===Golden&&p.pose===4&&n>=4&&n<13){
      const a=palm?n-7:p.pose===RETURN?n-3:n-4;
      const r=(p.route===4?162:palm?133:83)+a*2;
      if(palm&&!fx.reduced()){
        g.save();g.globalAlpha*=Math.max(0,1-a/14);
        for(let i=-1;i<=1;i++){
          const end=x+55+a*5;
          g.beginPath();g.moveTo(x-90,y+i*21);
          g.quadraticCurveTo(x,y+i*12,end,y+i*51);
          g.quadraticCurveTo(x+4,y+i*12-8,x-90,y+i*21);
          g.fillStyle=i?'#ffbd48c9':'#ffefb4';g.fill();
        }
        g.restore();
      }
      glow(x,y,r*.81,'#ffb21678');stamp(1,x+9,y,r*.8,r,.88*Math.min(1,1.45-a*.1),.12);
    }
    if(p.pose===DIVE&&!p.y&&n>=6){
      stamp(3,20,-9,278,118,Math.min(1,(29-n)/12));
      ring(0,0,156,19,'#ffdd88');
    }
    g.restore();
  }
  function scene(p,o,tick,floor,size,jump,front){
    g.save();g.translate(0,floor);
    if(!front&&p.pose===4&&p.route===4&&p.age<22){
      const a=Math.min(1,(p.age+4)/8,(22-p.age)/9);
      stamp(2,p.x-68*p.dir,-165,210,210,a*.71,tick*.018);
      stamp(0,p.x-68*p.dir,-122,231,231,a*.56);
      petals(p.x,0,139,185,p.age*2);
    }
    if(!front&&p.buff===Golden){
      const t=360-p.buffLeft,u=Math.min(1,(t+2)/18,p.buffLeft/20);
      const h=Math.min(305,floor*.89),x=p.x-46*p.dir;
      g.save();g.globalAlpha*=u;
      glow(x,-h*.54,h,'#ff992251');
      if(!fx.reduced())for(let i=-4;i<=4;i++){
        const k=Math.sin(i+t*.04)*18;
        g.fillStyle=i%2?'#ffdd7420':'#ffb7351a';g.beginPath();
        g.moveTo(x+i*12,-18);g.lineTo(x+i*57+k,-floor-28);g.lineTo(x+i*57+k+23,-floor-28);g.closePath();g.fill();
      }
      stamp(2,x,-h*.68,h*.95,h*.95,.99,t*.005);
      stamp(0,x,-h*(.39+.13*u),h,h,p.pose===13 ? .89:.64);
      if(p.pose===4&&p.age>=3&&p.age<14)
        stamp(1,p.x+p.dir*(64+4*p.age),-h*.57,104,142,.76,p.dir*.46);
      petals(x,0,176,h,t);g.restore();
    }
    if(!front&&p.palm){
      const n=p.palm,x=p.palmX,w=350;
      if(n>13&&!fx.reduced()){
        g.save();g.translate(x,0);g.scale(1,.21);
        stamp(2,0,0,274,274,.9,tick*.028);
        stamp(1,0,0,104,201,.76);
        g.restore();
      }
      const descent=Math.max(0,Math.min(1,(38-n)/25));
      const y=-floor-49+(floor-72)*descent*descent;
      glow(x,-4,195,'#ff851658');
      stamp(2,x,0,w,68,.91);
      ring(x,0,w/2,34,'#ffcd53',2.5);
      ring(x,0,Math.min(175,5+n*3.5),Math.min(34,2+n*.6),'#fff3be');
      stamp(2,x,-floor+18,406,108,.85);
      stamp(1,x,y,281,298,Math.min(1,n/6),Math.PI);
      if(n<=13){
        g.save();g.globalAlpha*=n/13;
        stamp(3,x,-28,455,191);petals(x,0,233,280,tick);
        for(let i=0;i<10;i++){
          const a=i*2.4,dx=Math.cos(a)*197,dy=Math.sin(a)*41;
          g.beginPath();g.moveTo(x,0);g.lineTo(x+dx*.54,dy*.35);g.lineTo(x+dx*.72-16,dy*.71);
          g.lineTo(x+dx,dy);g.strokeStyle='#ffddb2';g.lineWidth=2;g.stroke();
        }
        g.restore();
      }
    }
    if(p.cage){
      const t=100-p.cage,y=-o.y*jump;
      if(!front){
        stamp(2,o.x,y,182,41,.96);
        glow(o.x,y-size*.38,92,'#ffb13d6c');
      }
      const pull=Math.max(0,1-p.cage/9);
      g.beginPath();
      for(let i=0;i<=36;i++){
        const a=t*.107+i*tau/36,z=Math.sin(a);
        const x=o.x+Math.cos(a)*77,by=y-size*.44+z*18+Math.cos(a+t*.06)*41;
        if((z>=0)!==front||!i)g.moveTo(x+(p.x-x)*pull,by+(-86-by)*pull);
        else g.lineTo(x+(p.x-x)*pull,by+(-86-by)*pull);
      }
      g.strokeStyle='#ff9a2660';g.lineWidth=7;g.stroke();
      g.strokeStyle='#fff1a0';g.lineWidth=2;g.stroke();
      for(let i=0;i<18;i++){
        const a=t*.107+i*tau/18,z=Math.sin(a);
        if((z>=0)!==front)continue;
        const u=pull;
        const x=o.x+Math.cos(a)*77,by=y-size*.44+z*18+Math.cos(a+t*.06)*41;
        bead(x+(p.x-x)*u,by+(-86-by)*u,7+z*1.9,p.beadPower||i%3===0);
      }
      if(front&&p.cage<4)stamp(3,o.x,y-72,170,170,p.beadPower ? .95:.44);
    }
    if(front&&p.bead>=0){
      for(let i=0;i<11;i++){
        const a=i*tau/11+tick*.1;bead(p.bead+Math.cos(a)*25,-76+Math.sin(a)*29,8,p.beadPower||i%3===0);
      }
    }
    if(front&&p.mirrorX>=0){glow(p.mirrorX,-78,66,'#fbc35888');yinYang(p.mirrorX,-78,26,tick);}
    g.restore();
  }
  function impact(p,x,y,size,tick){
    const age=tick-p.hit;if(p.hit<0||age<0||age>16||p.blocked)return;
    const big=p.blow===4||p.damage>=19,r=(big?108:53)+age*2;
    stamp(3,x,y-size*.53,r,r,1-age/17,age*.05);
    if(big)ring(x,y-size*.53,22+age*4,45+age*4,'#ffdc96a0');
  }
  function label(p){
    if(p.pose===4&&p.chain===4)return ['','金刚伏魔掌','揽雀归元','大力金刚掌','大力金刚掌'][p.route];
    if(p.pose===11)return '佛珠镇邪';
    return ({[YIELD]:'四两拨千斤',[TRANSFER]:'斗转星移',[DIVE]:'金刚伏虎',[RETURN]:'因果报应',
      [GATHER]:'蓄劲',[RIPOSTE]:'借力还击',[HEAVEN]:'如来神掌'})[p.pose];
  }
  return {actor,scene,impact,label};
}
