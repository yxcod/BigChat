const test = require('node:test');
const assert = require('node:assert/strict');
const {Match, bot} = require('../../../assets/games/arena/rules.js');

const LEFT = 1, RIGHT = 2, GUARD = 4, JUMP = 8, HIT = 16, SKILL = 32;
function advance(m, ticks, a = 0, b = 0) {
  for (let i = 0; i < ticks && m.winnerSeat === -2; i++) {
    m.input(0, a);
    m.input(1, b);
    m.step();
  }
}

test('countdown, a brief jump attack between ticks, guard and KO', () => {
  const m = new Match(0, 1);
  const [a, b] = m.fighters;
  advance(m, 90, HIT, SKILL);
  assert.deepEqual([a.hp, b.hp, a.x, b.x], [100, 100, 265, 735]);
  advance(m, 22, RIGHT, LEFT);
  m.input(0, JUMP | HIT);
  m.input(0, 0);
  advance(m, 4);
  assert.ok(a.y > 0);
  assert.equal(a.pose, 5);
  assert.equal(b.hp, 86);
  advance(m, 35);
  advance(m, 200, RIGHT | HIT, GUARD);
  assert.equal(b.hp, 86);
  for (let i = 0; i < 400 && m.winnerSeat === -2; i++) {
    advance(m, 1, (a.x < b.x ? RIGHT : LEFT) | HIT);
  }
  assert.equal(m.winnerSeat, 0);
  const final = JSON.stringify(m);
  m.step();
  assert.equal(JSON.stringify(m), final);
});

test('ice projectile and dash have different ranges, damage and cooldown', () => {
  const m = new Match(0, 1);
  const [a, b] = m.fighters;
  advance(m, 90);
  advance(m, 26, 0, SKILL);
  assert.equal(a.hp, 82);
  assert.equal(b.cool, 65);
  advance(m, 32, RIGHT);
  advance(m, 15, SKILL);
  assert.equal(b.hp, 78);
  advance(m, 2000);
  assert.deepEqual([m.tick, m.winnerSeat], [1890, 0]);
});

test('stale input stops moving, timeout and simultaneous KO can draw', () => {
  const idle = new Match(1, 1);
  advance(idle, 90);
  idle.input(0, RIGHT);
  for (let i = 0; i < 60; i++) idle.step();
  assert.equal(idle.fighters[0].pose, 0);
  advance(idle, 2000);
  assert.equal(idle.winnerSeat, -1);
  const trade = new Match(0, 1);
  advance(trade, 90);
  advance(trade, 1100, RIGHT | HIT, LEFT | HIT);
  assert.deepEqual(trade.fighters.map(p => p.hp), [0, 0]);
  assert.equal(trade.winnerSeat, -1);
});

test('both CPU fighters can play a full round at each difficulty', () => {
  for (const hero of [0, 1]) {
    for (const level of [0, 1, 2]) {
      const m = new Match(1 - hero, hero);
      const reaction = [16, 10, 6][level];
      while (m.winnerSeat === -2 && m.tick < 1890) {
        advance(m, reaction, 0, bot(m, level));
      }
      assert.ok([-1, 1].includes(m.winnerSeat));
      assert.ok(m.fighters.every(p => p.hp >= 0 && p.hp <= 100));
    }
  }
});
