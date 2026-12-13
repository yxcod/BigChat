const test=require('node:test');
const assert=require('node:assert/strict');
const Peer=require('../../../assets/games/shared/peer_link.js');
const tick=()=>new Promise(r=>setImmediate(r));
const sdp=['v=0','m=application 9 UDP/DTLS/SCTP webrtc-datachannel',
  'a=candidate:1 1 udp 100 a.local 43100 typ host',
  'a=candidate:2 1 udp 100 10.1.2.3 43100 typ host',
  'a=candidate:3 1 udp 100 203.0.113.2 43100 typ srflx',
  'a=candidate:4 1 udp 100 203.0.113.4 43100 typ relay',''].join('\r\n');

test('LAN, public and relay choices are symmetric and respect either opt-out',()=>{
  assert.deepEqual(Peer.plan('auto','auto'),['lan','p2p']);
  for(const mode of Object.keys(Peer.labels)){
    assert.deepEqual(Peer.plan('server',mode),[]);
    assert.deepEqual(Peer.plan(mode,'server'),[]);
    assert.deepEqual(Peer.plan('auto',mode),Peer.plan(mode,'auto'));
  }
  assert.deepEqual(Peer.plan('lan','p2p'),[]);
  assert.deepEqual(Peer.plan('p2p','auto'),['p2p']);
  assert.deepEqual(Peer.plan('auto','lan'),['lan']);
});
test('no public candidates on LAN, no LAN candidates in WAN, data only',()=>{
  const lan=Peer.description(sdp,'lan',['192.168.0.15','203.0.113.6']);
  assert.match(lan,/192\.168\.0\.15 43100/);
  assert.match(lan,/a\.local/);
  assert.doesNotMatch(lan,/203\.0/);
  const wan=Peer.description(sdp,'p2p');
  assert.match(wan,/typ srflx/);
  assert.doesNotMatch(wan,/host|local|relay/);
  assert.equal(Peer.description(wan,'lan'),null);
  assert.equal(Peer.description(lan,'p2p'),null);
  assert.equal(Peer.description(sdp+'m=audio 10 RTP/AVP 0\r\n','lan'),null);
});
function harness(mode='auto'){
  const signals=[],configs=[],packets=[];
  const peer=new Peer({signal:(kind,data)=>signals.push([kind,data]),receive:x=>packets.push(x),
    mode,stun:'stun:example.org:3478',create:config=>{
      configs.push(config);
      return {
        iceGatheringState:'complete',localDescription:{sdp},createOffer:async()=>({sdp}),
        setLocalDescription:async()=>{},close(){},
        createDataChannel:label=>({label,readyState:'open',close(){},send(){}})
      };
    }});
  peer.start(0,true);
  const hello=(id,mode)=>peer.message({kind:'hello',data:JSON.stringify({id,mode})});
  hello('remote','auto');
  return {peer,signals,configs,packets,hello};
}
test('auto tries LAN without STUN first, then STUN, then relay; stale answer ignored',async t=>{
  const {peer,configs,signals}=harness();
  t.after(()=>peer.stop());
  await tick();
  assert.deepEqual(configs[0].iceServers,[]);
  const lan=peer.attempt;
  peer.poll(lan.deadline+1);
  await tick();
  assert.equal(peer.attempt.route,'p2p');
  assert.equal(configs[1].iceServers[0].urls,'stun:example.org:3478');
  peer.message({kind:'failed',data:JSON.stringify({id:'remote',to:peer.id,n:lan.n})});
  assert.equal(peer.attempt.route,'p2p');
  peer.poll(peer.attempt.deadline+1);
  assert.equal(peer.attempt,null);
  assert.equal(peer.send({}),false);
  assert.equal(signals.filter(([k])=>k==='lease').length,0);
  peer.poll(peer.retry+1);
  assert.equal(peer.attempt.route,'lan');
});
test('only a verified peer receives input and leases, timeout restores the relay',async t=>{
  const {peer,signals,packets}=harness('lan');
  t.after(()=>peer.stop());
  await tick();
  const a=peer.attempt,dc=a.dc;
  dc.onopen();
  const emit=m=>dc.onmessage({data:JSON.stringify(m)});
  emit({pong:a.sent+1});
  emit({input:7});
  assert.equal(peer.send(1),false);
  emit({pong:a.sent});
  peer.poll(performance.now());
  assert.equal(peer.active,'lan');
  assert.equal(peer.send(1),true);
  emit({input:8});
  peer.poll(a.deadline+1);
  assert.equal(peer.active,null);
  emit({input:9});
  assert.deepEqual(packets,[8]);
  assert.deepEqual(signals.filter(([k])=>k==='lease'),[['lease','on'],['lease','off']]);
});
test('explicit relay and older servers do not initiate discovery',async t=>{
  const {peer,configs,signals,hello}=harness('server');
  t.after(()=>peer.stop());
  peer.poll(performance.now()+30000);
  assert.deepEqual(configs,[]);
  peer.select('auto');
  hello('new','server');
  assert.deepEqual(configs,[]);
  const count=signals.length;
  peer.start(1,false);
  hello('old','auto');
  assert.equal(signals.length,count);
});
