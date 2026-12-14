'use strict';
// Observe accepted checkpoints on the monotonic receiver clock. Compare
// intervals, not clock epochs. A skipped packet can have a perfectly normal
// transit time, so track excess spacing as well as interarrival variation.
class GamePlayout {
  constructor(step){
    this.step=step;
    this.delay=this.goal=this.variation=0;
  }
  observe(now,tick,{route='ws',rtt,jitter}={}){
    const direct=route==='lan'||route==='p2p';
    const base=route==='lan'?12:Math.min(35,Math.max(25,20+(rtt??60)*.16));
    if(route!==this.route||now-this.time>900){
      this.route=route;
      this.delay=this.goal=base;
      this.variation=this.peak=0;
      this.time=this.draw=now;this.tick=tick;
      return;
    }
    if(tick<=this.tick||now<this.time)return;
    const dt=now-this.time;
    const variation=Math.abs(dt-(tick-this.tick)*this.step);
    this.variation+=.15*(variation-this.variation);
    // Direct input has its own RTT. Its 10 Hz server checkpoints must
    // never impose a relay-sized delay on a healthy local link.
    const shock=direct?0:Math.max(variation,dt-2*this.step);
    this.peak=Math.max(shock,this.peak*Math.exp(-dt/800));
    const extra=Math.max((jitter??0)*.9,this.peak*.75,direct?0:this.variation*1.6);
    const target=Math.min(96,base+Math.max(0,extra-5));
    if(Math.abs(target-this.goal)>3)this.goal=target;
    this.tick=tick;this.time=now;
  }
  advance(now){
    const dt=Math.max(0,Math.min(50,now-this.draw));
    this.draw=now;
    // Bound the playout rate in either direction, including a burst drain.
    this.delay+=Math.max(-dt*.028,Math.min(dt*.22,this.goal-this.delay));
    return this.delay;
  }
}
if(typeof module!=='undefined')module.exports=GamePlayout;
