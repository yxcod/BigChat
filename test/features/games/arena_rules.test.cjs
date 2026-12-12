const test = require('node:test');
const assert = require('node:assert/strict');
const {Match, bot, countdown, endTick, intermission, rate} =
  require('../../../assets/games/arena/rules.js');

const LEFT = 1, RIGHT = 2, GUARD = 4, JUMP = 8, HIT = 16, SKILL = 32, UP = 64, LOW = 128;
function advance(m, ticks, a = 0, b = 0) {
  for (let i = 0; i < ticks && m.winnerSeat === -2; i++) {
    m.input(0, a);
    m.input(1, b);
    m.step();
  }
}

test('countdown, a brief jump attack between ticks, and guard', () => {
  const m = new Match(0, 1);
  const [a, b] = m.fighters;
  advance(m, countdown, HIT, SKILL);
  assert.deepEqual([a.hp, b.hp, a.x, b.x], [100, 100, 265, 735]);
  advance(m, 40, RIGHT, LEFT);
  m.input(0, JUMP | HIT);
  m.input(0, 0);
  advance(m, 4);
  assert.ok(a.y > 0);
  assert.equal(a.pose, 5);
  assert.equal(b.hp, 86);
  advance(m, 35);
  advance(m, 200, RIGHT | HIT, GUARD);
  assert.equal(b.hp, 86);
});

test('stick directions modify attacks, including a tap near the end of recovery', () => {
  for (const id of [0, 1]) {
    const m = new Match(id, 1-id);
    const [a, b] = m.fighters;
    advance(m, countdown);
    advance(m, 39, RIGHT, LEFT);
    advance(m, 1, UP);
    assert.equal(a.y, 0);
    m.input(0, UP | HIT);
    m.input(0, 0);
    advance(m, 6);
    assert.equal(a.pose, 9);
    assert.equal(b.hp, 84);
    assert.ok(b.y > 0);
    advance(m, 16);
    advance(m, 1, LOW | HIT);
    advance(m, 10);
    assert.equal(a.pose, 10);
    assert.equal(b.hp, 71);
  }
});

test('a sweep misses an airborne opponent, block stops a rising attack', () => {
  const m = new Match(0, 1);
  advance(m, countdown);
  advance(m, 39, RIGHT, LEFT);
  advance(m, 13, LOW | HIT, JUMP);
  assert.equal(m.fighters[1].hp, 100);
  advance(m, 32);
  advance(m, 14, UP | HIT, GUARD);
  assert.equal(m.fighters[1].hp, 100);
});

test('ice projectile and dash have distinct ranges, time wins one round only', () => {
  const m = new Match(0, 1);
  const [a, b] = m.fighters;
  advance(m, countdown);
  advance(m, 48, 0, SKILL);
  assert.equal(a.hp, 82);
  assert.equal(b.cool, 3*rate-47);
  advance(m, 55, RIGHT);
  advance(m, 23, SKILL);
  assert.equal(b.hp, 78);
  advance(m, endTick-m.tick);
  assert.deepEqual([m.roundWinner, m.winnerSeat], [0, -2]);
});

test('best of three keeps score, resets combat and freezes only after two wins', () => {
  for (const results of [[1, 1], [0, 1, 0], [1, 0, 1]]) {
    const m = new Match(0, 1);
    for (const [index, win] of results.entries()) {
      assert.equal(m.round, index + 1);
      assert.equal(m.roundTick, 0);
      assert.equal(m.winnerSeat, -2);
      assert.deepEqual(m.fighters.map(p => [p.id,p.hp,p.cool,p.held]), [[0,100,0,0],[1,100,0,0]]);
      advance(m, countdown);
      for (let i=0; i<700 && m.roundWinner === -2; i++) {
        const dx=m.fighters[1-win].x-m.fighters[win].x;
        const input=Math.abs(dx)>100?(dx>0?RIGHT:LEFT):HIT;
        advance(m, 1, win?0:input, win?input:0);
      }
      assert.equal(m.roundWinner, win);
      if (index < results.length-1) {
        const tick=m.tick;
        advance(m, intermission, HIT, SKILL);
        assert.equal(m.tick, tick+intermission);
      }
    }
    const winner=results.at(-1);
    assert.equal(m.winnerSeat, winner);
    assert.equal(m.score[winner], 2);
    const final=JSON.stringify(m);
    m.input(0, SKILL);
    m.step();
    assert.equal(JSON.stringify(m), final);
  }
});

test('stale input stops, simultaneous KO replays and unattended matches end', () => {
  const m = new Match(0, 1);
  advance(m, countdown);
  for (let i=0; i<1100 && m.roundWinner === -2; i++) {
    const close=m.fighters[1].x-m.fighters[0].x<=100;
    advance(m, 1, close?HIT:RIGHT, close?HIT:LEFT);
  }
  assert.deepEqual(m.fighters.map(p => p.hp), [0, 0]);
  assert.equal(m.roundWinner, -1);
  advance(m, intermission+countdown);
  assert.equal(m.round, 1);
  assert.deepEqual(m.score, [0, 0]);
  m.input(0, RIGHT);
  for (let i = 0; i < 60; i++) m.step();
  assert.equal(m.fighters[0].pose, 0);
  advance(m, 2*(endTick+intermission));
  assert.equal(m.winnerSeat, -1);
});

test('both CPU fighters can play a full match at each difficulty', () => {
  for (const hero of [0, 1]) {
    for (const level of [0, 1, 2]) {
      const m = new Match(1-hero, hero);
      const reaction = [25, 15, 8][level];
      while (m.winnerSeat === -2 && m.tick < 3*(endTick+intermission)) {
        advance(m, reaction, 0, bot(m, level));
      }
      assert.ok([-1, 1].includes(m.winnerSeat));
      assert.ok(m.fighters.every(p => p.hp >= 0 && p.hp <= 100));
    }
  }
});
