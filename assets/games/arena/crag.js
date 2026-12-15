'use strict';
// Stateful only within one render. No match PRNG, event queue, timers or new textures.
function arenaHammers(c, fx) {
  const {
    PULLED,
    VOLLEY,
    ORBIT,
    Rage
  } = Arena.crag;
  const pi = Math.PI,
    tau = 2 * pi,
    {
      sin,
      cos,
      min,
      max,
      atan2,
      hypot
    } = Math;
  let seed, t, lean;
  const R = () => ((seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0) / 4294967296),
    cl = x => min(1, max(0, x)),
    ease = x => cl(x) ** 2 * (3 - 2 * cl(x)),
    mix = (a, b, k) => a + (b - a) * k;
  const color = (g, stops) => {
    stops.forEach((v, i) => g.addColorStop(i / (stops.length - 1), v));
    return g
  };

  function lin(x, y, X, Y, ...s) {
    return color(c.createLinearGradient(x, y, X, Y), s)
  }

  function poly(points, fill, stroke, w = 1) {
    c.beginPath();
    for (let i = 0; i < points.length; i += 2) c.lineTo(points[i], points[i + 1]);
    if (fill) {
      c.closePath();
      c.fillStyle = fill;
      c.fill()
    }
    if (stroke) {
      c.lineWidth = w;
      c.strokeStyle = stroke;
      c.stroke()
    }
  }

  function oval(x, y, w, h, f, s, b = 1, rot = 0) {
    c.beginPath();
    c.ellipse(x, y, w, h, rot, 0, tau);
    if (f) {
      c.fillStyle = f;
      c.fill()
    }
    if (s) {
      c.strokeStyle = s;
      c.lineWidth = b;
      c.stroke()
    }
  }

  function transform(x, y, a, scale, f) {
    c.save();
    c.translate(x, y);
    c.rotate(a);
    c.scale(scale, scale);
    f();
    c.restore()
  }

  function alpha(v, f) {
    if (v <= 0) return;
    c.save();
    c.globalAlpha *= cl(v);
    f();
    c.restore()
  }

  function plus(f) {
    c.save();
    c.globalCompositeOperation = 'lighter';
    f();
    c.restore()
  }

  function light(x, y, w, h, col, k = 1) {
    alpha(k, () => {
      c.save();
      c.translate(x, y);
      c.scale(w, h);
      const g = c.createRadialGradient(0, 0, 0, 0, 0, 1);
      g.addColorStop(0, col);
      g.addColorStop(.36, col + '72');
      g.addColorStop(1, col + '00');
      c.fillStyle = g;
      c.fillRect(-1, -1, 2, 2);
      c.restore()
    })
  }

  function flash(x, y, r, k = 1, col = '#ffb439') {
    alpha(k, () => plus(() => {
      light(x, y, r, r, col);
      light(x, y, r * 1.8, r * .11, '#ffc45a');
      for (let i = 0; i < 16; i++) {
        let a = R() * tau,
          l = r * (.28 + R() * .94);
        transform(x, y, a, 1, () => poly([0, -4, l, 0, 0, 3], i % 2 ? '#ffd87399' : '#ffb13877'))
      }
      light(x, y, r * .48, r * .48, '#fff2a6')
    }))
  }

  function dust(x, y, rx, ry, n, clr = '#ffb02e', dir = -pi / 2, spread = pi) {
    n = Math.ceil(n * (lean ? 0.15 : 0.53));
    plus(() => {
      for (let i = 0; i < n; i++) {
        let a = dir + (R() - .5) * spread,
          d = (R() + t * .64) % 1,
          m = R() * 1.6 + .35,
          X = x + rx * cos(a) * d,
          Z = y + ry * sin(a) * d;
        alpha((1 - d) * 1.3, () => oval(X, Z, m * (1 + R() * 5), m * .65, i % 3 === 0 ? '#ffeb98' : clr,
          null, 1, a))
      }
    })
  }

  function rock(x, y, r, a, gold = '#ffb243') {
    transform(x, y, a, r, () => {
      poly([-1, 0, -.55, -.83, .35, -1, .87, -.3, .65, .6, -.33, .89], '#261e33', gold, .04);
      poly([-.55, -.83, .35, -1, .1, -.15, -1, 0], '#916049');
      poly([.35, -1, .87, -.3, .65, .6, .1, -.15], '#4d3943');
      poly([-.98, 0, -.55, -.83, .35, -1, -.45, -.7], gold)
    })
  }

  function scatter(x, y, w, h, n) {
    for (let i = 0; i < n; i++) {
      let v = (R() + t * .35) % 1,
        X = x + (2 * R() - 1) * w * (.24 + v),
        Z = y - (.2 + R() * .8) * h * 4 * v * (1 - v);
      rock(X, Z, (2 + R() ** 3 * 14) * (1 - v * .55), v * 6 + i)
    }
  }

  function trail(x, y, x2, y2, X, Y, w, palette = ['#ff7421', '#ffba2a', '#fff7bd'], n = 16) {
    if (lean) n = 6;
    plus(() => {
      for (let i = 0; i < n; i++) {
        let u = (R() - .5) * w,
          k = R() * .52;
        const pt = v => [(1 - v) ** 2 * x + 2 * v * (1 - v) * x2 + v * v * X, (1 - v) ** 2 * y + 2 * v * (
          1 - v) * (y2 + u) + v * v * (Y + u * .23)];
        c.beginPath();
        for (let j = 0; j <= 22; j++) c.lineTo(...pt(mix(k, 1, j / 22)));
        c.strokeStyle = palette[i % 3];
        c.lineWidth = i < 4 ? w * .36 : R() * 2.4 + .3;
        alpha(i < 4 ? .05 : .2 + R() * .54, () => c.stroke())
      }
    })
  }

  function chain(x, y, X, Z, bend = 12) {
    let d = hypot(X - x, Z - y),
      n = max(3, Math.floor(d / 11));
    for (let i = 0; i < n; i++) {
      let q = (i + .5) / n,
        b = atan2(Z - y + bend * pi * cos(q * pi), X - x);
      transform(mix(x, X, q), mix(y, Z, q) + sin(pi * q) * bend, b, 1, () => {
        let h = i % 2 ? 2 : 4.8;
        oval(0, 0, 7.4, h, '#281c22', '#0b0d16', 4);
        oval(0, -.5, 7.4, h, null, '#86644a', 2.9);
        poly([-5, -h, 2, -h - .5, 5, -h + 1], null, '#ffce73', 1.4)
      })
    }
  }

  function orb(x, y, r, a, gem = '#ffbc29') {
    plus(() => light(x, y, r * 1.85, r * 1.85, gem, .52));
    transform(x, y, a, r, () => {
      const g = color(c.createRadialGradient(-.34, -.54, .03, 0, 0, 1), ['#8a6a55', '#443448',
      '#101021']);
      oval(0, 0, 1, 1, g, '#170e13', .09);
      for (let i = 0; i < 9; i++) transform(0, 0, i * tau / 9, 1, () => {
        poly([-.03, -.99, .02, -.79, -.065, -.6], null, gem, .022);
        poly([.05, -.97, .27, -.925, .2, -.76], '#ffffff18')
      });
      oval(0, 0, .99, .99, null, '#db8428', .045);
      poly([-.82, -.19, -.39, -.65, -.18, -.45, .14, -.79, .72, -.21, .2, -.51, -.19, -.22, -.4, -.42],
        '#f7ad3e', '#ffdc77', .018);
      poly([-1, -.16, 1, -.16, 1, .13, 0, .22, -.99, .12], lin(0, -.17, 0, .2, '#ffdf78', '#db8232',
        '#723113'), '#482018', .035);
      poly([-.34, .01, 0, -.35, .35, 0, 0, .4], '#f7a322', '#3a1810', .05);
      poly([-.23, .01, 0, -.25, .23, .01, 0, .29], gem, '#ffe795', .032);
      poly([0, -.22, .06, 0, 0, .23, -.09, 0], '#ffffda');
      plus(() => light(0, 0, .56, .56, gem, .56));
    })
  }
  // Fist anchors in the source sprite sheet. Cel 16 composes the raised
  // shoulder and its opposite arm from cel 15, clipped at the torso.
  const hands = {
    3: [79, 142, 263, 111],
    7: [60, 129, 185, 84],
    12: [226, 87, 281, 87],
    13: [90, 138, 222, 122],
    14: [146, 284, 224, 283],
    1: [88, 201, 244, 201],
    4: [139, 72, 185, 94],
    8: [105, 67, 249, 127],
    10: [148, 118, 236, 136],
    16: [114, 16, 229, 16],
    0: [87, 199, 221, 194],
    2: [78, 150, 251, 130],
    5: [122, 295, 187, 295],
    6: [85, 117, 220, 120],
    9: [84, 128, 287, 81],
    11: [143, 172, 199, 172],
    15: [238, 161, 114, 16]
  };

  function sprite(sheet, i, x, y, s, origin = .5) {
    let d = (sheet.naturalWidth || sheet.width) / 4;
    c.save();
    c.translate(x, y);

    c.drawImage(sheet, (i % 4) * d, (i >> 2) * d, d, d, -s * origin, -s, s, s);
    c.restore()
  }

  function drawHero(i, x, y, s, orbs, bend, hero, origin, foot) {
    const bodyX = x;
    if (i === 2 || i === 3) {
      x += (.5 - origin) * s;
      y += (1 - foot) * s
    } else if (i === 6) y += .28 * s;
    else if (i !== 16) y += .025 * s;
    let h = hands[i] || hands[0];
    const p = k => [x + (h[k] / 313.5 - .5) * s, y + (h[k + 1] / 313.5 - 1) * s];
    let a = p(0),
      b = p(2);
    if (i !== 11 && i !== 6) chain(...a, ...orbs[0].slice(0, 2), bend);
    c.save();
    if (i === 16) {
      c.save();
      c.translate(x, y - s);
      c.scale(s / 313.5, s / 313.5);
      c.save();
      c.beginPath();
      c.moveTo(-157, 0);
      c.lineTo(46, 0);
      c.lineTo(46, 153);
      c.lineTo(37, 164);
      c.lineTo(46, 187);
      c.lineTo(74, 201);
      c.lineTo(157, 207);
      c.lineTo(157, 314);
      c.lineTo(-157, 314);
      c.closePath();
      c.clip();
      sprite(hero, 15, 0, 313.5, 313.5);
      c.restore();
      c.save();
      c.translate(30, 0);
      c.scale(-1, 1);
      c.beginPath();
      c.moveTo(-87, 0);
      c.lineTo(-10, 0);
      c.lineTo(-10, 41);
      c.lineTo(-37, 63);
      c.lineTo(-24, 107);
      c.lineTo(-21, 152);
      c.lineTo(-91, 154);
      c.closePath();
      c.clip();
      sprite(hero, 15, 0, 313.5, 313.5);
      c.restore();
      c.restore()
    } else if(i===2||i===3) sprite(hero,i,bodyX,y,s,origin);
    else sprite(hero,i,x,y,s);
    c.restore();
    if (i === 11 || i === 6) chain(...a, ...orbs[0].slice(0, 2), bend);
    chain(...b, ...orbs[1].slice(0, 2), bend);
    for (let v of [a, b]) {
      poly([v[0] - 4, v[1] + 3, v[0] - 9, v[1] + 17, v[0] - 1, v[1] + 12], '#b73023');
      oval(...v, 4.5, 4.5, '#ac5416', '#ffe579', 1.4)
    }
    orbs.forEach(([u, v, r], k) => orb(u, v, r, (k ? 1 : -1) * (.25 + .5 * sin(t * 4))))
  }

  function cracks(x, y, w, h) {
    plus(() => {
      light(x, y, w, h, '#f47918', .72);
      for (let i = 0; i < 18; i++) {
        let a = i * tau / 18,
          u = x,
          v = y;
        for (let j = 1; j <= 6; j++) {
          let X = x + cos(a) * w * j / 6 + R() * 16 - 8,
            Z = y + sin(a) * h * j / 6 + R() * 11 - 6;
          poly([u, v, X, Z], null, j < 4 ? '#ffdc57' : '#fc752477', 4 - j * .57);
          u = X;
          v = Z
        }
      }
    })
  }

  function halo(x, y, r, rot, teal = false) {
    const col = teal ? '#60ffeb' : '#ffd767';
    transform(x, y, rot, 1, () => {
      for (let j = 0; j < 4; j++) oval(0, 0, r * (1 - j * .04), r * (1 - j * .04), null, col + (j === 2 ?
        'ff' : '85'), j === 1 ? 2.7 : 1.1);
      for (let i = 0; i < 32; i++) transform(0, 0, i * tau / 32, 1, () => {
        if (i % 2 === 0) poly([-12, -r + 12, 0, -r - 12, 12, -r + 12, 0, -r + 2], col + '55', col,
          1.3);
        poly([0, -r + 18, 0, -r + 27], null, col, 2);
        if (!teal) poly([-9, -r + 22, 0, -r + 66, 9, -r + 22, 0, -r + 5], col + '17', col + 'ae', 1.3)
      });
    })
  }

  function inferno(x, y, k) {
    alpha(k, () => {
      plus(() => {
        light(x, y - 97, 195, 203, '#fc2307', .64);
        light(x, y, 188, 33, '#ff9d27', .9)
      });
      for (let i = 0; i < (lean ? 11 : 30); i++) {
        let r = R() * 2 - 1,
          v = (t * 2.1 + R()) % 1,
          L = 66 + R() * 174,
          u = x + r * 119,
          b = y - 8 - L * .42 * v,
          w = 6 + R() * 16,
          h = (.37 + v * .64) * L * .84;
        alpha(sin(pi * v) * .84, () => {
          c.fillStyle = lin(u, b, u, b - h, '#ffec65', '#ff7520', '#fb201704');
          c.beginPath();
          c.moveTo(u - w, b);
          c.quadraticCurveTo(u + w, b - h * .43, u + r * 24, b - h);
          c.quadraticCurveTo(u + w * 1.6, b - h * .41, u + w, b);
          c.closePath();
          c.fill()
        })
      }
      dust(x, y, 218, 276, 115, '#ff6c25', -pi / 2, 1.25);
      for (let i = 0; i < 12; i++) {
        let v = (t * .7 + R()) % 1;
        alpha(sin(pi * v), () => rock(x + (i % 2 ? -1 : 1) * (91 + R() * 53), y - v * 173, 3 + 10 * R(),
          t * 5 + i, '#ff8c31'))
      }
      plus(() => {
        for (let i = 0; i < 3; i++) oval(x, y - 2, 117 + i * 16, 15 + i * 5, null, i === 0 ?
          '#ffed77' : '#fe6813', 2)
      })
    })
  }

  function bell(x, y) {
    transform(x, y, 0, 1, () => {
      plus(() => {
        light(0, -123, 170, 173, '#ffc839', .33);
        light(0, -276, 63, 38, '#ffdf69', .9)
      });
      oval(0, -269, 17, 21, null, '#ffd154', 6);
      oval(0, -269, 17, 21, null, '#fff9bf', 2);
      c.beginPath();
      c.moveTo(-146, -10);
      c.quadraticCurveTo(-115, -35, -112, -134);
      c.bezierCurveTo(-108, -216, -81, -249, -22, -259);
      c.lineTo(-17, -271);
      c.lineTo(17, -271);
      c.lineTo(22, -259);
      c.bezierCurveTo(81, -249, 108, -216, 112, -134);
      c.quadraticCurveTo(115, -35, 146, -10);
      c.quadraticCurveTo(0, 29, -146, -10);
      c.closePath();
      c.fillStyle = lin(-146, 0, 146, 0, '#ffb118ae', '#fff68e55', '#ffd4480a', '#ffdd2908', '#fff49943',
        '#ff9a00cc');
      c.fill();
      c.shadowColor = '#ffa000';
      c.shadowBlur = lean ? 0 : 9;
      c.lineWidth = 7;
      c.strokeStyle = '#ffbc17';
      c.stroke();
      c.lineWidth = 2;
      c.strokeStyle = '#ffffce';
      c.stroke();
      c.shadowBlur = 0;
      for (let [w, v, h] of [
          [42, -253, 5],
          [74, -232, 7],
          [88, -213, 9],
          [119, -60, 13],
          [126, -45, 14],
          [141, -15, 19],
          [149, -6, 21]
        ]) {
        c.beginPath();
        c.ellipse(0, v, w, h, 0, 0, pi);
        c.strokeStyle = '#ffc439';
        c.lineWidth = 5;
        c.stroke();
        c.strokeStyle = '#ffffae';
        c.lineWidth = 1.7;
        c.stroke()
      }
      for (let i = -4; i <= 4; i++) {
        let p = i * 24;
        poly([p, -31, p + 10, -17, p, -7, p - 10, -17], '#ffc631ab', '#ffed79', 1.6)
      }
      for (let d of [-1, 1])
        for (let j = 0; j < 3; j++) {
          let X = d * (78 + j * 8),
            Y = -186 + j * 38;
          poly([X, Y - 15, X + 10, Y, X, Y + 15, X - 10, Y], '#ffbb3152', '#fff291', 2)
        }
      plus(() => {
        light(0, -4, 178, 20, '#ffbd0f', .9);
        dust(0, 0, 202, 278, 77, '#ffe165', -pi / 2, 1.4)
      })
    })
  }

  function whirl(x, y, front) {
    transform(x, y, 0, 1, () => {
      for (let j = 0; j < (lean ? 5 : 15); j++) {
        let r = 135 + R() * 30;
        let a = (front ? 0 : pi) + R() * .6;
        let g = lin(-r, 0, r, 0, '#ff9a1f60', '#ffef9aa0', '#ff711630', '#fff7babc');
        c.strokeStyle = g;
        c.lineWidth = j % 5 ? 1.6 : 5;
        c.beginPath();
        c.ellipse(0, 0, r, 34 + R() * 38, -.28 + .04 * j, a, a + 2.49);
        c.stroke()
      }
      if (!front)
        for (let i = 0; i < 15; i++) {
          let u = i / 15 * tau + t * 6;
          rock(147 * cos(u), 103 * sin(u), 6 + 5 * R(), u)
        }
      plus(() => {
        light(-145, 0, 33, 102, '#ff9c1f', .84);
        light(145, 0, 33, 102, '#ff9c1f', .84);
        dust(0, 0, 199, 117, 96, '#ff8727', pi, tau)
      })
    })
  }
  // All distances in this renderer are in 194-unit cel space. Keep the hook and
  // volley landing marks in world space regardless of the device aspect ratio.
  function quake(x, y, n, weight = 1) {
    if (n < 0 || n > 19) return;
    const u = n / 19;
    alpha(1 - u * u, () => {
      cracks(x, y, 218 * weight, 40);
      scatter(x, y, 162, 162, lean ? 10 : 27);
      dust(x, y, 216, 188, 54, '#ffa916', -pi / 2, pi);
      flash(x, y - 18, 90 * weight, 1 - u)
    });
    fx.mineral(8, x, y - 4, weight * (293 + 148 * u), 77 + 42 * u, 1 - u);
    fx.mineral(7, x, y - 45, weight * (119 + 189 * u), 119 + 66 * u, 1 - u);
  }

  function face(p, base) {
    const n = p.age;
    switch (p.pose) {
      case 4:
        if (!p.chain || !p.route) return base;
        if (p.chain === 4) return n < 6 ? (p.route === 3 ? 16 : 8) : n > 18 ? 10 : [0, 9, 15, 5][p.route];
        if (n > 14) return 10;
        if (n < 4) return p.route === 2 ? 5 : 8;
        return [
          [0, 5, 9, 3],
          [0, 5, 10, 15],
          [0, 9, 10, 6]
        ][p.route - 1][p.chain];
      case 6:
      case 12:
        return n < 4 ? 8 : n < 31 ? 9 : 10;
      case 11:
        return n < 5 ? 8 : n < 12 ? 16 : n < 25 ? 5 : 10;
      case 13:
        return n < 4 ? 11 : 15;
      case 9:
        return n < 4 ? 5 : n < 16 ? 15 : 10;
      case 10:
        return n < 16 ? 5 : 10;
      case 5:
      case VOLLEY:
        return 6;
      case ORBIT:
        return 11;
      default:
        return base;
    }
  }

  // The rising finisher traces a coiling stone dragon above the upper hammer.
  function dragon(x, y, n, rise, fade) {
    const top = 278 * rise;
    if (top < 32) return;
    alpha(fade, () => {
      for (let j = lean ? 10 : 23; j >= 0; j--) {
        const v = j / (lean ? 10 : 23), a = v * 9 + n * .24;
        const u = x + sin(a) * (34 + 19 * v), z = y - top * (1 - v);
        transform(u, z, -.25 * cos(a), 1 - .66 * v, () => {
          poly([-22, 9, -18, -12, 0, -23, 20, -10, 23, 13, 0, 23],
            lin(-22, 0, 22, 0, '#883d15', '#ffa225', '#fff1ad'), '#ffe796', 2);
          poly([-16, -3, 0, 7, 15, -4, 0, 15], '#9e451b');
        });
      }
      transform(x + sin(n * .24) * 34, y - top, -.9, 1.04, () => {
        plus(() => light(0, 0, 93, 84, '#ffb002', .8));
        poly([-8, -14, -62, -58, -47, -27, -82, -35, -39, -3, -64, 4, -19, 21],
          '#ff9a16', '#fff29d', 2);
        poly([-21, -10, -40, -56, -13, -33, 0, -59, 3, -24, 25, -15, 33, -2,
          56, -3, 58, 14, 21, 11, 40, 29, 16, 28, -21, 19, -39, -4],
          lin(-28, -24, 25, 28, '#ffca41', '#8c3716', '#e77f19'), '#ffe98e', 2);
        poly([-16, -19, 21, -6, 17, 4, 1, 0], '#fffecd');
        poly([29, 13, 40, 13, 34, 21], '#ffffbc');
        plus(() => light(9, -6, 28, 12, '#ffdc56'));
      });
    });
  }

  // The front edge meets the target's hurtbox at the simulation limit.
  // Scale out the viewport here, before applying the hero's cosmetic lean.
  function extension(range, gap, unit) {
    const limit = (range - Arena.crag.bodyRadius - Arena.crag.hammerRadius) / unit;
    return min(limit, max(86, gap));
  }

  function combo(p, balls, gap, unit, base) {
    const n = p.age,
      r = p.route,
      h = p.chain,
      start = Arena.crag.firstFrame(h),
      last = start + Arena.crag.activeFrames - 1;
    const radius = Arena.crag.hammerRadius / unit,
      reach = extension(p.cragReach, gap, unit);
    if (h !== 4) {
      // Three separate beats: low/high/spin, low/rise/lift, cross/rise/leap.
      const arm = h === 2 ? 0 : 1;
      const u = ease(n / start) * (1 - ease((n - last) / 9)),
        z = sin(pi * cl(n / 15));
      const level = [
        [30, 79, 69],
        [57, 116, 158],
        [87, 96, 60]
      ][r - 1][h - 1];
      const X = mix(balls[arm][0], reach, u),
        Y = mix(-62, -level, u) + (r === 2 ? 20 : -32) * z;
      balls[arm] = [X, Y, radius];
      // Keep the idle hand behind the striking one, including legacy rage.
      if (arm === 0) balls[1][0] = min(balls[1][0], reach + radius - balls[1][2]);
      if (r === 1 && h === 3) balls[0] = [-124, -91 + cos(n * .5) * 43, 30];
      if (n < 14) alpha(z, () => trail(20, r === 2 ? -8 : -121, X + 23, r === 2 ? -23 : -148, X, Y, 30,
        undefined, 10));
      if (r === 3 && h === 3) {
        // Only lift off once the horizontal strike is finished.
        const leap = sin(pi * cl((n - last) / 14));
        balls[0] = [-84 - 21 * z, -76 - 125 * leap, 29];
        balls[1][1] -= 115 * leap;
        return -74 * leap;
      }
      return 0;
    }
    const u = ease((n - 2) / (start - 2)),
      v = ease((n - last) / 10),
      out = 1 - v;
    if (r === 1) {
      const a = (n < start ? n - start : max(0, n - last)) * .34,
        span = mix(80, reach, u * out);
      for (let j = 0; j < 2; j++) balls[j] = [cos(a + j * pi) * span,
        -88 + sin((n - start) * .34 + j * pi) * 55, radius];
      if (balls[0][0] > 0) balls.reverse();
      fx.mineral(2, 31, -88, 410, 117, out, -.1);
      alpha(out, () => {
        whirl(0, -82, false);
        dust(110, -82, 222, 100, 48, '#ffbc40', 0, 1.5)
      })
    } else if (r === 2) {
      for (let j = 0; j < 2; j++) {
        const x = mix(34, reach - 2 * radius * j, u * out),
          y = mix(-26, -125 - 60 * ease((n - start) / 6) - 36 * j, u * out);
        balls[j] = [x, y, radius];
        alpha(out, () => trail(-27, -9, 171, -4, x, y, 57))
      }
      if (n > 3) {
        const rise = ease((n - 3) / 10);
        fx.mineral(3, reach - 21, base - 142 * rise, 151, 300 * rise, out);
        for (let j = 0; j < 4; j++) fx.mineral(2, reach - 15, base - (55 + j * 65) * rise, 187 - j * 19, 64,
          out * (1 - .11 * j), -.27);
        dragon(reach, base, n, rise, out);
        alpha(out, () => dust(reach, base, 122, 275, 85, '#ffd773', -pi / 2, .93))
      }
    } else {
      for (let j = 0; j < 2; j++) {
        const x = mix(j ? 70 : -75, reach - 2 * radius * (1 - j), u * out),
          y = mix(mix(-232, -radius, u), balls[j][1], v);
        balls[j] = [x, y, radius];
        if (n > 3) alpha(out, () => trail(j ? 81 : -80, -216, x + 30, -227, x, y, 77))
      }
      quake(reach - radius, base, n - start, 1.2)
    }
    return 0;
  }

  function draw(p, o, tick, size, jump, sheet, pose, origin, foot, lift, result) {
    const n = p.age,
      a = result ? -1 : p.pose;
    const wild = !result && p.buff === Rage;
    const k = wild ? 1.24 : 1,
      unit = size / 194,
      base = result ? 0 : p.y * jump / unit;
    const gap = (o.x - p.x) * p.dir / unit;
    t = tick / 60;
    seed = 727;
    lean = fx.reduced();
    c.save();
    c.scale(unit, unit);
    c.lineJoin = 'round';
    c.lineCap = 'round';
    const frame = result ? pose : face(p, pose);
    let rise = lift / unit;

    const sway = sin(t * (a === 1 ? 15 : 4)) * 6;
    let balls = [
      [-83 * k, -44 - sway, 29 * k],
      [82 * k, -70 + sway, 29 * k]
    ];
    if (wild) {
      inferno(0, 0, cl(p.buffLeft / 17));
      fx.mineral(5, 0, 0, 304 + 14 * sin(t * 8), 57, .73);
      if (p.buffLeft > 266) {
        let fade = cl((p.buffLeft - 266) / 16);
        alpha(fade * .66, () => halo(0, -128, 131, t * .7));
        fx.mineral(6, 0, -102, 188, 313, fade * .82)
      }
    }
    if (a === 13 || result === 1) balls = [
      [105 * k, -68, 32 * k],
      [-82 * k, -203 * k, 31 * k]
    ];
    if (a === 2) balls = [
      [-89 * k, -48, 29 * k],
      [86 * k, -48, 29 * k]
    ];
    if (a === 4 && p.chain && p.route) {
      rise += combo(p, balls, gap, unit, base);
      for (const b of balls) b[1] += rise;
    }
    const variant = Arena.crag.variants[a];
    if (variant) {
      const {start, end} = variant,
        u = ease(n / start) * (1 - ease((n - end) / 5)),
        reach = extension(Arena.crag.variantReach(p, variant), gap, unit);
      const X = mix(79, reach, u),
        Y = mix(-82, a === 9 ? -98 - 72 * ease((n - start) / 8) :
          a === 10 ? -26 : base - o.y * jump / unit - 43, u);
      balls[1] = [X, Y, Arena.crag.hammerRadius / unit];
      if (u > 0) alpha(u, () => trail(-32, -46, X + 55, a === 9 ? -26 : -99, X, Y, 57))
    }
    if (a === 6 || a === 12) {
      const q = ease((n - 3) / 14),
        r = ease((n - 17) / 16);
      const far = max(85, min(gap, 480 / unit));
      const X = mix(82, far, q * (o.pose === PULLED ? 1 : 1 - r)),
        V = -92 - sin(pi * q) * 57 - sin(pi * r) * 46;
      balls[1] = [X, V, 34 * k];
      if (n > 3 && n < 34) {
        trail(68, -105, (X + 75) * .5, -37, X, V, 46);
        dust(X, V, 150, 55, 45, '#ffac39', pi, 1.2);
        fx.mineral(0, X, V, 104, 104, .66, t * 9)
      }
    }
    if (a === 11) {
      const h = ease(n / 7),
        r = ease((n - 8) / 7),
        v = ease((n - 22) / 11);
      const aim = max(109, min(164 / unit, gap));
      for (let j = 0; j < 2; j++) {
        const X = mix(j ? 72 : -79, aim + (j ? 37 : -37), r),
          V = -mix(71, 246, h) + 214 * r - 47 * sin(pi * r);
        balls[j] = [mix(X, j ? 89 : -87, v), mix(V, -67, v), 34];
        if (n > 9 && n < 23) alpha(1 - ease((n - 16) / 7), () => trail(j ? 72 : -79, -245, X + 53, -275, X, V,
          68))
      }
      quake(aim, 0, n - 15)
    }
    if (a === VOLLEY) {
      const reach = (121 + Math.floor(p.y * 106 / 100)) / unit;
      for (let j = 0; j < 2; j++) {
        const N = n - (j ? 0 : 13),
          q = ease(N / 11) * (1 - ease((N - 12) / 10));
        const X = mix(j ? 84 : -73, reach, q),
          V = mix(j ? -86 : -159, base - 32, q);
        balls[j] = [X, V, 28 + q * 5];
        if (q > .04) trail(j ? 70 : -73, -142, X - 74, V - 98, X, V, 56);
        quake(reach, base, N - 11, .74)
      }
      fx.mineral(5, 0, -48, 163, 37, .73);
    }
    if (a === ORBIT) {
      const u = n * .268;
      whirl(0, -106, false);
      balls = [
        [cos(u) * 162 / unit, -106 + sin(u) * 69, 32],
        [-cos(u) * 162 / unit, -106 - sin(u) * 69, 32]
      ];
      if (balls[0][0] > 0) balls.reverse();
      fx.mineral(2, 0, -106, 378 / unit, 141, .82, .14 * sin(u))
    }
    const leanX = a === 4 ? sin(n * pi / (p.chain === 4 ? 26 : Arena.heroes[p.id].tempo)) * 194 * .055 : 0;
    drawHero(frame, leanX, rise, 194 * k, balls, a === VOLLEY || a === 6 || a === 12 ? 7 : 13, sheet, origin,
      foot);
    if (a === ORBIT) {
      whirl(0, -106, true);
      if (p.reflect >= 0 && tick - p.reflect < 14) {
        const h = (tick - p.reflect) / 14;
        flash(137, -104, 83, 1 - h, '#c4faff');
        fx.mineral(7, 143 + 70 * h, -105, 130 + 90 * h, 140, 1 - h)
      }
    }
    if (a === 2 && wild) {
      bell(0, 0);
      if (p.hit >= 0 && tick - p.hit < 14 && p.blocked) {
        const h = (tick - p.hit) / 14;
        plus(() => light(88, -89, 104, 133, '#ffdb78', 1 - h));
        oval(0, -43 + h * 46, 130 + h * 43, 27, null, '#ffdc6e', 3 * (1 - h))
      }
    }
    c.restore()
  }
  return {
    draw
  }
}
