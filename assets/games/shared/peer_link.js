'use strict';
// A two-seat input path. The owning game keeps its server socket, authority,
// sequence numbers and reconciliation. Only discovery uses server signalling.
class PeerLink {
  static plan(a,b){
    if(a==='server'||b==='server')return [];
    if(a==='auto'&&b==='auto')return ['lan','p2p'];
    if(a!=='auto'&&b!=='auto'&&a!==b)return [];
    return [a==='auto'?b:a];
  }
  // Exchange a complete, filtered data-only description per attempt. Never
  // trickle a public candidate into a local-only attempt or vice versa.
  static description(sdp,route,lanAddresses=[]){
    if(typeof sdp!=='string'||sdp.length>12000)return null;
    let media=0,count=0;
    const lines=[];
    for(const line of sdp.split(/\r?\n/)){
      if(!line)continue;
      if(line.startsWith('m=')){
        if(!line.startsWith('m=application ')||++media>1)return null;
      }
      if(line.startsWith('a=candidate:')){
        const [,component,proto,,ip,port,typ,type]=line.split(/\s+/);
        if(component!=='1'||proto?.toLowerCase()!=='udp'||typ!=='typ'||!(+port>0))continue;
        const local=/^(10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.|169\.254\.|f[cd][\da-f]{2}:|fe[89ab][\da-f]:)|\.local\.?$/i.test(ip);
        if(route==='lan'?!(local&&type==='host'):
          local||!['srflx','host'].includes(type)||!/^[\da-f:.]+$/i.test(ip))continue;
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
    return media&&count?lines.join('\r\n')+'\r\n':null;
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
    if(this.timer)this.start(this.seat,true);
  }
  start(seat,supported){
    this.stop();
    if(!supported){this.status='服务端未开启直连';return;}
    this.seat=seat;
    this.id=crypto.getRandomValues(new Uint32Array(2)).join('-');
    this.status=this.mode==='server'?'已指定中转':'等待对方协商';
    this.started=performance.now();
    this.timer=setInterval(()=>this.poll(performance.now()),250);
    this.hello();
  }
  hello(){
    this.nextHello=performance.now()+1500;
    this.signal('hello',JSON.stringify({id:this.id,mode:this.mode}));
  }
  poll(now){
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
    if(this.active&&now>=a.renew){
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
      this.remote={id:m.id,mode:m.mode};
      this.routes=PeerLink.plan(this.mode,m.mode);
      this.hello();
      if(!this.routes.length){
        this.status=this.mode==='server'?'已指定中转':m.mode==='server'?'对方指定中转':'双方线路不一致';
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
      else if(kind==='answer'&&!this.seat&&!a.answered){
        a.answered=true;
        this.accept(a,kind,m.sdp).catch(()=>this.fail(a));
      }
    }
  }
  notify(a,kind,sdp){
    this.signal(kind,JSON.stringify({id:this.id,to:this.remote.id,n:a.n,route:a.route,sdp}));
  }
  begin(index,offer){
    this.clear();
    const route=this.routes[index];
    if(!route){this.fallback();return;}
    const a=this.attempt={index,route,n:offer?.n??++this.serial,nextPing:0,renew:0,
      deadline:performance.now()+(route==='lan'?4000:8500)};
    this.status=route==='lan'?'探测局域网':'探测公网 P2P';
    this.connect(a,offer).catch(()=>this.fail(a));
  }
  async accept(a,type,sdp){
    const filtered=PeerLink.description(sdp,a.route);
    if(!filtered)throw Error('No matching data candidate');
    await a.pc.setRemoteDescription({type,sdp:filtered});
  }
  async connect(a,offer){
    const wan=a.route==='p2p';
    if(wan&&!/^stun:[\w.-]+(:\d+)?$/.test(this.stun))throw Error('STUN unavailable');
    const pc=a.pc=this.create({iceServers:wan?[{urls:this.stun}]:[]});
    pc.oniceconnectionstatechange=()=>{
      if(['closed','failed','disconnected'].includes(pc.iceConnectionState))this.fail(a);
    };
    if(offer){
      pc.ondatachannel=e=>this.attach(a,e.channel);
      await this.accept(a,'offer',offer.sdp);
    }else{
      this.attach(a,pc.createDataChannel('game-input-v1',{ordered:true,maxPacketLifeTime:120}));
    }
    const desc=await (offer?pc.createAnswer():pc.createOffer());
    if(this.attempt!==a)return;
    await pc.setLocalDescription(desc);
    if(this.attempt!==a)return;
    if(pc.iceGatheringState!=='complete')await new Promise(resolve=>{
      const done=()=>{clearTimeout(timeout);pc.onicegatheringstatechange=null;resolve();};
      const timeout=setTimeout(done,wan?2300:950);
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
        this.active=a.route;
        this.status='双向直连已验证';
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
  fail(a,notify=true){
    if(a!==this.attempt)return;
    if(notify)this.notify(a,'failed');
    this.clear();
    if(!this.seat)this.begin(a.index+1);
    else this.fallback();
  }
  fallback(){
    this.status='直连未通，已中转';
    this.retry=performance.now()+20000;
  }
  clear(){
    const a=this.attempt,wasActive=this.active;
    this.attempt=null;this.active=null;this.rtt=null;this.jitter=0;this.retry=Infinity;
    a?.cancel?.();
    a?.dc?.close();
    a?.pc?.close();
    if(wasActive)this.signal('lease','off');
  }
  stop(){
    clearInterval(this.timer);
    this.timer=null;this.remote=null;
    this.clear();
    this.status='等待游戏专线';
  }
}
PeerLink.labels={auto:'智能推荐',lan:'局域网直连',p2p:'公网 P2P',server:'服务器中转'};
if(typeof module!=='undefined')module.exports=PeerLink;
