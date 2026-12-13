const test=require('node:test');
const assert=require('node:assert/strict');
const Live=require('../../../assets/games/shared/live_stream.js');
test('live channel only sends after binding, filters rooms, probes latency and falls back on a stall',()=>{
 const host=[],sent=[],frames=[],pings=[];
 const socket={readyState:1,send:x=>sent.push(JSON.parse(x)),close(){this.closed=true;}};
 const live=new Live({host:x=>host.push(x),connect:()=>socket,link:()=>{},
   receive:x=>frames.push(x),pong:x=>pings.push(x)});
 try{
   live.start();assert.equal(host[0].type,'openStream');
   live.bind({url:'ws://localhost/api/game',bind:{type:'gameBind'},roomId:'a',seat:1});
   socket.onopen();assert.equal(live.send({}),false);
   const emit=x=>socket.onmessage({data:JSON.stringify(x)});
   emit({type:'gameBound'});
   emit({type:'gamePong',id:sent[1].id});
   assert.equal(pings.length,1);
   assert.ok(live.send({keys:18}));
   assert.deepEqual(sent[2],{keys:18,roomId:'a'});
   for(const roomId of ['b','a'])emit({type:'arenaFrame',roomId,state:{tick:9},serverMs:.2});
   assert.deepEqual(frames,[{tick:9,seat:1,serverMs:.2}]);
   live.poll(performance.now()+5000);
   assert.equal(live.send({}),false);assert.ok(socket.closed);
   emit({type:'arenaFrame',roomId:'a',state:{tick:10}});
   assert.equal(frames.length,1);
 }finally{live.stop();}
});

test('native game socket binds without browser credentials, signals only from the other seat',()=>{
  const signals=[],sent=[],socket={readyState:1,send:m=>sent.push(JSON.parse(m)),close(){}};
  const live=new Live({host(){},connect:()=>socket,link(){},signal:m=>signals.push(m)});
  try{
    live.start();
    live.bind({url:'ws://127.0.0.1/stream/once',seat:0,roomId:'first'});
    socket.onopen();
    assert.deepEqual(sent,[]);
    const emit=m=>socket.onmessage({data:JSON.stringify(m)});
    const msg={type:'gameSignal',from:1,roomId:'first',kind:'hello'};
    emit(msg);
    emit({type:'gameBound',peerVersion:1});
    emit({...msg,roomId:'second'});
    emit({...msg,from:0});
    emit(msg);
    assert.deepEqual(signals,[msg]);
    assert.equal(sent[0].type,'gamePing');
  }finally{live.stop();}
});

test('missing grants retry with bounded backoff; delayed callbacks cannot drop a new stream',()=>{
 const host=[],socket={readyState:1,send(){throw Error('closed');},close(){}};
 const live=new Live({host:x=>host.push(x),connect:()=>socket,link(){},receive(){},pong(){}});
 try{
   live.start();
   for(let i=0;i<6;i++){
     live.unavailable();
     assert.ok(live.next-performance.now()<=4000);
     live.poll(live.next+1);
   }
   assert.equal(host.length,7);
   live.bind({url:'ws://localhost',roomId:'room',seat:0});
   live.unavailable();
   assert.equal(live.socket,socket);
   socket.onmessage({data:'{"type":"gameBound"}'});
   assert.equal(live.socket,null);
   assert.equal(live.bound,false);
 }finally{live.stop();}
});

test('UDP snapshots supersede late WS copies and cannot hide broken signalling',()=>{
  const frames=[],status=[],socket={readyState:1,send(){},close(){}};
  const live=new Live({host(){},connect:()=>socket,link(){},udp:ms=>status.push(ms),receive:s=>frames.push(s.tick)});
  try{
    live.start();
    live.bind({url:'ws://localhost',roomId:'r',seat:1});
    const emit=m=>socket.onmessage({data:JSON.stringify(m)});
    emit({type:'gameBound'});
    emit({type:'udpStatus',ms:25});
    for(const tick of [3,3,2,4])emit({type:'arenaFrame',roomId:'r',state:{tick}});
    assert.deepEqual(frames,[3,4]);
    live.wsAt-=7000;
    live.poll(performance.now());
    assert.equal(live.bound,false);
    assert.deepEqual(status,[25,null]);
  }finally{live.stop();}
});
