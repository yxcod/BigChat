// Local training table. Network play uses only the private view from GameRoomService.
'use strict';
const Mahjong = (() => {
  const range = n => Array.from({length:n}, (_,i)=>i);
  const four = fn => range(4).map(fn);
  const counts = hand => {
    const c = Array(34).fill(0);
    for (const t of hand) c[t]++;
    return c;
  };
  const seven = c => c.filter(n=>n===2).length===7;

  function groups(c) {
    const t = c.findIndex(n=>n>0);
    if (t<0) return true;
    if (c[t]>=3) {
      c[t]-=3;
      const ok=groups(c);
      c[t]+=3;
      if (ok) return true;
    }
    if (t>=27 || t%9>6 || !c[t+1] || !c[t+2]) return false;
    c[t]--; c[t+1]--; c[t+2]--;
    const ok=groups(c);
    c[t]++; c[t+1]++; c[t+2]++;
    return ok;
  }

  function wins(hand) {
    if (hand.length>14 || hand.length%3!==2) return false;
    const c=counts(hand);
    if (c.some(n=>n>4)) return false;
    if (seven(c)) return true;
    return c.some((n,t)=>{
      if (n<2) return false;
      c[t]-=2;
      const ok=groups(c);
      c[t]+=2;
      return ok;
    });
  }

  function meldTiles(m) {
    if (m.kind==='chi') return [m.tile,m.tile+1,m.tile+2];
    return Array(m.kind==='peng'?3:4).fill(m.tile);
  }

  function waits(hand, melds=[]) {
    const seen=counts(hand.concat(melds.flatMap(meldTiles)));
    return range(34).filter(t=>seen[t]<4 && wins([...hand,t]));
  }

  // Preserve pairs, completed sets and connected tiles. Advanced bots also
  // compare winning draws, using only their own hand and public discards.
  function discard(hand,level,open=[]) {
    const c=counts(hand);
    let pick=hand[0], best=-Infinity;
    for (const t of new Set(hand)) {
      const near=d=>t<27 && t%9+d>=0 && t%9+d<9 ? c[t+d] : 0;
      const links=near(-1)+near(1)+(near(-2)+near(2))*.45;
      const run=near(-1)*near(1) || near(-1)*near(-2) || near(1)*near(2);
      let value=(t>=27?2:Math.abs(t%9-4)/4)-4*(c[t]-1)-links-3*!!run;
      if (level===2) {
        const rest=hand.slice();
        rest.splice(rest.indexOf(t),1);
        const visible=counts(open.concat(hand));
        value+=waits(rest).reduce((sum,x)=>sum+Math.max(0,4-visible[x]),0)*20;
      }
      value+=Math.random()*[10,1.7,.2][level];
      if (value>best) {best=value;pick=t;}
    }
    return pick;
  }

  class Table {
    constructor() {
      this.wall=range(136).map(i=>i%34);
      for(let i=135;i>0;i--) {
        const j=Math.floor(Math.random()*(i+1));
        [this.wall[i],this.wall[j]]=[this.wall[j],this.wall[i]];
      }
      this.hands=four(()=>this.wall.splice(-13));
      this.rivers=four(()=>[]);
      this.melds=four(()=>[]);
      this.step=0;
      this.winner=-1;
      this.draw(0);
    }
    draw(seat,supplement=false) {
      this.source=-1;
      this.turn=seat;
      this.supplement=supplement;
      this.options=[];
      this.drawn=true;
      if (!this.wall.length) { this.winner=-2; return; }
      const h=this.hands[seat], tile=this.wall.pop();
      h.push(tile);
      if (wins(h)) this.options.push({kind:'hu',tile});
      if (!this.wall.length) return;
      const c=counts(h);
      c.forEach((n,tile)=>{
        if(n===4) this.options.push({kind:'hidden',tile});
      });
      for(const m of this.melds[seat]) {
        if(m.kind==='peng' && c[m.tile]) this.options.push({kind:'add',tile:m.tile});
      }
    }
    respond() {
      const t=this.offered;
      let priority=0;
      for(let d=1;d<=3;d++) {
        const seat=(this.source+d)%4;
        if(this.passed.has(seat)) continue;
        const h=this.hands[seat], c=counts(h), options=[];
        let rank=0;
        if(!this.upgrading) {
          if(d===1 && t<27) {
            for(let a=t-2;a<=t;a++) {
              if(a>=0 && a%9<=6 && a+2<27 && [a,a+1,a+2].every(x=>x===t || c[x])) {
                options.push({kind:'chi',tile:a});
                rank=1;
              }
            }
          }
          if(c[t]>=2) {
            options.push({kind:'peng',tile:t});
            if(c[t]===3 && this.wall.length) options.push({kind:'gang',tile:t});
            rank=2;
          }
        }
        if(wins([...h,t])) {options.push({kind:'hu',tile:t}); rank=3;}
        if(rank>priority) {
          this.turn=seat;
          this.options=[...options,{kind:'pass',tile:t}];
          priority=rank;
        }
      }
      if(priority) return;
      if(this.upgrading) {
        this.melds[this.source].find(m=>m.kind==='peng' && m.tile===t).kind='gang';
        this.upgrading=false;
        this.draw(this.source,true);
      } else this.draw((this.source+1)%4);
    }
    settle() {
      const seat=this.turn, self=this.source<0, h=this.hands[seat];
      this.winner=seat;
      if(!self) {
        h.push(this.offered);
        if(!this.upgrading) this.rivers[this.source].pop();
      }
      const tags=[self?'self':this.upgrading?'rob':'win'], c=counts(h);
      let unit=1;
      if(seven(c)) {tags.push('seven'); unit+=2;}
      else if(c.every(n=>![1,4].includes(n)) && this.melds[seat].every(m=>m.kind!=='chi')) {
        tags.push('triples'); unit+=2;
      }
      if(h[0]<27 && h.concat(this.melds[seat].flatMap(meldTiles)).every(t=>Math.floor(t/9)===Math.floor(h[0]/9))) {
        tags.push('pure'); unit+=3;
      }
      if(self && this.supplement) {tags.push('bloom'); unit++;}
      this.result={tags,unit,from:this.source,scores:four(i=>i===seat?(self?3:1)*unit:self||i===this.source?-unit:0)};
      this.options=[];
    }
    play(seat,{kind,tile}) {
      if(this.winner!==-1 || seat!==this.turn) return false;
      const h=this.hands[seat];
      if(kind==='discard') {
        if(this.source>=0 || !h.includes(tile)) return false;
      } else if (!this.options.some(o=>o.kind===kind && o.tile===tile)) return false;
      this.step++;
      if(kind==='pass') {this.passed.add(seat);this.respond();return true;}
      this.last={kind,tile,seat};
      this.drawn=false;
      const take=x=>h.splice(h.indexOf(x),1);
      if(kind==='hu') this.settle();
      else if(kind==='discard' || kind==='add') {
        take(tile);
        this.upgrading=kind==='add';
        if(!this.upgrading) this.rivers[seat].push(tile);
        this.source=seat;
        this.offered=tile;
        this.passed=new Set();
        this.respond();
      } else {
        const m={kind,tile,from:this.source};
        const needed=meldTiles(m);
        if(kind!=='hidden') {
          this.rivers[this.source].pop();
          needed.splice(needed.indexOf(this.offered),1);
        }
        needed.forEach(take);
        this.melds[seat].push(m);
        this.source=-1;
        this.options=[];
        if(kind==='gang'||kind==='hidden') this.draw(seat,true);
      }
      return true;
    }
    bot(level) {
      const o=this.options, find=k=>o.find(a=>a.kind===k);
      const h=this.hands[this.turn];
      if(find('hu')) return find('hu');
      if(level>0 || Math.random()>.45) {
        const set=find('hidden') || find('add') || find('gang') || find('peng');
        if(set) return set;
        if(find('chi') && Math.random()<.65) return find('chi');
      }
      return find('pass') || {kind:'discard',tile:discard(h,level,this.rivers.flat().concat(this.melds.flat().flatMap(meldTiles)))};
    }
    view() {
      const {step,turn,source,options,winner,last,result,drawn,rivers,melds,hands}=this;
      return {seat:0,step,turn,source,winner,last,result,drawn:drawn && turn===0,
        options:turn===0?options:[],hand:hands[0].slice(),remaining:this.wall.length,
        counts:hands.map(h=>h.length),rivers, melds:melds.map((ms,i)=>ms.map(m=>
          i && m.kind==='hidden' && winner===-1 ? {...m,tile:-1}:m)),
        reveal:winner!==-1?hands:null};
    }
  }
  return {Table,wins,waits,discard,meldTiles};
})();
if (typeof module!=='undefined') module.exports=Mahjong;
