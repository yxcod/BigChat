'use strict';
// Mirrors Arena.cpp. Only solo play resolves combat locally. Online previews reuse movement only.
const Arena = (() => {
  const L=1, R=2, LEGACY_GUARD=4, JUMP=8, HIT=16, SKILL=32, UP=64, LOW=128, ALT=256, ULT=512;
  const IDLE=0, WALK=1, GUARD=2, AIR=3, PUNCH=4, KICK=5, SPECIAL=6, HURT=7, DOWN=8,
    RISING=9, SWEEP=10, BURST=11, SECRET=12, FINISHER=13, LAUNCHED=14, STUNNED=15, TIRED=16;
  const rate=60, countdown=rate*2, endTick=countdown+90*rate, intermission=90;
  const pressureLimit=4, pressureWindow=rate*3/4, fatigueTicks=rate/2;
  const Dash=1, Bolt=2, Wave=3, Armor=4, Haste=5, Fury=6, Regen=7, Storm=8;
  const casts=[SPECIAL,BURST,SECRET,FINISHER];
  const DRAGON=17,WHEEL=18,TRAPPED=19,ECLIPSE=20,SEALED=21,LIFTED=22;
  const reversalTicks=16,wheelBuffer=1024,wheelSpeed=13,trapTicks=90,eclipseHit=38,eclipseDuration=54;
  const REELING=23,KNOCKED=24,comboDamage=[0,9,10,12,20],linkWindow=rate/2;
  const FROZEN=25,ROOTED=26,ICE_LIFT=27;
  const PULLED=28,VOLLEY=29,ORBIT=30,Rage=9,Hook=10,Slam=11;
  // Arena units, independent of viewport and visual scale. The 64-unit
  // minimum separation represents two body radii. Mirror Arena.h.
  const bodyRadius=32, hammerRadius=25, hammerCenter=153;
  const variants={
    [KICK]:{start:2,end:16,reach:125},
    [RISING]:{start:4,end:13,reach:105},
    [SWEEP]:{start:5,end:12,reach:139}
  };
  const crag={PULLED,VOLLEY,ORBIT,Rage,bodyRadius,hammerRadius,variants,
    variantReach:(p,move)=>p.cragKit&&p.cragReach===crag.reach?122+hammerRadius+bodyRadius:move.reach,
    reach:hammerCenter+hammerRadius+bodyRadius,legacyReach:145,
    firstFrame:chain=>chain===4?8:5,activeFrames:5};
  const frost={FROZEN,ROOTED,ICE_LIFT,stormTicks:120,stormInterval:15};
  const frostDamage=[0,8,9,10,18],rebounds=[12,9,7,5,3];
  const blaze={DRAGON,WHEEL,TRAPPED,ECLIPSE,SEALED,LIFTED,REELING,KNOCKED,eclipseHit,eclipseDuration};
  // xorshift32 mirrors the match on the server, including on rollback.
  function openString(f,match){
    let x=match.strikeSeed;
    x^=x<<13;x^=x>>>17;x^=x<<5;
    match.strikeSeed=x>>>0;
    if(f.cragKit){
      f.chain=1;
      f.route=1+match.strikeSeed%3;
    }else if(f.iceKit){
      f.chain=1;
      f.route=match.strikeSeed<0x80000000?1:match.strikeSeed<0xc0000000?2:3;
    }else f.chain=match.strikeSeed<3006477107?1:-1;
  }
  const bound=p=>p===PULLED||p===TRAPPED||p===SEALED||p===FROZEN||p===ROOTED;
  const controlled=p=>bound(p)||p===LIFTED||p===LAUNCHED||p===STUNNED||p===REELING||p===KNOCKED||p===ICE_LIFT;
  // Power is speed, wave radius or buff duration. Control is stun ticks or negative launch speed.
  const moveSpec=(name,kind,damage,power,control,cooldown=0)=>({name,kind,damage,power,control,cooldown});
  // Rooms hosted by pre-pearl servers still simulate the original moves.
  const legacyIce=[moveSpec('冰魄',Bolt,18,11,0,180),moveSpec('霜环',Wave,16,182,-10,240),
    moveSpec('凝冰刺',Dash,16,12,38),moveSpec('极寒封界',Bolt,32,17,96)];
  const legacyCrag=[moveSpec('崩山',Wave,18,160,-12,300),moveSpec('撼地',Dash,16,11,34,360),
    moveSpec('裂岩震',Wave,15,242,0),moveSpec('金刚不坏',Armor,0,360,0)];
  const movesFor=f=>f.id===2&&!f.cragKit?legacyCrag:f.id===1&&!f.iceKit?legacyIce:heroes[f.id].moves;
  const heroes=[
    {file:'blaze',name:'赤霄',role:'强攻',style:'突进爆发高，远程牵制弱',color:'#ff7744',hp:265,speed:5,punch:11,tempo:16,
      moves:[moveSpec('炎突',Dash,22,15,0,180),
             moveSpec('焰轮',Wave,18,170,30,270),
             moveSpec('赤焰波',Bolt,18,12,0),
             moveSpec('天火燎原',Dash,53,26,-13,0)],
      ultimate:'长距离突进击飞'},
    {file:'frost',name:'凌霜',role:'控场',style:'回珠减速，冰雨冻结带印目标',color:'#4fdcff',hp:280,speed:5,punch:9,tempo:16,
      moves:[moveSpec('回旋冰珠',Bolt,18,16,0,180),
             moveSpec('霜环',Wave,16,182,20,240),
             moveSpec('弹冰珠',Bolt,8,7,0),
             moveSpec('寒魄冰雨',Storm,5,162,0)],
      ultimate:'冰雨减速 80%，叠加回珠印记时冻结'},
    {file:'crag',name:'玄岳',role:'重装',style:'双锤牵引，眩晕重砸',color:'#ffba45',hp:295,speed:4,punch:12,tempo:24,
      moves:[moveSpec('回星引',Hook,8,480,60,300),
             moveSpec('双星撼岳',Slam,22,206,0,360),
             moveSpec('回星引',Hook,8,480,60),
             moveSpec('怒岳真身',Rage,0,300,0)],
      ultimate:'狂暴 5 秒 · 普攻翻倍，防御免伤'},
    {file:'jade',name:'飞岚',role:'疾速',style:'快步连拳，血少单击轻',color:'#48edac',hp:260,speed:7,punch:10,tempo:12,
      moves:[moveSpec('穿风',Dash,22,19,0,132),
             moveSpec('风刃',Bolt,18,16,0,195),
             moveSpec('回旋岚',Wave,23,165,-11),
             moveSpec('风行无影',Haste,0,420,0,0)],
      ultimate:'7 秒加速与快速连拳'},
    {file:'volt',name:'紫电',role:'爆发',style:'攻击凶猛，身板最脆',color:'#c081ff',hp:250,speed:6,punch:12,tempo:17,
      moves:[moveSpec('雷闪',Dash,21,17,24,186),
             moveSpec('电弧',Bolt,19,18,0,252),
             moveSpec('轰雷阵',Wave,23,195,-12),
             moveSpec('超载雷暴',Fury,0,390,0,0)],
      ultimate:'6.5 秒伤害提高一半'},
    {file:'tide',name:'逐浪',role:'续航',style:'攻守平衡，追击速度慢',color:'#35dbdc',hp:275,speed:4,punch:10,tempo:17,
      moves:[moveSpec('潮汐',Bolt,17,9,-10,195),
             moveSpec('逐流',Dash,20,14,0,216),
             moveSpec('镇海印',Wave,19,192,42),
             moveSpec('沧海归元',Regen,0,360,0,0)],
      ultimate:'6 秒内回复最多 60 生命'},
    {file:'petal',name:'绯音',role:'牵制',style:'擅长中距控制，拳力较弱',color:'#ff82b7',hp:270,speed:6,punch:9,tempo:15,
      moves:[moveSpec('落樱',Wave,17,215,28,204),
             moveSpec('飞花',Bolt,16,13,0,198),
             moveSpec('蝶舞步',Dash,18,17,-10),
             moveSpec('花雨迷阵',Wave,37,354,78,0)],
      ultimate:'大范围眩晕 1.3 秒'}
  ];
  const durations=[0,0,0,0,0,21,30,8,0,26,23,30,30,38,0,0,0,36,30,0,eclipseDuration];
  function duration(f){
    if(f.cragKit){
      if(f.pose===SPECIAL||f.pose===SECRET)return 37;
      if(f.pose===BURST)return 34;
      if(f.pose===FINISHER)return 14;
      if(f.pose===VOLLEY)return 33;
      if(f.pose===ORBIT)return 120;
    }
    if(f.pose===PUNCH)return Math.abs(f.chain)===4?26:f.buff===Haste?10:heroes[f.id].tempo;
    if(f.pose===HURT&&Math.abs(f.blow)===3)return 12;
    return controlled(f.pose)?f.lock:durations[f.pose]||0;
  }
  function canUlt(f,trapped=false){
    return f.buff!==Rage&&!f.fatigue&&f.rage===100&&!f.y&&(!duration(f)||(f.pose===PUNCH&&f.connected)||(f.pose===WHEEL&&trapped))&&
      (movesFor(f)[3].kind!==Bolt||f.orb<0);
  }
  const clamp=x=>Math.max(48,Math.min(952,x));
  const retreatSpeed=f=>Math.max(1,Math.floor(heroes[f.id].speed/3));
  const walkSpeed=f=>heroes[f.id].speed+(f.buff===Haste?3:0);
  const axis=keys=>Number(!!(keys&R))-Number(!!(keys&L));
  function travel(f,speed,tick){
    if(!f.mark&&!f.chill)return speed;
    return Math.floor(speed*(tick%5+1)/5)-Math.floor(speed*(tick%5)/5);
  }
  function groundVelocity(f){
    if(f.pose===GUARD)return -f.dir*retreatSpeed(f)*(f.mark||f.chill ? .2 : 1);
    return f.pose===WALK?walkSpeed(f)*axis(f.held)*(f.mark||f.chill ? .2 : 1):0;
  }
  const boost=(f,damage)=>f.buff===Fury?Math.floor(damage*1.5):damage;
  function fighter(id,x,dir){
    const hp=heroes[id].hp;
    return {id,x,dir,y:0,vy:0,hp,maxHp:hp,pose:IDLE,age:0,cool:0,orb:-1,orbDir:1,
      rage:0,altCool:0,orbSlot:0,orbDamage:0,buff:0,buffLeft:0,lock:0,resist:0,canUlt:false,
      pressure:0,pressureUntil:0,fatigue:0,blocked:false,reversal:0,chain:0,linkUntil:0,blow:0,
      cragKit:id===2,cragReach:id===2?crag.reach:0,destination:0,charged:0,reflect:-1,iceKit:id===1,route:0,orbY:0,orbVy:0,bounces:0,touched:0,returning:0,
      mark:0,chill:0,storm:0,zone:0,iced:0,
      held:0,pressed:0,lastInput:0,hit:-1,damage:0,connected:false,buffered:0,expires:0};
  }
  function pose(p,value){
    if(p.pose!==value){p.pose=value;p.age=0;p.connected=false;}
  }
  function move(f,dir,match){
    const {tick,combos}=match;
    const moves=movesFor(f);
    f.age++;
    if(f.blow&&tick-f.hit>32)f.blow=0;
    if(tick>f.pressureUntil)f.pressure=0;
    if(f.fatigue)f.fatigue--;
    if(f.cool)f.cool--;
    if(f.altCool)f.altCool--;
    if(f.resist)f.resist--;
    if(f.buffLeft){
      f.buffLeft--;
      if(f.buff===Regen&&f.buffLeft%30===0)f.hp=Math.min(f.maxHp,f.hp+5);
      if(!f.buffLeft)f.buff=0;
    }
    if(tick-f.lastInput>24)f.held=0;
    let keys=(f.held&~ULT)|f.pressed;
    f.pressed=0;
    if(f.storm)f.storm--;
    if(f.iceKit&&f.orb>=0)flyPearl(f);
    else if(f.orb>=0){
      const speed=!f.id&&f.orbSlot===1?wheelSpeed:moves[f.orbSlot].power;
      f.orb+=speed*f.orbDir;
      if(f.orb<0||f.orb>1000)f.orb=-1;
    }
    // Spend exactly 16 ticks travelling, independent of the initial distance.
    if(f.pose===PULLED){
      f.x+=Math.trunc((f.destination-f.x)/(17-f.age));
      if(f.age===16){f.lock-=16;pose(f,STUNNED);}
    }
    if(duration(f)&&f.age>=duration(f))pose(f,IDLE);
    if(f.fatigue){
      f.buffered=0;
      if(!duration(f))pose(f,TIRED);
    }else if((keys&ULT)&&canUlt(f)){
      f.dir=dir;f.buffered=f.rage=0;pose(f,FINISHER);
      const ult=moves[3];
      if(ult.kind===Rage||(ult.kind>=Armor&&ult.kind<=Regen)){f.buff=ult.kind;f.buffLeft=ult.power;}
    }else if(!duration(f)){
      if(f.buffered&&tick<=f.expires)keys=(keys&~(UP|LOW))|f.buffered;
      f.buffered=0;
      f.dir=dir;
      const back=dir>0?L:R;
      if(!f.y&&(keys===back||keys===LEGACY_GUARD)){
        pose(f,GUARD);
        f.x-=dir*travel(f,retreatSpeed(f),tick);
      }else{
        if(!f.y&&(keys&JUMP))f.vy=16;
        const air=f.y||f.vy;
        const dx=axis(keys);
        f.x+=travel(f,walkSpeed(f),tick)*dx;
        const action=keys&SKILL?(keys&LOW?2:0):keys&ALT?1:-1;
        // Direction selects the move. Its button owns the timer and duration.
        const button=action===1?1:0;
        const cool=button===1?'altCool':'cool';
        const skill=moves[action];
        const wheel=combos&&!f.id&&action===1&&(keys&wheelBuffer);
        if(f.cragKit&&action===1&&!f.altCool){
          pose(f,f.buff===Rage?ORBIT:air?VOLLEY:BURST);
          if(f.pose===VOLLEY){f.y=Math.max(16,f.y);f.vy=0;}
          f.altCool=moves[1].cooldown;
        }else if(!air&&skill&&!f[cool]&&(f.orb<0||(!wheel&&skill.kind!==Bolt))){
          const dragon=combos&&!f.id&&action===0&&(keys&UP);
          pose(f,wheel?WHEEL:dragon?DRAGON:casts[action]);
          if(f.cragKit)f.charged=Number(f.buff===Rage);
          f[cool]=moves[button].cooldown;
        }else if(keys&HIT){
          pose(f,air?KICK:keys&UP?RISING:keys&LOW?SWEEP:PUNCH);
          if((!f.id||f.iceKit||f.cragKit)&&f.pose===PUNCH&&match.strikeSeed){
            if(tick<=f.linkUntil)f.chain+=Math.sign(f.chain);
            else openString(f,match);
            f.linkUntil=0;
          }
        }
        else pose(f,air?AIR:dx?WALK:IDLE);
      }
    }else if(f.pose===ORBIT){
      f.x+=axis(keys)*travel(f,2,tick);
    }else if(f.pose===PUNCH&&Math.abs(f.chain)>1&&f.age<=3){
      f.x+=4*f.dir;
    }else if(f.pose===REELING&&f.age>=6&&f.age<16){
      f.x-=(16-f.age)*f.dir;
    }else if(f.pose===DRAGON){
      if(f.age===4)f.vy=15;
      if(f.age<=7&&!f.connected)f.x+=5*f.dir;
    }else if(f.pose===WHEEL&&f.age===9){
      f.orbSlot=1;f.orbDir=f.dir;f.orb=f.x+50*f.dir;f.orbDamage=10;
    }else if(f.pose===KICK)f.x+=4*f.dir;
    else if(f.pose===LAUNCHED&&f.age<12)f.x-=5*f.dir;
    else if(casts.includes(f.pose)){
      const skill=moves[casts.indexOf(f.pose)];
      if(skill.kind===Dash&&f.age>=4&&f.age<=17&&!f.connected)f.x+=skill.power*f.dir;
      if(skill.kind===Bolt&&f.age===9){
        f.orbSlot=casts.indexOf(f.pose);f.orbDir=f.dir;f.orb=f.x+50*f.dir;
        f.orbDamage=boost(f,skill.damage);
        if(f.iceKit){
          f.orbY=f.orbSlot?68:78;f.orbVy=f.orbSlot?-7:0;
          f.bounces=f.touched=f.returning=0;
        }
      }
    }
    if(f.mark)f.mark--;
    if(f.chill)f.chill--;
    if(f.chain&&f.pose!==PUNCH&&(f.pose>WALK||tick>f.linkUntil))f.chain=f.linkUntil=0;
    f.x=clamp(f.x);
    if(f.pose!==VOLLEY&&(f.vy||f.y)){
      f.y=Math.max(0,f.y+f.vy);
      f.vy=f.y?f.vy-1:0;
    }
  }
  // Predict animation and travel only, never hits or a round result. Keep
  // opponents near the received position and respect the normal body spacing.
  function previewStep(match,seat,advanceOpponent){
    const [a,b]=match.fighters,d=a.x<=b.x?1:-1;
    const me=match.fighters[seat],other=match.fighters[1-seat],dir=seat?-d:d;
    match.tick++;
    move(me,dir,match);
    if(advanceOpponent)move(other,-dir,match);
    if(me.y<85&&other.y<85&&Math.abs(me.x-other.x)<64){
      me.x=clamp(other.x-dir*64);
    }
  }
  function hammerContact(f,o,dx,dy){
    const n=f.age;
    if(f.pose===VOLLEY){
      if((n!==11&&n!==24)||Math.abs(dx-121-Math.floor(f.y*106/100))>88||o.y>90)return;
      const launch=n===24&&f.connected;
      if(n===11)f.connected=true;
      return {damage:n===11?10:14,effect:VOLLEY,control:launch?-16:0};
    }
    if(f.pose===ORBIT){
      if(n%24===1&&Math.abs(dx)<=177&&Math.abs(dy)<124)
        return {damage:o.pose===STUNNED?10:5,effect:ORBIT};
      return;
    }
    if(f.connected||dx<0)return;
    const moves=heroes[2].moves;
    if((f.pose===SPECIAL||f.pose===SECRET)&&n===17&&dx<=moves[0].power&&o.y<110){
      f.connected=true;
      return {damage:moves[0].damage,effect:PULLED,control:f.charged?90:moves[0].control,destination:clamp(f.x+f.dir*(f.charged?124:104))};
    }
    if(f.pose===BURST&&n===15&&dx<=moves[1].power&&o.y<90){
      f.connected=true;
      return {damage:moves[1].damage*(o.pose===STUNNED?2:1),effect:BURST};
    }
    const start=crag.firstFrame(f.chain);
    if(f.pose===PUNCH&&n>=start&&n<start+crag.activeFrames&&dx<=f.cragReach&&Math.abs(dy)<125){
      f.connected=true;
      const control=f.chain!==4?0:f.route===1?26:f.route===2?-15:32;
      return {damage:(f.chain===4?22:heroes[2].punch)*(f.buff===Rage?2:1),normal:true,crag:true,
        control,effect:PUNCH,blow:f.chain,route:f.route};
    }
  }
  function contact(f,o){
    const dx=(o.x-f.x)*f.dir,dy=o.y-f.y,hero=heroes[f.id],moves=movesFor(f);
    if(f.cragKit&&(f.pose===PUNCH||f.pose===SPECIAL||f.pose===SECRET||
        f.pose===BURST||f.pose===VOLLEY||f.pose===ORBIT))
      return hammerContact(f,o,dx,dy);
    if(f.pose===ECLIPSE&&f.age===eclipseHit&&o.pose===SEALED)return {damage:80,effect:ECLIPSE};
    if(!f.iceKit&&f.orb>=0&&Math.abs(f.orb-o.x)<42&&o.y<80){
      f.orb=-1;
      if(!f.id&&f.orbSlot===1)return {damage:10,control:trapTicks,effect:WHEEL};
      return {damage:f.orbDamage,control:moves[f.orbSlot].control};
    }
    if(f.connected)return;
    if(f.pose===DRAGON&&f.age>=4&&f.age<=11&&dx>=0&&dx<=122&&dy>=-68&&dy<=140){
      f.connected=true;
      return {damage:26,control:-f.vy,effect:DRAGON,height:f.y};
    }
    let damage=0,control=0;
    const skill=moves[casts.indexOf(f.pose)];
    if(skill){
      if(f.age<6||f.age>18)return;
      if(skill.kind===Dash&&dx>=0&&dx<=124&&o.y<100)damage=skill.damage;
      if(skill.kind===Wave&&Math.abs(dx)<=skill.power&&o.y<125)damage=skill.damage;
      if(damage&&f.iceKit&&f.pose===BURST){
        f.connected=true;
        return {damage,control:skill.control,effect:BURST};
      }
      control=skill.control;
    }else if(dx>=0){
      const start=Math.abs(f.chain)===4?6:3;
      if(f.iceKit&&f.pose===PUNCH&&f.chain&&f.age>=start&&f.age<=start+4&&
          dx<=(f.route===3?155:130)&&Math.abs(dy)<(f.route===2?145:85)){
        f.connected=true;
        const lock=f.chain===4?(f.route===2?32:24):0;
        return {damage:frostDamage[f.chain],control:lock,normal:true,effect:PUNCH,blow:f.chain,route:f.route};
      }
      if(f.pose===PUNCH&&f.age>=start&&f.age<=start+4&&dx<=108&&Math.abs(dy)<80){
        if(f.chain&&o.pose!==GUARD){
          f.connected=true;
          const lock=f.chain===4?24:f.chain===-4?32:0;
          return {damage:comboDamage[Math.abs(f.chain)],control:lock,normal:true,effect:PUNCH,blow:f.chain};
        }
        damage=hero.punch;
      }
      const variant=variants[f.pose];
      if(variant&&f.age>=variant.start&&f.age<=variant.end&&dx<=crag.variantReach(f,variant)){
        if(f.pose===KICK&&dy>=-145&&dy<=70)damage=14;
        if(f.pose===RISING&&dy<=150){damage=16;control=-11;}
        if(f.pose===SWEEP&&o.y<28)damage=13;
      }
    }
    if(!damage)return;
    f.connected=true;
    return {damage:f.buff===Rage?damage*2:boost(f,damage),control,normal:f.pose===PUNCH};
  }
  function takeHit(f,hit,away,tick){
    if(!hit||!f.hp)return;
    f.hit=tick;
    const bell=f.pose===GUARD&&f.buff===Rage;
    f.blocked=f.pose===GUARD&&(bell||hit.effect!==PULLED||hit.control!==90);
    if(bell){f.damage=f.blow=0;return;}
    f.blow=f.blocked?0:hit.blow||0;
    const damage=f.buff===Armor?Math.ceil(hit.damage/2):hit.damage;
    f.damage=f.blocked?Math.max(1,Math.floor((damage*15+50)/100)):damage;
    if(hit.effect!==ORBIT&&hit.effect!==PULLED&&hit.effect!==VOLLEY&&
       !(hit.normal&&hit.crag&&f.pose===STUNNED)&&f.buff!==Armor&&!bound(f.pose)&&(f.blocked||(hit.effect!==WHEEL&&hit.effect!==DRAGON)))
      f.x=clamp(f.x+away*(f.blocked?4:!hit.crag&&hit.route===3&&hit.blow===3?-32:hit.blow?10:20));
    f.hp=Math.max(0,f.hp-f.damage);
    if(!f.hp){pose(f,DOWN);return;}
    if(hit.effect===ORBIT||(f.blocked&&!(hit.effect===VOLLEY&&hit.control&&!f.resist)))return;
    f.chain=f.linkUntil=0;
    f.pressure=0;
    const pursuit=!hit.crag&&hit.route===2&&f.pose===ICE_LIFT&&hit.blow>=3;
    if(f.buff===Armor||f.pose===FINISHER||f.pose===ECLIPSE||(controlled(f.pose)&&!pursuit))return;
    if(hit.route===2&&((!hit.crag&&hit.blow===2)||hit.blow===3)&&!f.resist){
      f.vy=hit.crag?8:hit.blow===2?10:5;f.lock=23;
      pose(f,ICE_LIFT);f.age=0;
      return;
    }
    if(hit.control&&!f.resist){
      f.rage=Math.max(0,f.rage-15);
      if(hit.effect===PULLED){
        f.y=f.vy=0;f.destination=hit.destination;f.lock=16+hit.control;pose(f,PULLED);
      }else if(hit.effect===VOLLEY||(hit.crag&&hit.route===2)){
        f.dir=-away;f.vy=-hit.control;f.lock=36;pose(f,LAUNCHED);
      }else if(hit.crag){
        f.dir=-away;f.lock=hit.control;
        if(hit.route===3)f.y=f.vy=0;
        pose(f,hit.route===3?KNOCKED:REELING);
      }else if(hit.effect===PUNCH||hit.effect===BURST){
        f.dir=-away;f.lock=hit.control;
        const slam=hit.blow<0||hit.route===2;
        if(slam||hit.route===3)f.y=f.vy=0;
        pose(f,hit.route===3?ROOTED:slam?KNOCKED:REELING);
      }else if(hit.effect===WHEEL){
        f.y=f.vy=0;f.lock=trapTicks;pose(f,TRAPPED);
      }else if(hit.effect===DRAGON){
        f.dir=-away;f.y=hit.height+28;f.vy=-hit.control;f.lock=0;
        for(let h=f.y,v=f.vy;h>0;h+=v--)f.lock++;
        pose(f,LIFTED);
      }else if(hit.control<0){
        f.dir=-away;f.vy=-hit.control;f.lock=2*f.vy+3;pose(f,LAUNCHED);
      }else{f.lock=hit.control;pose(f,STUNNED);}
      f.resist=f.lock+60;
    }else if(f.resist<=48){
      pose(f,HURT);f.age=0;
    }
  }
  function pressureOnBlock(attacker,target,tick){
    if(target.hit!==tick||attacker.pose===ORBIT)return;
    if(!target.blocked){attacker.pressure=0;return;}
    if(++attacker.pressure<pressureLimit){
      attacker.pressureUntil=tick+pressureWindow;
      return;
    }
    attacker.pressure=attacker.buffered=0;
    attacker.fatigue=fatigueTicks;
    // Exhaustion starts now. Let the blocking contact frame and recovery play.
    if(attacker.pose===PUNCH&&Math.abs(attacker.chain)===4&&attacker.connected)return;
    if(!controlled(attacker.pose))pose(attacker,TIRED);
  }
  function flyPearl(f){
    if(f.returning){
      const speed=f.orbSlot===2?34:16;
      if(Math.abs(f.orb-f.x)<=speed){f.orb=-1;return;}
      f.orbDir=f.orb<f.x?1:-1;
      f.orb+=speed*f.orbDir;
      if(f.orbSlot===2)f.orbY=Math.min(78,f.orbY+12);
      return;
    }
    f.orb+=heroes[1].moves[f.orbSlot].power*f.orbDir;
    if(f.orbSlot===2){
      f.orbY+=f.orbVy--;
      if(f.orbY<=14){
        f.orbY=14;f.touched=0;
        if(f.bounces===rebounds.length)f.returning=1;
        else f.orbVy=rebounds[f.bounces++];
      }
    }
    if(f.orb<=0||f.orb>=1000){
      f.orb=Math.max(0,Math.min(1000,f.orb));f.returning=1;f.touched=0;
    }
  }
  // Persistent hits don't interrupt the target on every pulse.
  function pulseDamage(o,damage,tick){
    o.blocked=o.pose===GUARD;
    if(o.blocked&&o.buff===Rage)damage=0;
    if(o.buff===Armor)damage=Math.ceil(damage/2);
    if(o.blocked&&damage)damage=Math.max(1,Math.floor((damage*15+50)/100));
    o.damage=damage;o.blow=0;o.hit=tick;
    o.hp=Math.max(0,o.hp-damage);
    if(!o.hp)pose(o,DOWN);
  }
  // Intercept before projectile contact, including ice returns and the fire wheel.
  function intercept(f,o,tick){
    if(f.pose!==ORBIT||o.orb<0||Math.abs(f.x-o.orb)>160||Math.abs((o.iceKit?o.orbY:75)-f.y-70)>128)return;
    o.orb=-1;
    f.reflect=tick;
    if(!f.connected){f.connected=true;pulseDamage(o,6,tick);}
  }
  function iceContacts(f,o,tick){
    if(!f.iceKit||!o.hp)return;
    const exposed=o.pose!==GUARD&&o.buff!==Armor;
    if(f.orb>=0&&!f.touched&&Math.abs(f.orb-o.x)<=44&&f.orbY>=o.y-12&&f.orbY<=o.y+116){
      f.touched=1;
      if(!f.returning){
        pulseDamage(o,f.orbDamage,tick);
        if(!f.orbSlot)pressureOnBlock(f,o,tick);
      }else if(!f.orbSlot&&exposed)o.mark=90;
    }
    if(f.pose===FINISHER&&f.age===9){
      f.storm=frost.stormTicks;f.zone=o.x;f.iced=0;
    }
    const rain=heroes[1].moves[3];
    if(!f.storm||!o.hp||Math.abs(o.x-f.zone)>rain.power)return;
    if(f.storm%frost.stormInterval===0)pulseDamage(o,rain.damage,tick);
    if(!o.hp||!exposed)return;
    o.chill=1;
    if(o.mark&&!f.iced&&!o.resist&&!controlled(o.pose)&&o.pose!==FINISHER&&o.pose!==ECLIPSE){
      f.iced=1;
      o.mark=o.y=o.vy=o.chain=o.linkUntil=0;
      o.lock=72;o.resist=o.lock+rate;
      pose(o,FROZEN);
    }
  }
  function burn(f,tick){
    if(f.pose!==TRAPPED||!f.age||f.age%15)return;
    f.hp=Math.max(0,f.hp-3);f.hit=tick;f.damage=3;f.blocked=false;f.blow=0;
    if(!f.hp)pose(f,DOWN);
  }
  function ignite(f,target,dir){
    if(f.id||target.pose!==TRAPPED||!(f.pressed&ULT)||!canUlt(f,true))return;
    f.dir=dir;f.rage=f.buffered=0;pose(f,ECLIPSE);pose(target,SEALED);
    target.lock=eclipseHit+6;target.resist=Math.max(target.resist,target.lock+rate);
  }
  class Match {
    constructor(first,second,seed=(Math.random()*4294967296>>>0)||1){
      this.strikeSeed=seed; // zero is reserved for pre-combo servers
      this.combos=true;
      this.tick=0;this.winnerSeat=-2;this.score=[0,0];this.draws=0;
      this.resetRound(first,second);
    }
    resetRound(first,second){
      this.roundTick=this.nextRound=0;
      this.roundWinner=-2;
      this.round=1+this.score[0]+this.score[1];
      this.fighters=[fighter(first,265,1),fighter(second,735,-1)];
    }
    input(i,keys){
      if(this.winnerSeat!==-2||this.roundWinner!==-2)return;
      const f=this.fighters[i],tapped=keys&~f.held;
      const target=this.fighters[1-i],dir=f.x<=target.x?1:-1;
      f.pressed|=canUlt(f,target.pose===TRAPPED)?tapped:tapped&~ULT;
      const back=dir>0?L:R,forward=dir>0?R:L;
      if(this.combos&&!f.id&&this.roundTick>=countdown&&((keys&3)===back||(f.held&3)===back))
        f.reversal=dir*(this.tick+reversalTicks);
      if(tapped&(JUMP|HIT|SKILL|ALT)){
        f.buffered=keys&(JUMP|HIT|SKILL|ALT|UP|LOW);
        if((tapped&ALT)&&(keys&3)===forward&&f.reversal&&f.reversal*dir>=this.tick)
          f.buffered|=wheelBuffer;
        f.reversal=0;
        f.expires=this.tick+7;
      }
      f.held=keys;
      f.lastInput=this.tick;
    }
    step(){
      if(this.winnerSeat!==-2)return;
      const [a,b]=this.fighters;
      this.tick++;
      if(this.roundWinner!==-2){
        if(this.tick>=this.nextRound)this.resetRound(a.id,b.id);
        return;
      }
      if(++this.roundTick<=countdown){
        a.pressed=b.pressed=a.buffered=b.buffered=0;
        return;
      }
      const d=a.x<=b.x?1:-1;
      ignite(a,b,d);ignite(b,a,-d);
      move(a,d,this);move(b,-d,this);
      if(a.y<85&&b.y<85&&Math.abs(a.x-b.x)<64){
        const mid=Math.max(80,Math.min(920,Math.floor((a.x+b.x)/2)));
        if(bound(a.pose))b.x=clamp(a.x+d*64);
        else if(bound(b.pose))a.x=clamp(b.x-d*64);
        else{a.x=mid-d*32;b.x=mid+d*32;}
      }
      intercept(a,b,this.tick);intercept(b,a,this.tick);
      iceContacts(a,b,this.tick);iceContacts(b,a,this.tick);
      const hits=[contact(b,a),contact(a,b)];
      for(let i=0;i<2;i++){
        const attacker=this.fighters[1-i];
        if(hits[i]?.normal){
          // A guarded punch advances the string without granting rage or hit effects.
          if(this.fighters[i].pose!==GUARD)attacker.rage=Math.min(100,attacker.rage+20);
          if(attacker.chain&&Math.abs(attacker.chain)<4)attacker.linkUntil=this.tick+linkWindow;
        }
      }
      burn(a,this.tick);burn(b,this.tick);
      takeHit(a,hits[0],-d,this.tick);takeHit(b,hits[1],d,this.tick);
      // Two simultaneous hooks converge without crossing or favouring seat zero.
      if(a.pose===PULLED&&b.pose===PULLED&&!a.age&&!b.age){
        const half=(a.charged||b.charged)?62:52;
        const mid=Math.max(48+half,Math.min(952-half,Math.floor((a.x+b.x)/2)));
        a.destination=mid-d*half;b.destination=mid+d*half;
      }
      const active=a.hp&&b.hp&&this.roundTick<endTick;
      if(active){
        if(!a.iceKit||hits[1])pressureOnBlock(a,b,this.tick);
        if(!b.iceKit||hits[0])pressureOnBlock(b,a,this.tick);
      }
      a.canUlt=!!active&&canUlt(a,b.pose===TRAPPED);b.canUlt=!!active&&canUlt(b,a.pose===TRAPPED);
      if(active)return;
      const balance=a.hp*b.maxHp-b.hp*a.maxHp;
      this.roundWinner=!balance?-1:balance>0?0:1;
      if(this.roundWinner===-1){
        if(++this.draws===3)this.winnerSeat=-1;
      }else{
        this.draws=0;
        if(++this.score[this.roundWinner]===2)this.winnerSeat=this.roundWinner;
      }
      this.nextRound=this.tick+intermission;
    }
  }
  // Solo practice only. Stop attacks already in progress without cancelling
  // the player's hit reactions, airborne physics or any cooldowns.
  function stopBot(match){
    const f=match.fighters[1];
    f.held=f.pressed=f.buffered=f.expires=f.reversal=f.chain=f.linkUntil=0;
    f.orb=-1;f.storm=0;
    if([WALK,GUARD,PUNCH,KICK,RISING,SWEEP,DRAGON,WHEEL,ECLIPSE,VOLLEY,ORBIT,...casts].includes(f.pose))
      pose(f,f.y||f.vy?AIR:IDLE);
  }
  function bot(match,level){
    const [you,ai]=match.fighters;
    const dist=Math.abs(you.x-ai.x),forward=you.x<ai.x?L:R;
    const danger=(you.orb>=0&&Math.abs(you.orb-ai.x)<210)||
      (dist<165&&[PUNCH,KICK,RISING,SWEEP,...casts].includes(you.pose));
    const inRange=skill=>skill.kind===Bolt?dist<710:skill.kind===Dash?dist<skill.power*12+90:
      skill.kind===Wave?dist<skill.power-10:true;
    const moves=heroes[ai.id].moves;
    if(ai.fatigue)return 0;
    if(ai.canUlt&&inRange(moves[3])&&(moves[3].kind!==Regen||ai.hp<ai.maxHp-32))return ULT;
    if(you.fatigue&&level>0)return dist<=(ai.cragKit?ai.cragReach:108)?HIT:forward;
    if(danger&&Math.random()<[.15,.46,.76][level])return forward===L?R:L;
    if(ai.pressure===pressureLimit-1&&you.pose===GUARD&&level===2)return 0;
    if(Math.random()<[.32,.15,.04][level])return 0;
    if(ai.cragKit){
      if(ai.y&&!ai.altCool&&Math.abs(dist-121-ai.y)<72)return ALT;
      if(you.pose===STUNNED&&dist<=150)return !ai.altCool?ALT:HIT;
      if(!ai.altCool&&dist<(ai.buff===Rage?174:195)&&Math.random()<.65)return ALT;
      if(!ai.cool&&dist<486&&dist>125)return SKILL;
      if(!ai.altCool&&dist>190&&dist<298&&Math.random()<.2)return JUMP;
      if(dist<=ai.cragReach)return HIT;
      return forward;
    }
    if(ai.y&&dist<215)return forward|HIT;
    if(dist<=108&&Math.random()<.62)return HIT;
    if(!ai.cool&&inRange(moves[2])&&Math.random()<[.17,.35,.6][level])return LOW|SKILL;
    if(!ai.altCool&&inRange(moves[1])&&Math.random()<.55)return ALT;
    if(!ai.cool&&inRange(moves[0])&&Math.random()<.66)return SKILL;
    if(dist<=108)return you.y||Math.random()<.52?UP|HIT:LOW|HIT;
    if(dist<138&&Math.random()<.33)return LOW|HIT;
    if(moves[0].kind===Bolt&&dist<235&&ai.cool<45&&ai.x>160&&ai.x<840)return forward===L?R:L;
    if(dist<260&&Math.random()<.23)return forward|JUMP;
    return forward;
  }
  return {Match,previewStep,groundVelocity,clamp,bot,stopBot,rate,countdown,endTick,intermission,pressureLimit,fatigueTicks,heroes,casts,Dash,Bolt,Wave,blaze,frost,crag,movesFor,legacyIce};
})();
if(typeof module!=='undefined')module.exports=Arena;
