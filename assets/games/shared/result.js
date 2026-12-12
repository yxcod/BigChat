// Display the result once per completed round. Keep it available across minimization.
const roundResult = (() => {
  let overlay, pending, timer;
  function clear() {
    clearTimeout(timer);
    overlay?.remove();
    overlay = pending = null;
  }

  function reveal() {
    if (!pending || document.hidden || !visible || overlay || panel.open) return;
    const {title, detail, celebrate} = pending;
    pending = null;
    overlay = document.createElement('div');
    overlay.className = 'round-result';
    overlay.setAttribute('role', 'dialog');
    overlay.setAttribute('aria-label', title);
    overlay.innerHTML = '<div class="plaque"><strong></strong><p></p><button>查看棋局</button></div>';
    overlay.querySelector('strong').textContent = title;
    overlay.querySelector('p').textContent = detail;
    overlay.querySelector('button').onclick = clear;
    document.body.append(overlay);
    if (!celebrate || matchMedia('(prefers-reduced-motion:reduce)').matches) return;
    const rays = document.createElement('div');
    rays.className = 'glow';
    overlay.prepend(rays);
    for (let i = 0; i < 32; i++) {
      const fleck = document.createElement('i');
      const size = 3 + i % 5;
      fleck.style.cssText = 'width:'+size+'px;height:'+(size*1.6)+'px;left:'+(i*37%100)+'%;top:-16px';
      overlay.prepend(fleck);
      fleck.animate([
        {transform:'translate(0,0) rotate(0deg)',opacity:0},
        {opacity:1,offset:.18},
        {transform:'translate('+Math.sin(i)*48+'px,110vh) rotate(480deg)',opacity:0}
      ], {duration:1700+(i%7)*190, delay:(i%9)*85});
    }
  }

  function show(title, detail, celebrate, delay=240) {
    clear();
    timer = setTimeout(() => {
      pending = {title,detail,celebrate};
      reveal();
    },delay);
  }
  document.addEventListener('visibilitychange', reveal);
  document.getElementById('panel').addEventListener('close',reveal);
  return {show,clear,reveal};
})();
