// Board index 0 is Black's top-left corner as seen by Red. Positive pieces are Red.
const XQ = (() => {
  const [K,A,E,H,R,C,P] = [1,2,3,4,5,6,7];
  const names = ['','帅仕相马车炮兵','将士象马车炮卒'];
  const name = p => names[p > 0 ? 1 : 2][Math.abs(p)-1];
  const side = Math.sign;
  const x = i => i % 9, y = i => Math.floor(i / 9);
  function initial() {
    const b = Array(90).fill(0);
    const back = [R,H,E,A,K,A,E,H,R];
    for (let i=0;i<9;i++) {
      b[i]=-back[i]; b[81+i]=back[i];
      if (!(i%2)) { b[27+i]=-P; b[54+i]=P; }
    }
    b[19]=b[25]=-C; b[64]=b[70]=C; return b;
  }
  // Precompute geometric destinations; occupancy and king safety are position-dependent.
  const shapes = Array.from({length:8},(_,kind)=>Array.from({length:90},(_,f)=>
    Array.from({length:90},(_,i)=>i).filter(t=>{
      const a=Math.abs(x(t)-x(f)), b=Math.abs(y(t)-y(f));
      if (f===t) return false;
      switch(kind) {
        case K: case P: return a+b===1;
        case A: return a===1 && b===1;
        case E: return a===2 && b===2;
        case H: return a*b===2;
        case R: case C: return !a || !b;
        default: return false;
      }
    })));
  function reaches(b,f,t) {
    const p=b[f], s=side(p), dx=x(t)-x(f), dy=y(t)-y(f);
    const a=Math.abs(dx), d=Math.abs(dy), kind=Math.abs(p);
    if(!p || f===t || side(b[t])===s) return false;
    const palace=x(t)>=3 && x(t)<=5 && (s===1?y(t)>=7:y(t)<=2);
    switch(kind) {
      case K:
        if(palace && a+d===1) return true;
        if(dx || b[t]!==-s*K) return false;
        break;
      case A: return palace && a===1 && d===1;
      case E: return a===2 && d===2 && (s===1?y(t)>=5:y(t)<=4) && !b[(f+t)/2];
      case H: return a*d===2 && !b[f+(a===2?side(dx):9*side(dy))];
      case P: return (!dx && dy===-s) || (!dy && a===1 && (s===1?y(f)<=4:y(f)>=5));
      default: if(dx && dy) return false;
    }
    let screens=0;
    const step=side(dx)+9*side(dy);
    for(let i=f+step;i!==t;i+=step) if(b[i]) screens++;
    return screens===(kind===C && b[t]?1:0);
  }
  function check(b,s) {
    const general=b.indexOf(s*K);
    return general<0 || b.some((p,i)=>side(p)===-s && reaches(b,i,general));
  }
  function legal(b,s,f,t) {
    if(side(b[f])!==s || Math.abs(b[t])===K || !reaches(b,f,t)) return false;
    const taken=b[t]; b[t]=b[f]; b[f]=0;
    const safe=!check(b,s); b[f]=b[t]; b[t]=taken; return safe;
  }
  function moves(b,s) {
    const found=[];
    for(let f=0;f<90;f++) if(side(b[f])===s)
      for(const t of shapes[Math.abs(b[f])][f]) if(legal(b,s,f,t)) found.push({from:f,to:t});
    return found;
  }
  function play(b,m) { b[m.to]=b[m.from];b[m.from]=0; }
  const digits='一二三四五六七八九';
  function notation(b,m) {
    const p=b[m.from],s=side(p),kind=Math.abs(p);
    const digit=n=>s>0?digits[n-1]:String(n);
    const file=i=>digit(s>0?9-x(i):x(i)+1);
    const peers=[];
    for(let i=x(m.from);i<90;i+=9) if(b[i]===p) peers.push(i);
    if(s<0) peers.reverse();
    const rank=peers.indexOf(m.from);
    let prefix=name(p)+file(m.from);
    if(peers.length>1) prefix=(rank===0?'前':rank===peers.length-1?'后':peers.length===3?'中':digit(rank+1))+name(p);
    const delta=y(m.to)-y(m.from);
    return prefix+(!delta?'平':delta*s<0?'进':'退')+
      (!delta||[A,E,H].includes(kind)?file(m.to):digit(Math.abs(delta)));
  }
  function ending(b,history,s) {
    if(!moves(b,s).length) return {ending:check(b,s)?'mate':'stalemate',winner:-s};
    const before=b.slice(),checks=[true,true];
    let repeats=1,quiet=0;
    for(let i=history.length-1;i>=0 && quiet<120;i--) {
      const m=history[i];if(m.capture) break;
      before[m.from]=before[m.to];before[m.to]=0;
      checks[i%2] &&= m.check;quiet++;
      if(!(quiet%2) && before.every((p,j)=>p===b[j]) && ++repeats===3)
        return checks[0]!==checks[1]?{ending:'perpetual',winner:checks[0]?-1:1}:{ending:'repetition'};
    }
    return quiet===120?{ending:'quiet'}:null;
  }
  return {initial,legal,moves,check,play,notation,ending,name};
})();
