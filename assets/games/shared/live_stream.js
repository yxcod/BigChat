'use strict';
// Only the one-use binding crosses the bridge. No credentials in URLs/storage.
// GameRoom remains responsible for reliable results and resync after reconnect.
class LiveStream {
  constructor({host,receive,link,pong,signal=()=>{},connect=url=>new WebSocket(url)}){
    Object.assign(this,{host,receive,link,pong,signal,connect});
    this.failures=0;this.id=0;this.next=0;this.lastReport=-Infinity;
  }
  start(){
    if(this.timer)return;
    this.timer=setInterval(()=>this.poll(performance.now()),1000);
    this.poll(performance.now());
  }
  poll(now){
    if(!this.socket){
      if(now>=this.next){
        this.next=now+5500; // Dart grant timeout is 4s; avoid overlapping grants.
        this.host({type:'openStream'});
      }
      return;
    }
    if(now-this.last>4500){this.drop(this.bound?'同步超时':'鉴权超时');return;}
    if(this.bound&&this.socket.readyState===1){
      if(now-this.sent<3000)return;
      this.sent=now;
      try{this.socket.send(JSON.stringify({type:'gamePing',id:++this.id}));}
      catch(_){this.drop('心跳发送失败');}
    }
  }
  unavailable(){
    if(!this.timer||this.socket)return;
    this.drop('授权暂不可用');
  }
  bind({url,bind,roomId,seat,secure=false}){
    if(!this.timer||this.socket)return;
    let socket;
    try{socket=this.connect(url);}catch(_){this.drop('连接失败');return;}
    this.socket=socket;this.roomId=roomId;
    this.last=performance.now();this.sent=-Infinity;
    socket.onopen=()=>{
      if(bind&&this.socket===socket)socket.send(JSON.stringify(bind));
    };
    socket.onclose=socket.onerror=()=>{if(this.socket===socket)this.drop(this.bound?'连接中断':'专线握手失败');};
    socket.onmessage=e=>{
      if(this.socket!==socket)return;
      let msg;
      try{msg=JSON.parse(e.data);}catch(_){return;}
      const now=performance.now();
      if(!this.bound&&msg?.type==='gameBound'){
        this.bound=true;this.last=now;this.link(true,null,seat,msg.peerVersion,secure?msg.turn:null);this.poll(now);
      }else if(this.bound&&msg?.type==='gameSignal'&&msg.roomId===roomId&&msg.from===1-seat){
        this.signal(msg);
      }else if(this.bound&&msg?.type==='gamePong'&&msg.id===this.id){
        this.pong(now-this.sent,now);this.sent=-Infinity;
      }else if(this.bound&&msg?.type==='arenaFrame'&&msg.roomId===roomId&&msg.state){
        this.failures=0;this.last=now;
        this.receive({...msg.state,seat,serverMs:msg.serverMs});
        if(now-this.lastReport>=800){
          this.lastReport=now;
          this.host({type:'streamFrame'});
        }
      }
    };
  }
  send(action){
    if(!this.bound||this.socket?.readyState!==1)return false;
    try{
      this.socket.send(JSON.stringify({...action,roomId:this.roomId}));
      return true;
    }catch(_){this.drop();return false;}
  }
  drop(reason=''){
    const socket=this.socket;
    this.socket=null;this.bound=false;
    this.next=this.timer?performance.now()+Math.min(4000,500*2**Math.min(this.failures++,3)):0;
    this.link(false,reason);
    socket?.close();
  }
  stop(){
    clearInterval(this.timer);this.timer=null;this.drop();
  }
}
if(typeof module!=='undefined')module.exports=LiveStream;
