'use strict';
// A two-seat input path. The owning game keeps its server socket, authority,
// sequence numbers and reconciliation. Only discovery uses server signalling.
class PeerLink {
  static plan(a,b,canTurn=false){
    if(a==='server'||b==='server')return [];
    if(a==='auto'&&b==='auto')return canTurn?['lan','p2p','turn']:['lan','p2p'];
    if(!canTurn&&(a==='turn'||b==='turn'))return [];
    if(a!=='auto'&&b!=='auto'&&a!==b)return [];
    return [a==='auto'?b:a];
  }
  static turnConfig(turn){
    if(!turn||typeof turn.host!=='string'||turn.host.length>253||
       !/^[a-z0-9.-]+$/i.test(turn.host)||typeof turn.username!=='string'||
       !/^\d{9,12}:[0-9a-f]{24}$/.test(turn.username)||typeof turn.credential!=='string'||
       !/^[a-zA-Z0-9+/]{27}=$/.test(turn.credential)||turn.ttl!==900)return null;
    const urls=['udp','tcp'].map(t=>'turn:'+turn.host+':3478?transport='+t);
    return {server:{urls,username:turn.username,credential:turn.credential},
      expires:performance.now()+(turn.ttl-10)*1000};
  }
  static publicAddress(line,relay=false){
    if(typeof line!=='string'||line.length>900||/[\r\n]/.test(line))return null;
    const [,component,proto,,ip,port,typ,type]=line.split(/\s+/);
    if(!line.startsWith('candidate:')||component!=='1'||proto?.toLowerCase()!=='udp'||
       typ!=='typ'||(relay?type!=='relay':!['host','srflx'].includes(type))||!(+port>0&&+port<=65535))return null;
    if(ip.includes(':'))return /^[23][\da-f]{3}:[\da-f:]+$/i.test(ip)?ip:null;
    const parts=ip.split('.');
    if(parts.length!==4||parts.some(v=>!/^(0|[1-9]\d{0,2})$/.test(v)||+v>255))return null;
    const [a,b]=parts.map(Number);
    if(!a||a===10||a===127||a>=224||a===169&&b===254||a===192&&b===168||
       a===172&&b>=16&&b<=31||a===100&&b>=64&&b<=127||a===198&&(b===18||b===19))return null;
    return ip;
  }
  static family(line){
    const address=PeerLink.publicAddress(line);
    return address?(address.includes(':')?6:4):0;
  }
  // LAN and older clients use a complete description. New public peers
  // exchange data-only SDP immediately, then discover routes in parallel.
  static description(sdp,route,lanAddresses=[],headerOnly=false){
    if(typeof sdp!=='string'||sdp.length>12000)return null;
    let media=0,count=0;
    const lines=[];
    for(const line of sdp.split(/\r?\n/)){
      if(!line||headerOnly&&(line.startsWith('a=candidate:')||line==='a=end-of-candidates'))continue;
      if(line.startsWith('m=')){
        if(!line.startsWith('m=application ')||++media>1)return null;
      }
      if(line.startsWith('a=candidate:')){
        const [,component,proto,,ip,port,typ,type]=line.split(/\s+/);
        if(component!=='1'||proto?.toLowerCase()!=='udp'||typ!=='typ'||!(+port>0))continue;
        const local=/^(10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.|169\.254\.|f[cd][\da-f]{2}:|fe[89ab][\da-f]:)|\.local\.?$/i.test(ip);
        if(route==='lan'?!(local&&type==='host'):
          local||!PeerLink.publicAddress(line.slice(2)))continue;
        // Some Wi-Fi networks block multicast name resolution. Supply the
        // app's Wi-Fi address alongside mDNS for this same local ICE port.
        if(route==='lan'&&ip.endsWith('.local')){
          for(const addr of lanAddresses){
            if(!/^(10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.)[\d.]+$/.test(addr))continue;
            lines.push(line.replace(ip,addr).replace(/^a=candidate:\S+/,'a=candidate:lan'+lines.length));
          }
        }
        count++;
      }
      lines.push(line);
    }
    return media&&(headerOnly||count)?lines.join('\r\n')+'\r\n':null;
  }
  constructor({signal,receive,mode,stun,create=opts=>new RTCPeerConnection(opts)}){
    Object.assign(this,{signal,receive,stun,create});
    this.mode=Object.prototype.hasOwnProperty.call(PeerLink.labels,mode)?mode:'auto';
    this.status='等待游戏专线';
    this.serial=0;
  }
  select(mode){
    if(!Object.prototype.hasOwnProperty.call(PeerLink.labels,mode))return;
    this.mode=mode;
    if(this.timer)this.start(this.seat,true,this.turn);
  }
  // Never carry a peer across rooms or a seat change. During a short
  // signalling outage the verified data channel still has its own heartbeat.
  streamLost(){
    if(!this.active){this.stop();return;}
    this.offlineUntil??=performance.now()+12000;
  }
  streamReady(seat,supported,credentials){
    const turn=PeerLink.turnConfig(credentials);
    if(supported&&this.active&&this.seat===seat&&performance.now()<this.offlineUntil){
      this.turn=turn;
      this.offlineUntil=null;
      this.attempt.renew=0;
      this.hello();
    }else this.start(seat,supported,turn);
  }
  start(seat,supported,turn=null){
    this.stop();
    if(!supported){this.status='服务端未开启直连';return;}
    this.turn=turn;
    this.seat=seat;
    this.failures=0;this.lastFailure='';
    this.id=crypto.getRandomValues(new Uint32Array(2)).join('-');
    this.status=this.mode==='server'?'已指定中转':'等待对方协商';
    this.started=performance.now();
    this.timer=setInterval(()=>this.poll(performance.now()),250);
    this.hello();
  }
  get turnReady(){return !!this.turn&&performance.now()<this.turn.expires;}
  hello(){
    this.nextHello=performance.now()+1500;
    this.signal('hello',JSON.stringify({id:this.id,mode:this.mode,trickle:1,families:1,turn:this.turnReady}));
  }
  poll(now){
    if(this.offlineUntil&&(!this.active||now>this.offlineUntil)){this.stop();return;}
    if(!this.remote){
      if(now>=this.nextHello)this.hello();
      if(this.mode!=='server'&&now-this.started>4500)this.status='对方未响应直连';
      return;
    }
    const a=this.attempt;
    if(!a){
      if(!this.seat&&now>=this.retry)this.begin(0);
      return;
    }
    if(now>a.deadline){this.fail(a);return;}
    if(a.dc?.readyState==='open'&&now>=a.nextPing)this.ping(a,now);
    if(this.active&&!this.offlineUntil&&now>=a.renew){
      a.renew=now+1000;
      this.signal('lease','on');
    }
  }
  message({kind,data}){
    if(!this.timer||typeof data!=='string'||data.length>12288)return;
    let m;
    try{m=JSON.parse(data);}catch(_){return;}
    if(!m||typeof m.id!=='string'||m.id.length>32)return;
    if(kind==='hello'){
      if(!Object.prototype.hasOwnProperty.call(PeerLink.labels,m.mode)||this.remote?.id===m.id)return;
      this.clear();
      this.remote={id:m.id,mode:m.mode,trickle:m.trickle===1,families:m.families===1};
      this.failures=0;
      const available=this.turnReady&&m.turn===true&&this.remote.trickle;
      this.routes=PeerLink.plan(this.mode,m.mode,available);
      this.hello();
      if(!this.routes.length){
        this.status=this.mode==='server'?'已指定中转':m.mode==='server'?'对方指定中转':
          !available&&(this.mode==='turn'||m.mode==='turn')?
            (this.turnReady?'对方未配置 TURN':'未配置 TURN 或 WSS'):'双方线路不一致';
      }else if(!this.seat)this.begin(0);
      else this.status='等待直连探测';
      return;
    }
    if(m.id!==this.remote?.id||m.to!==this.id||!Number.isSafeInteger(m.n))return;
    if(kind==='failed'&&!this.attempt&&this.seat===1&&m.n>(this.remote.last??0)){
      this.remote.last=m.n;
      this.fallback();
      return;
    }
    if(kind==='offer'&&this.seat===1&&this.routes.includes(m.route)&&m.n>(this.remote.last??0)){
      this.remote.last=m.n;
      this.begin(this.routes.indexOf(m.route),m);
    }else if(this.attempt&&m.n===this.attempt.n){
      const a=this.attempt;
      if(kind==='failed')this.fail(a,false);
      else if(kind==='ice'&&a.trickle)this.addIce(a,m.candidate);
      else if(kind==='answer'&&!this.seat&&!a.answered){
        a.answered=true;
        this.accept(a,kind,m.sdp).catch(()=>this.fail(a,true,'应答协商失败'));
      }
    }
  }
  notify(a,kind,value){
    const payload=kind==='ice'?{candidate:value}:{sdp:value};
    this.signal(kind,JSON.stringify({id:this.id,to:this.remote.id,n:a.n,route:a.route,...payload}));
  }
  begin(index,offer){
    this.clear();
    const route=this.routes[index];
    if(!route){this.fallback();return;}
    const a=this.attempt={index,route,n:offer?.n??++this.serial,nextPing:0,renew:0,
      trickle:route==='turn'||route==='p2p'&&this.remote.trickle,
      local:new Set(),other:new Set(),outgoing:[],incoming:[],
      preferV6:route==='p2p'&&this.remote.trickle&&this.remote.families,
      familyGrace:performance.now()+400,
      deadline:performance.now()+(route==='lan'?4000:route==='p2p'&&this.routes.includes('turn')?6000:12000)};
    this.status=route==='lan'?'探测局域网':route==='turn'?'申请 TURN 中转':'探测公网 P2P';
    this.connect(a,offer).catch(()=>this.fail(a,true,'连接协商失败'));
  }
  localIce(a,line){
    if(a!==this.attempt||!PeerLink.publicAddress(line,a.route==='turn')||a.local.has(line)||a.local.size>=16)return;
    a.local.add(line);
    if(a.preferV6)this.flushIce(a);
    if(a.published)this.notify(a,'ice',line);
    else a.outgoing.push(line);
  }
  addIce(a,line){
    if(!PeerLink.publicAddress(line,a.route==='turn')||a.other.has(line)||a.other.size>=16)return;
    a.other.add(line);
    a.incoming.push(line);
    this.flushIce(a);
  }
  // Give global IPv6 a short head start, without serial 12s v6/v4 timeouts.
  // Never give a v4-only WebView a v6 candidate. Revisit it on late local ICE.
  flushIce(a){
    if(a!==this.attempt||!a.accepted)return;
    const families=new Set([...a.local].map(PeerLink.family));
    const remaining=a.familyGrace-performance.now();
    const waitV4=a.preferV6&&remaining>0&&(!a.gathered||families.has(6));
    if(waitV4&&!a.flushTimer)a.flushTimer=setTimeout(()=>{
      a.flushTimer=null;this.flushIce(a);
    },Math.ceil(remaining));
    a.incoming=a.incoming.filter(line=>{
      const family=PeerLink.family(line);
      if(a.preferV6&&(family===6&&!families.has(6)||family===4&&waitV4))return true;
      this.applyIce(a,line);
      return false;
    });
  }
  async applyIce(a,line){
    try{
      await a.pc.addIceCandidate({candidate:line,sdpMLineIndex:0});
    }catch(_){
      // Another interface can still succeed.
      a.invalidIce=true;
    }
  }
  async accept(a,type,sdp){
    const filtered=PeerLink.description(sdp,a.route,[],a.trickle);
    if(!filtered)throw Error('No matching data candidate');
    await a.pc.setRemoteDescription({type,sdp:filtered});
    if(this.attempt!==a)return;
    a.accepted=true;
    this.flushIce(a);
  }
  async connect(a,offer){
    const wan=a.route==='p2p';
    const urls=wan?[...new Set((this.stun??'').split(',').map(x=>x.trim())
      .filter(url=>/^stun:[\w.-]+(:\d+)?$/.test(url)))].slice(0,4):[];
    if(wan&&!urls.length){this.fail(a,true,'未配置 STUN');return;}
    const relay=a.route==='turn';
    if(relay&&!this.turnReady){this.fail(a,true,'TURN 授权不可用');return;}
    // Only a server-issued config can create a relay. Never accept ICE
    // servers, credentials or URLs from another player.
    const pc=a.pc=this.create(relay?{iceTransportPolicy:'relay',iceServers:[this.turn.server]}:
      {iceServers:urls.map(url=>({urls:url}))});
    if(a.trickle){
      pc.onicecandidate=e=>{
        if(!e.candidate){a.gathered=true;this.flushIce(a);}
        else this.localIce(a,e.candidate.candidate);
      };
      pc.onicecandidateerror=e=>{a.stunError=e.errorCode||true;};
    }
    pc.oniceconnectionstatechange=()=>{
      if(pc.iceConnectionState==='failed'||pc.iceConnectionState==='closed')this.fail(a);
      // A brief Wi-Fi hiccup can look like ICE disconnection. The data
      // heartbeat remains authoritative and expires within 1.8 seconds.
    };
    if(offer){
      pc.ondatachannel=e=>this.attach(a,e.channel);
      await this.accept(a,'offer',offer.sdp);
      if(this.attempt!==a)return;
    }else{
      this.attach(a,pc.createDataChannel('game-input-v1',{ordered:true,maxPacketLifeTime:120}));
    }
    const desc=await (offer?pc.createAnswer():pc.createOffer());
    if(this.attempt!==a)return;
    await pc.setLocalDescription(desc);
    if(this.attempt!==a)return;
    if(a.trickle){
      const sdp=PeerLink.description(pc.localDescription.sdp,a.route,[],true);
      if(!sdp){this.fail(a,true,'无效的协商信息');return;}
      this.notify(a,offer?'answer':'offer',sdp);
      if(this.attempt!==a)return;
      a.published=true;
      for(const line of a.outgoing.splice(0))this.notify(a,'ice',line);
      for(const line of pc.localDescription.sdp.split(/\r?\n/)){
        if(line.startsWith('a=candidate:'))this.localIce(a,line.slice(2));
      }
      return;
    }
    if(pc.iceGatheringState!=='complete')await new Promise(resolve=>{
      const done=()=>{clearTimeout(timeout);pc.onicegatheringstatechange=null;resolve();};
      const timeout=setTimeout(done,wan?4600:950);
      pc.onicegatheringstatechange=()=>{if(pc.iceGatheringState==='complete')done();};
      a.cancel=done;
    });
    if(this.attempt!==a)return;
    const sdp=PeerLink.description(pc.localDescription.sdp,a.route,this.lanAddresses);
    if(!sdp||sdp.length>11500){this.fail(a);return;}
    this.notify(a,offer?'answer':'offer',sdp);
  }
  attach(a,dc){
    if(a!==this.attempt||a.dc||dc.label!=='game-input-v1'){dc.close();return;}
    a.dc=dc;
    dc.onerror=dc.onclose=()=>this.fail(a);
    dc.onopen=()=>this.ping(a,performance.now());
    dc.onmessage=e=>{
      if(a!==this.attempt||typeof e.data!=='string'||e.data.length>1024)return;
      let m;
      try{m=JSON.parse(e.data);}catch(_){return;}
      if(Number.isFinite(m?.ping)){this.write(a,{pong:m.ping});return;}
      if(Number.isFinite(m?.pong)&&m.pong===a.sent){
        const now=performance.now(),ms=now-a.sent;
        a.sent=null;
        if(this.active)this.jitter=.75*this.jitter+.25*Math.abs(ms-this.rtt);
        this.rtt=ms;
        if(!this.active&&a.route==='p2p')this.selectedFamily(a);
        this.failures=0;
        this.active=a.route;
        this.status=a.route==='turn'?'TURN 双向已验证':'双向直连已验证';
        a.deadline=now+1800;
      }else if(this.active&&m?.input)this.receive(m.input);
    };
  }
  ping(a,now){
    a.sent=now;a.nextPing=now+500;
    this.write(a,{ping:now});
  }
  write(a,message){
    try{
      if(a.dc.readyState!=='open'||a.dc.bufferedAmount>8192)throw Error('backpressure');
      a.dc.send(JSON.stringify(message));
      return true;
    }catch(_){this.fail(a);return false;}
  }
  send(input){
    return !!this.active&&this.write(this.attempt,{input});
  }
  async selectedFamily(a){
    // Only publish the family of the selected pair. Never log IPs or SDP.
    try{
      const stats=await a.pc.getStats();
      if(this.attempt!==a)return;
      let pair;
      stats.forEach(s=>{
        if(s.type==='transport'&&s.selectedCandidatePairId)pair=stats.get(s.selectedCandidatePairId);
        if(!pair&&s.type==='candidate-pair'&&s.nominated&&s.state==='succeeded')pair=s;
      });
      const remote=stats.get(pair?.remoteCandidateId);
      const ip=remote?.address||remote?.ip;
      if(ip)a.family=ip.includes(':')?'IPv6':'IPv4';
    }catch(_){/* Some WebViews redact transport stats. */}
  }
  get detail(){
    const a=this.attempt;
    if(!a?.trickle)return this.lastFailure;
    if(this.active)return a.family||'双向心跳正常';
    return '候选 本端 '+a.local.size+' / 对方 '+a.other.size;
  }
  failure(a){
    if(a.route==='turn'){
      if(this.active)return 'TURN 中断';
      if(!a.accepted)return 'TURN 协商未完成';
      if(!a.local.size)return 'TURN 分配失败'+(Number.isInteger(a.stunError)?' '+a.stunError:'');
      if(!a.other.size)return '对方无 TURN 地址';
      return a.invalidIce?'TURN 地址不可用':'TURN 连接超时';
    }
    if(this.active)return '直连中断';
    if(!a.trickle)return '直连未通';
    if(!a.accepted)return '对方未完成协商';
    if(!a.local.size)return a.stunError?'STUN 不可达':'未取得公网地址';
    if(!a.other.size)return '对方无公网地址';
    if(a.preferV6&&![...a.other].some(line=>
      [...a.local].some(l=>PeerLink.family(l)===PeerLink.family(line))))return '无共同公网地址族';
    if(a.invalidIce)return '候选地址不可用';
    const own=new Set([...a.local].map(line=>PeerLink.publicAddress(line)));
    return [...a.other].some(x=>own.has(PeerLink.publicAddress(x)))?
      '同出口未穿透':'公网穿透超时';
  }
  fail(a,notify=true,reason=this.failure(a)){
    if(a!==this.attempt)return;
    if(this.offlineUntil){this.stop();return;}
    if(a.route!=='lan')this.lastFailure=reason;
    if(notify)this.notify(a,'failed');
    this.clear();
    if(!this.seat&&a.index+1<this.routes.length)this.begin(a.index+1);
    else this.fallback(reason);
  }
  fallback(reason='直连未通'){
    this.status=reason+'，已回退';
    const delay=reason==='直连中断'?1000:Math.min(60000,10000*2**Math.min(this.failures++,3));
    this.retry=performance.now()+delay;
  }
  clear(){
    const a=this.attempt,wasActive=this.active;
    this.attempt=null;this.active=null;this.rtt=null;this.jitter=0;this.retry=Infinity;
    clearTimeout(a?.flushTimer);
    a?.cancel?.();
    a?.dc?.close();
    a?.pc?.close();
    if(wasActive)this.signal('lease','off');
  }
  stop(){
    clearInterval(this.timer);
    this.timer=null;this.remote=null;this.offlineUntil=null;this.turn=null;
    this.clear();
    this.status='等待游戏专线';
  }
}
PeerLink.labels={auto:'智能推荐',lan:'局域网直连',p2p:'公网 P2P',turn:'TURN 中转',server:'服务器中转'};
if(typeof module!=='undefined')module.exports=PeerLink;
