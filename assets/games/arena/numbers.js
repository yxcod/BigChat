'use strict';
// Original, cut-corner numerals. Glyph paths are built once, independent of
// device fonts. Coordinates use a 22 x 32 em before slant and perspective.
function arenaNumbers(g){
  const shapes=[
    'M6 0H18L22 5V25L16 32H4L0 27V7ZM9 7L7 10V25H13L15 22V7Z',
    'M10 0H17V25H22L20 32H1L3 25H9V10L1 13L3 5Z',
    'M0 6L6 0H18L22 5V14L18 18L7 23V25H22L20 32H0V21L4 17L15 12V7H7V10H0Z',
    'M1 0H19L22 4V12L18 16L22 19V26L16 32H0L2 25H13L15 23V19H6L8 13H13L15 11V7H0Z',
    'M9 0H17L7 19H13V12L20 9V19H23L22 25H20V32H13V25H0V18Z',
    'M2 0H23L21 7H8L7 12H18L22 16V26L16 32H0L2 25H13L15 23V18H0Z',
    'M7 0H22L20 7H10L7 10V13L11 11H18L22 15V26L16 32H5L0 27V8ZM9 18L7 20V25H13L15 23V18Z',
    'M1 0H22V7L16 16L11 32H3L9 14L14 7H7L6 11H0Z',
    'M6 0H18L22 4V12L18 16L22 19V26L16 32H4L0 28V20L4 16L0 13V6ZM9 6L7 8V13H13L15 11V6ZM9 19L7 21V26H13L15 24V19Z',
    'M6 0H18L22 5V24L15 32H0L2 25H12L15 22V19L11 21H4L0 17V6ZM9 7L7 9V14H13L15 12V7Z',
    'M1 14L17 13L15 19L0 20Z'
  ];
  const paths=typeof Path2D==='function'?shapes.map(s=>new Path2D(s)):null;
  const {basic,periodic,skill,ultimate,critical}=Arena.Impact,guard=5,immune=6;
  const lifetime=[34,27,37,43,47,30,30],sizes=[.86,.67,1,1.1,1.24,.73,.8];
  const colors=['#daeaff','#ffc156',null,'#f9a4ff','#ffae19','#7debff','#91f8ff'];
  const events=[[],[]];
  function reset(){events[0].length=events[1].length=0;}
  function capture(p,other,i,x,y,tick,size){
    const list=events[i];
    // A corrected prediction can undo a hit or change its damage into a block.
    while(list.length&&list[list.length-1].hit>p.hit)list.pop();
    while(list.length&&tick-list[0].hit>=lifetime[list[0].kind])list.shift();
    const age=tick-p.hit;
    if(!(p.hit>=0)||age<0||age>=47)return;
    const combo=Math.abs(p.blow||0);
    const blocked=p.blocked??!p.damage;
    const kind=blocked?(p.damage?guard:immune):
      combo===4?critical:p.impact>=basic&&p.impact<=critical?p.impact:basic;
    if(age>=lifetime[kind])return;
    const prev=list[list.length-1];
    if(prev?.hit===p.hit&&prev.kind===kind&&prev.damage===p.damage)return;
    if(prev?.hit===p.hit)list.pop();
    const side=p.x===other.x?(i?1:-1):Math.sign(p.x-other.x);
    // A heavy finisher replaces the small chain captions, leaving its own count legible.
    if(kind===critical)list.length=0;
    const e={hit:p.hit,damage:p.damage,kind,combo,x,y,side,
      tint:colors[kind]||Arena.heroes[other.id].color,
      offset:other.stacks||p.y>60||kind===critical?size*.61:size*.4};
    list.push(e);
    if(list.length>4)list.shift();
  }
  function polygon(color,points){
    g.beginPath();g.moveTo(points[0],points[1]);
    for(let i=2;i<points.length;i+=2)g.lineTo(points[i],points[i+1]);
    g.closePath();g.fillStyle=color;g.fill();
  }
  function flare(x,y,r){
    polygon('#fffde4',[x-r,y,x-2,y-1,x,y-r,x+1,y-2,x+r,y,x+2,y+1,x,y+r,x-1,y+2]);
  }
  function burst(kind,age,lean){
    const big=kind===critical,u=Math.min(1,age/15);
    if(big){
      polygon('#500d23',[-54,1,-24,-11,-57,-23,-8,-16,1,-29,13,-14,59,-26,37,-6,54,-10,32,5,54,14,15,12,-7,22,-3,13,-50,22,-25,7]);
      polygon('#ed3817',[-47,1,-16,-8,-48,-19,-6,-11,0,-22,11,-9,52,-22,31,-4,46,-6,26,6,41,10,-40,19,-18,4]);
      polygon('#ffb321',[-63,14,22,-8,65,-14,12,3,-30,8]);
    }else if(kind===ultimate){
      for(const s of [1,-1]){
        g.save();g.scale(s,1);
        polygon('#592087',[17,-5,61,-22,47,-5,53,-5,31,11,14,13]);
        polygon('#f8baff',[29,-3,59,-19,44,-4]);
        polygon('#ffde94',[30,5,47,-2,33,9]);g.restore();
      }
    }
    if(lean||u>=1)return;
    g.save();g.globalAlpha*=1-u;
    for(let i=0;i<(big?11:6);i++){
      const a=i*2.4,r=(big?32:24)+u*(14+i%3*12);
      g.save();g.rotate(a);
      polygon(i%2?'#fff8a2':big?'#ff821a':'#ffa9ff',[r,-1.9,r+18*(1-u)+3,0,r,2,r-3,0]);g.restore();
    }
    g.restore();
  }
  function caption(text,x,y,px,color){
    g.font='900 '+px+'px "PingFang SC","Microsoft YaHei",sans-serif';
    g.textAlign='center';g.lineWidth=4;g.strokeStyle='#271126';g.fillStyle=color;
    g.strokeText(text,x,y);g.fillText(text,x,y);
  }
  function glyph(code,fill,rim,shade,depth){
    if(!paths){
      const text=code===10?'−':String(code);
      g.font='900 37px sans-serif';g.textAlign='left';g.strokeStyle=shade;
      g.lineWidth=5;g.strokeText(text,0,29);g.fillStyle=fill;g.fillText(text,0,29);return;
    }
    const path=paths[code];
    g.save();g.translate(-.6,depth);g.strokeStyle=shade;g.lineWidth=5.8;g.stroke(path);g.restore();
    g.lineWidth=5;g.strokeStyle=shade;g.stroke(path);
    g.lineWidth=2.4;g.strokeStyle=rim;g.stroke(path);
    g.fillStyle=fill;g.fill(path,'evenodd');
  }
  function position(e,tick,base,rank){
    const {kind,x,side,offset}=e;
    const margin=(kind===critical?90:kind===ultimate?70:kind>=guard?76:49)*base*sizes[kind];
    const drift=kind>=guard?13:kind===periodic?24:48;
    const dir=x<100?1:x>900?-1:side;
    const u=(tick-e.hit)/lifetime[kind];
    const centre=x+dir*(offset+drift*(1-(1-u)**2)+rank*39);
    e.tx=Math.max(margin,Math.min(1000-margin,centre));
    e.margin=margin;
  }
  function paint(e,tick,height,size,rank,lean){
    const {kind,damage,side,tint,combo}=e,age=tick-e.hit;
    const big=kind===critical,superHit=kind===ultimate,shield=kind>=guard;
    const span=lifetime[kind],u=age/span;
    if(u<0||u>=1)return;
    const base=Math.max(.8,Math.min(1.15,size/146));
    const pop=age<3?Math.sin(age*Math.PI/6):Math.max(0,1-(age-3)/8)**2;
    const appear=Math.min(1,(age+1)/3);
    const scale=base*sizes[kind]*(.64+.36*appear+pop*(big ? .36 : .21))*(1-rank*.12);
    const rise=(1-(1-u)**3)*(kind===periodic?36:53)-u*u*18;
    const top=height*.205+scale*(big?41:combo>=2&&!rank?34:22);
    const y=Math.max(top,e.y-size*.88-base*(rise+rank*27));
    g.save();
    g.translate(e.tx,y);
    g.rotate((shield?0:-.085)+(big?-.1:0)*pop);
    g.scale(scale,scale);
    g.globalAlpha=Math.min(1,(span-age)/11)*Math.max(.32,1-rank*.33);
    g.lineJoin='round';g.lineCap='round';
    if(big||superHit)burst(kind,age,lean);
    if(kind===skill||kind===periodic){
      polygon(tint,[-44,12,35,7,24,12]);
      if(kind===skill)polygon(tint+'cb',[-49,6,-15,2,-27,7]);
    }
    g.transform(1,0,-.175,1,0,0);
    if(shield){
      const x=kind===immune?-28:-49;
      polygon('#092643',[x-13,-14,x,-18,x+13,-14,x+11,4,x,15,x-11,4]);
      polygon(tint,[x-10,-12,x,-15,x+10,-12,x+8,3,x,11,x-8,3]);
      polygon('#11628d',[x-7,-10,x,-12,x+7,-10,x+5,2,x,7,x-5,2]);
      flare(x,-3,6);
      caption(kind===immune?'免疫':'格挡',x+35,6,19,'#caffff');
    }
    if(kind!==immune){
      const digits=String(damage),count=digits.length;
      const fill=g.createLinearGradient(0,0,0,32);
      fill.addColorStop(0,'#ffffff');fill.addColorStop(.33,big?'#fffbc2':'#fff');
      fill.addColorStop(.53,big?'#ffed60':tint);fill.addColorStop(1,big?'#ff5211':superHit?'#c080ff':tint);
      const shade=big?'#460b19':shield?'#0a2545':'#200f2a';
      const rim=big?'#fff3a1':superHit?'#fff4bf':kind===basic?'#899ec5':'#fff4df';
      g.save();g.translate((shield?39:0)-(count*25+18)/2,-16);
      glyph(10,fill,rim,shade,2);
      g.translate(19,0);
      for(let i=0;i<count;i++){
        g.save();
        const hop=Math.sin(Math.min(1,Math.max(0,(age-i*1.6)/9))*Math.PI);
        g.translate(25*i,-hop*(big?4.2:2.1));
        glyph(+digits[i],fill,rim,shade,big?4:2.6);g.restore();
      }
      g.restore();
    }
    if(big){
      polygon('#891528',[-36,-20,-27,-37,11,-39,1,-30,10,-24]);
      caption('暴击',-12,-24,17,'#fff399');
      if(combo>=2)caption(combo+' HIT',24,-24,11,'#fff');
      if(!lean&&age<20)flare(23+age*.63,-13,3+7*Math.sin(age/20*Math.PI));
    }else if(!rank&&!shield&&combo>=2)caption(combo+' HIT',0,-21,15,'#ffdf9a');
    g.restore();
  }
  function draw(pair,xy,tick,height,size,lean){
    const base=Math.max(.8,Math.min(1.15,size/146));
    for(let i=0;i<2;i++){
      capture(pair[i],pair[1-i],i,...xy[i],tick,size);
      const list=events[i];
      for(let j=0;j<list.length;j++)position(list[j],tick,base,list.length-j-1);
    }
    // Simultaneous hits at the wall may both want to drift towards centre.
    const a=events[0][events[0].length-1],b=events[1][events[1].length-1];
    if(a&&b){
      const left=a.x<=b.x?a:b,right=left===a?b:a;
      const gap=left.margin+right.margin;
      if(right.tx-left.tx<gap){
        left.tx=Math.max(left.margin,Math.min(1000-right.margin-gap,(left.tx+right.tx-gap)/2));
        right.tx=left.tx+gap;
      }
    }
    for(const list of events){
      for(let j=0;j<list.length;j++)paint(list[j],tick,height,size,list.length-j-1,lean);
    }
  }
  return {draw,reset};
}
