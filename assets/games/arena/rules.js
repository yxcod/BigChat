// Mirrors Arena.cpp. The local simulation is only used for solo play.
const Arena = (() => {
  const L=1, R=2, BLOCK=4, JUMP=8, HIT=16, SKILL=32, UP=64, LOW=128;
  const IDLE=0, WALK=1, GUARD=2, AIR=3, PUNCH=4, KICK=5, SPECIAL=6, HURT=7, DOWN=8, RISING=9, SWEEP=10;
  const rate=60, countdown=rate*2, endTick=countdown+60*rate, intermission=90;
  const durations=[0,0,0,0,16,21,34,11,0,26,23];
  const clamp=x=>Math.max(48,Math.min(952,x));
  function fighter(id,x,dir){
    return {id,x,dir,y:0,vy:0,hp:100,pose:IDLE,age:0,cool:0,orb:-1,orbDir:1,
      held:0,pressed:0,lastInput:0,hit:-1,damage:0,connected:false,buffered:0,expires:0};
  }
  function pose(p,value){
    if(p.pose!==value){p.pose=value;p.age=0;p.connected=false;}
  }
  function move(f,dir,tick){
    f.age++;
    if(f.cool)f.cool--;
    if(tick-f.lastInput>24)f.held=0;
    let keys=f.held|f.pressed;
    f.pressed=0;
    if(f.orb>=0){
      f.orb+=11*f.orbDir;
      if(f.orb<0||f.orb>1000)f.orb=-1;
    }
    if(durations[f.pose]&&f.age>=durations[f.pose])pose(f,IDLE);
    if(!durations[f.pose]){
      if(f.buffered&&tick<=f.expires)keys=(keys&~(UP|LOW))|f.buffered;
      f.buffered=0;
      f.dir=dir;
      if(!f.y&&(keys&BLOCK))pose(f,GUARD);
      else{
        if(!f.y&&(keys&JUMP))f.vy=16;
        const air=f.y||f.vy;
        const dx=Number(!!(keys&R))-Number(!!(keys&L));
        f.x+=5*dx;
        if(!air&&(keys&SKILL)&&!f.cool){pose(f,SPECIAL);f.cool=3*rate;}
        else if(keys&HIT)pose(f,air?KICK:keys&UP?RISING:keys&LOW?SWEEP:PUNCH);
        else pose(f,air?AIR:dx?WALK:IDLE);
      }
    }else if(f.pose===KICK)f.x+=4*f.dir;
    else if(f.pose===SPECIAL){
      if(f.id===0&&f.age>=4&&f.age<=17&&!f.connected)f.x+=15*f.dir;
      if(f.id===1&&f.age===9){f.orbDir=f.dir;f.orb=f.x+50*f.dir;}
    }
    f.x=clamp(f.x);
    if(f.vy||f.y){
      f.y=Math.max(0,f.y+f.vy);
      f.vy=f.y?f.vy-1:0;
    }
  }
  function contact(f,o){
    const dx=(o.x-f.x)*f.dir,dy=o.y-f.y;
    if(f.orb>=0&&Math.abs(f.orb-o.x)<42&&o.y<80){f.orb=-1;return 18;}
    if(f.connected||dx<0)return 0;
    let damage=0;
    if(f.pose===PUNCH&&f.age>=3&&f.age<=7&&dx<=108&&Math.abs(dy)<80)damage=10;
    if(f.pose===KICK&&f.age>=2&&f.age<=16&&dx<=125&&dy>=-145&&dy<=70)damage=14;
    if(f.pose===SPECIAL&&f.id===0&&f.age>=6&&f.age<=18&&dx<=124&&o.y<91)damage=22;
    if(f.pose===RISING&&f.age>=4&&f.age<=13&&dx<=105&&dy<=150)damage=16;
    if(f.pose===SWEEP&&f.age>=5&&f.age<=12&&dx<=139&&o.y<28)damage=13;
    if(damage)f.connected=true;
    return damage;
  }
  class Match {
    constructor(first,second){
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
      f.pressed|=tapped;
      if(tapped&(JUMP|HIT|SKILL)){
        f.buffered=keys&(JUMP|HIT|SKILL|UP|LOW);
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
      move(a,d,this.tick);move(b,-d,this.tick);
      if(a.y<85&&b.y<85&&Math.abs(a.x-b.x)<64){
        const mid=Math.max(80,Math.min(920,Math.floor((a.x+b.x)/2)));
        a.x=mid-d*32;b.x=mid+d*32;
      }
      const hits=[contact(b,a),contact(a,b)];
      const launch=[b.pose===RISING,a.pose===RISING];
      this.fighters.forEach((f,i)=>{
        if(!hits[i])return;
        f.hit=this.tick;f.damage=f.pose===GUARD?0:hits[i];
        f.x=clamp(f.x+(i?d:-d)*(f.damage?24:8));
        if(f.damage){
          f.hp=Math.max(0,f.hp-f.damage);
          if(launch[i])f.vy=10;
          pose(f,f.hp?HURT:DOWN);f.age=0;
        }
      });
      if(a.hp&&b.hp&&this.roundTick<endTick)return;
      this.roundWinner=a.hp===b.hp?-1:a.hp>b.hp?0:1;
      if(this.roundWinner===-1){
        if(++this.draws===3)this.winnerSeat=-1;
      }else{
        this.draws=0;
        if(++this.score[this.roundWinner]===2)this.winnerSeat=this.roundWinner;
      }
      this.nextRound=this.tick+intermission;
    }
  }
  function bot(match,level){
    const [you,ai]=match.fighters;
    const dist=Math.abs(you.x-ai.x),forward=you.x<ai.x?L:R;
    const danger=(you.orb>=0&&Math.abs(you.orb-ai.x)<210)||
      (dist<165&&[PUNCH,KICK,SPECIAL,RISING,SWEEP].includes(you.pose));
    if(danger&&Math.random()<[.15,.46,.76][level])return BLOCK;
    if(Math.random()<[.32,.15,.04][level])return 0;
    if(!ai.cool&&dist<(ai.id?650:305)&&Math.random()<.66)return SKILL;
    if(dist<105){
      if(you.y>0)return UP|HIT;
      const choice=Math.random();
      return choice<.18?BLOCK:choice<.45?UP|HIT:choice<.6?LOW|HIT:HIT;
    }
    if(ai.y&&dist<215)return forward|HIT;
    if(dist<138&&Math.random()<.33)return LOW|HIT;
    if(ai.id&&dist<235&&ai.cool<45&&ai.x>160&&ai.x<840)return forward===L?R:L;
    if(dist<260&&Math.random()<.23)return forward|JUMP;
    return forward;
  }
  return {Match,bot,rate,countdown,endTick,intermission};
})();
if(typeof module!=='undefined')module.exports=Arena;
