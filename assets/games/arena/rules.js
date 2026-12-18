'use strict';
// Mirrors Arena.cpp. Only solo play resolves combat locally. Online previews reuse movement only.
const Arena = (() => {
  const L=1, R=2, LEGACY_GUARD=4, JUMP=8, HIT=16, SKILL=32, UP=64, LOW=128, ALT=256, ULT=512;
  const IDLE=0, WALK=1, GUARD=2, AIR=3, PUNCH=4, KICK=5, SPECIAL=6, HURT=7, DOWN=8,
    RISING=9, SWEEP=10, BURST=11, SECRET=12, FINISHER=13, LAUNCHED=14, STUNNED=15, TIRED=16;
  const rate=60, countdown=rate*2, endTick=countdown+90*rate, intermission=90;
  const pressureLimit=4, pressureWindow=rate*3/4, fatigueTicks=rate/2;
  // Presentation only. Keep these values in sync with arena::Impact.
  const Impact={basic:0,periodic:1,skill:2,ultimate:3,critical:4};
  const Dash=1, Bolt=2, Wave=3, Armor=4, Haste=5, Fury=6, Regen=7, Storm=8;
  const casts=[SPECIAL,BURST,SECRET,FINISHER];
  const DRAGON=17,WHEEL=18,TRAPPED=19,ECLIPSE=20,SEALED=21,LIFTED=22;
  const reversalTicks=16,wheelBuffer=1024,wheelSpeed=13,trapTicks=90,eclipseHit=38,eclipseDuration=54;
  const REELING=23,KNOCKED=24,comboDamage=[0,10,11,13,24],linkWindow=rate/2;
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
  const bound=p=>p===SilkNet||p===Theatre||p===Ensnared||p===Suspended||p===Petals||p===PULLED||p===TRAPPED||p===SEALED||p===FROZEN||p===ROOTED;
  const controlled=p=>bound(p)||p===LIFTED||p===LAUNCHED||p===STUNNED||p===REELING||p===KNOCKED||p===ICE_LIFT;
  // Power is speed, wave radius or buff duration. Control is stun ticks or negative launch speed.
  const moveSpec=(name,kind,damage,power,control,cooldown=0)=>({name,kind,damage,power,control,cooldown});
  // Rooms hosted by pre-pearl servers still simulate the original moves.
  const legacyIce=[moveSpec('冰魄',Bolt,18,11,0,180),moveSpec('霜环',Wave,16,182,-10,240),
    moveSpec('凝冰刺',Dash,16,12,38),moveSpec('极寒封界',Bolt,32,17,96)];
  const legacyCrag=[moveSpec('崩山',Wave,18,160,-12,300),moveSpec('撼地',Dash,16,11,34,360),
    moveSpec('裂岩震',Wave,15,242,0),moveSpec('金刚不坏',Armor,0,360,0)];
  const legacyJade=[moveSpec('穿风',Dash,22,19,0,132),moveSpec('风刃',Bolt,18,16,0,195),
    moveSpec('回旋岚',Wave,23,165,-11),moveSpec('风行无影',Haste,0,420,0)];
  const jade={reach:146,damage:[0,7,8,9,16],first:n=>n===4?4:2,names:['','疾雨连星','回燕穿林','扶摇逐燕']};
  const COUNTER=31,STAKE=32,JUDGMENT=33,SHOVE=34,Overload=12;
  const volt={COUNTER,STAKE,JUDGMENT,Overload,names:['','崩雷直拳','撼天雷勾','退步惊雷']};
  const YIELD=35,TRANSFER=36,DIVE=37,RETURN=38,GATHER=39,RIPOSTE=40,HEAVEN=41,THROW=42,FALL=43,BREAK=44,Golden=13;
  const monk={YIELD,TRANSFER,DIVE,RETURN,GATHER,RIPOSTE,HEAVEN,Golden};
  const tideMoves=[moveSpec('潮汐',Bolt,17,9,-10,195),moveSpec('逐流',Dash,20,14,0,216),
    moveSpec('镇海印',Wave,19,192,42),moveSpec('沧海归元',Regen,0,360,0,0)];
  const legacyVolt=[moveSpec('雷闪',Dash,21,17,24,186),moveSpec('电弧',Bolt,19,18,0,252),
    moveSpec('轰雷阵',Wave,23,195,-12),moveSpec('超载雷暴',Fury,0,390,0,0)];
  const movesFor=f=>f.id===5&&!f.monkKit?tideMoves:f.id===4&&!f.voltKit?legacyVolt:f.id===3&&!f.jadeKit?legacyJade:f.id===2&&!f.cragKit?legacyCrag:f.id===1&&!f.iceKit?legacyIce:heroes[f.id].moves;
  const heroes=[
    {file:'blaze',name:'赤炎',role:'强攻',style:'突进爆发高，远程牵制弱',color:'#ff7744',hp:265,speed:5,punch:11,tempo:16,
      moves:[moveSpec('炎突',Dash,25,15,0,180),
             moveSpec('焰轮',Wave,18,170,30,270),
             moveSpec('赤焰波',Bolt,18,12,0),
             moveSpec('天火燎原',Dash,60,26,-13,0)],
      ultimate:'长距离突进击飞'},
    {file:'frost',name:'凌霜',role:'控场',style:'回珠减速，冰雨冻结带印目标',color:'#4fdcff',hp:280,speed:5,punch:9,tempo:16,
      moves:[moveSpec('回旋冰珠',Bolt,20,16,0,180),
             moveSpec('霜环',Wave,19,182,20,240),
             moveSpec('弹冰珠',Bolt,9,7,0),
             moveSpec('寒魄冰雨',Storm,5,162,0)],
      ultimate:'冰雨减速 80%，叠加回珠印记时冻结'},
    {file:'crag',name:'玄岳',role:'重装',style:'双锤牵引，眩晕重砸',color:'#ffba45',hp:295,speed:4,punch:12,tempo:24,
      moves:[moveSpec('回星引',Hook,8,480,60,300),
             moveSpec('双星撼岳',Slam,22,206,0,360),
             moveSpec('回星引',Hook,8,480,60),
             moveSpec('怒岳真身',Rage,0,300,0)],
      ultimate:'狂暴 5 秒 · 普攻提升约 75%，防御免伤'},
    {file:'jade',name:'燕岚',role:'疾速',style:'双刺快攻，穿身换位，浮空追击',color:'#48edac',hp:260,speed:7,punch:10,tempo:13,
      moves:[moveSpec('穿风步',Dash,18,19,0,168),
             moveSpec('双燕回',Bolt,10,18,0,228),
             moveSpec('回旋岚',Wave,16,165,0),
             moveSpec('风行无影',Haste,0,420,0,0)],
      ultimate:'7 秒疾速，四连末段追加残影'},
    {file:'volt',name:'紫电',role:'爆发',style:'近身蓄雷，远程放电',color:'#c081ff',hp:250,speed:6,punch:12,tempo:17,
      moves:[moveSpec('雷闪步',Dash,18,17,24,210),moveSpec('轰雷拳',Bolt,17,21,0,240),
             moveSpec('引雷桩',Wave,3,120,0),moveSpec('超载雷暴',Overload,0,360,0)],
      ultimate:'6 秒满电加速，↓＋大招释放天罚落雷'},
    {file:'monk',name:'无忧',role:'化劲',style:'借力化劲，掌法反击',color:'#ffc664',hp:290,speed:4,punch:10,tempo:19,
      moves:[moveSpec('四两拨千斤',Wave,15,162,36,300),moveSpec('佛珠镇邪',Bolt,16,20,0,330),
             moveSpec('斗转星移',Wave,20,155,48),moveSpec('万佛朝宗',Golden,0,360,0)],
      ultimate:'6 秒金身，可提前释放如来神掌'},
    {file:'petal',name:'绯音',role:'牵制',style:'擅长中距控制，拳力较弱',color:'#ff82b7',hp:270,speed:6,punch:9,tempo:15,
      moves:[moveSpec('落樱',Wave,17,215,28,204),
             moveSpec('飞花',Bolt,16,13,0,198),
             moveSpec('蝶舞步',Dash,18,17,-10),
             moveSpec('花雨迷阵',Wave,37,354,78,0)],
      ultimate:'大范围眩晕 1.3 秒'},
    {file:'mengli',name:'梦璃',role:'远程',style:'四音叠印，凤鸣破防',color:'#ffae65',hp:250,speed:4,punch:6,tempo:27,
      moves:[moveSpec('弦音护心',Wave,12,155,0,240),moveSpec('春江花月',Wave,0,155,0,480),
             moveSpec('离魂曲',Wave,5,155,0),moveSpec('九霄凤鸣',Storm,8,240,0)],
      ultimate:'悬空 4 秒 · 长按攻击连奏，↓＋攻击蓄力凤凰绝响'},
    {file:'pick_shen',name:'沈行舟',role:'醉剑',style:'举杯入醉，剑影穿身',color:'#72f9e1',hp:235,speed:6,punch:10,tempo:17,
      moves:[moveSpec('踏风',Wave,16,0,0,240),moveSpec('饮酒',Wave,0,0,0,150),
             moveSpec('醉卧流云',Wave,26,182,0,150),moveSpec('一剑横江',Wave,52,500,0)],
      ultimate:'酣醉满怒时↓＋大招，首刺命中断月'},
    {file:'pick_ling',name:'铃',role:'腿法',style:'双辫牵制，铃动连踢',color:'#ff6784',hp:240,speed:6,punch:9,tempo:15,
      moves:[moveSpec('双铃牵月',Wave,8,360,0,420),moveSpec('惊鸿连环腿',Wave,32,245,0,330),
        moveSpec('绊月',Wave,16,360,33,420),moveSpec('万铃葬花',Wave,80,390,0)],
      ultimate:'首击缠住后腾空八踢，满铃追加落梅爆破'},
    {file:'pick_qian',name:'千机',role:'傀儡师',style:'牵丝控偶，移形夹击',color:'#6bfbe2',hp:238,speed:5,punch:9,tempo:17,
      moves:[moveSpec('出傀',Wave,15,344,0,360),moveSpec('罗网',Wave,15,224,0,420),
        moveSpec('出傀',Wave,15,344,0,360),moveSpec('万象戏台',Wave,80,380,0)],
      ultimate:'首击牵丝，三傀合击后重砸'}
  ];
  // Slot 6 remains decodable in historical results and legacy snapshots.
  const roster=Object.freeze(heroes.map((_,id)=>id).filter(id=>id!==6));
  function rivalFor(id,choice,random=Math.random){
    if(roster.includes(choice))return choice;
    const pool=roster.filter(other=>other!==id);
    return pool[Math.floor(random()*pool.length)];
  }
  const durations=[0,0,0,0,0,21,30,8,0,26,23,30,30,38,0,0,0,36,30,0,eclipseDuration];
  const [Drink,Lean,DrawBack,Ghost,CrossCut,Moon,Split]=[45,46,47,48,49,50,51];
  const Plunge=52,Petals=53,Suspended=54,BellBreak=55,Flurry=56;
  const Exchange=57,SilkNet=58,Theatre=59,Ensnared=60;
  function duration(f){
    if(f.pose===Theatre||f.pose===Ensnared)return 131;
    if(f.pose===SilkNet)return 54;
    if(f.id===10){
      if(f.pose===PUNCH)return f.chain===4?26:17;
      if(f.pose===SPECIAL||f.pose===SECRET)return 23;
      if(f.pose===Exchange)return 18;
    }
    if(f.pose===Suspended||f.pose===Petals)return 142;
    if(f.id===9){
      if(f.pose===PUNCH)return f.chain===4?23:15;
      if(f.pose===SPECIAL||f.pose===SECRET)return 30;
      if(f.pose===BURST)return 54;
      if(f.pose===Plunge)return 36;
      if(f.pose===FINISHER)return 37;
    }
    if(f.id===8){
      if(f.pose===PUNCH)return f.chain===4?24:17;
      if(f.pose===Drink)return 34;
      if(f.pose===Lean)return 30;
      if(f.pose===DrawBack)return 20;
      if(f.pose===Ghost)return 22;
      if(f.pose===SPECIAL)return 26;
      if(f.pose===CrossCut)return 17;
      if(f.pose===Moon)return 43;
      if(f.pose===Split)return 62;
      if(f.pose===FINISHER)return 35;
    }

    if(f.monkKit){
      if(f.pose===PUNCH)return f.chain===4?31:19;
      if(f.pose===YIELD||f.pose===TRANSFER)return f.focus?72:48;
      if(f.pose===GATHER)return 38;
      if(f.pose===DIVE)return 29;
      if(f.pose===RIPOSTE||f.pose===RETURN)return 19;
      if(f.pose===BURST)return 26;
      if(f.pose===FINISHER)return 22;
      if(f.pose===HEAVEN)return 48;
    }
    if(f.voltKit){
      if(f.pose===PUNCH)return f.chain===4?(f.buff===Overload?23:26):f.buff===Overload?15:17;
      if(f.pose===SPECIAL)return 23;
      if(f.pose===BURST||f.pose===STAKE)return 25;
      if(f.pose===COUNTER)return f.barrier?8:30;
      if(f.pose===FINISHER)return 18;
      if(f.pose===JUDGMENT)return 38;
    }
    if(f.id===7&&casts.includes(f.pose))return f.pose===FINISHER?240:14;
    if(f.jadeKit){
      if(f.pose===PUNCH){
        const frames=f.chain===4?22:13;
        if(f.buff!==Haste)return frames;
        // Phase the 27/20 clock at startup so repeated attacks retain fractional ticks.
        const elapsed=420-f.buffLeft-f.age;
        return Math.ceil((Math.floor(elapsed*27/20)+frames)*20/27)-elapsed;
      }
      if(f.pose===SPECIAL)return 20;
      if(f.pose===SECRET)return 16;
      if(f.pose===FINISHER)return 15;
    }
    if(f.cragKit){
      if(f.pose===SPECIAL||f.pose===SECRET)return 37;
      if(f.pose===BURST)return 34;
      if(f.pose===FINISHER)return 14;
      if(f.pose===VOLLEY)return 33;
      if(f.pose===ORBIT)return 120;
    }
    if(f.pose===PUNCH)return Math.abs(f.chain)===4?26:f.buff===Haste?10:f.id===5?17:heroes[f.id].tempo;
    if(f.pose===HURT&&Math.abs(f.blow)===3)return 12;
    return controlled(f.pose)?f.lock:durations[f.pose]||0;
  }
  function canUlt(f,trapped=false){
    if(f.buff===Golden||f.voltKit&&f.buff===Overload)return !f.fatigue&&!f.y&&!duration(f);
    return !(f.jadeKit&&f.buff===Haste)&&f.buff!==Rage&&!f.fatigue&&f.rage===100&&!f.y&&(!duration(f)||(f.pose===PUNCH&&f.connected)||(f.pose===WHEEL&&trapped))&&
      (movesFor(f)[3].kind!==Bolt||f.orb<0);
  }
  // A confirmed fourth strike can hand its own reaction to a capture. Never
  // infer this from the combo counter alone (blocked punches also count).
  function captureLink(f,o){
    return (f.id===9||f.id===10)&&f.rage===100&&!f.fatigue&&f.pose===PUNCH&&
      f.chain===4&&f.connected&&o.blow===4&&!o.blocked&&o.age<16&&
      (o.pose===STUNNED||o.pose===LAUNCHED||o.pose===KNOCKED)&&o.resist===o.lock+60-o.age;
  }
  function captureProtected(o){
    return o.resist>0||controlled(o.pose)||o.land===18||o.buff===Armor||o.pose===FINISHER||o.pose===ECLIPSE||o.pose===Split;
  }
  function readyUltimate(f,o){
    if(f.id===9||f.id===10)return captureLink(f,o)||(!captureProtected(o)&&canUlt(f));
    return canUlt(f,o.pose===TRAPPED);
  }
  const clamp=x=>Math.max(48,Math.min(952,x));
  const retreatSpeed=f=>Math.max(1,Math.floor(heroes[f.id].speed/3));
  const walkSpeed=f=>heroes[f.id].speed+(f.buff===Haste?3:0);
  const axis=keys=>Number(!!(keys&R))-Number(!!(keys&L));
  function travel(f,speed,tick){
    if(f.gust||f.tether)return 0;
    if(!f.mark&&!f.chill){
      if(f.shock)return Math.floor(speed*4*(tick%10+1)/10)-Math.floor(speed*4*(tick%10)/10);
      if(f.buff===Overload&&speed===6)return tick%2?7:8;
      if(f.jadeKit&&speed===10)return tick%5?10:9;
      return speed;
    }
    return Math.floor(speed*(tick%5+1)/5)-Math.floor(speed*(tick%5)/5);
  }
  function groundVelocity(f){
    if(f.gust||f.tether)return 0;
    const scale=(f.mark||f.chill) ? .2 : f.shock ? .4 : f.buff===Overload&&f.pose===WALK?1.25:1;
    if(f.pose===GUARD)return -f.dir*retreatSpeed(f)*scale;
    return f.pose===WALK?(f.jadeKit&&f.buff===Haste?9.8:walkSpeed(f))*axis(f.held)*scale:0;
  }
  const boost=(f,damage)=>f.buff===Fury?Math.floor(damage*1.5):damage;
  function fighter(id,x,dir){
    const hp=heroes[id].hp;
    return {...(id===10?{thread:0,dollX:-1}:{}),...(id===9?{bells:0,bellFade:0,ringPower:0,kicks:0}:{}),tether:0,pullTo:0,...(id===8?{wine:0,wineLeft:0,secretCool:0,recut:0,originX:0,shadowTick:0,waveX:0,waveDir:0,waveLeft:0,blades:[],bladeMask:0,bladeHit:-1}:{}),monkKit:id===5,...(id===5?{zen:0,fadeZen:0,perfect:0,rest:0,karma:0,borrow:0,redirect:0,focus:0,bead:-1,beadDir:0,range:0,beadPower:0,cage:0,mirrorX:-1,mirrorDir:0,mirrorDamage:0,palmX:0,palm:0,palmPower:0}:{}),
      voltKit:id===4,shock:0,...(id===4?{cells:0,decay:0,amped:0,repeat:0,
      rodX:0,rod:0,detonate:0,aim:0,bolt:0,force:0,parry:0,barrierX:0,barrier:0,shots:[]}:{}),...(id===7?{phrase:0,phraseUntil:0,ward:0,echoX:0,echoLeft:0,fieldX:0,fieldLeft:0,offense:0,charge:0,shotWait:0,land:0,stacks:0,markTicks:0,waves:[]}:{}),
      id,x,dir,y:0,vy:0,hp,maxHp:hp,pose:IDLE,age:0,cool:0,orb:-1,orbDir:1,
      rage:0,altCool:0,orbSlot:0,orbDamage:0,buff:0,buffLeft:0,lock:0,resist:0,canUlt:false,
      pressure:0,pressureUntil:0,fatigue:0,blocked:false,reversal:0,chain:0,linkUntil:0,blow:0,
      jadeKit:id===3,crossFrom:-1,crossTick:-1,slip:0,echo:0,gust:0,birdDir:1,
      birdX:-1,birdY:0,birdAge:0,birdHit:0,twinX:-1,twinY:0,twinAge:0,twinHit:0,
      cragKit:id===2,cragReach:id===2?crag.reach:0,destination:0,charged:0,reflect:-1,iceKit:id===1,route:0,orbY:0,orbVy:0,bounces:0,touched:0,returning:0,
      mark:0,chill:0,storm:0,zone:0,iced:0,
      held:0,pressed:0,lastInput:0,hit:-1,damage:0,impact:Impact.basic,connected:false,buffered:0,expires:0};
  }
  function pose(p,value){
    if(p.pose!==value){p.pose=value;p.age=0;p.connected=false;}
  }
  const singing=f=>f.id===7&&f.pose===FINISHER;
  function musicTick(f){
    if(f.ward)f.ward--;
    if(f.land)f.land--;
    if(f.echoLeft)f.echoLeft--;
    if(f.fieldLeft)f.fieldLeft--;
    if(f.markTicks&&--f.markTicks===0)f.stacks=0;
    if(f.shotWait)f.shotWait--;
    // Immutable waves keep rollback seeds independent of the live match.
    if(!f.waves.length)return;
    f.waves=f.waves.filter(w=>w.left>0&&w.x>=0&&w.x<=1000).map(w=>{
      const step=Math.min(w.left,w.kind===6?24:21);
      return {...w,x:w.x+w.dir*step,left:w.left-step};
    });
  }
  function shoot(f,kind){
    f.waves=[...f.waves,{x:f.x+40*f.dir,dir:f.dir,kind,left:kind>=5?960:610}];
  }
  function song(f,keys,dir){
    f.dir=dir;f.buffered=f.pressure=0;
    f.y=Math.min(54,(f.age+1)*5,(240-f.age)*6);
    if(f.age<240){
      if((keys&(LOW|HIT))===(LOW|HIT)){
        if(++f.charge<48)return;
        shoot(f,6);
      }else{
        f.charge=0;
        if((keys&HIT)&&!f.shotWait){shoot(f,5);f.shotWait=30;}
        return;
      }
    }
    f.charge=f.shotWait=f.y=f.vy=0;f.land=18;
    pose(f,IDLE);
  }
  function musicAction(f,keys,back,air,dx,tick){
    if(!air&&(keys&SKILL)&&!f.cool){
      f.cool=heroes[7].moves[0].cooldown;f.ward=60;f.echoX=0;pose(f,SPECIAL);
      if((keys&back)&&!f.gust){
        f.echoX=clamp(f.x-dx*travel(f,walkSpeed(f),tick));f.echoLeft=31;
        f.x=f.echoX-128*f.dir;
      }
    }else if(!air&&(keys&ALT)&&!f.altCool){
      f.altCool=heroes[7].moves[1].cooldown;
      f.offense=Number(!!(keys&LOW));f.fieldX=clamp(f.x);f.fieldLeft=120;
      pose(f,f.offense?SECRET:BURST);
    }else if(!air&&(keys&HIT)){
      f.phrase=tick<=f.phraseUntil?f.phrase%4+1:1;
      f.phraseUntil=tick+heroes[7].tempo+linkWindow;pose(f,PUNCH);
      shoot(f,f.phrase);
    }else pose(f,air?AIR:dx&&!f.gust?WALK:IDLE);
  }
  function mitigated(f,n){
    if(f.buff===Golden)return Math.ceil(n*11/20);
    if(singing(f)||f.land===18)return Math.ceil(n*3/10);
    return f.ward?Math.ceil(n*7/10):n;
  }
  // Immutable projectile lists are shared by rollback seeds. Kinds 1/2 are
  // the two cannons, 3 is the retreat finisher, 4 a ranged jab, 5 a return.
  function fireVolt(f,kind,damage,dir=f.dir){
    f.shots=[...f.shots,{x:f.x+dir*52,dir,kind,damage}];
  }
  // The first confirmed cut opens the string. Only stroke two chooses the route.
  // Both clients and the authority advance these counters at 60 Hz.
  // The marionette is a second attack origin, never a second hurtbox.
  function loomAction(f,keys,air,dx,tick){
    if(!air&&(keys&SKILL)&&!f.cool){
      f.cool=heroes[10].moves[0].cooldown;
      f.dollX=clamp(f.x+f.dir*344);f.thread=252;
      pose(f,keys&LOW?SECRET:SPECIAL);
    }else if(!air&&(keys&ALT)&&!f.altCool){
      f.altCool=heroes[10].moves[1].cooldown;
      if((keys&LOW)&&f.thread>8&&!f.gust&&!f.tether){
        pose(f,Exchange);
      }else pose(f,BURST);
    }else if(keys&HIT){
      if(air){pose(f,KICK);return;}
      f.chain=f.chain&&tick<=f.linkUntil&&f.chain<4?f.chain+1:1;
      f.route=f.chain!==4?0:keys&UP?2:keys&LOW?3:dx===f.dir?1:0;
      f.linkUntil=0;pose(f,PUNCH);
    }else pose(f,air?AIR:dx&&!f.gust&&!f.tether?WALK:IDLE);
  }
  function loomMove(f){
    if(f.thread&&!--f.thread)f.dollX=-1;
    if(f.pose===Exchange&&f.age===6&&f.thread&&!f.gust&&!f.tether){
      const x=f.x;f.x=f.dollX;f.dollX=x;f.dir=-f.dir;
    }
  }
  function loomHit(f,o,dx,dy){
    const n=f.age;
    if(f.pose===Theatre&&o.pose===Ensnared){
      if(n===22||n===39||n===56||n===73||n===90)return swordHit(9,0,0,ORBIT,Impact.ultimate);
      if(n===113)return swordHit(29,0,0,ORBIT,Impact.ultimate);
      return null;
    }
    if(f.connected)return null;
    const follow=f.pose===PUNCH&&f.chain>1?(f.chain-1)*10:0;
    const dist=Math.abs(o.x-f.dollX);
    const inReach=f.thread?dist<=151+follow:dx>=0&&dx<=174+follow;
    if(f.pose===PUNCH&&f.chain&&Math.abs(dy)<=106){
      const last=f.chain===4;
      const start=last?7:4;
      if(n<start||n>start+4||!inReach)return null;
      f.connected=true;
      if(!last)return swordHit(8+f.chain,0,f.chain,IDLE,Impact.basic);
      if(f.route===1)return swordHit(22,18,4,SHOVE,Impact.critical);
      if(f.route===2)return swordHit(17,-15,4,IDLE,Impact.critical);
      return swordHit(f.route===3?18:24,f.route===3?40:29,4,FALL,Impact.critical);
    }
    if(f.pose===KICK&&n>=4&&n<12&&inReach&&Math.abs(dy)<=130){
      f.connected=true;return swordHit(12,0,0,KICK,Impact.basic);
    }
    if((f.pose===SPECIAL||f.pose===SECRET)&&n>=2&&n<=13&&o.y<=85){
      const reach=Math.min(344,38+n*25);
      if(dx>=0&&Math.abs(dx-reach)<=44){
        f.connected=true;return swordHit(15,0,0,SPECIAL,Impact.skill);
      }
    }
    if(f.pose===BURST&&n===12&&o.y<=109){
      const between=f.thread&&(o.x-f.x)*(o.x-f.dollX)<=0;
      if(between||Math.abs(dx)<=224||inReach){
        f.connected=true;return swordHit(between?21:15,0,0,BURST,Impact.skill);
      }
    }
    if(f.pose===FINISHER&&n===15&&o.y<=125&&(Math.abs(dx)<=380||inReach)){
      f.connected=true;return swordHit(6,0,0,FINISHER,Impact.ultimate);
    }
    return null;
  }
  function capture(f,o){
    f.y=f.vy=f.tether=o.y=o.vy=o.tether=o.buffered=o.chain=o.linkUntil=0;
    if(f.id===10){
      f.thread=0;f.dollX=-1;
      pose(f,Theatre);pose(o,Ensnared);
    }else{
      o.x=o.pullTo=clamp(f.x+f.dir*84);o.dir=-f.dir;
      pose(f,Petals);pose(o,Suspended);
    }
  }
  // Resolve on the input edge before either seat moves, including launchers
  // and fourth hits from a remote puppet. No new rollback fields are needed.
  function linkCapture(f,o,dir){
    if(!(f.pressed&ULT)||!captureLink(f,o))return false;
    f.pressed&=~ULT;f.rage=f.buffered=0;f.dir=dir;
    if(f.id===9)chargeBells(f);
    capture(f,o);
    return true;
  }
  function loomFollow(f,o,h){
    if(!h||f.id!==10||o.blocked||!f.hp||!o.hp)return;
    if(f.pose===Theatre&&o.pose===Ensnared&&f.age===113){
      o.lock=44;o.resist=104;pose(o,KNOCKED);return;
    }
    if((f.pose!==FINISHER&&f.pose!==BURST)||!f.connected)return;
    if(captureProtected(o)){
      if(f.pose===FINISHER)f.rage=60; // Immunity began during startup. Misses and blocks still cost full rage.
      return;
    }
    o.y=o.vy=o.buffered=o.chain=o.linkUntil=0;
    if(f.pose===BURST){
      o.resist=114;pose(o,SilkNet);
    }else capture(f,o);
  }
  function chargeBells(f){
    f.ringPower=f.bells===4?1:0;
    if(f.ringPower)f.bells=f.bellFade=0;
  }
  function lingAction(f,keys,air,dx,tick){
    if(!air&&(keys&SKILL)&&!f.cool){
      chargeBells(f);f.cool=heroes[9].moves[0].cooldown;
      pose(f,keys&LOW?SECRET:SPECIAL);
    }else if((keys&ALT)&&!f.altCool){
      chargeBells(f);f.altCool=heroes[9].moves[1].cooldown;
      f.kicks=5+2*f.ringPower;
      pose(f,air?Plunge:BURST);
      if(air){f.y=Math.max(16,f.y);f.vy=0;}
    }else if(keys&HIT){
      if(air){pose(f,KICK);return;}
      f.chain=f.chain&&tick<=f.linkUntil&&f.chain<4?f.chain+1:1;
      if(f.chain===1)f.route=1;
      if(f.chain===2)f.route=keys&UP?2:keys&LOW?3:1;
      f.linkUntil=0;pose(f,PUNCH);
    }else pose(f,air?AIR:dx&&!f.gust&&!f.tether?WALK:IDLE);
  }
  function bellMove(f){
    if(f.bellFade>0&&--f.bellFade===0&&f.bells>0&&--f.bells>0)f.bellFade=60;
    const n=f.age;
    // Reach the advertised 245 units on the first kick (100 travel + 145 reach).
    if(f.pose===BURST&&n>=2&&n<=7&&!f.gust&&!f.tether)f.x+=f.dir*(n<=6?20:10);
    if(f.pose===Plunge&&n>=7&&n<=22){
      if(!f.gust&&!f.tether)f.x+=f.dir*9;
      f.y-=Math.trunc((f.y+22-n)/(23-n));
    }
    if(f.pose===Petals||f.pose===Suspended){
      const start=f.pose===Petals?15:7;
      f.y=Math.max(0,Math.min(135,Math.min((n-start)*9,(124-n)*9)));
      f.vy=0;
    }
    if(f.tether){
      if(f.tether>72)f.x+=Math.trunc((f.pullTo-f.x)/(f.tether-72));
      else f.x=f.pullTo;
      f.tether--;
    }
  }
  function lingHit(f,o,dx,dy){
    const n=f.age;
    if(f.pose===Petals&&o.pose===Suspended){
      if(n>=24&&n<=94&&(n-24)%10===0)return swordHit(6,0,0,ORBIT,Impact.ultimate);
      if(n===124)return swordHit(26,0,0,ORBIT,Impact.ultimate);
      if(n===130&&f.ringPower)return swordHit(10,0,0,ORBIT,Impact.critical);
      return null;
    }
    if(f.pose===BURST||f.pose===Plunge){
      if(n===0&&o.tether)f.kicks+=2;
      const air=f.pose===Plunge;
      const end=air?24:46;
      if(dx<0||dx>(air?155:145)||Math.abs(dy)>(air?165:105))return null;
      if(n===end)return swordHit((air?14:12)+4*f.ringPower,air?30:17,0,air?FALL:SHOVE,f.ringPower?Impact.critical:Impact.skill);
      for(let i=0;i<f.kicks-1;i++){
        if(n===6+Math.trunc(i*(end-6)/(f.kicks-1)))return swordHit(5,0,0,Flurry,Impact.skill);
      }
      return null;
    }
    if(f.connected||dx<0)return null;
    if(f.pose===PUNCH&&f.chain){
      const last=f.chain===4;
      const start=last?6:3;
      if(n<start||n>start+4||dx>(last?151:132)||Math.abs(dy)>102)return null;
      f.connected=true;
      if(!last)return swordHit(8+f.chain,0,f.chain,IDLE,Impact.basic);
      if(f.route===2)return swordHit(16,-14,4,IDLE,Impact.critical);
      if(f.route===3)return swordHit(18,34,4,FALL,Impact.critical);
      return swordHit(23,20,4,SHOVE,Impact.critical);
    }
    if(f.pose===KICK&&n>=3&&n<=14&&dx<=141&&Math.abs(dy)<=112){
      f.connected=true;return swordHit(12,0,0,KICK,Impact.basic);
    }
    if((f.pose===SPECIAL||f.pose===SECRET)&&n===13&&dx<=360&&o.y<=(f.pose===SECRET?25:110)){
      f.connected=true;
      if(f.pose===SECRET)return swordHit(16,33,0,f.ringPower?BellBreak:FALL,Impact.skill);
      return swordHit(8,0,0,f.ringPower?BellBreak:SPECIAL,Impact.skill);
    }
    if(f.pose===FINISHER&&n===14&&dx<=390&&o.y<=125){
      f.connected=true;return swordHit(6,0,0,FINISHER,Impact.ultimate);
    }
    return null;
  }
  function lingFollow(f,o,h){
    if(!h||f.id!==9||o.blocked||!f.hp||!o.hp)return;
    if(h.normal||h.effect===KICK||h.effect===Flurry||h.effect===SHOVE||f.pose===Plunge&&h.effect===FALL){
      f.bells=Math.min(4,f.bells+1);f.bellFade=180;
    }
    if(h.blow===4||h.effect===SHOVE||h.effect===FALL)o.tether=0;
    if(f.pose===PUNCH&&f.route===3&&h.blow===3&&!f.gust&&!f.tether&&!o.tether&&!bound(o.pose)&&!singing(o)&&o.land!==18){
      const side=f.x<o.x?1:-1;
      const x=clamp(o.x+side*84);
      if(Math.abs(x-o.x)>=64){f.x=x;f.dir=-side;}
    }
    if(f.pose===PUNCH&&f.route===2&&h.blow===4&&o.pose===LAUNCHED&&!f.gust&&!f.tether)f.vy=14;
    if(f.pose===Petals&&o.pose===Suspended){
      if(f.age===(f.ringPower?130:124)){
        o.y=o.vy=0;o.lock=42;o.resist=102;pose(o,KNOCKED);
      }
      return;
    }
    if((f.pose!==SPECIAL&&f.pose!==FINISHER)||!f.connected)return;
    if(captureProtected(o)){
      if(f.pose===FINISHER)f.rage=60;
      return;
    }
    o.y=o.vy=o.buffered=o.chain=o.linkUntil=0;
    o.pullTo=clamp(f.x+f.dir*84);
    if(f.pose===SPECIAL){
      o.tether=88;o.lock=16;pose(o,STUNNED);
    }else capture(f,o);
  }
  function swordHit(damage,control,blow,effect,impact){
    return {damage,control,normal:!!blow,blow,effect,impact};
  }
  function swordStrike(f,dx,dy){
    if(f.connected)return null;
    const n=f.age;
    if(f.pose===Split){
      if(n===48)return swordHit(64,54,0,Split,Impact.ultimate);
      return null;
    }
    if(dx<0||Math.abs(dy)>(f.pose===Ghost?145:108))return null;
    if(f.pose===PUNCH){
      const last=f.chain===4;
      const start=last?7:4;
      const reach=last?(f.route===2?147:168):f.chain===3?151:137;
      if(n<start||n>start+5||dx>reach)return null;
      f.connected=true;
      const damage=last?(f.route===1?28:f.route===2?19:24):9+f.chain;
      const control=last?(f.route===2?-14:24):0;
      return swordHit(damage,control,f.chain,last&&f.route===1?SHOVE:IDLE,last?Impact.critical:Impact.basic);
    }
    if((f.pose===Ghost||f.pose===Moon)&&n>=5&&n<=16&&dx<=147){
      f.connected=true;
      if(f.pose===Moon)return swordHit(9,0,0,IDLE,Impact.skill);
      return swordHit(16,0,0,IDLE,Impact.skill);
    }
    if((f.pose===DrawBack||f.pose===CrossCut)&&n>=3&&n<=9&&dx<=182){
      f.connected=true;
      return swordHit(f.pose===DrawBack?26:19,0,0,IDLE,Impact.critical);
    }
    return null;
  }
  function swordAction(f,keys,back,air,dx,tick){
    if((keys&SKILL)&&!f.cool){
      f.cool=240;f.originX=f.x;
      pose(f,f.wine?SPECIAL:Ghost);
      if(air&&!f.wine)f.vy=-8;
    }else if(!air&&(keys&ALT)&&(keys&LOW)&&f.wine===2&&!f.secretCool){
      f.secretCool=heroes[8].moves[2].cooldown;pose(f,Lean);
    }else if(!air&&(keys&ALT)&&!(keys&LOW)&&f.wine<2&&!f.altCool){
      f.altCool=heroes[8].moves[1].cooldown;pose(f,Drink);
    }else if(!air&&(keys&HIT)){
      f.chain=f.chain&&tick<=f.linkUntil&&f.chain<4?f.chain+1:1;
      if(f.chain===1)f.route=1;
      if(f.chain===2)f.route=(keys&UP)?2:f.wine&&(keys&back)?3:1;
      f.linkUntil=0;pose(f,PUNCH);
    }else pose(f,air?AIR:dx&&!f.gust?WALK:IDLE);
  }
  function swordTick(f,dir,tapped,tick){
    if(f.secretCool)f.secretCool--;
    if(f.wineLeft&&!--f.wineLeft){
      if(--f.wine)f.wineLeft=240;
    }
    if(f.pose===Drink&&f.age===33){
      f.wine++;f.wineLeft=f.wine===1?480:300;
      // Only a completed second drink starts the long cooldown.
      if(f.wine===2)f.altCool=15*rate;
    }
    if(f.waveLeft){
      f.waveX+=f.waveDir*18;
      if(f.waveX<0||f.waveX>1000)f.waveLeft=0;
      else f.waveLeft--;
    }
    if(f.pose===FINISHER&&f.age===12){
      f.waveX=f.x+46*f.dir;f.waveDir=f.dir;f.waveLeft=28;
    }
    if(f.recut){
      if(f.pose>AIR&&f.pose!==Ghost)f.recut=0;
      else if((tapped&SKILL)&&!f.fatigue){
        pose(f,CrossCut);f.dir=dir;f.buffered=f.recut=0;
      }else f.recut--;
    }
    if(f.pose===PUNCH&&f.route===2&&f.chain===4&&f.connected&&f.y&&f.age>=10&&
       (f.buffered&SKILL)&&tick<=f.expires&&!f.cool)pose(f,AIR);
  }
  // Each blade aims once at release. Sixteenths prevent a shallow shot
  // drifting vertically over long distances. Never mutate rollback seeds.
  function flyBlades(f,o){
    if(f.id!==8)return;
    if(f.pose===SPECIAL&&f.age===6){
      f.bladeMask=0;
      const spread=Math.min(20,Math.floor((Math.min(f.x,1000-f.x)-8)/3));
      f.blades=[0,1,2,3].map(slot=>({
        slot,age:-12-9*slot,x:f.x+f.dir*(3-2*slot)*spread,
        y:190+f.y+(slot===1||slot===2?19:0),vx:0,vy:0
      }));
    }else if(f.blades.length){
      f.blades=f.blades.map(b=>{
        const age=b.age+1;
        if(age<0)return {...b,age};
        if(age===0){
          const dx=o.x-b.x,dy=o.y+76-b.y;
          const frames=Math.max(5,Math.ceil(Math.max(Math.abs(dx),Math.abs(dy))/21));
          return {...b,age,vx:Math.trunc(dx*16/frames),vy:Math.trunc(dy*16/frames)};
        }
        const step=v=>Math.trunc(v*age/16)-Math.trunc(v*b.age/16);
        return {...b,age,x:b.x+step(b.vx),y:b.y+step(b.vy)};
      }).filter(b=>b.age<=50&&b.x>=0&&b.x<=1000&&b.y>=0&&b.y<=420);
    }
  }
  function bladeContacts(f,o,tick){
    if(!f.blades?.length)return;
    f.blades=f.blades.filter(b=>{
      if(b.age<0||Math.abs(b.x-o.x)>32||Math.abs(b.y-o.y-76)>53)return true;
      const bonus=b.slot===3&&f.bladeMask===7&&o.pose!==GUARD;
      takeHit(o,swordHit(bonus?19:7,0,0,IDLE,bonus?Impact.critical:Impact.skill),
        Math.sign(b.vx)||f.dir,tick);
      if(!o.blocked)f.bladeMask|=1<<b.slot;
      f.bladeHit=tick;
      return false;
    });
  }
  function swordFollow(f,o,tick){
    if(f.id!==8||o.blocked||o.hit!==tick||!o.hp||!f.hp)return;
    if(f.pose===PUNCH&&f.route===2&&f.chain===4&&o.pose===LAUNCHED&&!f.gust)f.vy=13;
    if(f.pose===Moon){
      if(o.buff===Armor||singing(o)||o.pose===FINISHER||o.pose===Split||o.pose===ECLIPSE||bound(o.pose))return;
      o.y=o.vy=0;o.lock=49;o.resist=0;pose(o,STUNNED);o.age=0;
      pose(f,Split);
    }
    if(!f.gust&&(f.pose===Ghost||f.pose===Split||(f.pose===PUNCH&&f.route===3&&f.chain===3))){
      cross(f,o,tick);f.shadowTick=tick;
      if(f.pose===Ghost){f.recut=27;pose(f,IDLE);}
    }
  }
  function evade(f,o,hit){
    if(f.id!==8||f.pose!==Lean||f.age>=21||!hit?.damage||hit.effect===PULLED||
       o.pose===SWEEP||o.pose===BURST||o.pose===FINISHER||o.pose===Split||o.pose===WHEEL||
       (o.id===8&&o.route===2&&o.chain===3))return false;
    if(!hit.normal&&o.pose!==SPECIAL&&o.pose!==KICK&&o.pose!==RISING&&o.pose!==Ghost)return false;
    if(Math.abs(f.x-o.x)>185)return false;
    f.dir=f.x<o.x?1:-1;pose(f,DrawBack);return true;
  }
  function river(f,o,tick){
    if(!f.waveLeft||Math.abs(f.waveX-o.x)>52||o.y>145)return;
    f.waveLeft=0;
    takeHit(o,{damage:52,control:30,effect:SHOVE,impact:Impact.ultimate},f.waveDir,tick);
  }
  // Wuyou uses whole simulation ticks. The held fourth press reserves its
  // confirm while charging, but a hit can still interrupt the windup.
  function monkTick(f){
    if(f.buff===Golden){f.zen=3;f.fadeZen=480;}
    else if(f.fadeZen&&!--f.fadeZen&&f.zen){f.zen--;if(f.zen)f.fadeZen=60;}
    if(f.perfect)f.perfect--;
    if(f.rest)f.rest--;
    if(f.karma)f.karma--;
    if(f.redirect)f.redirect--;
    if(f.cage)f.cage--;
    if(f.palm)f.palm--;
    if(f.bead>=0){
      f.bead+=20*f.beadDir;
      if(!--f.range||f.bead<0||f.bead>1000)f.bead=-1;
    }
    if(f.mirrorX>=0){
      f.mirrorX+=21*f.mirrorDir;
      if(f.mirrorX<0||f.mirrorX>1000)f.mirrorX=-1;
    }
  }
  function monkAction(f,keys,back,air,tick,fresh){
    if((keys&SKILL)&&!f.cool){
      f.cool=300;
      f.focus=Number(!air&&f.zen===3);
      if(f.focus&&f.buff!==Golden)f.zen=f.fadeZen=0;
      pose(f,air?DIVE:(keys&3)===back?TRANSFER:YIELD);
      if(air){f.y=Math.max(18,f.y);f.vy=0;}
    }else if(!air&&(keys&ALT)&&!f.altCool){
      f.altCool=330;f.beadPower=Number(f.zen===3);
      if(f.beadPower&&f.buff!==Golden)f.zen=f.fadeZen=0;
      pose(f,BURST);
    }else if(keys&HIT){
      if(!air&&f.karma&&fresh){f.karma=0;pose(f,RETURN);return;}
      const next=f.chain&&tick<=f.linkUntil?f.chain+1:1;
      if(air||next!==4&&(keys&(UP|LOW))){pose(f,air?KICK:keys&UP?RISING:SWEEP);return;}
      f.chain=next;f.linkUntil=0;
      f.route=next===4?(keys&3)===back?2:1:0;
      pose(f,next===4&&fresh&&f.route===1?GATHER:PUNCH);
    }else pose(f,air?AIR:axis(keys)&&!f.gust?WALK:IDLE);
  }
  function monkMove(f){
    if(f.pose===GATHER){
      if(!(f.held&HIT)||f.age>=36){
        f.route=f.age>=36?4:f.age>=18?3:1;
        pose(f,PUNCH);
      }
    }else if(f.pose===BURST&&f.age===8){
      f.beadDir=f.dir;f.bead=f.x+f.dir*48;f.range=25;
    }else if(f.pose===DIVE&&f.age>=6&&f.y){
      if(!f.gust)f.x+=f.dir*13;
      f.vy=-18;
    }
  }
  function monkStrike(f,o,dx,dy){
    if(f.connected)return;
    const n=f.age;
    if(f.pose===DIVE&&!f.y&&n>=6){
      f.connected=true;
      if(Math.abs(dx)<=157&&o.y<130)return {damage:24,control:Math.abs(dx)<=75?36:0,effect:Math.abs(dx)<=75?FALL:SHOVE};
    }
    if(f.pose===RETURN&&n>=3&&n<=7&&dx>=0&&dx<=184&&Math.abs(dy)<112){
      f.connected=true;return {damage:f.borrow,control:30,impact:Impact.critical};
    }
    if(f.pose!==PUNCH||!f.chain)return;
    const last=f.chain===4,start=last?7:4;
    if(n<start||n>start+4||dx<0||dx>(last?158:128)||Math.abs(dy)>102)return;
    f.connected=true;
    const route=last?f.route:0;
    let damage=last?[0,26,18,28,35][route]:[0,10,11,13][f.chain];
    if(f.buff===Golden)damage=Math.floor((damage*13+5)/10);
    return {damage,normal:true,blow:f.chain,control:[0,42,48,24,-14][route],
      effect:[IDLE,PUNCH,THROW,SHOVE,BREAK][route]};
  }
  function guarding(f){
    return f.monkKit&&(f.pose===YIELD||f.pose===TRANSFER||f.pose===GUARD&&f.perfect>0);
  }
  function divert(f,damage,projectile){
    const passive=f.pose===GUARD;
    f.redirect=15;f.perfect=0;
    if(passive){
      f.zen=Math.min(3,f.zen+1);f.fadeZen=480;f.rest=72;f.karma=30;
      f.borrow=Math.min(35,12+Math.floor(damage*4/5));
    }else{
      pose(f,RIPOSTE);
      if(projectile){f.mirrorX=f.x+f.dir*54;f.mirrorDir=f.dir;f.mirrorDamage=damage;}
    }
  }
  function parry(f,o,hit,tick){
    if(!hit||!guarding(f)||hit.effect===ECLIPSE)return false;
    const transfer=f.pose===TRANSFER,passive=f.pose===GUARD;
    divert(f,hit.damage,false);
    if(passive)return true;
    const damage=transfer?20:Math.min(f.focus?50:40,15+Math.floor(hit.damage*3/5));
    if(!bound(o.pose)&&!singing(o)&&o.buff!==Armor&&!o.resist)
      o.x=clamp(f.x+f.dir*Math.min(91,Math.abs(o.x-f.x)));
    takeHit(o,{damage,control:transfer||f.focus?48:36,effect:transfer?THROW:f.focus?IDLE:SHOVE,impact:Impact.critical},f.dir,tick);
    if(transfer&&o.pose===KNOCKED&&o.age===0)toss(f,o);
    return true;
  }
  function toss(f,o){
    const d=f.dir,mid=Math.max(101,Math.min(899,Math.floor((f.x+o.x)/2)));
    f.x=mid+d*53;o.x=mid-d*53;f.dir=-d;o.dir=d;
  }
  function monkContacts(f,o,tick){
    if(!f.monkKit||!o.hp)return;
    if(f.palm===13&&Math.abs(o.x-f.palmX)<=175)
      takeHit(o,{damage:f.palmPower,control:60,effect:FALL,impact:Impact.ultimate},o.x>=f.palmX?1:-1,tick);
    if(f.cage===1)pulseDamage(o,f.beadPower?21:9,tick,f.beadPower?Impact.critical:Impact.skill);
    for(const bead of [true,false]){
      const x=bead?f.bead:f.mirrorX;
      if(x<0)continue;
      const gap=Math.abs(x-o.x),orbit=o.pose===ORBIT&&gap<=160;
      if(!orbit&&(gap>44||o.y>110))continue;
      if(bead)f.bead=-1;else f.mirrorX=-1;
      if(orbit){o.reflect=tick;if(!o.connected){o.connected=true;pulseDamage(f,6,tick);}continue;}
      const exposed=o.pose!==GUARD&&o.buff!==Armor&&!singing(o)&&o.land!==18&&!bound(o.pose);
      if(!bead)takeHit(o,{damage:f.mirrorDamage,impact:Impact.skill},f.mirrorDir,tick);
      else{
        pulseDamage(o,16,tick);
        if(exposed&&o.hp){f.cage=f.beadPower?97:73;o.gust=Math.max(o.gust,f.cage);}
      }
    }
  }
  function voltTick(f){
    if(f.buff===Overload){f.cells=3;f.decay=300;}
    else if(f.decay&&!--f.decay&&f.cells){f.cells--;if(f.cells)f.decay=60;}
    if(f.rod)f.rod--;
    if(f.detonate)f.detonate--;
    if(f.parry)f.parry--;
    if(f.barrier&&!--f.barrier)f.barrierX=0;
    if(f.bolt)f.bolt--;
    if(f.repeat)f.repeat--;
    if(f.shots.length)f.shots=f.shots.map(s=>({...s,x:s.x+s.dir*(s.kind===4?24:21)}))
      .filter(s=>s.x>=0&&s.x<=1000);
  }
  function voltAction(f,keys,back,air,tick){
    if(!air&&((keys&SKILL)&&!f.cool||(keys&ALT)&&!f.altCool)){
      const first=!!((keys&SKILL)&&!f.cool);
      const move=first?((keys&3)===back?COUNTER:SPECIAL):keys&LOW?STAKE:BURST;
      f.amped=Number(f.cells===3);
      if(f.amped&&move===COUNTER){
        f.barrierX=clamp(f.x+f.dir*92);f.barrier=90;
      }
      if(f.amped&&move!==STAKE&&f.buff!==Overload)f.cells=f.decay=0;
      if(first)f.cool=heroes[4].moves[0].cooldown;else f.altCool=heroes[4].moves[1].cooldown;
      pose(f,move);
    }else if(keys&HIT){
      const next=f.chain&&tick<=f.linkUntil?f.chain+1:1;
      pose(f,air?KICK:next===4?PUNCH:keys&UP?RISING:keys&LOW?SWEEP:PUNCH);
      if(f.pose===PUNCH){
        f.chain=next;f.linkUntil=0;
        f.route=next!==4?0:keys&UP?2:(keys&3)===back?3:1;
      }
    }else pose(f,air?AIR:axis(keys)&&!f.gust?WALK:IDLE);
  }
  function voltMove(f){
    const n=f.age;
    if(f.pose===COUNTER&&!f.gust&&n<=7)f.x-=f.dir*11;
    if(f.pose===PUNCH&&f.route===3){
      if(n<=8&&!f.gust)f.x-=f.dir*16;
      if(n===6){fireVolt(f,3,18);f.connected=true;}
    }
    if(f.pose===BURST&&n===8)fireVolt(f,f.amped?2:1,f.amped?29:17);
    if(f.pose===STAKE&&n===8){f.rodX=clamp(f.x+f.dir*191);f.rod=240;}
    if(f.pose===SPECIAL&&n>=4&&n<=17&&!f.connected&&!f.gust)f.x+=f.dir*(f.amped?25:17);
  }
  function voltStrike(f,o,dx,dy){
    if(f.pose===SPECIAL){
      if(f.connected||f.age<5||f.age>18||dx<0||dx>118||Math.abs(dy)>105)return;
      f.connected=true;
      if(f.amped&&o.pose!==GUARD)f.repeat=7;
      return {damage:18,control:24,effect:SPECIAL};
    }
    if(f.pose!==PUNCH||!f.chain||f.connected||f.route===3)return;
    const start=f.chain===4?6:3;
    if(f.age<start||f.age>start+3)return;
    const reach=[0,120,118,134,153][f.chain];
    if(dx<0||dx>reach||Math.abs(dy)>(f.route===2?145:92)){
      if(f.buff===Overload&&f.age===start){f.connected=true;fireVolt(f,4,f.chain===4?14:8);}
      return;
    }
    f.connected=true;
    return {damage:[0,9,10,12,f.route===2?16:23][f.chain],normal:true,blow:f.chain,
      control:f.route===1?36:f.route===2?-15:0,effect:f.route===1?PUNCH:IDLE};
  }
  // Intercept before either side resolves contact, even on a point-blank cast.
  function interceptProjectiles(f,o){
    const monkGuard=f.monkKit;
    if(monkGuard?!guarding(f):!f.voltKit||(!f.barrier&&f.pose!==COUNTER))return;
    // Only hostile projectiles test the fixed disc. Its diameter covers even
    // the fastest returning pearl between consecutive simulation ticks.
    const near=(x,y=72)=>x>=0&&(!monkGuard||guarding(f))&&(f.barrier?Math.abs(x-f.barrierX)<=22&&y<=180:
      (x-f.x)*f.dir>=-12&&(x-f.x)*f.dir<=113&&y<=155);
    const incoming=dir=>f.barrier||dir!==f.dir;
    function absorb(damage,dir){
      if(monkGuard){divert(f,damage,true);return;}
      f.parry=12;
      if(f.barrier){
        f.shots=[...f.shots,{x:f.barrierX,dir:-dir,kind:5,damage}];
      }else{f.cells=Math.min(3,f.cells+2);f.decay=300;}
    }
    if(o.blades?.length)o.blades=o.blades.filter(b=>{
      const dir=Math.sign(b.vx)||o.dir;
      if(b.age<0||!near(b.x,b.y)||!incoming(dir))return true;
      absorb(7,dir);return false;
    });
    if(o.waveLeft&&near(o.waveX)&&incoming(o.waveDir)){absorb(52,o.waveDir);o.waveLeft=0;}
    if(o.monkKit){
      if(near(o.bead)&&incoming(o.beadDir)){absorb(16,o.beadDir);o.bead=-1;}
      if(near(o.mirrorX)&&incoming(o.mirrorDir)){o.mirrorX=-1;if(monkGuard)divert(f,o.mirrorDamage,false);}
    }
    if(near(o.orb,o.iceKit?o.orbY:72)&&incoming(o.orbDir)){
      absorb(o.orbDamage||10,o.orbDir);o.orb=-1;
    }
    if(o.jadeKit)for(const b of birds)if(near(o[b+'X'],o[b+'Y'])&&(f.barrier||o[b+'Age']>0)){
      absorb(10,o[b+'Age']>0?o.birdDir:o.x<o[b+'X']?-1:1);o[b+'X']=-1;
    }
    if(o.id===7)o.waves=o.waves.filter(w=>{
      if(!near(w.x)||!incoming(w.dir))return true;
      absorb([0,6,6,7,11,8,24][w.kind],w.dir);return false;
    });
    if(o.voltKit)o.shots=o.shots.filter(s=>{
      if(!near(s.x)||!incoming(s.dir))return true;
      // Never ping-pong a returned shot between two discs.
      if(s.kind!==5)absorb(s.damage,s.dir);else if(monkGuard)divert(f,s.damage,false);
      return false;
    });
  }
  function voltContacts(f,o,tick){
    if(!f.voltKit||!o.hp)return;
    if(f.repeat===1&&Math.abs(o.x-f.x)<=175&&o.y<132)pulseDamage(o,10,tick,Impact.critical);
    if(f.bolt===13&&Math.abs(o.x-f.aim)<=85){
      const damage=f.force*(o.y>0||singing(o)?2:1);
      takeHit(o,{damage,control:-17,impact:Impact.ultimate},o.x>=f.aim?1:-1,tick);
    }
    if(f.rod){
      const near=Math.abs(o.x-f.rodX);
      if(f.pose===SPECIAL&&f.age>=4&&f.age<=18&&Math.abs(f.x-f.rodX)<=108){
        f.rod=0;f.detonate=15;
        if(near<=154&&o.y<138)takeHit(o,{damage:12,control:30,impact:Impact.critical},f.dir,tick);
      }else if(near<=120&&o.y<106){
        const exposed=o.pose!==GUARD&&o.buff!==Armor&&!singing(o)&&o.land!==18;
        if(exposed)o.shock=2;
        if(f.rod%30===0)pulseDamage(o,3,tick,Impact.periodic);
        // The initial pulse stuns in place. Later pulses never renew it.
        if(f.rod===240&&exposed&&o.hp&&!o.resist&&!controlled(o.pose)&&o.pose!==FINISHER&&o.pose!==ECLIPSE){
          o.chain=o.linkUntil=o.pressure=0;o.lock=30;o.resist=o.lock+rate;
          pose(o,STUNNED);
        }
      }
    }
    if(!f.shots.length)return;
    f.shots=f.shots.filter(s=>{
      const dx=Math.abs(s.x-o.x);
      if(o.pose===ORBIT&&dx<=160){
        o.reflect=tick;
        if(!o.connected){o.connected=true;pulseDamage(f,6,tick);}
        return false;
      }
      if(dx>(s.kind===2?62:43)||o.y>(s.kind===2?136:97))return true;
      const fin=s.kind===3;
      takeHit(o,{damage:s.damage,effect:fin||s.kind===2?SHOVE:IDLE,blow:fin?4:0,
        impact:s.kind===2?Impact.critical:s.kind===4?Impact.basic:Impact.skill},s.dir,tick);
      if((fin||s.kind===4)&&!o.blocked)f.rage=Math.min(100,f.rage+20);
      return false;
    });
  }
  function move(f,dir,match){
    const {tick,combos}=match;
    const moves=movesFor(f);
    f.age++;
    if(f.blow&&tick-f.hit>32)f.blow=0;
    if(tick-f.hit>=47)f.impact=Impact.basic;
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
    // A gap stops active input but must not turn the next held packet into a new strum.
    const stale=tick-f.lastInput>24;
    if(stale)f.held&=f.id===7?HIT:0;
    let keys=(stale?0:f.held&~ULT)|f.pressed;
    const tapped=f.pressed;f.pressed=0;
    if(f.shock)f.shock--;
    if(f.id===8)swordTick(f,dir,tapped,tick);
    if(f.monkKit)monkTick(f);
    if(f.voltKit)voltTick(f);
    if(f.id===7)musicTick(f);
    if(f.jadeKit){
      if(f.crossTick>=0&&(!f.chain||f.route!==2||tick-f.crossTick>2*linkWindow))
        f.crossFrom=f.crossTick=-1;
      flyBirds(f);
      if(f.echo)f.echo--;
      if(f.slip>0){
        if(f.gust||(f.pose!==SPECIAL&&f.pose>GUARD))f.slip=0;
        else if((f.buffered&SKILL)&&tick<=f.expires&&!f.fatigue){
          // Only a fresh second tap may spend the hit-confirm window.
          f.slip=-8;f.buffered=0;pose(f,SPECIAL);f.age=12;f.connected=true;
          return;
        }else f.slip--;
      }else if(f.slip<0)f.slip++;
    }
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
    if(!singing(f)&&duration(f)&&f.age>=duration(f))pose(f,IDLE);
    if(singing(f))song(f,keys,dir);
    else if(f.fatigue){
      f.buffered=0;
      if(!duration(f))pose(f,TIRED);
    }else if((keys&ULT)&&canUlt(f)&&f.buff===Golden&&(keys&LOW)){
      f.palmPower=40+4*Math.ceil(f.buffLeft/60);f.palm=49;
      f.buff=f.buffLeft=f.zen=f.fadeZen=f.buffered=0;f.dir=dir;pose(f,HEAVEN);
    }else if((keys&ULT)&&canUlt(f)&&f.voltKit&&f.buff===Overload&&(keys&LOW)){
      f.force=35+Math.floor(f.buffLeft/20);f.bolt=37;
      f.buff=f.buffLeft=f.cells=f.decay=f.buffered=0;f.dir=dir;pose(f,JUDGMENT);
    }else if(f.id===8&&(keys&ULT)&&canUlt(f)){
      if(!(keys&LOW)||f.wine===2){
        f.dir=dir;f.rage=f.buffered=0;f.originX=f.x;
        if(keys&LOW){f.wine=f.wineLeft=0;pose(f,Moon);}
        else pose(f,FINISHER);
      }
    }else if((keys&ULT)&&canUlt(f)&&f.buff!==Golden&&f.buff!==Overload){
      f.dir=dir;f.buffered=f.rage=0;pose(f,FINISHER);
      if(f.id===9)chargeBells(f);
      if(f.id===7)song(f,keys,dir);
      const ult=moves[3];
      if(f.monkKit){f.buff=Golden;f.buffLeft=360;f.zen=3;f.fadeZen=480;}
      if(f.voltKit){f.buff=Overload;f.buffLeft=360;f.cells=3;f.decay=300;}
      if(ult.kind===Rage||(ult.kind>=Armor&&ult.kind<=Regen)){f.buff=ult.kind;f.buffLeft=ult.power;}
    }else if(!duration(f)){
      // Ground strums consume a fresh press from the input buffer. Song reads held keys above.
      if(f.id===8)keys&=~ALT;
      if(f.id===7)keys&=~HIT;
      const fresh=tick<=f.expires&&!!(f.buffered&HIT);
      if(f.buffered&&tick<=f.expires)keys=(keys&~(UP|LOW|(f.jadeKit||f.voltKit||f.monkKit||f.id>=7?3:0)))|f.buffered;
      f.buffered=0;
      // Root only self-directed movement. Keep direction modifiers, guard,
      // attacks, ordinary gravity and forced hit reactions active.
      if(f.gust||f.tether)keys&=~JUMP;
      f.dir=dir;
      const back=dir>0?L:R;
      if(!f.y&&(keys===back||keys===LEGACY_GUARD)){
        if(f.monkKit&&!f.rest&&(tapped&(back|LEGACY_GUARD)))f.perfect=f.buff===Golden?24:15;
        pose(f,GUARD);
        f.x-=dir*travel(f,retreatSpeed(f),tick);
      }else{
        if(!f.y&&(keys&JUMP))f.vy=16;
        const air=f.y||f.vy;
        const dx=axis(keys);
        f.x+=travel(f,walkSpeed(f),tick)*dx;
        const action=f.jadeKit?(keys&SKILL?0:keys&ALT?(keys&LOW?2:1):-1):keys&SKILL?(keys&LOW?2:0):keys&ALT?1:-1;
        // Direction selects the move. Its button owns the timer and duration.
        const button=action===1||(f.jadeKit&&action===2)?1:0;
        const cool=button===1?'altCool':'cool';
        const skill=moves[action];
        const wheel=combos&&!f.id&&action===1&&(keys&wheelBuffer);
        if(f.id===10)loomAction(f,keys,air,dx,tick);
        else if(f.id===9)lingAction(f,keys,air,dx,tick);
        else if(f.id===8)swordAction(f,keys,back,air,dx,tick);
        else if(f.monkKit)monkAction(f,keys,back,air,tick,fresh);
        else if(f.voltKit)voltAction(f,keys,back,air,tick);
        else if(f.id===7)musicAction(f,keys,back,air,dx,tick);
        else if(f.cragKit&&action===1&&!f.altCool){
          pose(f,f.buff===Rage?ORBIT:air?VOLLEY:BURST);
          if(f.pose===VOLLEY){f.y=Math.max(16,f.y);f.vy=0;}
          f.altCool=moves[1].cooldown;
        }else if(!air&&skill&&!f[cool]&&(f.orb<0||(!wheel&&skill.kind!==Bolt))){
          const dragon=combos&&!f.id&&action===0&&(keys&UP);
          pose(f,wheel?WHEEL:dragon?DRAGON:casts[action]);
          if(f.cragKit)f.charged=Number(f.buff===Rage);
          if(f.jadeKit)f.chain=f.linkUntil=f.slip=0;
          f[cool]=moves[button].cooldown;
        }else if(keys&HIT){
          const chase=f.jadeKit&&f.route===3&&f.chain===3&&tick<=f.linkUntil;
          pose(f,chase?PUNCH:air?KICK:keys&UP&&!f.jadeKit?RISING:keys&LOW?SWEEP:PUNCH);
          if(f.jadeKit&&f.pose===PUNCH){
            f.slip=0;
            if(f.chain&&tick<=f.linkUntil)f.chain++;
            else {f.crossFrom=f.crossTick=-1;f.chain=1;f.route=keys&UP?3:dx===dir?2:1;}
            f.linkUntil=0;
            if(!f.gust&&f.route===3&&f.chain===3)f.vy=9;
            if(f.route===3&&f.chain===4&&f.y)f.vy=-9;
          }
          if((!f.id||f.iceKit||f.cragKit)&&f.pose===PUNCH&&match.strikeSeed){
            if(tick<=f.linkUntil)f.chain+=Math.sign(f.chain);
            else openString(f,match);
            f.linkUntil=0;
          }
        }
        else pose(f,air?AIR:dx&&!f.gust?WALK:IDLE);
      }
    }else if(f.id===8&&[Ghost,Moon].includes(f.pose)){
      if(!f.gust&&!f.connected&&f.age>=4&&f.age<=15){
        // 12 steps + blade reach = 483, enough to meet the opening gap of 470.
        f.x+=f.dir*(f.pose===Moon?28:18);
      }
    }else if(f.monkKit&&[BURST,DIVE,GATHER].includes(f.pose)){
      monkMove(f);
    }else if(f.voltKit&&(f.pose===SPECIAL||f.pose===BURST||f.pose===COUNTER||f.pose===STAKE||f.pose===PUNCH&&f.route===3)){
      voltMove(f);
    }else if(f.pose===ORBIT){
      f.x+=axis(keys)*travel(f,2,tick);
    }else if(f.id!==10&&!f.gust&&f.pose===PUNCH&&Math.abs(f.chain)>1&&f.age<=3){
      // Pursuit also reaches the outer edge of the 165-unit whirlwind after knockback.
      f.x+=(f.jadeKit&&f.route===3&&f.chain===3?14:4)*f.dir;
    }else if(f.pose===REELING&&f.age>=6&&f.age<16){
      f.x-=(16-f.age)*f.dir;
    }else if(!f.gust&&f.pose===DRAGON){
      if(f.age===4)f.vy=15;
      if(f.age<=7&&!f.connected)f.x+=5*f.dir;
    }else if(f.pose===WHEEL&&f.age===9){
      f.orbSlot=1;f.orbDir=f.dir;f.orb=f.x+50*f.dir;f.orbDamage=10;
    }else if(f.id!==10&&!f.gust&&f.pose===KICK)f.x+=4*f.dir;
    else if(f.pose===LAUNCHED&&f.age<12)f.x-=5*f.dir;
    else if(casts.includes(f.pose)){
      const skill=moves[casts.indexOf(f.pose)];
      if(!f.gust&&skill.kind===Dash&&f.age>=4&&f.age<=17&&!f.connected)f.x+=skill.power*f.dir;
      if(f.jadeKit&&f.pose===BURST){
        if(f.age===7){f.birdDir=f.dir;launchBird(f,'bird',89);}
        if(f.age===13)launchBird(f,'twin',49);
      }else if(skill.kind===Bolt&&f.age===9){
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
    const chasing=f.jadeKit&&f.route===3&&(f.pose===SECRET||f.pose===AIR&&f.chain===3);
    // The original forward input becomes retreat after a crossover. Preserve
    // the link between taps without extending the normal contact deadline.
    const turned=f.pose===GUARD&&(f.id===8||(f.crossTick>=0&&f.route===2)||((f.voltKit||f.monkKit)&&f.chain===3));
    if(f.monkKit&&f.pose!==GUARD)f.perfect=0;
    if(f.chain&&f.pose!==PUNCH&&f.pose!==GATHER&&((f.pose>WALK&&!chasing&&!turned)||tick>f.linkUntil))f.chain=f.linkUntil=0;
    if(f.id===10)loomMove(f);
    if(f.id===9||f.tether||f.pose===Suspended)bellMove(f);
    f.x=clamp(f.x);
    if(f.pose!==Suspended&&f.pose!==Petals&&f.pose!==Plunge&&!singing(f)&&f.pose!==VOLLEY&&(f.vy||f.y)){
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
    flyBlades(me,other);
    if(advanceOpponent)flyBlades(other,me);
    if(me.gust)me.gust--;
    if(advanceOpponent&&other.gust)other.gust--;
    if(!singing(me)&&me.y<85&&other.y<85&&Math.abs(me.x-other.x)<64){
      const side=me.pose===Exchange||other.pose===Exchange?(me.x<=other.x?1:-1):dir;
      me.x=clamp(other.x-side*64);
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
        return {damage:o.pose===STUNNED?10:5,impact:o.pose===STUNNED?Impact.critical:Impact.periodic,effect:ORBIT};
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
      return {damage:moves[1].damage*(o.pose===STUNNED?2:1),impact:o.pose===STUNNED?Impact.critical:Impact.skill,effect:BURST};
    }
    const start=crag.firstFrame(f.chain);
    if(f.pose===PUNCH&&n>=start&&n<start+crag.activeFrames&&dx<=f.cragReach&&Math.abs(dy)<125){
      f.connected=true;
      const control=f.chain!==4?0:f.route===1?26:f.route===2?-15:32;
      return {damage:f.buff===Rage?(f.chain===4?39:21):(f.chain===4?22:heroes[2].punch),normal:true,crag:true,impact:f.buff===Rage?Impact.critical:Impact.basic,
        control,effect:PUNCH,blow:f.chain,route:f.route};
    }
  }
  function contact(f,o){
    if(f.id===7)return;
    const dx=(o.x-f.x)*f.dir,dy=o.y-f.y,hero=heroes[f.id],moves=movesFor(f);
    if(f.id===10)return loomHit(f,o,dx,dy);
    if(f.id===9)return lingHit(f,o,dx,dy);
    if(f.id===8)return swordStrike(f,dx,dy);
    if(f.monkKit&&f.pose!==KICK&&f.pose!==RISING&&f.pose!==SWEEP)return monkStrike(f,o,dx,dy);
    if(f.voltKit&&(f.pose===PUNCH||f.pose===SPECIAL||f.pose===BURST||f.pose===FINISHER))return voltStrike(f,o,dx,dy);
    if(f.cragKit&&(f.pose===PUNCH||f.pose===SPECIAL||f.pose===SECRET||
        f.pose===BURST||f.pose===VOLLEY||f.pose===ORBIT))
      return hammerContact(f,o,dx,dy);
    if(f.pose===ECLIPSE&&f.age===eclipseHit&&o.pose===SEALED)return {damage:80,impact:Impact.critical,effect:ECLIPSE};
    if(f.jadeKit&&f.pose===PUNCH){
      const start=jade.first(f.chain);
      if(!f.chain||f.connected||f.age<start||f.age>start+3||dx<0||dx>jade.reach||Math.abs(dy)>=(f.route===3?145:94))return;
      f.connected=true;
      return {damage:jade.damage[f.chain],normal:true,jade:true,blow:f.chain,route:f.route,effect:PUNCH};
    }
    if(!f.iceKit&&f.orb>=0&&Math.abs(f.orb-o.x)<42&&o.y<80){
      f.orb=-1;
      if(!f.id&&f.orbSlot===1)return {damage:10,control:trapTicks,effect:WHEEL};
      const source=moves[f.orbSlot];
      return {damage:f.orbDamage,control:source.control,
        impact:f.orbDamage>source.damage?Impact.critical:f.orbSlot===3?Impact.ultimate:Impact.skill};
    }
    if(f.connected)return;
    if(f.pose===DRAGON&&f.age>=4&&f.age<=11&&dx>=0&&dx<=122&&dy>=-68&&dy<=140){
      f.connected=true;
      // Even when rooted at startup the strike still launches its target.
      return {damage:30,control:-(f.vy||18-f.age),effect:DRAGON,height:f.y};
    }
    let damage=0,control=0;
    const skill=moves[casts.indexOf(f.pose)];
    if(skill){
      if(f.age<6||f.age>18)return;
      if(skill.kind===Dash&&dx>=0&&dx<=124&&o.y<100)damage=skill.damage;
      if(skill.kind===Wave&&Math.abs(dx)<=skill.power&&o.y<125)damage=skill.damage;
      if(damage&&f.jadeKit){
        f.connected=true;
        return {damage,jade:true,effect:f.pose};
      }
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
      if(f.pose===PUNCH&&f.age>=start&&f.age<=start+4&&dx<=(f.id===0?118:108)&&Math.abs(dy)<80){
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
    const dealt=f.buff===Rage?Math.floor((damage*7+2)/4):boost(f,damage);
    const impact=dealt>damage?Impact.critical:f.pose===FINISHER?Impact.ultimate:skill?Impact.skill:Impact.basic;
    return {damage:dealt,control,normal:f.pose===PUNCH,impact};
  }
  function takeHit(f,hit,away,tick){
    if(!hit||!f.hp)return;
    f.hit=tick;
    f.impact=Math.abs(hit.blow)===4?Impact.critical:hit.impact??(hit.normal?Impact.basic:Impact.skill);
    if(hit.effect===BellBreak&&f.pose===GUARD&&f.buff!==Rage)pose(f,IDLE);
    if(hit.effect===BREAK&&f.pose===GUARD&&f.buff!==Rage){
      pose(f,IDLE);hit={...hit,control:30,damage:Math.ceil(hit.damage/2)};
    }
    const bell=f.pose===GUARD&&f.buff===Rage;
    f.blocked=f.pose===GUARD&&(bell||hit.effect!==PULLED||hit.control!==90);
    if(bell){f.damage=f.blow=0;return;}
    f.blow=f.blocked?0:hit.blow||0;
    const damage=f.buff===Armor?Math.ceil(hit.damage/2):mitigated(f,hit.damage);
    f.damage=f.blocked?Math.max(1,Math.floor((damage*15+50)/100)):damage;
    if(f.buff===Golden&&hit.normal&&!f.blocked){f.hp=Math.max(0,f.hp-f.damage);if(!f.hp)pose(f,DOWN);return;}
    if(hit.effect!==Flurry&&!singing(f)&&f.land!==18&&hit.effect!==ORBIT&&hit.effect!==PULLED&&hit.effect!==VOLLEY&&
       !(hit.normal&&hit.crag&&f.pose===STUNNED)&&f.buff!==Armor&&!bound(f.pose)&&(f.blocked||(hit.effect!==WHEEL&&hit.effect!==DRAGON)))
      f.x=clamp(f.x+away*(f.blocked?4:hit.effect===SHOVE?92:!hit.jade&&!hit.crag&&hit.route===3&&hit.blow===3?-32:hit.blow?10:20));
    f.hp=Math.max(0,f.hp-f.damage);
    if(!f.hp){pose(f,DOWN);return;}
    if(singing(f)||f.land===18||hit.effect===ORBIT||(f.blocked&&!(hit.effect===VOLLEY&&hit.control&&!f.resist)))return;
    // During the post-control grace period the punch animation keeps
    // playing. Preserve its confirmed route instead of hitting as chain 0.
    f.pressure=0;
    if(f.pose===PUNCH&&f.resist>48)return;
    f.chain=f.linkUntil=0;
    const pursuit=hit.effect===Split&&f.pose===STUNNED||!hit.crag&&(hit.jade?hit.route===3:hit.route===2)&&f.pose===ICE_LIFT&&hit.blow>=3;
    if(f.pose===Split||f.buff===Armor||f.pose===FINISHER||f.pose===ECLIPSE||(controlled(f.pose)&&!pursuit))return;
    if(hit.jade){
      if(!f.resist&&(hit.effect===SECRET||hit.route===3&&(hit.blow===2||hit.blow===3))){
        f.vy=hit.blow===3?5:10;f.lock=23;pose(f,ICE_LIFT);f.age=0;
      }else if(!f.resist&&hit.blow===4){
        f.rage=Math.max(0,f.rage-15);
        f.dir=-away;f.lock=[0,14,22,27][hit.route];f.resist=f.lock+rate;
        if(hit.route===3)f.y=f.vy=0;
        pose(f,hit.route===3?KNOCKED:hit.route===2?REELING:STUNNED);
      }else if(f.resist<=48){pose(f,HURT);f.age=0;}
      return;
    }
    if(hit.route===2&&((!hit.crag&&hit.blow===2)||hit.blow===3)&&!f.resist){
      f.vy=hit.crag?8:hit.blow===2?10:5;f.lock=23;
      pose(f,ICE_LIFT);f.age=0;
      return;
    }
    if(hit.control&&!f.resist){
      f.rage=Math.max(0,f.rage-15);
      if(hit.effect===THROW||hit.effect===FALL||hit.effect===BellBreak||hit.effect===Split){
        f.y=f.vy=0;f.lock=hit.control;pose(f,KNOCKED);
      }else if(hit.effect===PULLED){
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
    if(target.hit!==tick||attacker.pose===ORBIT||(attacker.voltKit&&target.impact===Impact.periodic))return;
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
  function pulseDamage(o,damage,tick,impact=Impact.skill){
    o.impact=impact;
    o.blocked=o.pose===GUARD;
    if(o.blocked&&o.buff===Rage)damage=0;
    if(o.buff===Armor)damage=Math.ceil(damage/2);
    damage=mitigated(o,damage);
    if(o.blocked&&damage)damage=Math.max(1,Math.floor((damage*15+50)/100));
    o.damage=damage;o.blow=0;o.hit=tick;
    o.hp=Math.max(0,o.hp-damage);
    if(!o.hp)pose(o,DOWN);
  }
  // Kinds 1–4 are strums, 5 is the aerial salvo, 6 the phoenix.
  // Resolve fatigue from the source, even when the caster has since landed.
  function musicHit(f,o,tick,kind,damage,push=0){
    if(!o.hp)return;
    const normal=kind>=1&&kind<=4,solo=kind===5,phoenix=kind===6;
    const guard=o.pose===GUARD,bell=guard&&o.buff===Rage;
    const immune=bell||o.buff===Armor||o.pose===FINISHER||o.pose===ECLIPSE||o.land===18;
    let stun=0;
    const empowered=kind===4||(phoenix&&f.stacks>0);
    if(phoenix&&!bell){
      damage+=5*f.stacks;
      f.stacks=f.markTicks=0;
    }else if(kind!==0&&!bell&&(!guard||solo)){
      f.markTicks=120;
      if(++f.stacks===4){
        f.stacks=f.markTicks=0;
        stun=solo?60:30;
        const extra=solo&&!guard?16:10;
        // An ordinary block reduces the wave, not the four-mark detonation.
        if(guard)damage=Math.max(1,Math.floor((damage*15+50)/100));
        damage+=extra;
      }
    }
    if(guard&&stun)pose(o,IDLE);
    // Same-frame impacts share a damage number (e.g. phoenix + landing).
    const previous=o.hit===tick?o.damage:0;
    const impact=empowered||stun?Impact.critical:normal?Impact.basic:
      solo||phoenix||!kind?Impact.ultimate:kind===8?Impact.periodic:Impact.skill;
    pulseDamage(o,damage,tick,previous?Math.max(o.impact,impact):impact);
    o.damage+=previous;
    if(normal&&!singing(f)&&f.land!==18){
      if(!guard)f.rage=Math.min(100,f.rage+20);
      if(f.pose===PUNCH)f.connected=true;
      pressureOnBlock(f,o,tick);
    }
    if(!o.hp||immune||bound(o.pose))return;
    const away=o.x>=f.x?1:-1;
    if(push)o.x=clamp(o.x+away*(guard?32:push));
    if(stun&&(!controlled(o.pose)||o.pose===STUNNED)){
      o.chain=o.linkUntil=o.y=o.vy=0;o.lock=stun;o.resist=stun+60;
      pose(o,STUNNED);o.age=0;
    }else if(!guard&&!controlled(o.pose)){
      if(phoenix){o.dir=-away;o.lock=27;o.vy=12;o.resist=87;pose(o,LAUNCHED);}
      else if(push){pose(o,HURT);o.age=0;}
    }
  }
  function musicContacts(f,o,tick){
    if(f.id!==7)return;
    const near=(x,r)=>Math.abs(o.x-x)<=r&&o.y<125;
    const landing=f.land===18&&near(f.x,165);
    if(f.ward===60&&!f.echoLeft&&near(f.x,155))musicHit(f,o,tick,7,12,112);
    if(f.echoLeft===1&&near(f.echoX,140))musicHit(f,o,tick,7,12);
    if(f.fieldLeft&&(f.fieldLeft-1)%15===0){
      const n=Math.floor((120-f.fieldLeft)/15);
      if(f.offense){
        if(n%2&&near(f.fieldX,155))musicHit(f,o,tick,8,5);
      }else{
        if(f.hp&&Math.abs(f.x-f.fieldX)<=155&&f.y<125)f.hp=Math.min(f.maxHp,f.hp+3);
        if(o.hp&&near(f.fieldX,155))o.hp=Math.min(o.maxHp,o.hp+1+n%2);
      }
    }
    if(f.waves.length)f.waves=f.waves.filter(w=>{
      if(o.pose===ORBIT&&Math.abs(w.x-o.x)<=160){
        o.reflect=tick;
        if(!o.connected){o.connected=true;pulseDamage(f,6,tick);}
        return false;
      }
      if(Math.abs(w.x-o.x)>(w.kind===6?82:40)||o.y>=(w.kind===6?145:90))return true;
      musicHit(f,o,tick,w.kind,[0,6,6,7,11,8,24][w.kind]);
      return false;
    });
    // Resolve a point-blank phoenix before the shock moves its target.
    if(landing)musicHit(f,o,tick,0,12,112);
  }
  // Intercept before projectile contact, including ice returns and the fire wheel.
  function intercept(f,o,tick){
    if(f.pose===ORBIT&&o.blades?.length)o.blades=o.blades.filter(b=>{
      if(b.age<0||Math.abs(f.x-b.x)>160||Math.abs(b.y-f.y-70)>128)return true;
      f.reflect=tick;
      if(!f.connected){f.connected=true;pulseDamage(o,6,tick);}
      return false;
    });
    if(f.pose===ORBIT&&o.waveLeft&&Math.abs(f.x-o.waveX)<=160){
      o.waveLeft=0;f.reflect=tick;
      if(!f.connected){f.connected=true;pulseDamage(o,6,tick);}
    }
    if(f.pose!==ORBIT||o.orb<0||Math.abs(f.x-o.orb)>160||Math.abs((o.iceKit?o.orbY:75)-f.y-70)>128)return;
    o.orb=-1;
    f.reflect=tick;
    if(!f.connected){f.connected=true;pulseDamage(o,6,tick);}
  }
  // Each swallow has its own outbound contact and homing return. Flat
  // scalar fields make rollback checkpoints independent of the live match.
  const birds=['bird','twin'];
  function launchBird(f,b,y){
    f[b+'X']=clamp(f.x+f.dir*49);f[b+'Y']=y;f[b+'Age']=1;f[b+'Hit']=0;
  }
  function flyBirds(f){
    for(const b of birds){
      let x=f[b+'X'],y=f[b+'Y'],a=f[b+'Age'];
      if(x<0)continue;
      if(a>0){
        x+=18*f.birdDir;
        y+=(b==='bird'?1:-1)*(a<=12?2:-2);
        if(++a>26||x<=0||x>=1000){x=Math.min(1000,Math.max(0,x));a=-1;f[b+'Hit']=0;}
      }else{
        const dx=f.x-x,dy=f.y+72-y,len=Math.max(Math.abs(dx),Math.abs(dy));
        if(len<=23||a<=-55)x=-1;
        else{x+=Math.trunc(23*dx/len);y+=Math.trunc(23*dy/len);a--;}
      }
      f[b+'X']=x;f[b+'Y']=y;f[b+'Age']=a;
    }
  }
  function jadeContacts(f,o,tick){
    if(!f.jadeKit||!o.hp)return false;
    let root=false;
    if(f.echo===1)pulseDamage(o,8,tick);
    for(const b of birds){
      const x=f[b+'X'],y=f[b+'Y'];
      if(x<0||!o.hp)continue;
      if(o.pose===ORBIT&&Math.abs(x-o.x)<=160&&Math.abs(y-o.y-70)<=128){
        f[b+'X']=-1;o.reflect=tick;
        if(!o.connected){o.connected=true;pulseDamage(f,6,tick);}
      }else if(!f[b+'Hit']&&Math.abs(x-o.x)<=44&&y>=o.y-12&&y<=o.y+120){
        f[b+'Hit']=1;
        if(f[b+'Age']>0)pulseDamage(o,heroes[3].moves[1].damage,tick);
        else if(o.pose!==GUARD&&o.buff!==Armor&&!singing(o)&&o.land!==18)root=true;
      }
    }
    return root;
  }
  function cross(f,o,tick=-1){
    const dir=f.x<o.x?1:-1;
    const x=clamp(o.x+dir*84);
    // Only a connected second normal can exchange sides at the boundary.
    // The optional skill recast never displaces the target.
    if(Math.abs(x-o.x)<64){
      if(tick<0||bound(o.pose)||singing(o)||o.land===18)return;
      o.x=x-dir*84;
    }
    if(tick>=0){f.crossFrom=f.x;f.crossTick=tick;}
    f.x=x;f.dir=-dir;
  }
  function jadeFollow(f,o,h,tick){
    if(!h?.jade||!f.hp||!o.hp)return;
    if(!f.gust&&h.effect===SPECIAL&&f.pose===SPECIAL&&!o.blocked&&Math.abs(clamp(o.x+f.dir*84)-o.x)>=64){f.slip=29;f.buffered=0;}
    if(h.effect===SECRET&&f.pose===SECRET&&o.pose===ICE_LIFT&&!o.blocked){
      f.chain=2;f.route=3;f.linkUntil=tick+22;
    }
    if(!h.normal)return;
    if(h.blow===4&&!o.blocked&&f.buff===Haste)f.echo=6;
    if(f.pose!==PUNCH||h.blow!==2)return;
    if(!f.gust&&h.route===2&&!o.blocked)cross(f,o,tick);
    if(h.route===3&&(o.blocked||o.pose!==ICE_LIFT))f.linkUntil=0;
  }
  function iceContacts(f,o,tick){
    if(!f.iceKit||!o.hp)return;
    const exposed=o.pose!==GUARD&&o.buff!==Armor&&!singing(o)&&o.land!==18;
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
    if(f.storm%frost.stormInterval===0)pulseDamage(o,rain.damage,tick,Impact.periodic);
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
    f.impact=Impact.periodic;
    f.damage=mitigated(f,3);f.hp=Math.max(0,f.hp-f.damage);f.hit=tick;f.blocked=false;f.blow=0;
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
      if(readyUltimate(f,target)){
        // Capture down at the press even if the thumb lifts before the next step.
        f.pressed|=tapped;
        if(f.id===8&&(tapped&ULT))f.pressed|=keys&LOW;
      }else f.pressed|=tapped&~ULT;
      const back=dir>0?L:R,forward=dir>0?R:L;
      if(this.combos&&!f.id&&this.roundTick>=countdown&&((keys&3)===back||(f.held&3)===back))
        f.reversal=dir*(this.tick+reversalTicks);
      if(tapped&(JUMP|HIT|SKILL|ALT)){
        f.buffered=keys&(JUMP|HIT|SKILL|ALT|UP|LOW|(f.jadeKit||f.voltKit||f.monkKit||f.id>=7?3:0));
        if(f.id===7&&!(tapped&HIT))f.buffered&=~HIT;
        if(f.id===8)f.buffered&=~((ALT|SKILL)&~tapped);
        if(f.jadeKit&&!(tapped&SKILL))f.buffered&=~SKILL;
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
      let d=a.x<=b.x?1:-1;
      ignite(a,b,d);ignite(b,a,-d);
      const linkedA=linkCapture(a,b,d),linkedB=linkCapture(b,a,-d);
      move(a,d,this);move(b,-d,this);
      if((a.pose===Exchange&&a.age===6)||(b.pose===Exchange&&b.age===6)){
        d=a.x<=b.x?1:-1;
        if(a.pose===Exchange)a.dir=d;
        if(b.pose===Exchange)b.dir=-d;
      }
      if(a.slip===-8||b.slip===-8){
        if(a.slip===-8&&b.slip===-8){[a.x,b.x]=[b.x,a.x];a.dir=-d;b.dir=d;}
        else if(a.slip===-8)cross(a,b);else cross(b,a);
        d=a.x<=b.x?1:-1;
      }
      flyBlades(a,b);flyBlades(b,a);
      interceptProjectiles(a,b);interceptProjectiles(b,a);
      const rootB=jadeContacts(a,b,this.tick),rootA=jadeContacts(b,a,this.tick);
      if(a.y<85&&b.y<85&&Math.abs(a.x-b.x)<64){
        const mid=Math.max(80,Math.min(920,Math.floor((a.x+b.x)/2)));
        if(bound(a.pose)||singing(a))b.x=clamp(a.x+d*64);
        else if(bound(b.pose)||singing(b))a.x=clamp(b.x-d*64);
        else{a.x=mid-d*32;b.x=mid+d*32;}
      }
      intercept(a,b,this.tick);intercept(b,a,this.tick);
      musicContacts(a,b,this.tick);musicContacts(b,a,this.tick);
      iceContacts(a,b,this.tick);iceContacts(b,a,this.tick);
      // Both seats lock the warning after movement and body separation.
      if(a.bolt===37)a.aim=b.x;
      if(b.bolt===37)b.aim=a.x;
      if(a.palm===49)a.palmX=b.x;
      if(b.palm===49)b.palmX=a.x;
      monkContacts(a,b,this.tick);monkContacts(b,a,this.tick);
      voltContacts(a,b,this.tick);voltContacts(b,a,this.tick);
      bladeContacts(a,b,this.tick);bladeContacts(b,a,this.tick);
      river(a,b,this.tick);river(b,a,this.tick);
      const hits=[linkedB?swordHit(6,0,0,ORBIT,Impact.ultimate):contact(b,a),
                  linkedA?swordHit(6,0,0,ORBIT,Impact.ultimate):contact(a,b)];
      if(evade(a,b,hits[0]))hits[0]=null;
      if(evade(b,a,hits[1]))hits[1]=null;
      if(parry(a,b,hits[0],this.tick))hits[0]=null;
      if(parry(b,a,hits[1],this.tick))hits[1]=null;
      for(let i=0;i<2;i++){
        const attacker=this.fighters[1-i];
        if(hits[i]?.normal){
          // A guarded punch advances the string without granting rage or hit effects.
          if(this.fighters[i].pose!==GUARD)attacker.rage=Math.min(100,attacker.rage+20);
          if(attacker.voltKit&&this.fighters[i].pose!==GUARD){
            attacker.cells=Math.min(3,attacker.cells+1);attacker.decay=300;
          }
          if(attacker.chain&&Math.abs(attacker.chain)<4)attacker.linkUntil=this.tick+linkWindow;
        }
      }
      burn(a,this.tick);burn(b,this.tick);
      for(let i=0;i<2;i++){
        const target=this.fighters[i],previous=hits[i]&&target.hit===this.tick?target.damage:0;
        takeHit(target,hits[i],i?d:-d,this.tick);
        const attacker=this.fighters[1-i];
        if(previous&&(attacker.voltKit||attacker.monkKit))target.damage+=previous;
        if(hits[i]?.effect===THROW&&target.pose===KNOCKED&&!target.age)toss(attacker,target);
      }
      if(hits[1])swordFollow(a,b,this.tick);
      if(hits[0])swordFollow(b,a,this.tick);
      if(a.hit===this.tick||b.hit===this.tick){
        for(const p of [a,b])if(p.monkKit&&p.zen)p.fadeZen=480;
        if(a.voltKit&&a.cells)a.decay=300;
        if(b.voltKit&&b.cells)b.decay=300;
      }
      loomFollow(a,b,hits[1]);loomFollow(b,a,hits[0]);
      lingFollow(a,b,hits[1]);lingFollow(b,a,hits[0]);
      jadeFollow(a,b,hits[1],this.tick);jadeFollow(b,a,hits[0],this.tick);
      // Contacts follow movement. Refresh after the whole step so a return
      // always stops the next 30 movement steps, including the final one.
      a.gust=rootA?rate/2:Math.max(0,a.gust-1);
      b.gust=rootB?rate/2:Math.max(0,b.gust-1);
      // Two simultaneous hooks converge without crossing or favouring seat zero.
      if(a.pose===PULLED&&b.pose===PULLED&&!a.age&&!b.age){
        const half=(a.charged||b.charged)?62:52;
        const mid=Math.max(48+half,Math.min(952-half,Math.floor((a.x+b.x)/2)));
        a.destination=mid-d*half;b.destination=mid+d*half;
      }
      const active=a.hp&&b.hp&&this.roundTick<endTick;
      if(active){
        if(a.id!==7&&(!a.iceKit||hits[1]))pressureOnBlock(a,b,this.tick);
        if(b.id!==7&&(!b.iceKit||hits[0]))pressureOnBlock(b,a,this.tick);
      }
      a.canUlt=!!active&&readyUltimate(a,b);b.canUlt=!!active&&readyUltimate(b,a);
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
    if(f.id===10){
      const target=match.fighters[0];
      if(target.pose===Ensnared||target.pose===SilkNet)pose(target,IDLE);
      if(f.pose===Theatre||f.pose===Exchange)pose(f,IDLE);
    }
    if(f.id===9){
      const target=match.fighters[0];target.tether=0;
      if(target.pose===Suspended)pose(target,target.y?AIR:IDLE);
      if(f.pose===Petals||f.pose===Plunge)pose(f,f.y?AIR:IDLE);
    }
    if(f.id===8){f.waveLeft=f.recut=f.bladeMask=0;f.blades=[];f.bladeHit=-1;}
    if(f.monkKit){if(f.cage)match.fighters[0].gust=0;f.bead=f.mirrorX=-1;f.cage=f.palm=f.perfect=f.karma=0;}
    if(f.voltKit){f.shots=[];f.rod=f.bolt=f.repeat=f.barrier=f.barrierX=0;}
    if(f.id===7){f.waves=[];f.echoLeft=f.fieldLeft=f.charge=f.shotWait=0;}
    f.orb=f.birdX=f.twinX=-1;f.storm=f.slip=f.echo=0;
    if([WALK,GUARD,PUNCH,KICK,RISING,SWEEP,DRAGON,WHEEL,ECLIPSE,VOLLEY,ORBIT,COUNTER,STAKE,JUDGMENT,YIELD,TRANSFER,DIVE,RETURN,GATHER,RIPOSTE,HEAVEN,Drink,Lean,DrawBack,Ghost,CrossCut,Moon,Split,...casts].includes(f.pose))
      pose(f,f.y||f.vy?AIR:IDLE);
  }
  // Local CPU decisions only. Read visible actions and projectiles, never
  // pending player inputs. Keep the reaction intervals in fight.js.
  function bot(match,level){
    const [you,ai]=match.fighters;
    const dist=Math.abs(you.x-ai.x),forward=you.x<ai.x?L:R,back=3-forward;
    const chance=p=>Math.random()<p;
    const reacting=chance([.24,.58,.84][level]);
    const reach=ai.cragReach||108;
    const link=ai.chain&&Math.abs(ai.chain)<4&&ai.linkUntil>=match.tick;
    const exposed=you.fatigue||controlled(you.pose)||you.pose===Drink||you.pose===TIRED;
    const incoming=(x,dir)=>x>=0&&(ai.x-x)*dir>0&&Math.abs(x-ai.x)<[420,330,224][level];
    const missile=you.shots?.some(s=>incoming(s.x,s.dir))||you.waves?.some(w=>incoming(w.x,w.dir))||
      incoming(you.orb,you.orbDir)||incoming(you.bead,you.beadDir)||
      incoming(you.birdX,you.birdDir)||incoming(you.twinX,you.birdDir)||
      you.blades?.some(s=>s.age>=0&&incoming(s.x,Math.sign(s.vx)));
    const swing=you.pose===PUNCH&&!you.connected&&dist<=(you.cragReach||166);
    // Guard a visible follow-up instead of mashing through a faster string.
    const follow=you.pose===PUNCH&&you.connected&&Math.abs(you.chain)<4&&
      (heroes[you.id].tempo<=16||you.buff===Haste||ai.blocked||you.voltKit)&&
      match.tick-ai.hit<=18&&dist<=(you.cragReach||178);
    const danger=missile||swing||follow||(you.pose===FINISHER&&dist<400&&!you.connected&&!singing(you))||
      (dist<205&&[KICK,RISING,SWEEP,DRAGON,SPECIAL,BURST,SECRET].includes(you.pose)&&!you.connected)||
      (you.cragKit&&you.pose===SPECIAL&&!you.connected&&dist<480);
    if(ai.fatigue)return 0;
    if(ai.pose===HURT&&ai.age<4&&level&&you.jadeKit)return back;
    if(singing(ai))return HIT|(level&&ai.age>=186&&ai.stacks>=2?LOW:0);
    if(ai.pose===ORBIT)return dist>100?forward:0;
    if(ai.pose===GATHER)return you.pose===GUARD||dist>145?HIT:0;
    if(controlled(ai.pose)||ai.pose===DOWN)return 0;
    // U is edge-triggered. A previous press must be released before the next one.
    const ult=ai.canUlt&&!(ai.held&ULT);
    if(ult&&captureLink(ai,you))return ULT;
    if(!ai.id&&ult&&you.pose===TRAPPED)return ULT;
    if(ai.monkKit&&ai.karma&&dist<177)return ai.held&HIT?0:HIT;
    if(ai.id===8&&ai.recut)return ai.held&SKILL?0:SKILL;
    if(ai.jadeKit&&ai.slip>0&&level&&!(ai.held&SKILL)&&chance(.65))return SKILL;
    if(ai.cragKit&&you.pose===STUNNED&&dist<=175)return !ai.altCool?ALT:HIT;
    if(ai.id===9&&you.tether&&dist<150&&!ai.altCool)return ALT;
    if(ai.voltKit&&ai.buff===Overload&&ult&&(singing(you)||you.pose===LAUNCHED||ai.buffLeft<88))return LOW|ULT;
    if(ult&&you.pose!==GUARD){
      if(ai.id===10||ai.id===9){
        if(dist<365||ai.thread&&Math.abs(ai.dollX-you.x)<140)return ULT;
      }else if(ai.id===8){
        if(dist<465)return ULT|(ai.wine===2&&!captureProtected(you)?LOW:0);
      }else if(ai.monkKit){
        if(!ai.buff)return ULT;
        if(ai.buffLeft<105||exposed&&you.hp<=52)return LOW|ULT;
      }else if(ai.voltKit){
        if(!ai.buff)return ULT;
      }else if(ai.id!==0||dist<410)return ULT;
    }
    // Shen cannot afford to trade blows. Cover the telegraph or use
    // the drunken counter while still in reach of the attacker.
    if(ai.id===8&&level&&danger&&!ai.y){
      if(ai.wine===2&&!ai.secretCool&&dist<166&&!missile)return LOW|ALT;
      return back;
    }
    // Avoid feeding the fourth blocked hit. React to telegraphs with a
    // counter where possible; do not stay in guard against a spent attack.
    if(level&&ai.pressure===pressureLimit-1&&you.pose===GUARD)return 0;
    if(level&&!ai.y&&!ai.gust&&!ai.tether&&dist>=260&&dist<=480&&you.cragKit&&!you.cool&&chance(.34))return forward|JUMP;
    if(level&&you.id===7&&dist>156&&you.waves.some(w=>incoming(w.x,w.dir))&&!ai.y&&!ai.barrier){
      if(ai.voltKit&&!ai.cool)return back|SKILL;
      if(ai.monkKit&&!ai.cool)return SKILL;
      if(you.stacks>0||singing(you))return back;
    }
    // Once committed to an attack, finish the motion before changing plans.
    const committed=ai.pose===PUNCH&&ai.age<heroes[ai.id].tempo-3;
    if(reacting&&danger&&!exposed&&!ai.y&&!committed){
      if(ai.voltKit&&missile&&!ai.cool&&!ai.barrier)return back|SKILL;
      if(ai.monkKit&&!ai.cool)return SKILL|(level===2&&!missile&&ai.zen===3?back:0);
      if(ai.id===7&&!ai.cool&&dist<144)return back|SKILL;
      if(ai.cragKit&&missile&&ai.buff===Rage&&!ai.altCool)return ALT;
      if(!ai.barrier&&(missile||!link||you.pose===FINISHER)){
        if(missile&&dist>200&&dist<495&&!ai.gust&&!ai.tether&&chance(.32))return JUMP|forward;
        if(!follow||ai.pose===GUARD||chance(.64))return back;
      }
    }
    if(ai.y>0&&ai.pose===AIR&&ai.id!==9&&!ai.cragKit){
      if(dist<146&&ai.id!==7&&ai.id!==8)return forward|HIT;
      return forward;
    }
    if(ai.id!==7&&!exposed&&!link&&chance([.24,.08,.025][level]))return 0;
    if(ai.id===10){
      const nearDoll=ai.thread&&Math.abs(ai.dollX-you.x)<150;
      if(nearDoll||!ai.thread&&dist<=174||link){
        return HIT|(link&&ai.chain===3?[0,forward,UP,LOW][Math.floor(Math.random()*4)]:0);
      }
      if(ai.thread){
        if(!ai.altCool){
          const between=(you.x-ai.x)*(you.x-ai.dollX)<=0;
          return ALT|(between?0:LOW);
        }
        return dist<128?back:forward;
      }
      if(!ai.cool&&dist<401)return SKILL;
      if(!ai.altCool&&dist<224)return ALT;
    }else if(ai.id===9){
      if(ai.y&&!ai.altCool&&dist<209)return ALT;
      if(ai.bells===4&&!ai.cool&&!you.resist&&dist<240&&you.pose===GUARD)return LOW|SKILL;
      if(link||dist<=138)return HIT|forward|(ai.chain===1?(chance(.35)?UP:chance(.35)?LOW:0):0);
      if(!ai.cool&&dist<355)return SKILL|(you.pose===GUARD&&ai.bells<4?LOW:0);
      if(!ai.altCool&&dist<232)return ALT;
    }else if(ai.id===8){
      if(link||dist<=137)return HIT|(ai.chain===1?(ai.wine?back:chance(.4)?UP:0):0);
      // Leave time for the 33-frame drink. Avoid pre-emptively drinking
      // into the reach of a hook, puppet or an incoming projectile.
      if(!ai.altCool&&ai.wine<2&&!missile&&(dist>515||dist>245&&exposed||
          dist>415&&you.id!==2&&you.id!==7&&you.id!==10&&chance(.38)))return ALT;
      if(!ai.cool&&dist<(ai.wine?740:330))return SKILL;
    }else if(ai.id===7){
      if(!ai.cool&&dist<143)return SKILL|(level&&dist<94?back:0);
      if(!ai.altCool&&dist<134)return LOW|ALT;
      if(!ai.altCool&&ai.hp<=ai.maxHp-23&&dist>285)return ALT;
      if(dist<=635)return ai.held&HIT?0:HIT;
    }else if(ai.monkKit){
      if(link||dist<=128)return HIT|(ai.chain===3&&ai.hp<120?back:0);
      if(!ai.altCool&&dist<530)return ALT;
    }else if(ai.voltKit){
      if(ai.buff===Overload&&dist>154&&dist<=580&&ai.barrier&&you.pose!==GUARD)return HIT;
      if(!ai.cool&&!link&&dist<=360&&(ai.cells===3||dist>125))return SKILL;
      if(link||dist<=120)return HIT|(ai.chain===3&&you.y?UP:0);
      if(ai.rod&&!ai.cool&&Math.abs(you.x-ai.rodX)<146)return SKILL;
      if(!ai.altCool&&dist<277&&dist>129&&level)return LOW|ALT;
      if(!ai.altCool&&dist<550&&(ai.cool||chance(.22)))return ALT;
      if(!ai.cool&&dist<370)return SKILL;
      if(ai.buff===Overload&&dist<525)return HIT;
    }else if(ai.jadeKit){
      if(link||dist<=146)return HIT|(link?0:chance(.32)?UP:chance(.5)?forward:0);
      if(!ai.altCool&&dist<164)return LOW|ALT;
      if(!ai.cool&&dist<361)return SKILL;
      if(!ai.altCool&&dist<525)return ALT;
    }else if(ai.cragKit){
      if(ai.y&&!ai.altCool&&Math.abs(dist-121-ai.y)<72)return ALT;
      if(link||dist<=reach)return HIT;
      if(!ai.cool&&dist<478&&you.pose!==GUARD)return SKILL;
      if(level&&!ai.altCool&&dist<295&&chance(.16))return JUMP|forward;
    }else if(ai.iceKit){
      if(link||dist<=130)return HIT;
      if(!ai.altCool&&dist<=182)return ALT;
      if(!ai.cool&&ai.orb<0&&dist>205)return SKILL|(level&&dist<350&&chance(.28)?LOW:0);
      if(ai.orb>=0&&!ai.returning&&dist<330&&!you.mark&&level)return back;
    }else if(!ai.id){
      if(link||dist<=118)return HIT;
      if(!ai.altCool&&ai.orb<0&&level&&dist>172&&dist<480){
        if(ai.held===back)return forward|ALT;
        if(chance(.62))return back;
      }
      if(!ai.cool&&dist<150&&level)return UP|SKILL;
      if(!ai.altCool&&dist<=170)return ALT;
      if(!ai.cool&&dist<=322)return SKILL;
      if(!ai.cool&&dist>360&&chance(.32))return LOW|SKILL;
    }else if(dist<=reach)return HIT;
    return forward;
  }
  return {roster,rivalFor,captureLink,captureProtected,qian:{Exchange,SilkNet,Theatre,Ensnared},ling:{Plunge,Petals,Suspended},shen:{Drink,Lean,DrawBack,Ghost,CrossCut,Moon,Split},Impact,Match,previewStep,groundVelocity,clamp,bot,stopBot,rate,countdown,endTick,intermission,pressureLimit,fatigueTicks,heroes,casts,Dash,Bolt,Wave,blaze,frost,crag,jade,volt,monk,movesFor,legacyIce};
})();
if(typeof module!=='undefined')module.exports=Arena;
