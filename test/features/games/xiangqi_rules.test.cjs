const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');

const source = fs.readFileSync(require.resolve('../../../assets/games/xiangqi/rules.js'), 'utf8');
const rules = vm.runInNewContext(source + '\nXQ');

function perft(board, side, depth) {
  if (!depth) return 1;
  return rules.moves(board, side).reduce((total, move) => {
    const next = board.slice();
    rules.play(next, move);
    return total + perft(next, -side, depth - 1);
  }, 0);
}

test('initial legal move tree and cannon notation', () => {
  const board = rules.initial();
  assert.equal(perft(board, 1, 2), 1920);
  assert.equal(rules.moves(board, 1).length, 44);
  assert.equal(rules.notation(board, {from: 64, to: 67}), '炮八平五');
  assert.equal(rules.legal(board, 1, 64, 1), true); // Opposing cannon is the screen.
  assert.equal(rules.legal(board, 1, 64, 19), false);
});

test('blocked horse, elephant eye, and an uncovered general', () => {
  const board = rules.initial();
  board[73] = 7;
  board[75] = 7;
  assert.equal(rules.legal(board, 1, 82, 65), false);
  assert.equal(rules.legal(board, 1, 83, 67), false);
  board.fill(0);
  board[4] = -1; board[85] = 1; board[49] = 5;
  assert.equal(rules.legal(board, 1, 49, 50), false);
});

test('repetition, checkmate, and stalemate have distinct outcomes', () => {
  const board = rules.initial(), history = [];
  for (let i = 0; i < 8; i++) {
    const from = [82, 1, 65, 20][i % 4], to = [65, 20, 82, 1][i % 4];
    rules.play(board, {from, to});
    history.push({from, to, capture: false, check: false});
  }
  assert.equal(rules.ending(board, history, 1).ending, 'repetition');
  board.fill(0);
  board[4] = -1; board[85] = 1; board[67] = 7;
  board[21] = board[23] = board[9] = 5;
  assert.equal(rules.ending(board, [], -1).ending, 'stalemate');
  board[13] = 5;
  assert.equal(rules.ending(board, [], -1).ending, 'mate');
});
