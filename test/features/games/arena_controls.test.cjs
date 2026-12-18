const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');

const source = fs.readFileSync(require.resolve('../../../assets/games/arena/controls.js'), 'utf8');

// Exercise the same pointer handlers used by both solo and online matches.
function pad() {
  const elements = {};
  function element(id) {
    return elements[id] ??= {
      id, style: {}, dataset: {}, setPointerCapture() {},
      classList: {toggle() {}, add() {}, remove() {}},
    };
  }
  const buttons = ['stick', 'jump', 'punch', 'power', 'alt', 'ultimate'].map((name, i) => {
    const el=element(name);
    el.dataset.key = [0, 8, 16, 32, 256, 512][i];
    return el;
  });
  const document = {
    getElementById: element, querySelector: element, querySelectorAll: () => buttons,
    addEventListener() {},
  };
  const window = {addEventListener() {}};
  const controls = vm.runInNewContext(source+'\nArenaPad', {
    document, window, innerWidth: 780, innerHeight: 366,
  });
  const messages = [];
  controls.init({
    playable: () => true,
    layout: JSON.stringify({stick:[.22,.72,100]}),
    input: keys => messages.push(keys),
  });
  function fire(name, type, pointerId, x, y) {
    element(name)['on'+type]({pointerId,clientX:x,clientY:y,preventDefault() {}});
  }
  return {fire, messages, window, controls, elements, style:element('stick').style};
}

test('floating origin follows a long drag and allows reversing before the initial contact', () => {
  const {fire,messages,style} = pad();
  const home = [style.left,style.top];
  fire('stickZone','pointerdown',1,190,235);
  const initial = style.transform;
  assert.equal(messages.length,0);
  fire('stickZone','pointermove',1,210,235);
  assert.equal(style.transform,initial);
  fire('stickZone','pointermove',1,340,235);
  assert.notEqual(style.transform,initial);
  fire('stickZone','pointermove',1,255,235);
  fire('stickZone','pointerup',1);
  assert.deepEqual(messages,[2,1,0]);
  assert.equal(style.transform,'');
  assert.deepEqual([style.left,style.top],home);
});

test('edge travel stays horizontal and cancellation keeps the attack finger active', () => {
  const {fire,messages,style} = pad();
  fire('stickZone','pointerdown',1,4,365);
  fire('stickZone','pointermove',1,145,365);
  fire('punch','pointerdown',2,700,305);
  fire('stickZone','pointerdown',3,200,220);
  fire('stickZone','pointermove',3,200,110);
  fire('stickZone','pointercancel',1);
  assert.equal(style.transform,'');
  fire('punch','pointerup',2);
  assert.deepEqual(messages,[2,18,16,0]);
});

test('capture loss and blur clear the stick without retriggering an old finger', () => {
  const {fire,messages,style,window} = pad();
  fire('stick','pointerdown',1,172,264);
  fire('stick','pointermove',1,172,160);
  fire('stick','lostpointercapture',1);
  fire('stickZone','pointerdown',2,230,180);
  fire('stickZone','pointermove',2,230,245);
  window.onblur();
  fire('stickZone','pointermove',2,290,240);
  assert.deepEqual(messages,[64,0,128,0]);
  assert.equal(style.transform,'');
});

test('second skill is independent and ultimate follows eligibility and punch position', () => {
  const {controls,elements,fire,messages} = pad();
  const view = {roundWinner:-2,winnerSeat:-2,fighters:[{id:3,x:500,canUlt:false}]};
  controls.update(view,0);
  const ult=elements.ultimate;
  assert.ok(ult.hidden);
  fire('ultimate','pointerdown',3);
  fire('alt','pointerdown',1);
  fire('alt','pointerup',1);
  assert.deepEqual(messages,[256,0]);
  view.fighters[0].canUlt=true;
  controls.update(view,0);
  assert.equal(ult.hidden,false);
  assert.equal(ult.style.left,elements.punch.style.left);
  assert.ok(parseFloat(ult.style.top)<parseFloat(elements.punch.style.top));
  fire('ultimate','pointerdown',2);
  assert.equal(messages.at(-1),512);
  view.winnerSeat=1;
  controls.update(view,0);
  assert.ok(ult.hidden);
  assert.equal(messages.at(-1),0);
});

test('Jade shows the forward opener on either side, including a held stick during crossover',()=>{
  const {controls,elements,fire}=pad();
  const view={roundWinner:-2,winnerSeat:-2,fighters:[{id:3,jadeKit:true,x:420},{id:0,x:530}]};
  controls.update(view,0);
  fire('stick','pointerdown',1,180,260);
  fire('stick','pointermove',1,234,260);
  assert.equal(elements.intent.textContent,'回燕');
  view.fighters[0].x=620;
  controls.update(view,0);
  assert.equal(elements.intent.hidden,true);
  fire('stick','pointermove',1,118,260);
  assert.equal(elements.intent.textContent,'回燕');
});

test('Shen updates the down hint while held and sends both controls for Moon',()=>{
  const {controls,elements,fire,messages}=pad();
  const p={id:8,x:265,wine:1,canUlt:true};
  const view={roundWinner:-2,winnerSeat:-2,fighters:[p,{id:0,x:735}]};
  controls.update(view,0);
  fire('stick','pointerdown',1,180,235);
  fire('stick','pointermove',1,180,295);
  assert.match(elements.intent.textContent,/饮酒两次/);
  p.wine=2;
  controls.update(view,0);
  assert.match(elements.intent.textContent,/流云.*断月/);
  fire('ultimate','pointerdown',2);
  fire('stick','pointerup',1);
  fire('ultimate','pointerup',2);
  assert.deepEqual(messages,[128,640,512,0]);
});
