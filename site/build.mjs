// Writes the site to dist/. `--preview` also writes preview.html: every page in
// one file, for looking at it where links between files don't work.
import { cpSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import * as art from './art.mjs';
import { dev } from './developers.mjs';
import { address, name } from './site.mjs';
import en from './words/en.mjs';
import fr from './words/fr.mjs';
import pt from './words/pt.mjs';

const { esc } = art;
const here = (f) => new URL(f, import.meta.url);
// French puts a space before : ; ? ! and inside « », and it must not break there.
const french = (x) => (typeof x === 'string' ? x.replace(/ ([:;?!»])/g, '\u00a0$1').replace(/« /g, '«\u00a0') : Array.isArray(x) ? x.map(french) : Object.fromEntries(Object.entries(x).map(([k, v]) => [k, french(v)])));
const languages = [en, french(fr), pt];
const ready = Boolean(name && address);

const paths = (page, t) => (page === 'dev' ? '/developers/' : (t.code === 'en' ? '/' : `/${t.code}/`) + (page === 'use' ? 'use/' : ''));
let link = paths;
let toPart = (page, t, part) => `${paths(page, t)}#${t.code}-${page}-${part}`;

const brand = (t) => `<a class="brand" href="${link('home', t)}">${art.mark}<span${name ? '' : ' class="unnamed"'}>${esc(name || t.placeholder)}</span></a>`;
const languageLinks = (t, page, full) => languages.map((l) => `<a href="${link(page === 'dev' ? 'home' : page, l)}" lang="${l.code}" hreflang="${l.code}"${l === t && page !== 'dev' ? ' aria-current="true"' : ''}${full ? '' : ` aria-label="${l.language}"`}>${full ? l.language : l.code.toUpperCase()}</a>`).join('');
const pageLinks = (t, page, which) => which.map((p) => `<a href="${link(p, t)}"${p === page ? ' aria-current="page"' : ''}>${esc(t.nav[p])}</a>`).join('');

const top = (t, page) => `<header class="top">${brand(t)}<nav class="pages" aria-label="${esc(t.nav.label)}">${pageLinks(t, page, ['home', 'use'])}</nav><nav aria-label="${esc(t.nav.languages)}">${languageLinks(t, page)}</nav></header>`;
const foot = (t, page) => `<footer class="foot"><div>${brand(t)}<p>${esc(t.footer.line)}</p></div><nav aria-label="${esc(t.nav.label)}">${pageLinks(t, page, ['home', 'use', 'dev'])}</nav><nav aria-label="${esc(t.nav.languages)}">${languageLinks(t, page, true)}</nav></footer>`;

function home(t) {
  const { scr } = t;
  const words = { ...scr, startNight: t.startNight, showMe: t.showMe, next: t.next, seeMorning: t.seeMorning, again: t.again };
  const disc = (b, s) => `<div class="disc"><b>${esc(b)}</b>${s ? `<span>${esc(s)}</span>` : ''}</div>`;
  const field = (k, picture) => `<div class="f-${k}"><div class="art">${picture}</div><div><h2>${esc(t.fields[k][0])}</h2><p>${esc(t.fields[k][1])}</p></div></div>`;
  const setupPictures = [
    `<div class="mini"><div class="role">${art.cotIcon}${esc(t.setup.nurseryRole)}</div><div class="role">${art.phoneIcon}${esc(t.setup.parentRole)}</div></div>`,
    `<div class="mini code">${art.code}</div>`,
    `<ul class="mini">${t.setup.checks.map((c) => `<li>${art.tick}${esc(c)}</li>`).join('')}</ul>`,
  ];
  const nightAt = `${t.code}-home-night`;
  const opening = `<div class="hero">${top(t, 'home')}<div class="open"><div><h1>${esc(t.h1)}</h1><p>${esc(t.intro)}</p><p class="status">${esc(t.status)}</p><div class="ways"><a class="go" href="#${nightAt}">${esc(t.tryIt)}</a><a class="more" href="${link('use', t)}">${esc(t.howTo)}</a></div></div><div class="drawer">${art.drawer(t)}</div></div></div>`;
  const why = `<section class="band why"><h2>${esc(t.why.title)}</h2><ul>${t.why.items.map(([h, x]) => `<li><h3>${esc(h)}</h3><p>${esc(x)}</p></li>`).join('')}</ul></section>`;
  const tonight = `<section class="tonight" id="${nightAt}" data-sky="day" data-scr="disc" data-hot="cot" data-words="${esc(JSON.stringify(words))}">
<div class="play"><div class="says" aria-live="polite"><div class="now" data-at="intro"><h2>${esc(t.play[0])}</h2><p>${esc(t.play[1])}</p></div>${Object.entries(t.steps).map(([k, [clock, title, text]]) => `<div data-at="${k}"><p class="clock">${clock}</p><h2>${esc(title)}</h2><p>${esc(text)}</p></div>`).join('')}</div>
<div class="stage"><div class="room"><span class="tag">${esc(t.nursery)}</span>${art.room(t)}</div>
<div class="phone"><div class="scr scr-disc">${disc(scr.listening, scr.quiet)}</div>
<div class="scr scr-look"><div class="picture">${art.baby('60 70 270 230')}<div class="shade"></div></div><div class="lamp"><input type="range" min="0" max="100" value="0" aria-label="${esc(t.brightness)}"><div>${['#fff', '#ffc27a', '#ff4a30'].map((c, i) => `<button type="button" style="--c:${c}" aria-label="${esc(t.colours[i])}" aria-pressed="false"></button>`).join('')}</div></div></div>
<div class="scr scr-check">${art.dashes}<b>${esc(scr.checking)}</b><span>${esc(scr.alarmIn)}</span><span class="left" aria-hidden="true">45 s</span></div>
<div class="scr scr-lost"><b>${esc(scr.lost)}</b><span>${esc(scr.go)}</span></div>
<div class="scr scr-morning">${art.nightRing(t)}</div><span class="tag">${esc(t.yours)}</span></div></div>
<div class="act"><div><button type="button" class="go">${esc(t.startNight)}</button><a class="only-intro" href="${link('use', t)}">${esc(t.howTo)}</a></div></div></div></section>`;
  return `${opening}<main id="main-${t.code}-home">${why}<section class="band places"><div class="lead"><h2>${esc(t.places.title)}</h2><p>${esc(t.places.text)}</p></div><ul class="moments" tabindex="0" aria-label="${esc(t.places.title)}">${t.places.items.map(([k, h, x]) => `<li>${art.places[k]}<h3>${esc(h)}</h3><p>${esc(x)}</p></li>`).join('')}</ul><div class="note"><h3>${esc(t.places.noteTitle)}</h3><div><p>${esc(t.places.note)}</p><a class="more" href="${toPart('use', t, 'away')}">${esc(t.places.more)}</a></div></div></section>
${tonight}
<section class="band silence"><div class="lead"><h2>${esc(t.silence.title)}</h2><p>${esc(t.silence.text)}</p></div><ol class="marks">${t.silence.steps.map(([b, x], i) => `<li>${art.silenceMarks[i]}<b>${esc(b)}</b><p>${esc(x)}</p></li>`).join('')}</ol><p>${esc(t.silence.note)}</p></section>
<section class="fields">${field('hear', `<div class="locks"><div><i></i><b>${esc(scr.listening)}</b><span>${esc(t.lock.quiet)}</span></div><div class="is-loud"><i></i><b>${esc(scr.loud)}</b><span>${esc(t.lock.loud)}</span></div></div>`)}${field('look', `<div class="phone">${art.baby('50 70 290 330')}</div>`)}${field('both', `<div class="pair"><div class="phone">${disc(scr.listening)}</div><div class="phone">${disc(scr.listening)}</div></div>`)}${field('wifi', art.house)}</section>
<section class="band setup"><h2>${esc(t.setup.title)}</h2><ol class="three">${t.setup.steps.map(([h, x], i) => `<li><div class="pic" aria-hidden="true">${setupPictures[i]}</div><h3>${esc(h)}</h3><p>${esc(x)}</p></li>`).join('')}</ol><a class="more" href="${link('use', t)}">${esc(t.setup.more)}</a></section>
<section class="band honest"><div><h2>${esc(t.honest.needTitle)}</h2><ul>${t.honest.need.map((x) => `<li>${esc(x)}</li>`).join('')}</ul></div><div><h2>${esc(t.honest.notTitle)}</h2><ul>${t.honest.not.map((x) => `<li>${esc(x)}</li>`).join('')}</ul></div></section></main>${foot(t, 'home')}`;
}

// Section links only scroll, so in the one-file preview a script handles them.
const longPage = (t, page, p, parts) => `<div class="page-top">${top(t, page)}<div class="band"><h1>${esc(p.title)}</h1><p>${esc(p.intro)}</p><nav class="contents" aria-label="${esc(t.use.contents)}">${parts.map(([id, h]) => `<a href="#${t.code}-${page}-${id}">${esc(h)}</a>`).join('')}</nav></div></div>
<main id="main-${t.code}-${page}">${parts.map(([id, h, look, body]) => `<section class="band part ${look}" id="${t.code}-${page}-${id}"><h2>${esc(h)}</h2><div>${body}</div></section>`).join('')}</main>${foot(t, page)}`;

function use(t) {
  const u = t.use;
  const steps = (list) => `<ol class="steps">${list.map(([h, x]) => `<li><h3>${esc(h)}</h3><p>${esc(x)}</p></li>`).join('')}</ol>`;
  const items = (list) => `<ul class="items">${list.map(([h, x]) => `<li><h3>${esc(h)}</h3><p>${esc(x)}</p></li>`).join('')}</ul>`;
  return longPage(t, 'use', u, [
    ['first', u.first.title, '', steps(u.first.steps) + `<p class="after">${esc(u.first.after)}</p>`],
    ['place', u.place.title, 'pink', items(u.place.items)],
    ['screen', u.states.title, 'dark', `<ul class="states">${u.states.items.map(([k, h, x]) => `<li>${art.state[k]}<div><h3>${esc(h)}</h3><p>${esc(x)}</p></div></li>`).join('')}</ul>`],
    ['night', u.night.title, '', items(u.night.items)],
    ['away', u.away.title, 'pink', steps(u.away.steps)],
    ['alarm', u.alarm.title, 'alarm', steps(u.alarm.steps)],
    ['fix', u.fix.title, '', items(u.fix.items)],
    ['morning', u.morning.title, 'pink', `<p>${esc(u.morning.text)}</p>`],
  ]);
}

const css = readFileSync(here('style.css'), 'utf8');
const js = readFileSync(here('night.js'), 'utf8');

function html(t, page, body) {
  const about = page === 'dev' ? dev : page === 'use' ? t.use : t;
  const title = [about.title, name].filter(Boolean).join(' – ');
  const full = (p) => (address ? address.replace(/\/$/, '') : '') + p;
  const others = page === 'dev' ? '' : languages.map((l) => `<link rel="alternate" hreflang="${l.code}" href="${full(paths(page, l))}">`).join('') + `<link rel="alternate" hreflang="x-default" href="${full(paths(page, en))}">`;
  return `<!DOCTYPE html>
<html lang="${t.code}"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>${esc(title)}</title><meta name="description" content="${esc(about.description)}">${ready ? '' : '<meta name="robots" content="noindex">'}<meta name="theme-color" content="#f8c6bc">${others}<link rel="icon" href="/icon.svg" type="image/svg+xml"><link rel="preload" href="/font.woff2" as="font" type="font/woff2" crossorigin><link rel="stylesheet" href="/style.css"></head>
<body><a class="skip" href="#main-${t.code}-${page}">${esc(t.nav.skip)}</a>${body}${page === 'home' ? '<script src="/night.js"></script>' : ''}</body></html>\n`;
}

const views = [...languages.flatMap((t) => [[t, 'home', () => home(t)], [t, 'use', () => use(t)]]), [en, 'dev', () => longPage(en, 'dev', dev, dev.parts)]];
const dist = here('dist/');
rmSync(dist, { recursive: true, force: true });
for (const [t, page, body] of views) {
  const folder = new URL('.' + paths(page, t), dist);
  mkdirSync(folder, { recursive: true });
  writeFileSync(new URL('index.html', folder), html(t, page, body()));
}
writeFileSync(new URL('404.html', dist), html(en, '404', `<div class="page-top">${top(en, '')}<div class="band"><h1>${esc(en.notFound[0])}</h1><p><a href="/">${esc(en.notFound[1])}</a></p></div></div><main id="main-en-404"></main>${foot(en, '')}`));
for (const f of ['style.css', 'night.js', 'font.woff2', 'font-licence.txt', 'icon.svg', '_headers']) cpSync(here(f), new URL(f, dist));

if (process.argv.includes('--preview')) {
  link = (page, t) => `#${t.code}-${page}`;
  toPart = (page, t, part) => `#${t.code}-${page}-${part}`;
  const font = readFileSync(here('font.woff2')).toString('base64');
  writeFileSync(here('preview.html'), `<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8"><title>${esc(name || 'Baby monitor')} website</title><meta name="claude:search" content="Preview of a website for a baby monitor made of two phones. A front page for parents with a pretend night to play with, a how-to page, and a page for developers, in English, French and Portuguese. Pink, black and yellow, with a drawn nursery."><meta name="viewport" content="width=device-width, initial-scale=1"><style>${css.replace('url(font.woff2)', `url(data:font/woff2;base64,${font})`)}
.view[hidden]{display:none}</style></head><body>${views.map(([t, page, body]) => `<div class="view" id="${t.code}-${page}" lang="${t.code}" hidden>${body()}</div>`).join('\n')}
<script>${js}</script><script>
{ const show = () => {
    const at = document.getElementById(location.hash.slice(1)), view = at?.closest('.view') || document.getElementById('en-home');
    for (const v of document.querySelectorAll('.view')) v.hidden = v !== view;
    document.documentElement.lang = view.lang;
    if (at && at !== view) at.scrollIntoView(); else scrollTo({ top: 0, behavior: 'instant' });
  };
  addEventListener('hashchange', show); show(); }
</script></body></html>`);
}
console.log(`Built ${views.length + 1} pages.` + (ready ? '' : ' Search engines are told to stay away until site.mjs has a name and an address.'));
