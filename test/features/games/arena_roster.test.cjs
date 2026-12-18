const test=require('node:test');
const assert=require('node:assert/strict');
const Arena=require('../../../assets/games/arena/rules.js');

test('Both solo rosters skip the retired slot without shifting existing IDs',()=>{
  assert.deepEqual(Arena.roster,[0,1,2,3,4,5,7,8,9,10]);
  assert.deepEqual(Arena.roster.map(i=>Arena.heroes[i].name),
    ['赤炎','凌霜','玄岳','燕岚','紫电','无忧','梦璃','沈行舟','铃','千机']);
  for(const me of Arena.roster){
    const choices=Arena.roster.filter(id=>id!==me);
    // Even a cached retired choice must be replaced by a valid random rival.
    for(const choice of [-1,6]){
      const rolled=choices.map((_,n)=>Arena.rivalFor(me,choice,()=>(n+.5)/choices.length));
      assert.deepEqual(rolled,choices);
    }
    for(const id of Arena.roster)assert.equal(Arena.rivalFor(me,id),id);
  }
});
