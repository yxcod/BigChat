const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const Arena = require('../../../assets/games/arena/rules.js');

// Execute the actual renderer with a recording context. Syntax checks alone
// cannot catch a missing variable in a spell that only runs on specific frames.
test('each cast, guard impact and fatigue frame draws both actors with finite coordinates', async () => {
  let draws = 0, depth = 0, lastDraw;
  const check = (...coords) => assert.ok(coords.every(Number.isFinite));
  const gradient = (...coords) => {
    check(...coords);
    return {addColorStop(offset) { assert.ok(offset >= 0 && offset <= 1); }};
  };
  const context = {
    save() { depth++; },
    restore() { assert.ok(depth > 0); depth--; },
    drawImage(image, ...coords) { check(...coords); draws++; lastDraw = coords; },
    createLinearGradient: gradient,
    createRadialGradient: gradient,
    fillText() {}, strokeText() {},
  };
  for (const op of [
    'arc', 'ellipse', 'translate', 'rotate', 'transform', 'setTransform', 'scale',
    'beginPath', 'closePath', 'fill', 'moveTo', 'lineTo', 'stroke', 'clip',
    'fillRect', 'clearRect', 'quadraticCurveTo', 'bezierCurveTo',
  ]) context[op] = check;
  const canvas = {getContext: () => context};
  const scripts = ['effects.js', 'paint.js'].map(name =>
    fs.readFileSync(require.resolve('../../../assets/games/arena/' + name), 'utf8'));
  const art = vm.runInNewContext(scripts.join('\n') + '\nArenaArt', {
    Arena, tone() {}, window: {addEventListener() {}}, document: {getElementById: () => canvas},
    innerWidth: 780, innerHeight: 366, devicePixelRatio: 2,
    Image: class {
      complete = true;
      naturalWidth = 1280;
      naturalHeight = 1280;
      async decode() {}
    },
  });
  await art.loaded;
  for (const id of Arena.heroes.keys()) {
    const m = new Arena.Match(id, (id + 1) % Arena.heroes.length);
    const [a, b] = m.fighters;
    art.reset();
    // The local sprite is drawn last. Check its upper-body centre across
    // several strides using the measured alpha centres of the running cels.
    const centres = [[66,72],[51,56],[69,73],[65,71],[73,74],[66,71],[71,74]][id];
    const positions = [];
    const seen = new Set();
    for (let stride=0;stride<40;stride++) {
      Object.assign(a, {pose:1, age:15, stride});
      art.draw(m, 0, 16 * stride, 16);
      const [sx,sy,w,,x,,width] = lastDraw;
      const cel = sx/w;
      assert.equal(sy, 0);
      assert.ok(cel===2 || cel===3);
      seen.add(cel);
      positions.push(centres[cel-2]+128*x/width);
    }
    assert.equal(seen.size, 2);
    assert.ok(Math.max(...positions)-Math.min(...positions)<1);
    for (const pose of [...Arena.casts, 14, 15, 16]) {
      Object.assign(a, {pose, lock: 35, orb: pose === 6 ? 420 : -1});
      Object.assign(b, {hit: m.tick, pose: 2, blocked: true, damage: 2});
      for (const age of [0, 4, 10, 20]) {
        a.age = age;
        a.fatigue = pose === 16 ? 30 - age : 0;
        b.hit = m.tick - age;
        draws = 0;
        art.draw(m, 0, 16 * m.tick++, 16);
        assert.equal(draws, 2);
        assert.equal(depth, 0);
      }
    }
  }
});
