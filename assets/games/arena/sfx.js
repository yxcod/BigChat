'use strict';
// Presentation only. Read the final displayed frame, never the intermediate
// rollback steps. A cue is a local PCM layer, gain, playback rate and pan.
function arenaCues(play){
  const {critical,periodic,skill,ultimate}=Arena.Impact;
  const {DRAGON,WHEEL,ECLIPSE}=Arena.blaze;
  const {VOLLEY,ORBIT}=Arena.crag;
  // Each entry is [windup, contact]. The body of the hit is mixed separately.
  // Columns follow Arena.casts: first, second, directional, ultimate.
  const moves=[
    [['rush','ember'],['flare','flare'],['wind','rupture'],['swell','eruption']],
    [['frost','ice'],['rush','shatter'],['wind','ice'],['swell','shatter']],
    [['links','iron'],['swing','iron'],['links','iron'],['drum','iron']],
    [['edge','pierce'],['draw','edge'],['silk','draw'],['swell','draw']],
    [['rush','spark'],['spark','rupture'],['swell','storm'],['swell','storm']],
    [['water','surf'],['rush','water'],['swell','rupture'],['swell','surf']],
    [['silk','petal'],['petal','edge'],['draw','silk'],['swell','petal']],
    [['chord','pulse'],['string2','chord'],['tremolo','string1'],['swell','phoenix']],
    [['jian','pierce'],['gourd','iron'],['wind','jian'],['swell','moonbreak']]
  ];
  const extra={
    [DRAGON]:['flare','eruption'],[WHEEL]:['rush','ember'],[ECLIPSE]:['swell','eruption'],
    [VOLLEY]:['links','iron'],[ORBIT]:['swing','links']
  };
  const swing=['wind','wind','swing','edge','wind','wind','silk','string1','jian'];
  const material=['ember','ice','iron','pierce','spark','water','petal','pulse','jian'];
  const taps=['fist','knuckle','palm'];
  const history=[new Map(),new Map()];
  function reset(){for(const seat of history)seat.clear();}
  function once(i,key,time,slop=3){
    const past=history[i].get(key);
    if(past!==undefined&&time<=past+slop)return false;
    history[i].set(key,time);
    return true;
  }
  const pan=p=>Math.max(-.36,Math.min(.36,(p.x-500)*.00084));
  function attack(p){
    const slot=Arena.casts.indexOf(p.pose);
    return slot>=0?moves[p.id][slot]:extra[p.pose];
  }
  function cast(p,tick){
    const {pose,id}=p,x=pan(p),n=Math.abs(p.chain||0);
    if(id===10){
      if(pose===4||pose===5){play('links',.31,1.32-n*.095,x);play(n===4?'swing':'wind',.38,1.14-n*.08,x);}
      if(pose===6||pose===12){play('rush',.55,.94,x);play('links',.5,1.16,x);}
      if(pose===11||pose===57){play('silk',.55,1.02,x);play('string2',.39,pose===11?1.22:.86,x);}
      if(pose===13||pose===59){play('drum',.67,.76,x);play(pose===13?'swell':'chord',.53,.8,x);}
      return;
    }
    if(id===9){
      if(pose===4||pose===5)play(n===4?'swing':'wind',n===4?.55:.32,1.28-n*.09,x);
      if(pose===6||pose===12){play('silk',.55,1.23,x);play('links',.37,1.52,x);}
      if(pose===11||pose===52)play('rush',.55,pose===52?.9:1.22,x);
      if(pose===13||pose===53){play('bell',.69,pose===13?1.15:.8,x);play('swell',.52,.88,x);}
      return;
    }
    if(id===8){
      if(pose===6){play('water',.48,.92,x);play('jian',.43,1.15,x);}
      else if(pose===45)play('gourd',.48,1,x);
      else if(pose===50||pose===13)play('swell',.49,.9,x);
      else if([4,46,47,48,49].includes(pose))play(pose===46?'silk':'jian',.48,1.16-.087*n,x);
      return;
    }
    if(p.monkKit){
      const {YIELD,TRANSFER,DIVE,GATHER,RETURN,RIPOSTE,HEAVEN}=Arena.monk;
      if(pose===13||pose===HEAVEN){
        play('temple',.52,pose===13?1:.8,x);play('swell',.3,.77,x);
      }else if(pose===YIELD||pose===TRANSFER)play('wind',.37,pose===TRANSFER ? .71:.92,x);
      else if(pose===11)play('mala',.4,1,x);
      else if(pose===GATHER)play('swell',.34,.9,x);
      else if(pose===DIVE)play('rush',.36,.82,x);
      else if(pose===RIPOSTE||pose===RETURN||pose===4||pose===9||pose===10||pose===5)
        play(n===4||pose===RETURN?'rush':'wind',.31,1.16-.08*n,x);
      return;
    }
    if(p.voltKit){
      const {COUNTER,STAKE,JUDGMENT}=Arena.volt;
      if(pose===COUNTER||pose===STAKE||pose===JUDGMENT){
        play('induction',.43,pose===COUNTER?1.52:pose===STAKE?1.14:.86,x);
        if(pose===COUNTER){
          play('draw',.28,1.22,x);
          if(p.barrier)play('bell',.28,.72,pan({x:p.barrierX}));
        }
        return;
      }
      if(pose===4){
        play('arcSnap',n===4 ? .32:.12,1.28-.09*n,x);
        if(n===4)play(p.route===2?'swing':p.route===3?'rush':'drum',.36,1.09,x);
      }
      if(pose===11||pose===13)play('induction',.33,pose===11?1.6:.94,x);
    }
    const cue=attack(p);
    if(cue){
      const ult=pose===13||pose===ECLIPSE;
      play(cue[0],ult ? .4 : .31,pose===12?1.19:pose===11 ? .89 : 1,x);
      if(ult)play(id===7?'chord':cue[1],.49,pose===ECLIPSE ? .74 : .92,x);
      else if(id===7){
        if(p.echoLeft)play('rush',.32,1.24,x);
        if(pose===11)play('surf',.24,1.04,x);
      }else if(id!==2)play(material[id],.15,pose===6?1.25:.82,x);
      return;
    }
    if(pose===4&&id===7){
      play('string'+(p.phrase||1),.39,1,x);
      if(p.phrase===4)play('tremolo',.23,1.5,x);
      return;
    }
    if(pose===4||pose===5||pose===9||pose===10){
      const weight=n===4||pose===9;
      play(pose===4?swing[id]:weight?'rush':'wind',weight ? .39 : .24,
        weight ? .76 : .96+(tick%7)*.021,x);
    }else if(pose===Arena.frost.FROZEN)play('shatter',.36,.78,x);
    else if(pose===Arena.frost.ROOTED)play('draw',.25,1.29,x);
    else if(pose===16)play('rush',.18,.66,x);
    else if(pose===14)play('wind',.2,.77,x);
  }
  function hit(p,a){
    const x=pan(p),n=Math.abs(p.blow||0),id=a.id;
    const heavy=p.impact===critical||n===4,ult=p.impact===ultimate;
    const varying=.965+((p.hit*17+id)%9)*.009;
    if(p.blocked||!p.damage){
      play(p.damage?'guard':'bell',p.damage ? .57 : .64,varying,x);
      if(p.damage)play('palm',.19,.84,x);
      return;
    }
    if(id===10){
      const slam=heavy||ult&&a.age>=113;
      play(slam?'heavy':'palm',slam?.8:.58,varying*.87,x);
      play('iron',.34,varying*(1.24-n*.07),x);
      if(slam)play('rupture',.53,.86,x);
      return;
    }
    if(id===9){
      const final=a.pose===53&&a.age>=124;
      const whip=a.pose===6||a.pose===12||a.pose===13;
      play(whip?'links':final||heavy?'heavy':n===2?'knuckle':'palm',final||heavy?.8:.54,varying*(heavy?.86:1.08),x);
      play('bell',whip?.5:heavy?.41:.21,1.17+(p.hit%4)*.12,x);
      if(heavy||final)play('rupture',.47,.86,x);
      return;
    }
    if(p.impact===periodic){
      play(id===1?'ice':id===7?'pulse':material[id],.26,varying*1.21,x);
      return;
    }
    if(id===8&&a.bladeHit===p.hit){
      play(heavy?'surf':'water',heavy?.64:.32,heavy?.91:1.36,x);
      play(heavy?'heavy':'pierce',heavy?.73:.5,varying,x);return;
    }
    const strong=heavy||ult;
    play(strong?'heavy':taps[(n||p.hit)%3],strong ? .8 : .55,varying*(n===3 ? .92 : 1),x);
    if(heavy)play('rupture',.48,.86*varying,x);
    // A projectile can outlive its cast. Use its retained slot on delayed hits.
    const isSkill=p.impact===skill||ult||heavy&&!n;
    let cue=isSkill&&attack(a);
    if(!cue&&isSkill&&Arena.movesFor(a)[a.orbSlot]?.kind===Arena.Bolt)
      cue=moves[id][a.orbSlot];
    // Aerial strums use the ordinary resonator. Reserve the phoenix tail
    // for release / landing so held notes don't stack a one-second roar.
    if(id===7&&a.pose===13)cue=null;
    if(id===7&&a.land&&isSkill)cue=moves[id][3];
    if(id===2&&!cue)play('stone',.31,.98,x);
    if(id===2&&p.pose===Arena.crag.PULLED)play('links',.37,1.18,x);
    if(id===7&&heavy&&!a.land)play('chord',.36,.75,x);
    if(a.monkKit){
      play('ironPalm',strong ? .59 : .44,varying*(1.09-.065*n),x);
      if(strong)play('drum',.32,.82,x);
      return;
    }
    const accent=cue?cue[1]:material[id];
    const pitch=id===7?1:(strong ? .81 : a.pose===12?1.26:1)*varying;
    play(accent,cue||strong ? .54 : id===0 ? .18 : id===2 ? .61 : .43,pitch,x);
  }
  function frame(state){
    const pair=state.fighters,tick=state.tick;
    for(let i=0;i<2;i++){
      const p=pair[i],x=pan(p),start=tick-p.age;
      if(p.hit>=0&&p.hit<=tick&&tick-p.hit<10&&once(i,'hit',p.hit,0))hit(p,pair[1-i]);
      if(state.winnerSeat!==-2||state.roundWinner!==-2)continue;
      if(p.pose>=4&&p.age<7&&once(i,p.pose,start))cast(p,start);
      if(p.id===10&&p.pose===59)for(const beat of [14,31,48,65,82,101]){
        if(p.age>=beat&&p.age<beat+6&&once(i,'theatre'+beat,start))play(beat===101?'swell':'swing',.48,.8+beat%5*.075,beat%2?.32:-.32);
      }
      if(p.id===9&&p.bells===4&&p.bellFade>=174&&once(i,'fullBell',tick+p.bellFade))play('bell',.43,1.85,x);
      if(p.id===9&&p.pose===53&&p.age>=108&&p.age<120&&once(i,'bellFall',start))play('swing',.63,.66,x);
      if(p.id===8&&p.blades?.length)for(const b of p.blades){
        if(b.age>=0&&b.age<5&&once(i,'blade'+b.slot,tick-b.age))
          play('jian',.36,1.04+b.slot*.09,pan(b));
      }
      if(p.id===8&&p.pose===51){
        for(const beat of [9,18,27,42,48]){
          if(p.age>=beat&&p.age<beat+6&&once(i,'cut'+beat,start))
            play(beat===42?'scabbard':beat===48?'moonbreak':'jian',beat===48?.76:.54,1.2-beat*.007,x);
        }
      }
      if(p.monkKit){
        if(p.redirect>9&&once(i,'divert',tick+p.redirect))play('bowl',.43,1,x);
        if(p.cage>1&&p.cage<10&&once(i,'return',tick+p.cage))play('mala',.33,1.3,x);
        if(p.palm>7&&p.palm<=13&&once(i,'heaven',tick+p.palm))
          play('avalanche',.68,.9,pan({x:p.palmX}));
        if(p.pose===Arena.monk.DIVE&&p.connected&&once(i,'dive',start))play('stone',.46,.84,x);
      }else if(p.voltKit){
        if(p.pose===11&&p.age>=8&&p.age<14&&once(i,'fire',start))
          play(p.amped?'storm':'arcSnap',.38,p.amped ? 1.19 : .83,x);
        if(p.rod>234&&once(i,'rod',tick+p.rod))play('iron',.36,1.18,x);
        if(p.parry>6&&once(i,'parry',tick+p.parry)){
          const at=p.barrier?pan({x:p.barrierX}):x;
          play('bell',.33,1.12,at);play('arcSnap',.37,1.36,at);
        }
        if(p.detonate>9&&once(i,'detonate',tick+p.detonate))play('storm',.45,1.21,x);
        if(p.bolt>7&&p.bolt<=13&&once(i,'skyfall',tick+p.bolt))play('skyfall',.65,1,pan({x:p.aim}));
      }else if(p.id===7){
        if(p.shotWait>23&&once(i,'salvo',tick+p.shotWait))play('chord',.37,1.5,x);
        if(p.charge>0&&p.charge<7&&once(i,'charge',tick-p.charge))play('tremolo',.42,.9,x);
        if(p.land>11&&once(i,'land',tick+p.land)){
          play('drum',.53,1,x);
          if(p.waves?.some(w=>w.kind===6))play('phoenix',.54,1,x);
        }
      }else if(p.cragKit){
        const slam=p.pose===11,volley=p.pose===VOLLEY;
        if(slam||volley){
          const drop=slam?15:p.age<24?11:24;
          if(p.age>=drop&&p.age<drop+5&&once(i,'drop'+drop,start))
            play('stone',slam ? .5 : .34,drop===11?1.24:.89,x);
        }
        if(p.pose===ORBIT&&once(i,'orbit',start+Math.floor(p.age/21)*21))play('links',.23,1.23,x);
        if(p.reflect>=0&&tick-p.reflect<5&&once(i,'reflect',p.reflect))play('guard',.46,1.18,x);
      }else if(p.iceKit&&p.orb>=0&&p.bounces&&!p.returning&&once(i,'bounce'+p.bounces,tick+p.cool,12)){
        play('ice',.18,1.1+p.bounces*.06,x);
      }else if(p.jadeKit&&p.slip<0&&once(i,'cross',tick-p.slip))play('draw',.34,1.31,x);
    }
  }
  return {frame,reset};
}

