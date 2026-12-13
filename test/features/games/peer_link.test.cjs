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

test('public negotiation starts without addresses and exchanges late ICE across two seats',async t=>{
  const links=[],signals=[],configs=[],accepted=[[],[]],pending=[];
  const empty=sdp.split('\r\n').filter(l=>!l.startsWith('a=candidate:')).join('\r\n');
  const late='candidate:5 1 udp 100 203.0.113.5 43102 typ srflx';
  for(let i=0;i<2;i++){
    links.push(new Peer({
      mode:i?'auto':'p2p',stun:'stun:one.example,stun:two.example:3478',
      signal:(kind,data)=>signals.push({i,kind,data}),
      receive(){},
      create:config=>{
        configs.push(config);
        return {
          iceGatheringState:'gathering',localDescription:{sdp:empty},close(){},
          createDataChannel:label=>({label,close(){}}),
          async createOffer(){return {sdp:empty};},
          async createAnswer(){return {sdp:empty};},
          async setLocalDescription(){},
          async setRemoteDescription(desc){
            assert.doesNotMatch(desc.sdp,/candidate:/);
            if(i===0)await new Promise(resolve=>pending.push(resolve));
          },
          async addIceCandidate(c){accepted[i].push(c.candidate);}
        };
      }
    }));
  }
  t.after(()=>links.forEach(p=>p.stop()));
  async function flush(){
    for(let n=0;n<8;n++){
      for(const m of signals.splice(0))links[1-m.i].message(m);
      await tick();
    }
    assert.equal(signals.length,0);
  }
  links.forEach((p,i)=>p.start(i,true));
  await flush();
  assert.equal(configs.length,2);
  assert.equal(configs[0].iceServers.length,2);
  const first=links[0].attempt,second=links[1].attempt;
  assert.ok(second.accepted);
  assert.ok(!first.accepted);
  for(const candidate of [late,late,'candidate:6 1 udp 100 192.168.0.4 43100 typ host']){
    second.pc.onicecandidate({candidate:{candidate}});
  }
  await flush();
  assert.deepEqual(accepted[0],[]);
  // Both WebViews have now completed gathering without global v6.
  for(const a of [first,second])a.pc.onicecandidate({candidate:null});
  pending[0]();
  await flush();
  assert.deepEqual(accepted[0],[late]);
  first.pc.onicecandidate({candidate:{candidate:late}});
  await flush();
  assert.deepEqual(accepted[1],[late]);
  assert.equal(links[0].active,null);
  links[0].poll(first.deadline+1);
  assert.match(links[0].status,/同出口/);
  first.pc.onicecandidate({candidate:{candidate:late}});
  assert.equal(signals.filter(s=>s.kind==='ice').length,0);
});

test('public path excludes private, reserved and injected ICE addresses',()=>{
  for(const ip of ['127.0.0.1','10.0.1.2','198.18.1.2','192.168.0.1','100.64.1.2','0.0.0.0',
    '169.254.5.6','fd00::1','::1','host.local','224.0.0.1','10.0.0.1\r\nm=audio']){
    assert.equal(Peer.publicAddress('candidate:1 1 UDP 42 '+ip+' 9876 typ host'),null);
  }
  assert.equal(Peer.publicAddress('candidate:1 1 UDP 42 2001:db8::1 9876 typ host'),'2001:db8::1');
});

test('brief signalling failure keeps a healthy peer, but not past expiry or stop',async t=>{
  const {peer,configs,signals}=harness('lan');
  t.after(()=>peer.stop());
  await tick();
  const a=peer.attempt;
  a.dc.onopen();
  a.dc.onmessage({data:JSON.stringify({pong:a.sent})});
  peer.streamLost();
  const end=peer.offlineUntil;
  peer.streamLost();
  assert.equal(peer.offlineUntil,end);
  assert.ok(peer.send({keys:2}));
  peer.poll(performance.now());
  assert.ok(!signals.some(([k])=>k==='lease'));
  peer.streamReady(0,true);
  peer.poll(performance.now());
  assert.equal(configs.length,1);
  assert.ok(signals.some(([k,v])=>k==='lease'&&v==='on'));
  peer.streamLost();
  peer.poll(peer.offlineUntil+1);
  assert.equal(peer.timer,null);
  assert.equal(peer.active,null);
  peer.streamReady(1,true);
  assert.equal(peer.seat,1);
});

