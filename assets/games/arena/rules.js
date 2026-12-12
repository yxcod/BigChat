// Solo uses the same fixed 30 Hz rules as Arena.cpp. Online clients only send
// held controls and display server snapshots, never local damage or wins.
const Arena = (() => {
  const L=1, R=2, BLOCK=4, JUMP=8, HIT=16, SKILL=32;
  const IDLE=0, WALK=1, GUARD=2, AIR=3, PUNCH=4, KICK=5, SPECIAL=6, HURT=7, DOWN=8;
  const durations=[0,0,0,0,13,15,23,8,0];
  const clamp=x=>Math.max(55,Math.min(945,x));
  function fighter(id,x,dir){
    return {id,x,dir,y:0,vy:0,hp:100,pose:IDLE,age:0,cool:0,orb:-1,orbDir:1,
      held:0,pressed:0,lastInput:0,hit:-1,damage:0,connected:false};
  }
  function pose(p,value){
    if(p.pose!==value){p.pose=value;p.age=0;p.connected=false;}
  }
  function move(f,dir,tick){
    f.age++;
    if(f.cool)f.cool--;
    if(tick-f.lastInput>12)f.held=0;
    const keys=f.held|f.pressed;
    f.pressed=0;
    if(f.orb>=0){
      f.orb+=21*f.orbDir;
      if(f.orb<0||f.orb>1000)f.orb=-1;
    }
    if(durations[f.pose]&&f.age>=durations[f.pose])pose(f,IDLE);
    if(!durations[f.pose]){
      f.dir=dir;
      if(!f.y&&(keys&BLOCK))pose(f,GUARD);
      else{
        if(!f.y&&(keys&JUMP))f.vy=22;
        const air=f.y||f.vy;
        const dx=Number(!!(keys&R))-Number(!!(keys&L));
        f.x+=9*dx;
        if(!air&&(keys&SKILL)&&!f.cool){pose(f,SPECIAL);f.cool=90;}
        else if(keys&HIT)pose(f,air?KICK:PUNCH);
        else pose(f,air?AIR:dx?WALK:IDLE);
      }
    }else if(f.pose===KICK)f.x+=6*f.dir;
    else if(f.pose===SPECIAL){
      if(f.id===0&&f.age>=3&&f.age<=10&&!f.connected)f.x+=26*f.dir;
      if(f.id===1&&f.age===7){f.orbDir=f.dir;f.orb=f.x+60*f.dir;}
    }
    f.x=clamp(f.x);
    if(f.vy||f.y){
      f.y=Math.max(0,f.y+f.vy);
      f.vy=f.y?f.vy-2:0;
    }
  }
  function contact(f,o){
    const dx=(o.x-f.x)*f.dir,dy=o.y-f.y;
    if(f.orb>=0&&Math.abs(f.orb-o.x)<50&&o.y<96){f.orb=-1;return 18;}
    if(f.connected||dx<0)return 0;
    let damage=0;
    if(f.pose===PUNCH&&f.age>=3&&f.age<=6&&dx<=135&&Math.abs(dy)<95)damage=10;
    if(f.pose===KICK&&f.age>=2&&f.age<=11&&dx<=155&&dy>=-155&&dy<=80)damage=14;
    if(f.pose===SPECIAL&&f.id===0&&f.age>=4&&f.age<=11&&dx<=150&&o.y<110)damage=22;
    if(damage)f.connected=true;
    return damage;
  }
  class Match {
    constructor(first,second){
      this.tick=0;
      this.winnerSeat=-2;
      this.fighters=[fighter(first,265,1),fighter(second,735,-1)];
    }
    input(i,keys){
      const f=this.fighters[i];
      f.pressed|=keys&~f.held;
      f.held=keys;
      f.lastInput=this.tick;
    }
    step(){
      if(this.winnerSeat!==-2)return;
      const [a,b]=this.fighters;
      if(++this.tick<=90){a.pressed=b.pressed=0;return;}
      const d=a.x<=b.x?1:-1;
      move(a,d,this.tick);move(b,-d,this.tick);
      if(a.y<100&&b.y<100&&Math.abs(a.x-b.x)<76){
        const mid=Math.max(93,Math.min(907,Math.floor((a.x+b.x)/2)));
        a.x=mid-d*38;b.x=mid+d*38;
      }
      const hits=[contact(b,a),contact(a,b)];
      this.fighters.forEach((f,i)=>{
        if(!hits[i])return;
        f.hit=this.tick;f.damage=f.pose===GUARD?0:hits[i];
        f.hp=Math.max(0,f.hp-f.damage);
        f.x=clamp(f.x+(i?d:-d)*(f.damage?30:9));
        if(f.damage){pose(f,f.hp?HURT:DOWN);f.age=0;}
      });
      if(!a.hp||!b.hp||this.tick>=1890)this.winnerSeat=a.hp===b.hp?-1:a.hp>b.hp?0:1;
    }
  }
  // Decisions are held for a reaction interval, so feints and counterattacks work.
  function bot(match,level){
    const [you,ai]=match.fighters;
    const dist=Math.abs(you.x-ai.x),forward=you.x<ai.x?L:R;
    const danger=(you.orb>=0&&Math.abs(you.orb-ai.x)<230)||
      (dist<180&&[PUNCH,KICK,SPECIAL].includes(you.pose));
    if(danger&&Math.random()<[.15,.46,.76][level])return BLOCK;
    if(Math.random()<[.32,.15,.04][level])return 0;
    if(!ai.cool&&dist<(ai.id?650:334)&&Math.random()<.66)return SKILL;
    if(dist<132)return Math.random()<.25?BLOCK:HIT;
    if(ai.y&&dist<235)return forward|HIT;
    if(ai.id&&dist<250&&ai.cool<24&&ai.x>160&&ai.x<840)return forward===L?R:L;
    if(dist<290&&Math.random()<.23)return forward|JUMP;
    return forward;
  }
  return {Match,bot};
})();
if(typeof module!=='undefined')module.exports=Arena;