// Decode the local sprite once. No fetches, synthesis or awaited work in frame().
function arenaAudio(){
  let ctx,output,bank,pending,enabled=false,visible=true;
  const voices=new Set(),cues=arenaCues(play);
  function preload(){
    if(bank||pending||!enabled)return;
    pending=fetch('sfx.wav').then(res=>{
      if(!res.ok)throw new Error('audio asset');
      return res.arrayBuffer();
    }).then(async bytes=>{
      const Offline=window.OfflineAudioContext||window.webkitOfflineAudioContext;
      const decoder=ctx||(Offline&&new Offline(1,1,44100));
      if(decoder)bank=await decoder.decodeAudioData(bytes);
    }).catch(()=>{}).finally(()=>{pending=null;});
  }
  function unlock(){
    if(!enabled||!visible)return;
    try{
      if(!ctx){
        const Context=window.AudioContext||window.webkitAudioContext;
        ctx=new Context({latencyHint:'interactive'});
        // Memoryless soft saturation protects simultaneous hits without a
        // look-ahead compressor adding latency to every contact.
        output=ctx.createGain();
        output.gain.value=.5;
        const limiter=ctx.createWaveShaper();
        limiter.curve=Float32Array.from({length:2049},(_,i)=>.96*Math.tanh((i-1024)/455));
        output.connect(limiter);limiter.connect(ctx.destination);
      }
      if(ctx.state!=='running')ctx.resume().catch(()=>{});
      preload();
    }catch(_){/* A WebView without audio must still accept controls. */}
  }
  function stop(){
    for(const voice of voices)voice.stop();
    voices.clear();
  }
  function play(name,level,rate=1,pan=0){
    if(!enabled||!visible||!bank||!output||ctx.state!=='running')return;
    if(!ArenaSfxIndex[name])return;
    const [at,duration]=ArenaSfxIndex[name];
    if(voices.size>=18){
      const oldest=voices.values().next().value;
      oldest.stop();voices.delete(oldest);
    }
    const voice=ctx.createBufferSource(),gain=ctx.createGain();
    voice.buffer=bank;voice.playbackRate.value=rate;gain.gain.value=level;
    voice.connect(gain);
    if(pan&&ctx.createStereoPanner){
      const node=ctx.createStereoPanner();node.pan.value=pan;
      gain.connect(node);node.connect(output);
    }else gain.connect(output);
    voices.add(voice);
    voice.onended=()=>voices.delete(voice);
    voice.start(0,at,duration);
  }
  function ui(event){
    if(event==='select')play('click',.32);
    else if(event==='ready'){play('drum',.52);play('draw',.32);}
    else{play('drum',.52,.8);play(event==='win'?'bell':'stone',.42,.86);}
  }
  return {
    unlock,ui,frame:cues.frame,stop,
    reset(){cues.reset();stop();},
    enable(value){enabled=value;if(enabled)preload();else stop();},
    show(value){visible=value;if(!visible)stop();else if(ctx)unlock();}
  };
}