test('dual-stack peers prefer IPv6, release IPv4, and skip unusable IPv6 on v4-only Wi-Fi',async t=>{
  const {peer}=harness('p2p');
  t.after(()=>peer.stop());
  const hello=id=>peer.message({kind:'hello',data:JSON.stringify({id,mode:'p2p',trickle:1,families:1})});
  const v4='candidate:4 1 udp 100 203.0.113.9 43100 typ srflx';
  const v6='candidate:6 1 udp 100 2001:db8::9 43100 typ srflx';
  for(const dual of [false,true]){
    hello(dual?'dual':'v4');
    await tick();
    const a=peer.attempt,added=[];
    a.accepted=true;
    a.pc.addIceCandidate=async c=>added.push(c.candidate);
    peer.addIce(a,v4);peer.addIce(a,v6);
    peer.localIce(a,v4);
    assert.deepEqual(added,[]);
    if(dual)peer.localIce(a,v6);
    a.pc.onicecandidate({candidate:null});
    assert.deepEqual(added,dual?[v6]:[v4]);
    a.familyGrace=0;peer.flushIce(a);
    assert.deepEqual(added,dual?[v6,v4]:[v4]);
    assert.doesNotMatch(peer.detail,/203|2001/);
    peer.fail(a);
    assert.match(peer.detail,/同出口/);
  }
});
test('a route change cannot reuse a stale candidate pair report',async t=>{
  const {peer}=harness('p2p');
  t.after(()=>peer.stop());
  await tick();
  const a=peer.attempt;
  a.pc.getStats=async()=>new Map([['t',{type:'transport',selectedCandidatePairId:'pair'}],
    ['pair',{remoteCandidateId:'r'}],['r',{address:'2001:db8::1'}]]);
  await peer.selectedFamily(a);
  assert.equal(a.family,'IPv6');
  peer.select('server');
  a.family=null;
  await peer.selectedFamily(a);
  assert.equal(a.family,null);
});

const testTurn=()=>({host:'relay.example.org',ttl:900,
  username:Math.floor(Date.now()/1000+900)+':'+'a'.repeat(24),credential:'Z'.repeat(27)+'='});

test('only mutually supported relay is tried, and explicit choices stay deterministic',()=>{
  assert.deepEqual(Peer.plan('auto','auto',true),['lan','p2p','turn']);
  for(const mode of ['p2p','lan','server']){
    assert.deepEqual(Peer.plan(mode,'turn',true),[]);
    assert.deepEqual(Peer.plan(mode,'auto',true),Peer.plan(mode,'auto'));
  }
  assert.deepEqual(Peer.plan('auto','turn',false),[]);
  assert.deepEqual(Peer.plan('turn','auto',true),['turn']);
  for(const host of ['evil/path','invalid:123','bad?transport=udp','x\ny']){
    assert.equal(Peer.turnConfig({...testTurn(),host}),null);
  }
  assert.equal(Peer.turnConfig({...testTurn(),ttl:0}),null);
});

test('both automatic peers exhaust direct routes before relay; only relay ICE, never auth, crosses signalling',async t=>{
  const {peer,configs,signals}=harness('auto');
  t.after(()=>peer.stop());
  const turn=testTurn();
  peer.streamReady(0,true,turn);
  peer.message({kind:'hello',data:JSON.stringify({id:'two',mode:'auto',turn:true,trickle:1})});
  const a=peer.attempt;assert.equal(a.route,'lan');
  peer.fail(a);assert.equal(peer.attempt.route,'p2p');
  peer.fail(peer.attempt);await tick();
  const r=peer.attempt,config=configs.at(-1);
  assert.equal(r.route,'turn');
  assert.equal(config.iceTransportPolicy,'relay');
  assert.equal(config.iceServers[0].username,turn.username);
  assert.deepEqual(config.iceServers[0].urls,['turn:relay.example.org:3478?transport=udp',
    'turn:relay.example.org:3478?transport=tcp']);
  const candidates=sdp.split('\r\n').filter(x=>x.startsWith('a=candidate:')).map(x=>x.slice(2));
  for(const line of candidates){peer.localIce(r,line);peer.addIce(r,line);}
  assert.deepEqual([...r.local],[candidates.at(-1)]);
  assert.deepEqual([...r.other],[candidates.at(-1)]);
  assert.ok(!JSON.stringify(signals).includes(turn.credential));
  assert.ok(!JSON.stringify(signals).includes(turn.username));
  const dc=r.dc;
  dc.onopen();dc.onmessage({data:JSON.stringify({pong:r.sent})});
  assert.equal(peer.active,'turn');assert.equal(peer.send({keys:1}),true);
  assert.match(peer.status,/TURN/);
  peer.fail(r);
  assert.equal(peer.send({}),false);assert.match(peer.status,/回退/);
  peer.stop();assert.equal(peer.turn,null);
});

test('TURN-only tests reject missing or expired credentials and cannot get servers from chat',async t=>{
  const {peer,configs}=harness('turn');
  t.after(()=>peer.stop());
  const count=configs.length;
  const hello=id=>peer.message({kind:'hello',data:JSON.stringify({id,mode:'auto',turn:true,trickle:1,iceServers:[testTurn()]})});
  hello('other');assert.match(peer.status,/未配置/);
  peer.streamReady(0,true,testTurn());
  peer.turn.expires=0;hello('other');
  await tick();
  assert.equal(configs.length,count);
  assert.match(peer.status,/未配置/);
});
