const test = require('node:test');
const assert = require('node:assert/strict');
const {Table, wins, waits, meldTiles} = require('../../../assets/games/mahjong/rules.js');

test('ordinary sets, seven pairs, and invalid suit boundaries', () => {
  assert.ok(wins([0,1,2,3,4,5,6,7,8,9,9,9,27,27]));
  assert.ok(wins([0,0,1,1,4,4,5,5,6,6,19,19,33,33]));
  assert.ok(!wins([7,8,9,11,11]));
  assert.ok(!wins([27,28,29,30,30]));
  assert.ok(!wins([1,1,1,1,1]));
  assert.deepEqual(waits([0,1,2,3]),[0,3]);
  assert.deepEqual(waits([0,1,2,3],[{kind:'peng',tile:0}]),[3]);
});

test('win before pong before chow, passing advances to next legal claim', () => {
  const t=new Table();
  t.hands=[[2,3],[0,1,5,8],[2,2,6,8],[0,1,4,4]];
  t.options=[];
  assert.ok(!t.play(2,{kind:'discard',tile:2}));
  assert.ok(!t.play(0,{kind:'discard',tile:33}));
  assert.ok(t.play(0,{kind:'discard',tile:2}));
  assert.equal(t.turn,3);
  assert.ok(!t.play(1,{kind:'chi',tile:0}));
  assert.ok(t.play(3,{kind:'pass',tile:2}));
  assert.equal(t.turn,2);
  assert.ok(t.play(2,{kind:'pass',tile:2}));
  assert.equal(t.turn,1);
  assert.ok(t.play(1,{kind:'chi',tile:0}));
  assert.deepEqual(t.hands[1],[5,8]);
  assert.deepEqual(t.rivers[0],[]);
});

test('concealed kong draws a supplement and keeps the tile hidden', () => {
  const t=new Table();
  t.hands[2]=[3,3,3,5];
  t.wall=[5,3];
  t.draw(2);
  assert.ok(t.play(2,{kind:'hidden',tile:3}));
  assert.equal(t.view().melds[2][0].tile,-1);
  assert.ok(t.play(2,{kind:'hu',tile:5}));
  assert.ok(t.result.tags.includes('bloom'));
  assert.equal(t.result.scores.reduce((a,b)=>a+b),0);
});

test('robbing a supplemental kong leaves the original pong intact', () => {
  const t=new Table();
  t.hands=[[3],[1,2,5,5],[10],[21]];
  t.melds[0]=[{kind:'peng',tile:0}];
  t.wall=[7,0];
  t.draw(0);
  assert.ok(t.play(0,{kind:'add',tile:0}));
  assert.ok(t.play(1,{kind:'hu',tile:0}));
  assert.equal(t.melds[0][0].kind,'peng');
  assert.equal(t.result.tags[0],'rob');
  assert.equal(t.result.from,0);
});

test('all difficulty levels complete rounds with exactly four of each tile', () => {
  for(let i=0;i<90;i++){
    const t=new Table();
    while(t.winner===-1) {
      assert.ok(t.step<500);
      assert.ok(t.play(t.turn,t.bot(i%3)));
    }
    const deck=t.wall.concat(t.hands.flat(),t.rivers.flat(),t.melds.flat().flatMap(meldTiles));
    assert.equal(deck.length,136);
    for(let x=0;x<34;x++) assert.equal(deck.filter(v=>v===x).length,4);
    if(t.result)assert.equal(t.result.scores.reduce((a,b)=>a+b),0);
  }
});
