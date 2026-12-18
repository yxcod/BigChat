'use strict';
// Local choreography only. Atlas origins are the planted foot line and nape.
// Keep the braids out of the body atlas so the bell can meet a moving target.
function arenaLing(g,fx,glow){
  const forms=new Image(),steps=new Image(),art=new Image();
  forms.src='ling-forms.webp';steps.src='ling-steps.webp';art.src='ling-fx.webp';
  const loaded=Promise.all([forms,steps,art].map(image=>image.decode()));
  const {Plunge,Petals,Suspended}=Arena.ling;
  const pi=Math.PI,cl=x=>Math.max(0,Math.min(1,x)),sin=Math.sin,cos=Math.cos;
  const names=['','红莲回旋','飞燕凌空','落梅扫影'];
  // sx,sy,width,height, pivotX,baseline, standing height, nape, striking toe/knee
  const cells=[
    [34,1,252,314,155,311,302,133,47],
    [318,17,311,295,481,305,303,518,61],
    [695,0,165,313,769,310,302,763,42,846,155],
    [980,0,242,314,1093,311,302,1070,45],
    [4,393,303,229,105,613,304,80,443,294,521],
    [382,314,158,313,442,623,307,425,352,527,404],
    [640,316,297,310,721,622,305,673,358,922,411],
    [965,315,288,311,1065,622,309,1032,355,1235,382],
    [62,627,179,314,131,935,284,111,697,209,640],
    [307,746,324,192,419,929,313,406,789,613,913],
    [648,641,292,208,732,872,299,737,686,924,744],
    [974,634,215,229,1084,902,307,1082,676],
    [0,975,311,266,130,1235,302,145,1020],
    [328,971,300,277,456,1234,307,362,1011],
    [631,965,245,282,753,1236,308,660,1015],
    [931,1112,323,139,1076,1233,315,953,1200],
    [20,3,330,411,188,407,421,249,53],
    [461,4,268,405,578,402,418,613,58],
    [779,2,460,406,1004,400,425,1044,57],
    [91,419,229,421,177,833,418,162,478,300,554],
    [391,430,413,322,551,801,412,473,481,781,538],
    [831,418,376,417,976,830,425,1003,478,1172,809],
    [77,840,234,412,172,1242,410,149,902,288,883],
    [373,847,344,407,506,1245,419,568,913,686,1212],
    [743,943,402,307,967,1236,416,1000,1005]
  ];
  // Ankle and shin guard centres in atlas pixels, one pair per visible boot.
  // Anchoring both ends also rotates the silk with a high kick or a sweep.
  const boots=[
    [58,289,80,244, 248,286,229,242],
    [348,257,388,234, 583,284,561,241],
    [728,289,745,249, 771,218,812,190],
    [1007,292,1026,248, 1186,291,1170,249],
    [272,524,229,527],
    [437,606,439,559, 519,482,522,437],
    [727,607,728,556, 903,410,859,413],
    [1069,606,1079,557, 1216,385,1171,398],
    [123,918,137,879, 207,663,192,705],
    [390,906,371,876, 596,905,554,895],
    [777,815,747,822, 915,744,874,750],
    [1073,828,1107,789],
    [29,1214,66,1188, 265,1213,251,1167],
    [362,1211,398,1184, 587,1208,563,1166],
    [717,1210,752,1178, 831,1206,845,1157],
    [1206,1200,1163,1203, 1167,1188,1141,1154],
    [63,373,107,329, 218,301,271,254],
    [510,259,566,288, 561,376,601,322],
    [821,305,874,282, 1173,369,1133,308],
    [144,801,161,761, 264,675,286,606],
    [594,681,544,710, 760,544,710,554],
    [950,661,979,684, 1141,801,1096,750],
    [144,1216,182,1173, 264,892,249,955],
    [489,1121,520,1067, 637,1223,600,1163],
    [797,1213,839,1201, 1057,1191,1074,1137]
  ];
  const tiles=[
    [2,0,407,355],[418,55,420,243],[845,0,409,354],
    [5,361,399,399],[415,354,419,408],[841,361,413,392],
    [56,762,294,492],[385,774,426,427],[822,769,432,457]
  ];
  function stamp(i,x,y,w,h,angle=0,alpha=1){
    if(!art.naturalWidth||alpha<=0)return;
    g.save();g.translate(x,y);g.rotate(angle);g.globalAlpha*=cl(alpha);
    g.drawImage(art,...tiles[i],-w/2,-h/2,w,h);g.restore();
  }
  function petals(x,y,age,radius,count){
    if(fx.reduced())return;
    g.save();g.translate(x,y);
    for(let i=0;i<count;i++){
      const t=(i*.618+age*.023)%1,a=i*2.4+t*1.37,r=(.18+t*.82)*radius;
      g.globalAlpha=sin(pi*t)*.94;
      g.fillStyle=i%4?i%2?'#ff4560':'#bf123f':'#ffd682';
      g.beginPath();g.ellipse(cos(a)*r,sin(a)*r*.72+r*(t-.5)*.32,2+i%5,1.5+i%2,a+age*.16,0,2*pi);g.fill();
    }
    g.restore();
  }
  function pose(p,result){
    const n=p.age;
    if(result)return result===1?0:15;
    switch(p.pose){
      case 1:return [16,17,18,1,17,16,18,17][Math.floor((p.stride??n)/3)%8];
      case 2:return 3;
      case 3:return p.vy>5?16:p.vy< -6?21:11;
      case 4:{
        const last=p.chain===4;
        if(n<(last?6:3))return last?(p.route===3?24:p.route===2?19:2):p.chain===1?24:2;
        if(n>=(last?16:11))return last&&p.route===3?24:19;
        if(last)return p.route===3?9:p.route===2?8:7;
        if(p.chain===1)return 4;
        if(p.chain===2)return p.route===2?19:5;
        return p.route===2?10:p.route===3?20:6;
      }
      case 5:return n<3?11:n<15?10:21;
      case 6:case 13:return n<6?13:n<15?12:n<24?13:0;
      case 12:return n<6?24:n<22?9:24;
      case 11:{
        if(n<6)return 1;
        if(n>=46)return n<51?7:19;
        // Strike frames are floored in the simulation, including the 7/9-hit variations.
        const z=((n-5)*(p.kicks-1)-1)/40;
        return z%1>.69?2:[5,6,19,7,4,6,5,20][Math.floor(z)];
      }
      case Plunge:
        if(n<6)return 11;
        if(n<24)return [10,20,21,10,21,20,10,21][Math.floor(((n-5)*(p.kicks-1)-1)/18)];
        return n<29?23:24;
      case Petals:
        if(n<16)return n<8?13:24;
        if(n<24)return 11;
        if(n<104)return (n-24)%10<7?[10,20,6,10,20,7,10,20][Math.floor((n-24)/10)]:11;
        return n<115?22:n<121?21:n<126?23:24;
      case 8:case 24:return 15;
      case 7:case 14:case 15:case 16:case Suspended:return 14;
      default:return 0;
    }
  }
  function body(k,size,swap,alpha=1){
    const [x,y,w,h,c,b,len]=cells[k],s=size/len;
    const sheet=k<16?forms:steps;
    if(!sheet.naturalWidth)return;
    g.save();g.globalAlpha*=alpha;
    g.drawImage(swap?swap(sheet):sheet,x,y,w,h,(x-c)*s,(y-b)*s,w*s,h*s);g.restore();
  }
  // Render at a nominal height of 160. All motion comes from the simulation
  // clock and current cel, so seeking, rollback and mirrors need no trail state.
  function glint(x,y,r){
    g.beginPath();g.moveTo(x-r,y);
    g.quadraticCurveTo(x,y,x,y-r*1.42);g.quadraticCurveTo(x,y,x+r,y);
    g.quadraticCurveTo(x,y,x,y+r*1.42);g.quadraticCurveTo(x,y,x-r,y);
    g.fillStyle='#fff7c2';g.fill();
  }
  function chime(x,y,size,tick,sign,reduced){
    const phase=tick*.105+sign*1.7;
    g.save();g.translate(x,y);g.scale(size/160,size/160);
    g.globalCompositeOperation='lighter';
    glow(0,-2,14,'#ff980776');
    glint(3*sin(phase),-4,2.5+.9*cos(phase));
    for(let j=0;j<(reduced?1:2);j++){
      const t=((tick+sign*7+40+j*20)%40)/40;
      const r=9+12*t;
      g.globalAlpha=.88*sin(t*pi);
      g.beginPath();
      for(const a of [0,pi]){
        const mid=a+sin(phase)*.22;
        g.moveTo(r*cos(mid-.79),r*sin(mid-.79));
        g.arc(0,0,r,mid-.79,mid+.79);
      }
      g.lineWidth=2.6;g.strokeStyle='#d959145b';g.stroke();
      g.lineWidth=.88;g.strokeStyle='#ffdf88';g.stroke();
    }
    if(!reduced)for(let j=0;j<8;j++){
      const t=(tick*.021+j*.618)%1,a=j*2.4+sign*t;
      const u=(13+11*t)*cos(a),v=(12+8*t)*sin(a)-5*t;
      g.globalAlpha=sin(t*pi);
      if(j%3===0)glint(u,v,1.3+1.1*sin(pi*t));
      else{g.fillStyle='#ffab32';g.fillRect(u,v,.95,.95);}
    }
    g.restore();
  }
  function blossom(x,y,phase){
    g.save();g.translate(x,y);g.rotate(phase*.37);
    for(let i=0;i<5;i++){
      g.rotate(2*pi/5);
      g.beginPath();g.moveTo(0,0);
      g.bezierCurveTo(-4,-2,-2.7,-6.7,0,-5.2);
      g.bezierCurveTo(2.5,-6.4,3.8,-2,0,0);
      g.fillStyle=i%2?'#ee2447':'#be0d36';g.fill();
      g.strokeStyle='#ff9866';g.lineWidth=.39;g.stroke();
      g.fillStyle='#ffda6e';g.fillRect(-.38,-2.1,.76,1.7);
    }
    g.restore();
  }
  function ankleWind(p,k,size,tick,s,front){
    const points=boots[k],cell=cells[k],reduced=fx.reduced();
    const moving=p.pose===1,attack=p.pose===4||p.pose===5||p.pose===11||p.pose===Plunge;
    const low=k===15||p.pose===Suspended;
    for(let i=0;i<points.length;i+=4){
      const x=(points[i]-cell[4])*s,y=(points[i+1]-cell[5])*s;
      const dx=points[i+2]-points[i],dy=points[i+3]-points[i+1];
      const phase=tick*.088+i*.76,w=sin(phase);
      const lift=-(y*160/size),planted=!p.y&&lift<17&&!low;
      g.save();g.translate(x,y);g.scale(size/160,size/160);
      g.globalAlpha=low?.3:attack?.78:.93;
      if(front){
        // The two visible turns alternate in front of the greave.
        g.rotate(Math.atan2(dx,-dy));
        const h=Math.hypot(dx,dy)*s*160/size;
        g.globalCompositeOperation='lighter';
        glow(0,1,12,'#ff400b68');
        g.beginPath();g.moveTo(-6,6);
        g.bezierCurveTo(-6,-2,9,-1+w,6,-h*.36);
        g.bezierCurveTo(5,-h*.64,-11,-h*.55,-6,-h*.96);
        g.lineWidth=3.3;g.strokeStyle='#f7370945';g.stroke();
        g.lineWidth=.68;g.strokeStyle='#ffbf66';g.stroke();
        if(!reduced){
          glint(-3+3*w,1-w,1.65+.66*cos(phase));
          g.beginPath();g.moveTo(4,-h*.95);
          g.quadraticCurveTo(7,-h*.35,4,1);
          g.strokeStyle='#ff921785';g.lineWidth=.66;g.stroke();
        }
      }else{
        if(planted){
          g.save();g.translate(1,lift);g.scale(.86,.31);
          g.globalCompositeOperation='lighter';glow(0,0,19,'#ff6411cd');g.restore();
        }
        glow(-4,-3,18,'#ff3b283f');
        if(!low){
          const length=moving?80:attack?68:63+6*w;
          // Translucent silk, separated into a core and two vanishing edges.
          g.save();g.scale(length/60,1);
          const grad=g.createLinearGradient(-60,0,0,0);
          grad.addColorStop(0,'#ff163000');grad.addColorStop(.58,'#fe1a3a63');
          grad.addColorStop(1,'#ff982eb5');
          for(let j=0;j<(reduced?1:2);j++){
            const a=sin(phase+j*1.9),b=cos(phase+j*1.9);
            const end=-14+12*b,peak=-28+9*a;
            g.beginPath();g.moveTo(3,1-j*3);
            g.bezierCurveTo(-16,5,-19,peak,-35,-17+7*b);
            g.bezierCurveTo(-46,-10+7*a,-55,-13+6*b,-60,end);
            g.bezierCurveTo(-51,-4+6*b,-44,-2+8*a,-34,-9+b*6);
            g.bezierCurveTo(-19,peak+9,-10,9,3,1-j*3);
            g.fillStyle=grad;g.fill();
            g.lineWidth=.62;g.strokeStyle=j?'#ff6e6f72':'#ff545d8c';g.stroke();
          }
          g.globalCompositeOperation='lighter';
          g.beginPath();g.moveTo(4,3);g.bezierCurveTo(-9,4,-14,-17+6*w,-32,-12+6*w);
          g.strokeStyle=grad;g.lineWidth=2;g.stroke();
          g.strokeStyle='#ffab5288';g.lineWidth=.62;g.stroke();
          if(!reduced){
            g.beginPath();g.moveTo(-5,-5);
            g.bezierCurveTo(-30,-38+6*w,-32,-6,-58,-24-7*w);
            g.strokeStyle='#ff454889';g.lineWidth=.47;g.stroke();
          }
          g.restore();
          if(!reduced){
            for(let j=0;j<9;j++){
              const t=(tick*(moving?.032:.014)+j*.618+i*.11)%1;
              const px=(j%3===1?25:-length)*t,py=-3-17*t+6*sin(j*3+4*t);
              g.globalAlpha=.95*sin(pi*t);
              if(j<4){
                g.fillStyle=j%2?'#ff4857':'#d71938';
                g.beginPath();g.ellipse(px,py,2.9,1+.38*sin(phase+j),j+phase*.62,0,pi*2);g.fill();
                g.lineWidth=.36;g.strokeStyle='#ffb078';g.stroke();
              }else glint(px,py,1);
            }
            if(planted&&!moving&&!attack){
              g.globalAlpha=.97;
              blossom(i?23+3*w:-32+3*w,-13+3*cos(phase),phase);
            }
          }
        }
      }
      g.restore();
    }
  }
  // One continuous plait with alternating over/under highlights. Sample the
  // same curve for the metal cap and its glow to avoid detached bell tips.
  function plait(x,y,u,v,h,k,ex,ey,size,hot,tick,bell=true,charge=0){
    const reduced=fx.reduced(),weight=size*.038;
    const count=charge?(reduced?12:20):reduced?10:Math.min(35,Math.ceil(14+Math.abs(ex-x)*.055));
    let a=x,b=y,angle=0;
    g.save();g.lineCap='round';
    g.beginPath();g.moveTo(x,y);g.bezierCurveTo(u,v,h,k,ex,ey);
    if(hot){g.lineWidth=weight*(charge?1.9:2.75);g.strokeStyle='#ff18484d';g.stroke();}
    g.lineWidth=weight*1.47;g.strokeStyle='#210e21';g.stroke();
    for(let i=1;i<=count;i++){
      const t=i/count,z=1-t;
      const c=z*z*z*x+3*z*z*t*u+3*z*t*t*h+t*t*t*ex,d=z*z*z*y+3*z*z*t*v+3*z*t*t*k+t*t*t*ey;
      angle=Math.atan2(d-b,c-a);
      const r=weight*(1-.25*t),side=i%2?1:-1;
      if(charge){
        // Weave over the previous link. The highlight propagates from root to cap.
        const wave=(.5+.5*cos(t*9-tick*.115+charge))**2;
        const inlay=i%3===2;
        const l=Math.hypot(c-a,d-b)*.62+r*.29;
        g.save();g.translate((a+c)/2,(b+d)/2);g.rotate(angle);g.scale(1,side);
        g.beginPath();g.moveTo(-l,-r*.55);
        g.bezierCurveTo(-l*.42,-r*.8,l*.52,-r*.74,l,r*.55);
        g.bezierCurveTo(l*.35,r*.73,-l*.26,r*.84,-l,-r*.55);
        g.fillStyle=inlay?'#a1440b':side>0?'#542939':'#432031';g.fill();
        g.lineWidth=r*.105;g.strokeStyle=inlay?'#ffb433':'#281126';g.stroke();
        g.beginPath();g.moveTo(-l*.95,-r*.49);
        g.bezierCurveTo(-l*.1,-r*.55,l*.11,-r*.38,l*.86,r*.44);
        g.bezierCurveTo(-l*.18,r*.28,-l*.24,r*.16,-l*.95,-r*.49);
        g.fillStyle=inlay?'#ffad22':'#834232';g.fill();
        g.globalCompositeOperation='lighter';
        g.globalAlpha=inlay?.31+.69*wave:.19+.43*wave;
        if(!reduced){
          if(inlay)glow(0,0,r*1.65,'#ff62077d');
          else if(wave>.6)glow(0,0,r*1.85,'#ff761297');
        }
        g.beginPath();g.moveTo(-l*.76,-r*.4);
        g.quadraticCurveTo(-.22*l,-r*.36,l*.46,r*.1);
        g.strokeStyle=inlay?'#ffe377':'#f17f56';g.lineWidth=r*(inlay?.245:.123);g.stroke();
        g.restore();
        a=c;b=d;
        continue;
      }
      g.fillStyle=i%6===0?'#e5a044':i%2?'#60343c':'#452536';
      g.beginPath();g.ellipse((c+a)/2,(d+b)/2,Math.hypot(c-a,d-b)*.62+r*.22,r*.63,angle+side*.23,0,pi*2);g.fill();
      if(!reduced){
        g.fillStyle=hot?'#ffbd71':'#af7570';
        g.beginPath();g.ellipse((c+a)/2,(d+b)/2-r*.35,r*.55,r*.14,angle+side*.43,0,pi*2);g.fill();
      }
      a=c;b=d;
    }
    if(!bell){g.restore();return;}
    if(hot)glow(ex,ey,size*.145,charge?'#ff8519ae':'#ff8c32ee');
    const swing=angle-pi/2+.22*sin(tick*.21);
    if(charge&&!reduced){
      g.save();g.translate(ex,ey);g.rotate(swing);g.scale(size/160,size/160);
      const flutter=4*sin(tick*.13+charge);
      g.beginPath();g.moveTo(0,6);g.bezierCurveTo(-4,21,-21,7+flutter,-31,17+flutter);
      g.bezierCurveTo(-15,11+flutter,-7,28,0,6);
      g.fillStyle='#e81436af';g.fill();g.strokeStyle='#ff66588f';g.lineWidth=.67;g.stroke();
      g.restore();
    }
    stamp(6,ex,ey,size*.10,size*.17,swing);
    if(charge)chime(ex,ey,size,tick,charge,reduced);
    g.restore();
  }
  function actor(p,o,tick,size,result,swap,jump,live){
    const k=pose(p,result),n=p.age,cell=cells[k],s=size/cell[6];
    const rootX=(cell[7]-cell[4])*s,rootY=(cell[8]-cell[5])*s;
    const spinning=!result&&(p.pose===Petals||p.pose===11||p.pose===4&&p.chain===4);
    const charged=!result&&p.bells===4;
    const hot=!result&&(charged||spinning||p.ringPower&&[6,12,13,Plunge].includes(p.pose));
    const bind=!result&&o.tether>0;
    const casting=!result&&[6,12,13].includes(p.pose)&&n>=5&&n<25;
    const reachLimit=p.pose===13?390:360;
    const wrap=!result&&p.pose===Petals&&(n<18||n>=98&&n<124);
    let ox=(o.x-p.x)*p.dir,oy=(p.y-o.y)*jump-size*.46;
    const step=!result&&p.pose===4?sin(pi*cl(n/(p.chain===4?23:15)))*13:0;
    const rise=!result&&p.pose===Petals&&n>=19&&n<110;
    const space=p.dir>0?1000-o.x:o.x;
    const side=rise&&space>size*.78&&Math.floor((n-19)/10)%2;
    const shift=side?ox+size*.53:step;
    if(rise&&!fx.reduced()&&space>size*.78&&n>=29&&n<100){
      const phase=(n-29)%10;
      if(phase<6){
        const d=phase/6;
        g.save();g.translate(ox,-size*.49);
        g.scale(side?1:-1,1);
        stamp(1,size*(d-.5),-size*.3*sin(pi*d),size*1.72,size*.43,.54*(d-.5),.84*(1-d));
        petals(0,0,tick,size*.68,11);
        g.restore();
      }
    }
    g.save();g.translate(shift,0);
    if(side)g.scale(-1,1);
    ox=(ox-shift)*(side?-1:1);
    if(!result&&p.pose===0)g.scale(1,1+.007*sin(tick*.088));
    if(rise&&!fx.reduced()){
      for(let i=2;i>0;i--){g.save();g.translate(-i*23,7*i);body(k,size,swap,.22/i);g.restore();}
    }
    for(const sign of [-1,1]){
      const phase=tick*.082+sign*.9,w=sin(phase);
      const reach=(p.pose===1?.96:.54)+w*.08+sign*.13;
      const endX=rootX-size*reach,endY=Math.min(-size*.08,rootY+size*((p.pose===1?.21:.63)+sign*.1+.085*cos(phase)));
      let x=endX,y=endY,bend=0;
      if(spinning){
        const z=n*.22+sign*1.88;
        x=rootX+cos(z)*size*.72;y=Math.min(-size*.12,rootY+size*(.15+.48*sin(z)));
        bend=sin(z)*size*.45;
      }
      let t=0;
      if(bind||wrap){t=1;x=ox;y=oy+sign*size*.058;}
      else if(casting){
        t=cl((n-5)/8)*cl((25-n)/10);
        x+=(Math.min(reachLimit,Math.max(64,ox))-x)*t;
        y+=((p.pose===12?-size*.09:oy)+sign*8-y)*t;
      }
      if(k===15){x=-size*(sign>0?.66:.37);y=-5;}
      const arc=sign*size*(p.pose===12?.06:.33);
      plait(rootX,rootY,rootX-size*.51+bend,rootY+size*.13+arc*t,
        x*(1-t)+t*(x*.65),y-size*.21*(1-t)+arc*t,x,y,size,hot||t>.4,tick,!bind&&!wrap,charged?sign:0);
    }
    if(charged)ankleWind(p,k,size,tick,s,false);
    body(k,size,swap);
    if(charged)ankleWind(p,k,size,tick,s,true);
    if(!result){
      if(casting&&n>=10&&!bind)stamp(4,Math.min(reachLimit,Math.max(64,ox)),p.pose===12?-size*.09:oy,90,90,n*.08,cl((22-n)/9));
      if(cell.length===11&&[4,5,11,Plunge,Petals].includes(p.pose)){
        const x=(cell[9]-cell[4])*s,y=(cell[10]-cell[5])*s;
        const age=p.pose===4?live-(p.chain===4?6:3):n;
        const alpha=p.pose===4?cl((age+1)/2)*cl(((p.chain===4?11:8)-age)/4):1;
        const heavy=spinning||p.pose===Plunge;
        g.save();g.translate(x,y);g.globalAlpha*=alpha;
        if(k===9||k===4){
          stamp(8,-size*.57,0,size*1.61,size*.35,.02,heavy?.95:.64);
        }else if([7,8,20,22].includes(k)){
          const high=k===8||k===22;
          g.rotate(high?-pi*.42:.06);
          stamp(0,-size*.42,0,size*1.15,size*(high?1.31:1.04),pi,.91);
          if(!fx.reduced())stamp(0,-size*.39,0,size*1.04,size*.91,pi+.13,.46);
        }else{
          const plunge=k===21||k===23;
          g.rotate(plunge?.93:k===10?-.22:0);
          stamp(1,-size*.29,0,size*.7,size*.28,0,.87);
        }
        glow(0,0,heavy?42:26,'#ffb437c0');
        if(heavy)petals(0,0,tick,50,10);
        g.restore();
      }
      if(p.pose===Plunge&&n>=23)stamp(5,65,-41,228,130,0,cl((36-n)/8));
    }
    g.restore();
  }
  function scene(p,o,tick,floor,size,front,jump){
    const n=p.age;
    g.save();g.translate(p.x,floor);g.scale(p.dir,1);
    const x=(o.x-p.x)*p.dir,y=-o.y*jump-size*.46;
    if(front&&(o.tether||p.pose===Petals&&(n<18||n>=98&&n<124))){
      for(const sign of [-1,1]){
        const end=x+sign*size*.18,sy=y+sign*9;
        plait(x-sign*size*.17,sy,x,sy+sign*14,x+sign*13,sy-6,end,sy,size,true,tick);
      }
      stamp(4,x,y,114,58,.02,.49);
    }
    if(p.pose===Petals){
      const fade=cl(n/12)*cl((142-n)/14);
      if(!front){
        const r=size*(1.46+.36*sin(n*.026));
        glow(x,y,210,'#ce00338a');
        stamp(3,x,y,r,r,n*.022,fade*.63);
        stamp(8,x,y,r*1.24,r*1.24,-n*.057,fade*.58);
        stamp(3,x,-3,size*2.6,size*.44,0,fade*.87);
        petals(x,y,tick,214,35);
      }else if(n>=117){
        const t=cl((n-117)/12);
        const a=cl((142-n)/15);
        stamp(1,x,-(1-t)*205-64,384,121,pi/2,a);
        if(n>=124){
          stamp(5,x,-102,354,257,0,a);
          stamp(4,x,0,150+30*(n-124),42+7*(n-124),0,a);
          if(p.ringPower&&n>=130)stamp(3,x,-102,282,282,.26,a*.81);
          petals(x,-68,n,182,30);
        }
      }
    }
    g.restore();
  }
  function impact(p,a,x,y,size,tick){
    const n=tick-p.hit;if(p.hit<0||n<0||n>10)return;
    const heavy=p.impact===Arena.Impact.critical||p.damage>=18;
    const r=heavy?135:75,alpha=cl((11-n)/8);
    g.save();g.translate(x,y-size*(a.pose===12||a.pose===4&&a.route===3&&p.blow===4?.16:.49));
    g.globalAlpha*=alpha;
    stamp(4,0,0,r+n*5,r+n*5,n*.042,p.blocked?.89:.55);
    if(!p.blocked){
      stamp(2,0,0,r,r,n*.045,.94);
      petals(0,0,n,r*.56,heavy?14:6);
    }
    g.restore();
  }
  function label(p){
    if(p.pose===4&&p.chain===4)return names[p.route];
    return ({6:'双铃牵月',12:'绊月',11:'惊鸿连环腿',[Plunge]:'惊鸿俯踢',13:'万铃葬花',[Petals]:'万铃葬花'})[p.pose];
  }
  return {loaded,actor,scene,impact,label,forms,steps};
}
