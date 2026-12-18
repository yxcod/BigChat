'use strict';
// Run with node tool/arena_balance.cjs. Each pair plays both seats, ten
// repeatable seeds per side. The results measure the local bots only.
const Arena = require('../assets/games/arena/rules.js');
const {roster, heroes, countdown} = Arena;
const originalRandom = Math.random;
const rows = [];
let seed;
function round(left, right, level, index) {
  seed = ((index+1)*747796405 + Math.min(left,right)*881 + Math.max(left,right)*7369) >>> 0;
  const match = new Arena.Match(left, right);
  match.tick = match.roundTick = countdown;
  const keys = [0,0];
  const period = level === 1 ? 15 : 8;
  while (match.roundWinner === -2) {
    if ((match.tick-countdown)%period === 0) {
      for (const seat of [0,1]) {
        const {fighters,tick} = match;
        keys[seat] = Arena.bot({tick, fighters:[fighters[1-seat],fighters[seat]]}, level);
      }
    }
    match.input(0,keys[0]);
    match.input(1,keys[1]);
    match.step();
    if (match.roundTick > Arena.endTick || match.fighters.some(f=>!Number.isFinite(f.hp)||f.hp<0||f.hp>f.maxHp)) {
      throw new Error('Invalid round '+[left,right,level,index,match.tick].join('/'));
    }
  }
  rows.push({level,left,right,index,winner:[left,right][match.roundWinner]??-1,
    frames:match.tick-countdown,hp:match.fighters.map(f=>f.hp)});
}
try {
  Math.random = () => {
    seed = (Math.imul(seed,1664525)+1013904223) >>> 0;
    return seed/4294967296;
  };
  for (const level of [1,2]) for (const l of roster) for (const r of roster) {
    if (l!==r) for (let k=0;k<10;k++) round(l,r,level,k);
  }
} finally {
  Math.random = originalRandom;
}
if (process.argv.includes('--json')) console.log(JSON.stringify(rows));
else {
  const rate = (games,id) => (games.filter(g=>g.winner===id).length*100/games.length).toFixed(1)+'%';

  for (const id of roster) {
    const games=rows.filter(g=>g.left===id||g.right===id);
    console.log(heroes[id].name, ...[1,2].map(l=>rate(games.filter(g=>g.level===l),id)), rate(games,id));
  }
}
