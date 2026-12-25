// The pretend night on the front page. It uses no microphone, camera or
// network, and nothing here is stored. The words come from the page itself.
for (const tonight of document.querySelectorAll('.tonight')) {
  const $ = (q) => tonight.querySelector(q), all = (q) => tonight.querySelectorAll(q);
  const w = JSON.parse(tonight.dataset.words);
  const LAMPS = ['#ffffff', '#ffc27a', '#ff4a30'];
  const SWELL = [1, 1.05, 1.1, 1.15, 1.22];
  const start = { step: 0, taps: 0, level: 0, lamp: 1, lost: -1 };
  let s = { ...start }, timer = 0;

  const says = () => {
    if (s.step === 0) return s.taps === 0 ? 'intro' : s.taps < 4 ? 'poke' : 'cry';
    if (s.step === 1) return s.level < 45 && !s.lit ? 'look' : 'looked';
    if (s.step === 2) return s.lost < 0 ? 'off' : s.lost < 45 ? 'checking' : 'lost';
    return 'morning';
  };
  // White light on a dark room, and the nursery when it is lit by the lamp.
  const lit = () => {
    const k = s.level / 100, hex = LAMPS[s.lamp];
    return 'rgb(' + [1, 3, 5].map((i) => Math.round(parseInt(hex.slice(i, i + 2), 16) * k + 14 * (1 - k))) + ')';
  };

  function draw() {
    const at = says(), looking = s.step === 1, gone = s.step === 2 && s.lost >= 0;
    const night = at !== 'intro' && at !== 'morning';
    tonight.dataset.sky = at === 'lost' ? 'lost' : night ? 'night' : 'day';
    tonight.dataset.scr = looking ? 'look' : { checking: 'check', lost: 'lost', morning: 'morning' }[at] || 'disc';
    tonight.dataset.hot = { intro: 'cot', poke: 'cot', off: 'phone' }[at] || '';
    for (const p of all('.says > div')) p.classList.toggle('now', p.dataset.at === at);

    const crying = at === 'cry', awake = at === 'poke';
    for (const [q, on] of [['.asleep', !crying && !awake], ['.awake', awake], ['.crying', crying],
      ['.dot', !gone && !looking && at !== 'morning'], ['.glow', looking && s.level > 0]]) $(q).style.display = on ? '' : 'none';
    all('.waves path').forEach((p, i) => { p.style.opacity = s.step === 0 && s.taps > i ? 1 : 0; });
    $('.rocker').style.transform = s.step === 0 && s.taps ? `rotate(${s.taps % 2 ? -2 : 2}deg)` : 'none';
    $('.dark').style.fill = looking ? lit() : '#8a6a72';
    $('.dark').style.opacity = night ? 1 : 0;
    $('.glow').style.fill = lit();
    $('.shade').style.background = lit();

    const disc = $('.scr-disc .disc');
    disc.style.transform = `scale(${s.step === 0 ? SWELL[s.taps] : 1})`;
    disc.style.background = crying ? 'var(--loud)' : '';
    disc.children[0].textContent = crying ? w.loud : w.listening;
    disc.children[1].textContent = crying ? w.crying : awake ? w.noise : w.quiet;
    $('.left').textContent = `${45 - Math.max(0, s.lost)} s`;
    $('.lamp input').value = s.level;
    all('.lamp button').forEach((b, i) => b.setAttribute('aria-pressed', s.lamp === i));

    const go = $('.go');
    go.textContent = { intro: w.startNight, morning: w.again, lost: w.seeMorning, cry: w.next, looked: w.next }[at] || w.showMe;
    go.classList.toggle('quiet', ['poke', 'look', 'off', 'checking'].includes(at));
    go.style.visibility = at === 'checking' ? 'hidden' : '';
    for (const el of all('.only-intro')) el.style.visibility = at === 'intro' || at === 'morning' ? '' : 'hidden';
    for (const [q, on] of [['.cot', at === 'intro' || awake], ['.nursery-phone', at === 'off']]) {
      $(q).classList.toggle('tap', on);
      if (on) { $(q).setAttribute('tabindex', 0); $(q).setAttribute('role', 'button'); }
      else { $(q).removeAttribute('tabindex'); $(q).removeAttribute('role'); }
    }
  }
  const set = (change) => { s = { ...s, ...change }; draw(); };
  const to = (step) => { clearInterval(timer); s = { ...start, step }; draw(); };

  const poke = () => { if (s.step === 0 && s.taps < 4) set({ taps: s.taps + 1 }); };
  function switchOff() {
    if (s.step !== 2 || s.lost >= 0) return;
    set({ lost: 0 });
    timer = setInterval(() => { set({ lost: s.lost + 1 }); if (s.lost >= 45) clearInterval(timer); }, 110);
  }
  function showMe() {
    clearInterval(timer);
    if (s.step === 0) { poke(); timer = setInterval(() => { poke(); if (s.taps >= 4) clearInterval(timer); }, 500); }
    if (s.step === 1) set({ level: 80, lit: true });
    if (s.step === 2) switchOff();
  }

  $('.go').addEventListener('click', () => {
    const at = says();
    if (at === 'cry' || at === 'looked' || at === 'lost') to(s.step + 1);
    else if (at === 'morning') to(0);
    else showMe();
    // On a small screen the long introduction makes way, and the words that
    // just changed may have scrolled off the top. A tap on the cot leaves both
    // alone, so that the cot doesn't move under the finger.
    tonight.classList.toggle('begun', says() !== 'intro');
    if (innerWidth <= 1200) $('.says').scrollIntoView({ block: 'start' });
  });
  for (const [q, act] of [['.cot', poke], ['.nursery-phone', switchOff]]) {
    $(q).addEventListener('click', act);
    $(q).addEventListener('keydown', (e) => { if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); act(); } });
  }
  $('.lamp input').addEventListener('input', (e) => { const level = Number(e.target.value); set({ level, lit: s.lit || level >= 45 }); });
  all('.lamp button').forEach((b, i) => b.addEventListener('click', () => set({ lamp: i, level: Math.max(s.level, 60), lit: true })));
  draw();
}
