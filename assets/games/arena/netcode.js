'use strict';
// Simulation, scores and room events always use server seats. Only the camera,
// the HUD and the horizontal stick axis use the local player's perspective.
const ArenaNet=(Arena=>{
  // Ordered fields of GameRoomService.cpp's self-contained fightersV1 packet.
  const fields=[
    'id','x','y','dir','hp','maxHp','rage','canUlt','altCool','secretCool',
    'orbSlot','buff','buffLeft','resist','lock','pose','age','cool','orb',
    'orbDir','hit','damage','blocked','pressure','fatigue','ack','held',
    'lastInput','vy','connected','buffered','expires'
  ];
  const iceFields=['route','orbY','orbVy','bounces','touched','returning','mark','chill','storm','zone','iced'];
  const jadeFields=['gust','route','slip','echo','birdDir','birdX','birdY','birdAge','birdHit',
    'twinX','twinY','twinAge','twinHit','crossFrom','crossTick'];
  function decode(state){
    if(!state?.fightersV1&&!state?.strikes&&!state?.ice&&!state?.crag&&!state?.jade&&!state?.music&&!state?.qian&&!state?.ling&&!state?.shen&&!state?.monk&&!state?.volt&&!state?.impact)return state;
    const pair=state.fightersV1;
    if(pair&&(!Array.isArray(pair)||pair.length!==2||
       pair.some(row=>!Array.isArray(row)||row.length!==fields.length)))return null;
    const fighters=pair?pair.map(row=>{
      const p={};
      for(let i=0;i<fields.length;i++)p[fields[i]]=row[i];
      return p;
    }):state.fighters?.map(p=>({...p}));
    // Two optional nibbles leave the fixed fightersV1 layout unchanged.
    if(Number.isInteger(state.impact))fighters?.forEach((p,i)=>{
      p.impact=(state.impact>>(4*i))&15;
    });
    if(state.ice){
      if(!Array.isArray(state.ice)||state.ice.length!==2||fighters?.length!==2||
          state.ice.some(row=>!Array.isArray(row)||row.length!==iceFields.length||!row.every(Number.isInteger)))return null;
      fighters.forEach((p,i)=>{
        p.iceKit=p.id===1;
        iceFields.forEach((key,j)=>p[key]=state.ice[i][j]);
      });
    }
    if(state.crag){
      // Four-field checkpoints are the previous 145-unit hammer rules.
      const width=state.crag[0]?.length;
      if(!Array.isArray(state.crag)||state.crag.length!==2||fighters?.length!==2||
          (width!==4&&width!==5)||state.crag.some((row,i)=>!Array.isArray(row)||
            row.length!==width||!row.every(Number.isInteger)||
            (width===5&&row[4]!==(fighters[i].id===2?Arena.crag.reach:0))))return null;
      fighters.forEach((p,i)=>{
        p.cragKit=p.id===2;
        p.cragReach=state.crag[i][4]??(p.cragKit?Arena.crag.legacyReach:0);
        [p.route,p.destination,p.charged,p.reflect]=state.crag[i];
      });
    }
    if(state.jade){
      if(!state.strikes||!Array.isArray(state.jade)||state.jade.length!==2||fighters?.length!==2||
          state.jade.some((row,i)=>!Array.isArray(row)||!row.every(Number.isInteger)||
            row.length!==(fighters[i].id===3?jadeFields.length:1)))return null;
      fighters.forEach((p,i)=>{
        p.jadeKit=p.id===3;
        state.jade[i].forEach((value,j)=>p[jadeFields[j]]=value);
      });
    }
    if(state.qian){
      if(!state.strikes||!Array.isArray(state.qian)||state.qian.length!==2||fighters?.length!==2)return null;
      for(const [i,p] of fighters.entries()){
        const row=state.qian[i];
        if(!Array.isArray(row)||row.length!==(p.id===10?3:0)||!row.every(Number.isInteger))return null;
        if(p.id!==10)continue;
        [p.route,p.thread,p.dollX]=row;
        if(p.route<0||p.route>3||p.thread<0||p.thread>252||
           (p.thread?p.dollX<48||p.dollX>952:p.dollX!==-1))return null;
      }
    }else if(fighters?.some(p=>p.id===10))return null;
    if(state.ling){
      const keys=['tether','pullTo','route','bells','bellFade','ringPower','kicks'];
      if(!state.strikes||!Array.isArray(state.ling)||state.ling.length!==2||fighters?.length!==2)return null;
      for(const [i,p] of fighters.entries()){
        const row=state.ling[i];
        if(!Array.isArray(row)||row.length!==(p.id===9?7:2)||!row.every(Number.isInteger))return null;
        row.forEach((v,j)=>p[keys[j]]=v);
        if(p.tether<0||p.tether>88||p.pullTo<0||p.pullTo>1000)return null;
        if(p.id===9&&(p.route<0||p.route>3||p.bells<0||p.bells>4||p.bellFade<0||p.bellFade>180||
           p.ringPower<0||p.ringPower>1||![0,5,7,9].includes(p.kicks)))return null;
      }
    }else if(fighters?.some(p=>p.id===9))return null;
    if(state.shen){
      const keys='route wine wineLeft recut originX shadowTick waveX waveDir waveLeft'.split(' ');
      if(!state.strikes||!Array.isArray(state.shen)||state.shen.length!==2||fighters?.length!==2)return null;
      for(const [i,p] of fighters.entries()){
        const row=state.shen[i];
        if(!Array.isArray(row)||!row.every(Number.isInteger))return null;
        if(p.id!==8){if(row.length)return null;continue;}
        const n=keys.length;
        if(row.length!==n&&(row.length<n+2||row.length>n+26||(row.length-n-2)%6))return null;
        keys.forEach((key,j)=>p[key]=row[j]);
        p.bladeMask=row[n]??0;p.bladeHit=row[n+1]??-1;p.blades=[];
        for(let j=n+2;j<row.length;j+=6){
          const [slot,age,x,y,vx,vy]=row.slice(j,j+6);
          if(slot<0||slot>3||age< -39||age>50)return null;
          p.blades.push({slot,age,x,y,vx,vy});
        }
      }
    }
    if(fighters?.some(p=>p.id===8&&!Number.isInteger(p.wine)))return null;
    if(state.monk){
      const fields='gust route zen fadeZen perfect rest karma borrow redirect focus bead beadDir range beadPower cage mirrorX mirrorDir mirrorDamage palmX palm palmPower'.split(' ');
      if(!state.strikes||!Array.isArray(state.monk)||state.monk.length!==2||fighters?.length!==2)return null;
      for(const [i,p] of fighters.entries()){
        const row=state.monk[i];
        if(!Array.isArray(row)||row.length!==(p.id===5?fields.length:1)||!row.every(Number.isInteger))return null;
        p.monkKit=p.id===5;
        row.forEach((v,j)=>p[fields[j]]=v);
      }
    }
    if(state.volt){
      const fields='shock route cells decay amped repeat rodX rod detonate aim bolt force parry barrierX barrier'.split(' ');
      if(!state.strikes||!Array.isArray(state.volt)||state.volt.length!==2||fighters?.length!==2)return null;
      for(const [i,p] of fighters.entries()){
        const row=state.volt[i];
        if(!Array.isArray(row)||!row.every(Number.isInteger))return null;
        if(p.id!==4){if(row.length!==1)return null;p.shock=row[0];continue;}
        if(row.length<fields.length||(row.length-fields.length)%4)return null;
        p.voltKit=true;p.shots=[];
        fields.forEach((field,j)=>p[field]=row[j]);
        for(let j=fields.length;j<row.length;j+=4)
          p.shots.push({x:row[j],dir:row[j+1],kind:row[j+2],damage:row[j+3]});
      }
    }
    if(state.music){
      const names='phrase phraseUntil ward echoX echoLeft fieldX fieldLeft offense charge shotWait land stacks markTicks'.split(' ');
      if(!Array.isArray(state.music)||state.music.length!==2||fighters?.length!==2)return null;
      for(const [i,p] of fighters.entries()){
        const row=state.music[i];
        if(!Array.isArray(row)||!row.every(Number.isInteger))return null;
        if(p.id!==7){if(row.length)return null;continue;}
        if(row.length<names.length||(row.length-names.length)%4)return null;
        names.forEach((k,j)=>p[k]=row[j]);
        p.waves=[];
        for(let j=names.length;j<row.length;j+=4)
          p.waves.push({x:row[j],dir:row[j+1],kind:row[j+2],left:row[j+3]});
      }
    }else if(fighters?.some(p=>p.id===7&&!p.waves))return null;
    const data=state.strikes;
    if(!data)return {...state,fighters};
    if(!Array.isArray(data)||data.length!==7||fighters?.length!==2)return null;
    fighters.forEach((p,i)=>{
      p.chain=data[1+3*i];p.linkUntil=data[2+3*i];p.blow=data[3+3*i];
    });
    return {...state,fighters,strikeSeed:data[0]};
  }
  function keys(mask,seat){
    return seat===1?(mask&~3)|((mask&1)<<1)|((mask&2)>>1):mask;
  }
  function camera(state,seat){
    if(seat!==1)return state;
    return {...state,fighters:state.fighters.map(p=>({
      ...p,...(p.thread?{dollX:1000-p.dollX}:{}),...(p.pullTo?{pullTo:1000-p.pullTo}:{}),...(p.id===8?{waveDir:-p.waveDir,waveX:1000-p.waveX,originX:1000-p.originX,
        blades:p.blades?.map(b=>({...b,x:1000-b.x,vx:-b.vx}))}:{}),...(p.monkKit?{bead:p.bead<0?-1:1000-p.bead,beadDir:-p.beadDir,
        mirrorX:p.mirrorX<0?-1:1000-p.mirrorX,mirrorDir:-p.mirrorDir,palmX:p.palmX?1000-p.palmX:0}:{}),
      ...(p.voltKit?{barrierX:p.barrierX?1000-p.barrierX:0,rodX:p.rodX?1000-p.rodX:0,aim:p.aim?1000-p.aim:0,
        shots:p.shots.map(s=>({...s,x:1000-s.x,dir:-s.dir}))}:{}),...(p.id===7?{echoX:p.echoX?1000-p.echoX:0,fieldX:p.fieldX?1000-p.fieldX:0,
        waves:p.waves.map(w=>({...w,x:1000-w.x,dir:-w.dir}))}:{}),...(p.jadeKit?{crossFrom:p.crossFrom>=0?1000-p.crossFrom:-1,birdDir:-p.birdDir,birdX:p.birdX<0?-1:1000-p.birdX,
        twinX:p.twinX<0?-1:1000-p.twinX}:{}),...(p.storm?{zone:1000-p.zone}:{}),x:1000-p.x,dir:-p.dir,orb:p.orb<0?p.orb:1000-p.orb,orbDir:-p.orbDir
    }))};
  }
  const Playout=typeof module!=='undefined'?require('../shared/playout.js'):GamePlayout;
  const stepMs=1000/Arena.rate;
  const maxLead=12; // Legacy servers cannot reconcile full predictions.
  const replayWindow=8; // arena::Timeline input history, in ticks.
  const replayLimit=45; // Keep playing through short stalls, never simulate indefinitely.
  // A later snapshot can acknowledge an input retroactively applied BEFORE
  // the seed (or already outside the eight-tick edge window). Replaying that
  // seed would discard confirmed movement until the next checkpoint.
  function coversAcks(seed,state,edges){
    const ack=seed.fighters.map(f=>f.ack??0);
    for(const [tick,seat,,seq] of edges){
      if(tick<seed.tick)continue;
      if(seq!==ack[seat]%2147483647+1)return false;
      ack[seat]=seq;
    }
    return state.fighters.every((p,i)=>p.ack==null||ack[i]===p.ack);
  }
  class Playback {
    constructor(){
      this.sequence=0;this.corrections=0;this.maxCorrection=0;
      this.rtt=null;this.ackAt=null;
      this.reset();
    }
    reset(){
      this.buffer=new Playout(stepMs);
      this.track=new Map();
      this.pending=[];
      this.remote=[];
      this.history=[];
      this.confirmed=[];
      this.predictions=new Map();
      this.last=null;
      this.cache=null;
      this.clockOrigin=null;
      this.skew=0;
      this.touchAt=this.drawDelay=this.drawAt=null;
      this.renderedTick=-1;
      this.arrival=0;
      this.previous=null;
      this.state=null;
    }
    input(mask,now){
      const prior=this.pending[this.pending.length-1]?.mask??this.state?.fighters[this.state.seat].held;
      if(mask!==prior&&this.touchAt==null)this.touchAt=now;
      this.sequence=this.sequence%2147483647+1;
      this.at=this.state?.replay?Math.max(this.pending[this.pending.length-1]?.at??0,this.cursor(now)):undefined;
      if(this.cache&&this.at<this.cache.sim.tick)this.cache=null;
      this.pending.push({seq:this.sequence,mask,time:now,at:this.at});
      if(this.pending.length>64){this.pending.shift();this.cache=null;}
      return this.sequence;
    }
    remoteInput({keys,seq,at,round}){
      const s=this.state;
      if(!s?.replay||s.closed||s.winnerSeat!==-2||s.roundWinner!==-2||round!==s.round||
         !Number.isInteger(keys)||keys<0||keys>1023||(keys&192)===192||
         !Number.isInteger(at)||at<s.tick-replayWindow||at>Math.min(s.tick+replayLimit,this.cursor(this.lastNow)+8)||
         !Number.isInteger(seq)||seq<1||seq>2147483647||this.remote.length>=64)return false;
      const last=this.remote[this.remote.length-1];
      if(seq<=(last?.seq??s.fighters[1-s.seat].ack??0)||at<(last?.at??0))return false;
      if(this.cache&&at<this.cache.sim.tick)this.cache=null;
      this.remote.push({seq,at,mask:keys});
      return true;
    }
    receive(state,now,link){
      const prior=this.state;
      if(prior&&(state.tick<prior.tick||prior.winnerSeat!==-2))return false;
      if(prior&&state.tick===prior.tick&&state.winnerSeat===-2&&!state.closed)return false;
      if(prior&&(!!state.replay!==!!prior.replay||state.round!==prior.round||state.roundTick<prior.roundTick||state.seat!==prior.seat||
          state.tick-prior.tick>(state.replay?54:30)||now-this.arrival>(state.replay?900:500)))this.reset();
      this.previous=this.state;
      this.state=state;
      this.arrival=this.lastNow=now;
      this.cache=null;
      const ack=state.fighters[state.seat].ack;
      if(!this.sequence&&ack>0)this.sequence=ack;
      if(state.replay){
        this.buffer.observe(now,state.tick,link);
        this.remember(state.tick,state.fighters[1-state.seat]);
        // The initial room snapshot can sit in the Flutter bridge while the
        // WebView starts. A received tick is a hard lower bound on server time.
        // Correct the origin itself: clamping cursor() alone leaves every
        // intervening display frame stuck on the same checkpoint.
        const latestOrigin=now-state.tick*stepMs;
        const observed=latestOrigin-Math.min(150,(this.ping??66)/2);
        if(this.clockOrigin==null||this.clockOrigin>latestOrigin+stepMs/2){
          this.clockOrigin=observed;
          this.skew=0;
        }else{
          const drift=observed-this.clockOrigin;
          this.skew=this.skew*.8+drift*.2;
          if(Math.abs(this.skew)>stepMs*.65)
            this.clockOrigin+=Math.max(-1.5,Math.min(1.5,this.skew*.06));
        }
        this.history.push(state);
        // Keep two windows: a late direction update may invalidate the
        // nearest seed. The new packet replaces its entire overlapping span.
        const floor=state.tick-2*replayWindow;
        while(this.history[0].tick<floor)this.history.shift();
        this.confirmed=this.confirmed.filter(([tick])=>tick>=floor&&tick<state.tick-replayWindow)
          .concat(state.replay.edges??[]);
        const seen=this.predictions.get(state.tick);
        if(seen)state.fighters.forEach((p,i)=>{
          this.maxCorrection=Math.max(this.maxCorrection,Math.hypot(p.x-seen[i][0],p.y-seen[i][1]));
        });
        if(seen&&state.fighters.some((p,i)=>
          [p.x,p.y,p.hp,p.pose,p.rage,p.hit].some((x,j)=>seen[i][j]!==x)))this.corrections++;
        for(const tick of this.predictions.keys())if(tick<=state.tick)this.predictions.delete(tick);
      }
      const index=this.pending.findIndex(item=>item.seq===ack);
      if(index>=0){
        const delay=now-this.pending[index].time;
        if(delay>=0){this.ackAt=now;this.rtt=this.rtt==null?delay:this.rtt*.75+delay*.25;}
        this.pending.splice(0,index+1);
      }
      // Pre-ack servers still get a short visual response, without replaying
      // a tap indefinitely. Reconnects always start with a fresh snapshot.
      const cutoff=now-(ack==null?90:state.replay?950:420);
      while(this.pending[0]?.time<cutoff)this.pending.shift();
      const confirmed=state.fighters[1-state.seat].ack??0;
      while(this.remote.length&&(this.remote[0].seq<=confirmed||this.remote[0].at<state.tick-replayWindow))
        this.remote.shift();
      if(state.roundWinner!==-2||state.winnerSeat!==-2||state.closed)this.pending.length=this.remote.length=0;
      return true;
    }
    // Estimate the authority's current frame, never a client-provided time in
    // milliseconds. The server clamps this again against its own history.
    cursor(now){
      if(this.state.replay){
        const local=Math.round((now-this.clockOrigin)/stepMs);
        return Math.min(this.state.tick+replayLimit-1,
          Math.max(this.state.tick,local,(this.last?.tick??0)-1));
      }
      const age=Math.max(0,now-this.arrival);
      const half=(this.ping??this.rtt??66)/2;
      return this.state.tick+Math.min(maxLead-1,Math.round((age+half)/stepMs));
    }
    // Only positions of the other seat enter the display history. Replaying
    // a corrected tick overwrites the prediction, never the reverse.
    remember(tick,p){
      this.track.set(tick,{x:p.x,y:p.y,pose:p.pose,dir:p.dir,hit:p.hit});
      if(this.track.size>24)
        for(const t of this.track.keys())if(t<tick-12)this.track.delete(t);
    }
    buffered(state,now){
      if(!state.replay||this.buffer.time==null)return state;
      const delay=this.buffer.advance(now);
      const at=state.tick-delay/stepMs,lo=Math.floor(at);
      const a=this.track.get(lo),b=this.track.get(lo+1);
      const i=1-state.seat,p=state.fighters[i],other=state.fighters[state.seat];
      // Combat, facing changes and close contact take precedence over delay.
      if(!a||!b||p.pose>3||p.fatigue||p.hp<=0||other.pose>3||
         Math.abs(p.x-other.x)<120||p.x<=48||p.x>=952||
         a.hit!==p.hit||b.hit!==p.hit||a.dir!==p.dir||b.dir!==p.dir||
         a.pose>3||b.pose>3||(a.pose===3)!==(p.pose===3)||(b.pose===3)!==(p.pose===3))return state;
      const x=a.x+(b.x-a.x)*(at-lo),y=a.y+(b.y-a.y)*(at-lo);
      if(Math.abs(x-p.x)>60||Math.abs(y-p.y)>48||Math.abs(x-other.x)<80)return state;
      const fighters=state.fighters.slice();
      fighters[i]={...p,x,y};
      return {...state,fighters};
    }
    rollback(now){
      const s=this.state;
      this.lastNow=now;
      if(this.touchAt!=null){
        this.drawDelay=Math.max(0,now-this.touchAt);
        this.drawAt=now;this.touchAt=null;
      }
      // Most animation frames only advance by one step. Rebuild only after a
      // new checkpoint or an input that belongs to an already simulated tick.
      // The extra seed supplies history only. Apply late local inputs no
      // earlier than the server can still accept them.
      const earliest=s.tick-replayWindow;
      if(!this.cache){
        const first=Math.max(earliest,Math.min(this.pending[0]?.at??s.tick,this.remote[0]?.at??s.tick));
        // A delayed acknowledgement can cross multiple received snapshots.
        // Rewind before our first unconfirmed edge, then replay actual inputs
        // from both seats and predict continuation of the last held directions.
        let seed=s;
        if(first<s.tick){
          // When the preceding checkpoint lacks a confirmed input, prefer
          // the first consistent snapshot after the edge. Jumping straight
          // to s can erase an entire stride during an unacknowledged turn.
          for(let i=this.history.length-2;i>=0;i--){
            const f=this.history[i];
            if(!coversAcks(f,s,this.confirmed))continue;
            seed=f;
            if(f.tick<=first)break;
          }
        }
        const sim=new Arena.Match(seed.fighters[0].id,seed.fighters[1].id,seed.strikeSeed??0);
        sim.tick=seed.tick;sim.roundTick=seed.roundTick;sim.round=seed.round;
        sim.score=seed.score.slice();sim.draws=seed.replay.draws;
        const extra=seed.replay.extra;
        // The optional pair doubles as a server capability flag. Older
        // rooms still resolve Up+Skill and forward+Alt as ordinary casts.
        const reversal=seed.replay.blaze;
        sim.combos=Array.isArray(reversal);
        sim.fighters.forEach((p,i)=>Object.assign(p,seed.fighters[i],{
          monkKit:!!seed.fighters[i].monkKit,voltKit:!!seed.fighters[i].voltKit,jadeKit:!!seed.fighters[i].jadeKit,iceKit:!!seed.fighters[i].iceKit,cragKit:!!seed.fighters[i].cragKit,
          reversal:reversal?.[i]??0,
          orbDamage:extra[i*3],pressureUntil:extra[i*3+1],pressed:extra[i*3+2]
        }));
        this.cache={sim,a:0,b:0,c:0};
      }
      const {sim}=this.cache;
      let {a,b,c}=this.cache;
      const target=this.cursor(now)+1;
      const edges=this.confirmed;
      while(a<edges.length&&edges[a][0]<sim.tick)a++;
      // The simulation is pure. Effects and sound run once on the final view.
      while(sim.tick<target&&sim.roundWinner===-2){
        while(a<edges.length&&edges[a][0]<=sim.tick){
          const [,seat,mask]=edges[a++];
          sim.input(seat,mask);
        }
        while(b<this.pending.length&&Math.max(earliest,this.pending[b].at)<=sim.tick){
          sim.input(s.seat,this.pending[b++].mask);
        }
        while(c<this.remote.length&&this.remote[c].at<=sim.tick){
          sim.input(1-s.seat,this.remote[c++].mask);
        }
        sim.step();
        this.remember(sim.tick,sim.fighters[1-s.seat]);
        this.predictions.set(sim.tick,sim.fighters.map(p=>[p.x,p.y,p.hp,p.pose,p.rage,p.hit]));
      }
      // A predicted knockout may be undone by a late block. Never emit a
      // local round result, final score, or history entry for speculative play.
      Object.assign(this.cache,{a,b,c});
      this.renderedTick=s.tick;
      this.last={...s,tick:sim.tick,fighters:sim.fighters.map(p=>({...p}))};
      return this.last;
    }
    sample(now){
      const s=this.state;
      if(!s||s.winnerSeat!==-2||s.roundWinner!==-2||s.closed||
          s.roundTick<Arena.countdown||s.fighters[0].pressure==null)return s;
      const elapsed=Math.max(0,now-this.arrival);
      if(s.replay)return this.rollback(now);
      if(elapsed>250)return this.renderedTick===s.tick?this.last:s;
      const seat=s.seat;
      const sim=new Arena.Match(s.fighters[0].id,s.fighters[1].id,s.strikeSeed??0);
      sim.combos=false;
      sim.tick=s.tick;
      for(let i=0;i<2;i++){
        const p=s.fighters[i],a=sim.fighters[i];
        Object.assign(a,p,{monkKit:!!p.monkKit,voltKit:!!p.voltKit,jadeKit:!!p.jadeKit,iceKit:!!p.iceKit,cragKit:!!p.cragKit});
        // The old server has position and pose but no velocity or held keys.
        if(p.vy==null){
          const prev=this.previous?.fighters[i];
          const dx=prev?p.x-prev.x:0;
          a.vy=p.y&&prev?Math.round((p.y-prev.y)/(s.tick-this.previous.tick))-1:0;
          a.held=p.pose===2?(p.dir>0?1:2):p.pose===1?(dx>0?2:dx<0?1:0):0;
          a.lastInput=s.tick;
        }
      }
      // Advance from the latest confirmed input to the current local touch.
      // A tap can begin and end between two frames; replay both edges in order.
      const oldest=this.pending.length?now-this.pending[0].time:0;
      const delay=Math.max(this.rtt??66,oldest);
      const lead=Math.min(maxLead,Math.max(1,Math.round((elapsed+delay)/stepMs)));
      const remote=Math.min(5,Math.round((elapsed+Math.min(delay/2,42))/stepMs));
      let cursor=0;
      for(let j=1;j<=lead;j++){
        const until=now-(lead-j)*stepMs;
        while(cursor<this.pending.length&&this.pending[cursor].time<=until){
          sim.input(seat,this.pending[cursor++].mask);
        }
        Arena.previewStep(sim,seat,j<=remote);
      }
      const fighters=s.fighters.map((p,i)=>{
        const a=sim.fighters[i],last=this.last?.fighters[i];
        // Never predict the end of a hit reaction, stun, launch or fatigue.
        if(p.pose===Arena.qian.Ensnared||p.pose===Arena.qian.SilkNet||p.pose===Arena.crag.PULLED||p.pose===7||p.pose===14||p.pose===15||p.pose===Arena.blaze.REELING||p.pose===Arena.blaze.KNOCKED||p.fatigue)return p;
        // Only smooth small network corrections. Hit reactions, knockback,
        // round changes and large corrections apply immediately.
        if(last&&s.tick!==this.renderedTick&&p.hit===last.hit&&
           p.pose!==7&&p.pose<14&&Math.abs(a.x-last.x)<80){
          const excess=a.x-last.x;
          if(Math.abs(excess)>Arena.heroes[p.id].speed+3&&p.pose<=3)
            a.x=last.x+excess*.55;
        }
        // Damage, scores, meters, cooldowns and ultimate eligibility stay
        // authoritative even if the predicted move would make contact.
        return {...p,x:a.x,y:a.y,dir:a.dir,age:a.age,pose:a.pose,chain:a.chain,route:a.route,charged:a.charged,
          ...(p.id===10?{dollX:a.dollX,thread:a.thread}:{}),
          ...(p.jadeKit?{birdX:a.birdX,birdY:a.birdY,twinX:a.twinX,twinY:a.twinY,birdDir:a.birdDir,
            birdAge:a.birdAge,twinAge:a.twinAge}:{}),
          orb:a.orb,orbDir:a.orbDir,orbSlot:a.orbSlot};
      });
      this.renderedTick=s.tick;
      this.last={...s,fighters};
      return this.last;
    }
  }
  // Match ticks are discrete and rollback may replace a position mid-stride.
  // Only the canvas sees this continuous track. Never seed a replay with it.
  class MotionView {
    reset(){this.last=null;}
    sample(state,now,play){
      if(state.closed||state.winnerSeat!==-2||state.roundWinner!==-2||
         state.roundTick<Arena.countdown||state.fighters[0].pressure==null){
        this.reset();
        return state;
      }
      if(play)state=play.buffered(state,now);
      const prev=this.last;
      const dt=prev?(now-prev.time)/stepMs:0;
      const continuous=prev&&dt>0&&dt<=4&&prev.round===state.round&&prev.seat===state.seat&&
        state.tick>=prev.tick&&state.tick-prev.tick<=6;
      const advanced=continuous&&state.tick===prev.tick?prev.advanced:now;
      const [a,b]=state.fighters;
      const contact=a.y<85&&b.y<85&&Math.abs(a.x-b.x)<=64;
      const travel=(from,to,velocity)=>{
        // A repeated tick is normal on a fast screen. Stop projecting once
        // the simulation has not advanced for roughly two ticks.
        const step=velocity*dt;
        const target=from+step;
        const error=to-target;
        // A single unconfirmed reversal can span a full rollback window
        // at the combined running and retreat speeds. This only applies to
        // continuous ground motion; hits, turns and teleports bypass it.
        if(Math.abs(error)>replayWindow*12)return to;
        if(now-advanced>=stepMs*1.95)return from;
        const limit=Math.abs(step)*.45;
        return target+Math.max(-limit,Math.min(limit,error*.24*dt));
      };
      const fighters=state.fighters.map((p,i)=>{
        // Solo matches update the same objects in place between calls.
        const last=continuous&&prev.fighters[i];
        const out={...p,stride:0};
        if(p.gust)return out;
        const remote=play&&state.replay&&i!==state.seat;
        // Follow the simulated arc, damping only the residual from a late
        // checkpoint. Never extend a landing, hit reaction or airborne attack.
        if(remote&&last&&!contact&&p.pose===3&&last.pose===3&&p.y&&last.y&&
           p.hit===last.hit&&p.dir===last.dir&&p.x>48&&p.x<952&&
           Math.abs(p.x-last.x)<60&&Math.abs(p.y-last.y)<50){
          const decay=Math.pow(.56,dt);
          const before=play.track.get(state.tick-1),after=play.track.get(state.tick);
          if(!before||!after||before.pose!==3||after.pose!==3)return out;
          const vx=after.x-before.x;
          if(Math.abs(vx)>10)return out;
          out.x=Arena.clamp(p.x+(last.x+vx*dt-p.x)*decay);
          out.y=Math.max(0,p.y+(last.y+(after.y-before.y)*dt-p.y)*decay);
          return out;
        }
        // A late reversal or stop can shift several ticks at once. Keep
        // chasing the corrected trajectory without delaying a local turn.
        if(remote&&last&&!contact&&last.hit===p.hit&&last.dir===p.dir&&
           !p.fatigue&&!last.fatigue&&p.pose<=2&&last.pose<=2&&
           p.x>48&&p.x<952&&Math.abs(p.x-last.x)<96&&
           (p.pose!==last.pose||p.pose===0||last.chasing)){
          const dx=p.x-last.x,step=Arena.groundVelocity(p)*dt;
          const error=dx-step;
          if(Math.abs(error)>.5){
            out.x=Arena.clamp(last.x+step+error*(1-Math.pow(Math.abs(error)>15 ? .64 : .76,dt)));
            out.chasing=true;
            if(step)out.stride=last.stride+dt;
          }
          return out;
        }
        if(!last||contact||last.id!==p.id||last.dir!==p.dir||last.hit!==p.hit||
           p.y||last.y||p.fatigue||p.x<=48||p.x>=952)return out;
        const velocity=Arena.groundVelocity(p);
        if(velocity&&last.pose===p.pose&&velocity===Arena.groundVelocity(last)){
          out.x=Arena.clamp(travel(last.x,p.x,velocity));
          out.stride=last.stride+Math.abs((out.x-last.x)/velocity);
        }else if(p.pose===0&&last.pose<=2&&Math.abs(last.x-p.x)<24){
          const offset=(last.x-p.x)*Math.pow(.58,dt);
          if(Math.abs(offset)>.25)out.x+=offset;
        }
        return out;
      });
      // During continuous body pushing the rules move both fighters by
      // the same rounded midpoint delta. Move the pair as one rigid unit.
      if(contact&&continuous&&prev.contact&&state.fighters.every((p,i)=>{
        const last=prev.fighters[i];
        return !p.gust&&!p.y&&!last.y&&p.pose<=2&&p.pose===last.pose&&p.hit===last.hit&&
          p.dir===last.dir&&p.id===last.id&&p.x>48&&p.x<952&&
          Arena.groundVelocity(p)===Arena.groundVelocity(last);
      })){
        const speed=Math.floor((Arena.groundVelocity(a)+Arena.groundVelocity(b))/2);
        if(speed){
          const offset=travel(prev.fighters[0].x,a.x,speed)-a.x;
          if(state.fighters.every(p=>p.x+offset>=48&&p.x+offset<=952)){
            fighters.forEach((p,i)=>{
              p.x+=offset;
              p.stride=prev.fighters[i].stride+Math.abs((p.x-prev.fighters[i].x)/speed);
            });
          }
        }
      }else if(!contact&&a.y<85&&b.y<85&&Math.abs(fighters[0].x-fighters[1].x)<64){
        fighters[0].x=a.x;fighters[1].x=b.x;
      }
      // Shen plants each foot in world space. Count actual travel after
      // slowing and body separation, without advancing on a stalled frame.
      if(continuous)for(let i=0;i<2;i++){
        const p=fighters[i],last=prev.fighters[i];
        if(p.id!==8||p.pose!==1||last.id!==8||last.pose!==1||p.dir!==last.dir||p.hit!==last.hit)continue;
        const dx=(p.x-last.x)*p.dir;
        if(Math.abs(dx)<48)p.stride=last.stride+Math.max(0,dx)/Arena.heroes[8].speed;
      }
      this.last={time:now,advanced,contact,round:state.round,seat:state.seat,tick:state.tick,fighters};
      return {...state,fighters};
    }
  }
  class Meter {
    constructor(){
      this.samples=[];
      this.longFrames=[];
      this.previousCorrections=0;
      this.resume();
      this.ping=this.jitter=this.server=this.bridge=null;
      this.path='兼容通道';
    }
    resume(){
      this.start=this.lastFrame=this.arrived=this.ready=null;
      this.frames=this.updates=this.receiveGap=this.readyGap=this.lock=0;
    }
    record(route,ms,now){
      if(!Number.isFinite(ms)||ms<0)return;
      this.samples.push({route,ms,now});
      while(this.samples.length>96||this.samples[0].now<now-10000)this.samples.shift();
    }
    udp(ms,loss,now=performance.now()){
      this.loss=ms!=null&&Number.isFinite(loss)&&loss>=0&&loss<=100?loss:null;
      this.record('udp',ms,now);
      this.udpJitter=ms==null||this.udpPing==null?null:
        (this.udpJitter??0)*.7+Math.abs(ms-this.udpPing)*.3;
      this.udpPing=ms;
    }
    pong(ms,now){
      if(ms<0||!Number.isFinite(ms))return;
      if(this.ping!=null)this.jitter=(this.jitter??0)*.7+Math.abs(ms-this.ping)*.3;
      this.record('ws',ms,now);
      this.ping=ms;this.pingAt=now;
    }
    receive(s,now=performance.now()){
      this.updates++;
      if(this.arrived!=null)this.receiveGap=Math.max(this.receiveGap,now-this.arrived);
      if(this.ready!=null&&s.readyUs!=null)
        this.readyGap=Math.max(this.readyGap,(s.readyUs-this.ready)/1000);
      this.ready=s.readyUs;this.arrived=now;
      this.sim=s.simUs;
      this.lock=Math.max(this.lock,s.lockUs??0);
      this.server=s.serverMs??null;
    }
    sample(now,age,play,peer){
      if(this.lastFrame!=null){
        const gap=now-this.lastFrame;
        if(gap>25)this.longFrames.push(now);
        this.worst=Math.max(this.worst??0,gap);
        this.frames++;
      }
      this.lastFrame=now;
      if(this.start==null)this.start=now;
      const dt=now-this.start;
      if(dt<1000)return null;
      const fps=Math.round(1000*this.frames/dt),hz=Math.round(1000*this.updates/dt);
      this.start=now;this.frames=this.updates=0;
      const stale=age>1500;
      const ping=now-this.pingAt<5000?this.ping:null;
      const ack=play.ackAt!=null&&now-play.ackAt<5000?play.rtt:null;
      const ms=n=>n==null?'—':Math.round(n)+' ms';
      const direct=peer?.active;
      const udp=!direct&&this.udpPing!=null;
      const path=direct?(peer.attempt?.family==='IPv6'?'IPv6 直连':PeerLink.labels[direct]):
        this.path.startsWith('兼容')?'兼容通道':udp?'UDP 中转':'WebSocket 中转';
      const latency=direct?peer.rtt:this.udpPing??ping??ack;
      const color=stale||latency>150?'#ff8074':latency==null?'#c5d6ea':latency>75?'#ffcf60':'#58f9bf';
      const status=stale?'同步中':(!direct&&!udp&&ping==null?'确认 ':'')+ms(latency);
      const route=direct||(udp?'udp':'ws');
      const values=this.samples.filter(v=>v.route===route&&v.now>=now-10000).map(v=>v.ms).sort((a,b)=>a-b);
      const n=values.length,mean=n?values.reduce((a,b)=>a+b,0)/n:null;
      const count=play.corrections??0,corrections=(count-this.previousCorrections)*1000/dt;
      this.previousCorrections=count;
      while(this.longFrames.length&&this.longFrames[0]<now-10000)this.longFrames.shift();
      const precise=v=>v==null?'—':v.toFixed(2)+' ms';
      const network=[
        '10秒均值  '+ms(mean),'10秒 P95  '+ms(values[Math.ceil(n*.95)-1]),'10秒峰值  '+ms(values[n-1]),
        'UDP 往返  '+ms(this.udpPing),'下行缺包  '+(this.loss==null?'—':this.loss.toFixed(1)+'%'),
        'WS 往返  '+ms(ping),
        '往返抖动  '+ms(direct?peer.jitter:udp?this.udpJitter:ping==null?null:this.jitter),
        '对手缓冲  '+ms(play.state?.replay?play.buffer?.delay:null),'操作确认  '+ms(ack)];
      const sync=[
        '快照  '+hz+' 帧/秒接收','最大到达间隔  '+ms(this.receiveGap||null),'距上次同步  '+ms(Math.max(0,age)),
        '推演  '+precise(this.sim==null?null:this.sim/1000),
        '最大锁等待  '+precise(this.sim==null?null:this.lock/1000),
        '生成间隔峰值  '+ms(this.readyGap||null),
        '服务端处理  '+precise(this.server),
        play.state?.replay?'回滚修正  '+corrections.toFixed(1)+' 次/秒':'回滚未启用',
        '最大偏差  '+(play.state?.replay?Math.round(play.maxCorrection)+' 单位':'—'),
        '10秒长帧 >25ms  '+this.longFrames.length,'最长帧间隔  '+ms(this.worst),
        '输入到推演  '+ms(play.drawAt!=null&&now-play.drawAt<5000?play.drawDelay:null)];
      if(this.bridge!=null)sync.push('画面桥接  '+ms(this.bridge));
      play.maxCorrection=0;
      this.worst=this.receiveGap=this.readyGap=this.lock=0;
      if(peer){
        network.push('设置 · '+PeerLink.labels[peer.mode],peer.status);
        const {detail,lastFailure}=peer;
        if(detail)network.push(detail);
        if(lastFailure&&!direct&&!peer.status.includes(lastFailure))network.push('上次 · '+lastFailure);
      }
      return {color,label:'● '+path+'  ·  '+status+'  ·  '+fps+' FPS',pages:[network,sync],details:network.concat(sync).join('\n')};
    }
  }
  return {decode,keys,camera,Playback,MotionView,Meter};
})(typeof module!=='undefined'?require('./rules.js'):Arena);
if(typeof module!=='undefined')module.exports=ArenaNet;
