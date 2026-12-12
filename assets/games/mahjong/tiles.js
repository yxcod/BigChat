'use strict';
// Each face uses the same 60 x 80 drawing space in the hand, river and result.
const Tiles=(()=>{
  const ink='#102e43', green='#047c55',red='#c62220',blue='#174b99';
  const layouts=[[],[4],[1,7],[0,4,8],[0,2,6,8],[0,2,4,6,8],
    [0,2,3,5,6,8],[0,1,2,3,5,6,8],[0,1,2,3,5,6,7,8],[0,1,2,3,4,5,6,7,8]];
  const honors='東南西北中發白';
  const name=t=>t<0?'暗牌':t<27?(t%9+1)+'万筒条'[Math.floor(t/9)]:'东南西北中发白'[t-27];
  function glyph(text,y,s,color) {
    return '<text x="30" y="'+y+'" text-anchor="middle" font-weight="900" font-size="'+s+'" fill="'+color+'">'+text+'</text>';
  }
  function pips(n,bamboo) {
    if(n===1 && bamboo) return '<path fill="'+green+'" d="M13 68Q28 49 16 28Q11 13 24 8Q32 6 36 14L50 18L34 21Q24 26 43 40L49 55L34 47L23 71L22 53Z"/><path fill="'+red+'" d="M16 19Q13 5 26 5L33 10L22 11Z"/><circle cx="26" cy="15" r="2"/><path d="M23 31L39 44L27 40Z" fill="#f5d797"/><path d="M30 47L40 65M29 52L32 68" stroke="'+blue+'" stroke-width="4"/>';
    return layouts[n].map((p,i)=>{
      const x=n===8?17+26*(i%2):n===7 && i>=3?17+26*(i%2):30+(p%3-1)*(n<7?13:17);
      const y=n===8?11+19*Math.floor(i/2):n===7?(i<3?10+i*10:49+20*Math.floor((i-3)/2)):40+(Math.floor(p/3)-1)*(n<=3?16:22);
      const col=bamboo ? (n===7 && i<3 || n===5 && p===4 || n===9 && p%3===1?red:green) :
        (n===1 || p===4 ? red : n>=6 ? [green,red,blue][Math.floor(p/3)] : [blue,green][i%2]);
      const r=n===1?23:n<=2?13:n<7?10:7.6;
      return '<g transform="translate('+x+' '+y+')" fill="'+col+'">'+(bamboo?
        '<rect x="-5" y="-9" width="10" height="18" rx="3"/><path d="M-2 -7V6" stroke="#b7e4ac" stroke-width="2"/><path d="M-6 0H6" stroke="'+col+'" stroke-width="3"/>':
        '<circle r="'+r+'"/><circle fill="none" stroke="#fff6d5" stroke-width="1.6" r="'+r*.65+'"/><circle fill="'+(n===1?green:'#fff5cf')+'" r="'+r*.31+'"/>')+'</g>';
    }).join('');
  }
  function face(t) {
    const n=t%9+1;
    const art=t<9 ? glyph('一二三四五六七八九'[t],34,35,ink)+glyph('萬',71,37,red)
      :t<27 ? pips(n,t>=18)
      :t===33 ? '<rect x="10" y="11" width="40" height="58" rx="3" fill="none" stroke="'+blue+'" stroke-width="6"/><rect x="16" y="17" width="28" height="46" fill="none" stroke="'+blue+'" stroke-width="1.8"/>'
      :glyph(honors[t-27],58,53,t===31?red:t===32?green:ink);
    return '<svg viewBox="0 0 60 80" aria-hidden="true">'+art+'</svg>';
  }
  const art=Array.from({length:34},(_,i)=>face(i));
  function tile(t,cls='',attrs='') {
    const tag=attrs?'button':'i';
    return '<'+tag+' class="tile '+(t<0?'back ':'')+cls+'" aria-label="'+name(t)+'" '+attrs+'>'+(art[t]||'')+'</'+tag+'>';
  }
  return {tile,name};
})();
