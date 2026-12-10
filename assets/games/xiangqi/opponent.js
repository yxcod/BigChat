// Search off the UI thread; keep the best completed depth when the budget expires.
importScripts('rules.js');
const value=[0,12000,120,125,305,650,340,70];
function evaluate(b) {
  let score=0;
  for(let i=0;i<90;i++) {
    const p=b[i];if(!p) continue;
    const k=Math.abs(p),rank=p>0?9-Math.floor(i/9):Math.floor(i/9),center=4-Math.abs(4-i%9);
    let v=value[k];
    if(k===7) v+=rank*3+(rank>=5?48+center*5:0);
    if(k===4 || k===6) v+=4*center+2*Math.min(5,rank);
    if(k===5) v+=center+Math.min(5,rank)*2;
    score+=Math.sign(p)*v;
  }
  return score;
}
const timeout=Symbol('time');
onmessage=({data:{board,level}})=>{
  const deadline=performance.now()+[150,550,1500][level];
  let nodes=0;
  function ordered(b,s) {
    const choices=XQ.moves(b,s);
    const priority=m=>b[m.to]?10*value[Math.abs(b[m.to])]-value[Math.abs(b[m.from])]:0;
    return choices.sort((a,c)=>priority(c)-priority(a));
  }
  function search(b,s,depth,alpha,beta,ply) {
    if((++nodes%32)===0 && performance.now()>deadline) throw timeout;
    if(!depth) return s*evaluate(b);
    const list=ordered(b,s);
    if(!list.length) return -30000+ply;
    for(const m of list) {
      const next=b.slice();XQ.play(next,m);
      const score=-search(next,-s,depth-1,-beta,-alpha,ply+1);
      if(score>=beta) return score;
      alpha=Math.max(alpha,score);
    }
    return alpha;
  }
  const roots=ordered(board,-1);
  if(!roots.length) return postMessage(null);
  let best=roots[0];
  try {
    for(let depth=1;depth<=[1,3,5][level];depth++) {
      let high=-Infinity, choice=best;
      for(const m of roots) {
        const b=board.slice();XQ.play(b,m);
        const score=-search(b,1,depth-1,-Infinity,-high,1)+(level===0?Math.random()*12:0);
        if(score>high){high=score;choice=m}
      }
      best=choice;roots.splice(roots.indexOf(best),1);roots.unshift(best);
    }
  } catch(e) {if(e!==timeout) throw e}
  postMessage(best);
};
