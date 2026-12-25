// Drawings, as strings. They are the app's own, from the tour and the look
// screen, so that the site and the app show the same baby and the same room.
import { readFileSync } from 'node:fs';

export const esc = (s) => String(s).replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' })[c]);

const icon = readFileSync(new URL('icon.svg', import.meta.url), 'utf8').trim();
export const mark = icon.replace('<svg ', '<svg aria-hidden="true" ');

const ring = (x, y, r) => `<g class="hot"><circle class="ring" cx="${x}" cy="${y}" r="${r}" fill="none" stroke="#fff" stroke-width="5"/></g>`;
const hint = (x, y, text) => { const wide = text.length * 6.6 + 22; return `<g class="hot"><rect x="${x - wide / 2}" y="${y - 15}" width="${wide}" height="22" rx="11" fill="#2b0a12"/><text x="${x}" y="${y}" text-anchor="middle" font-size="12.500" font-weight="700" fill="#fbe3de">${esc(text)}</text></g>`; };

export const room = (t) => `<svg viewBox="-75 -250 430 490" preserveAspectRatio="xMaxYMax slice" role="group" aria-label="${esc(t.sceneAlt)}">
<rect x="-400" y="-500" width="1100" height="680" fill="#6b3a3c"/><rect x="-400" y="176" width="1100" height="200" fill="#4b2529"/><rect x="-400" y="172" width="1100" height="6" fill="#83494a"/>
<g fill="#7c4547">${[[-40, -30], [-10, 40], [10, -80], [40, 10], [55, -50], [90, -90], [105, -20], [130, 40], [160, -70], [345, 20], [240, 30], [200, 5], [-50, 100], [-60, -100], [340, -90], [-30, -160], [40, -140], [100, -170], [150, -130], [330, -170], [-20, -230], [70, -220], [310, -20], [270, -30], [190, -40]].map(([x, y]) => `<circle cx="${x}" cy="${y}" r="5"/>`).join('')}</g>
<g transform="translate(-16 -70)"><rect x="196" y="-108" width="116" height="106" rx="58" fill="#d9958a"/><rect x="205" y="-99" width="98" height="92" rx="46" fill="#2b0a12"/><path d="M262 -78a26 26 0 1 0 18 42a22 22 0 1 1 -18 -42z" fill="#fbe3de"/><circle cx="226" cy="-52" r="2.500" fill="#fbe3de"/><circle cx="240" cy="-80" r="2" fill="#fbe3de"/><circle cx="234" cy="-26" r="2" fill="#fbe3de"/><rect x="188" y="-9" width="132" height="10" rx="5" fill="#d9958a"/></g>
<ellipse cx="150" cy="212" rx="170" ry="17" fill="#6b3a3c"/>
<g class="cot" aria-label="${esc(t.cotAlt)}"><g class="rocker">
<path d="M30 84v92M52 84v80M74 84v80M96 84v80M118 84v80M140 84v80M162 84v80M184 84v80M206 84v92M30 84h176" fill="none" stroke="#d9958a" stroke-width="6" stroke-linecap="round"/>
<path d="M96 158q4-36 44-34 50 2 56 34z" fill="#f6d0c6"/><circle cx="150" cy="140" r="4" fill="#d08f84"/><circle cx="172" cy="148" r="4" fill="#d08f84"/><circle cx="126" cy="146" r="4" fill="#d08f84"/>
<circle cx="80" cy="130" r="27" fill="#fce3db"/><path d="M54 124q2-24 26-22 24-1 26 21-12-13-22-13-6 7-12 1-12 2-18 13z" fill="#7e443f"/>
<g class="asleep" fill="none" stroke="#5a2b2b" stroke-width="3" stroke-linecap="round"><path d="M64 133q5 4 10 0M87 133q5 4 10 0M76 145q4 2 8 0"/></g>
<g class="awake" style="display:none" fill="#5a2b2b"><circle cx="69" cy="131" r="3.500"/><circle cx="92" cy="131" r="3.500"/><circle cx="80" cy="144" r="4"/></g>
<g class="crying" style="display:none"><path d="M64 128l9 4-9 3M97 128l-9 4 9 3" fill="none" stroke="#5a2b2b" stroke-width="3" stroke-linecap="round"/><ellipse cx="80" cy="146" rx="8" ry="7" fill="#8d3a38"/><path d="M60 140q-5 8 0 10 5-2 0-10zM101 140q-5 8 0 10 5-2 0-10z" fill="#9fc8dc"/></g>
<rect x="24" y="158" width="188" height="14" rx="7" fill="#d9958a"/></g><rect x="20" y="78" width="196" height="102" fill="transparent"/></g>
<g class="waves" fill="none" stroke="#fbe3de" stroke-width="5" stroke-linecap="round"><path d="M222 112q9 14 0 28" opacity="0"/><path d="M236 102q15 24 0 48" opacity="0"/><path d="M250 92q21 34 0 68" opacity="0"/></g>
<g class="nursery-phone" aria-label="${esc(t.phoneAlt)}"><path d="M302 140v36M280 176h44" stroke="#2b0a12" stroke-width="7" stroke-linecap="round"/><rect x="268" y="42" width="68" height="104" rx="12" fill="#2b0a12"/><rect x="274" y="49" width="56" height="90" rx="7"/><circle class="dot" cx="302" cy="94" r="14" fill="#f0998c"/></g>
<rect class="dark" x="-400" y="-500" width="1100" height="900" opacity="0" style="mix-blend-mode:multiply" pointer-events="none"/><rect class="glow" x="274" y="49" width="56" height="90" rx="7" style="display:none" pointer-events="none"/>
<g class="cot" pointer-events="none">${ring(118, 126, 40)}${hint(118, 204, t.hint)}</g><g class="nursery-phone" pointer-events="none">${ring(302, 94, 34)}${hint(282, 204, t.hintOff)}</g>
</svg>`;

const rails = Array.from({ length: 13 }, (_, i) => `<rect x="34" y="${28 + 38 * i}" width="26" height="9" rx="4.500"/><rect x="330" y="${28 + 38 * i}" width="26" height="9" rx="4.500"/>`).join('');
export const baby = (box) => `<svg aria-hidden="true" viewBox="${box}" preserveAspectRatio="xMidYMid slice"><rect x="-300" y="-100" width="1000" height="700" fill="#2a1216"/><rect x="40" y="-30" width="310" height="560" rx="26" fill="#8a4f4a"/><rect x="58" y="-14" width="274" height="528" rx="18" fill="#d9958a"/><path d="M58 60h274v440q0 14-18 14H76q-18 0-18-14z" fill="#cb857b" opacity=".55"/><g fill="#b9736a">${rails}</g>
<path d="M150 214q-56 262 45 268 104-6 47-268z" fill="#a9635c" transform="translate(9 9)" opacity=".5"/><path d="M156 216q-34-10-46-58M234 216q34-10 46-58" fill="none" stroke="#f3c4b9" stroke-width="30" stroke-linecap="round"/><circle cx="108" cy="146" r="16" fill="#fbdcd3"/><circle cx="282" cy="146" r="16" fill="#fbdcd3"/>
<path d="M150 208q45-22 90 0 62 268-45 272-108-4-45-272z" fill="#f6d0c6"/><path d="M195 206v262" stroke="#c98379" stroke-width="3" stroke-dasharray="3 5"/><path d="M240 208q62 268-45 272 62-60 22-278z" fill="#dba297" opacity=".7"/><circle cx="170" cy="300" r="7" fill="#d08f84"/><circle cx="218" cy="350" r="7" fill="#c27f75"/>
<ellipse cx="195" cy="150" rx="55" ry="60" fill="#fce3db"/><ellipse cx="141" cy="156" rx="9" ry="13" fill="#f3c4b9"/><ellipse cx="249" cy="156" rx="9" ry="13" fill="#e3aea3"/><path d="M140 146q0-62 55-62 56 0 55 62-14-34-40-38-6 12-18 0-34 2-52 38z" fill="#7e443f"/><path d="M165 158q9 8 18 0M207 158q9 8 18 0M187 187q8 5 16 0" fill="none" stroke="#5a2b2b" stroke-width="3.500" stroke-linecap="round"/><path d="M192 172q3 4 7 0" fill="none" stroke="#c98379" stroke-width="3" stroke-linecap="round"/></svg>`;

export const nightRing = (t) => `<svg viewBox="28 14 294 310" role="img" aria-label="${esc(t.scr.night)} ${esc(t.scr.nightSmall)}, 20:40 – 06:16"><g fill="none" stroke="#2b0a12" stroke-width="24"><path d="M143.900 275.900A120 120 0 1 1 288.100 119.900"/><path d="M293.500 140.800A120 120 0 0 1 206.100 275.900"/></g><circle cx="229.300" cy="53" r="18" fill="#ff5e4d" stroke="#f8c6bc" stroke-width="5"/><g fill="#2b0a12"><text x="215" y="90" text-anchor="middle" font-size="19" font-weight="700">02:15</text><text x="270" y="142" text-anchor="end" font-size="19" font-weight="700">03:40</text><text x="136" y="314" text-anchor="end" font-size="18">20:40</text><text x="214" y="314" font-size="18">06:16</text><text x="175" y="192" text-anchor="middle" font-size="34" font-weight="800" letter-spacing="-1">${esc(t.scr.night)}</text><text x="175" y="217" text-anchor="middle" font-size="19">${esc(t.scr.nightSmall)}</text></g></svg>`;

export const dashes = '<svg aria-hidden="true" viewBox="0 0 284 284"><circle cx="142" cy="142" r="134" fill="none" stroke="currentColor" stroke-width="12" stroke-dasharray="34 26.140"/></svg>';

const a = 'aria-hidden="true" viewBox="0 0 100 100" fill="none" stroke="#1a1400" stroke-width="7" stroke-linecap="round" stroke-linejoin="round"';
export const silenceMarks = [
  `<svg ${a}><circle cx="50" cy="50" r="46" fill="#1a1400" stroke="none"/><path d="M26 50h11l7-16 12 32 7-16h11" stroke="#ffd92e"/></svg>`,
  `<svg ${a}><circle cx="50" cy="50" r="45" stroke-dasharray="14 9.560" stroke-linecap="butt"/><path d="M50 28v24l14 10"/></svg>`,
  `<svg ${a}><circle cx="50" cy="50" r="46" fill="#1a1400" stroke="none"/><path d="M32 62h36c-6-6-5-13-5-19a13 13 0 0 0-26 0c0 6 1 13-5 19zM45 72h10M20 34q4-10 11-15M80 34q-4-10-11-15" stroke="#ffd92e" stroke-width="6"/></svg>`,
  `<svg ${a}><rect x="24" y="5" width="52" height="90" rx="12"/><path d="M38 58h24c-4-4-3.500-9-3.500-13a8.500 8.500 0 0 0-17 0c0 4 .5 9-3.500 13zM46 66h8" stroke-width="5"/></svg>`,
];
export const state = {
  on: '<svg aria-hidden="true" viewBox="0 0 84 84"><circle cx="42" cy="42" r="42" fill="#43292a"/><circle cx="42" cy="42" r="35" fill="#f0998c"/></svg>',
  loud: '<svg aria-hidden="true" viewBox="0 0 84 84"><rect width="84" height="84" rx="22" fill="#ff5e4d"/><path d="M22 34v16M35 24v36M49 18v48M62 34v16" stroke="#2b0a12" stroke-width="6" stroke-linecap="round"/></svg>',
  check: '<svg aria-hidden="true" viewBox="0 0 84 84"><circle cx="42" cy="42" r="37" fill="none" stroke="#ffd92e" stroke-width="7" stroke-dasharray="14 9.250"/></svg>',
  lost: '<svg aria-hidden="true" viewBox="0 0 84 84"><rect width="84" height="84" rx="22" fill="#ffd92e"/><path d="M42 20v28M42 62v1" stroke="#1a1400" stroke-width="9" stroke-linecap="round"/></svg>',
};

export const house = `<svg aria-hidden="true" viewBox="0 0 440 270"><path d="M30 118L220 18l190 100v136a14 14 0 0 1-14 14H44a14 14 0 0 1-14-14z" fill="#f8c6bc"/><path d="M12 128L220 18l208 110" fill="none" stroke="#2b0a12" stroke-width="12" stroke-linecap="round" stroke-linejoin="round"/><path d="M220 100v168" stroke="#fde8e3" stroke-width="8"/>
<path d="M148 186h144" stroke="#f0998c" stroke-width="10" stroke-linecap="round" stroke-dasharray="1 20"/><rect x="82" y="138" width="58" height="100" rx="13" fill="#2b0a12"/><rect x="88" y="145" width="46" height="86" rx="7" fill="#000"/><circle cx="111" cy="188" r="13" fill="#f0998c"/><rect x="300" y="138" width="58" height="100" rx="13" fill="#2b0a12"/><rect x="306" y="145" width="46" height="86" rx="7" fill="#000"/><circle cx="329" cy="188" r="17" fill="#f0998c"/></svg>`;
export const cotIcon = '<svg aria-hidden="true" viewBox="0 0 34 30" fill="none" stroke="currentColor" stroke-width="3" stroke-linecap="round"><path d="M2 5v23M32 5v23M2 9h30M2 23h30M10 9v14M17 9v14M24 9v14"/></svg>';
export const phoneIcon = '<svg aria-hidden="true" viewBox="0 0 34 34"><rect x="7" y="1" width="20" height="32" rx="5" fill="currentColor"/><circle cx="17" cy="16" r="5.500" fill="#f0998c"/></svg>';
export const tick = '<svg aria-hidden="true" viewBox="0 0 24 24"><circle cx="12" cy="12" r="12" fill="#2b0a12"/><path d="M7 12.500l3.500 3.500 6.500-7.500" fill="none" stroke="#fbe3de" stroke-width="2.400" stroke-linecap="round" stroke-linejoin="round"/></svg>';

// Looks like a pairing code and scans as nothing, on purpose.
export const code = (() => {
  const n = 21, inEye = (x, y) => (x < 8 && y < 8) || (x > 12 && y < 8) || (x < 8 && y > 12);
  let d = '', seed = 7;
  for (let y = 0; y < n; y++) for (let x = 0; x < n; x++) { seed = (seed * 1103515245 + 12345) % 2147483648; if (!inEye(x, y) && seed / 2147483648 > .52) d += `M${x} ${y}h1v1h-1z`; }
  const eye = (x, y) => `<path d="M${x} ${y}h7v7h-7zM${x + 1} ${y + 1}v5h5v-5z" fill-rule="evenodd"/><path d="M${x + 2} ${y + 2}h3v3h-3z"/>`;
  return `<svg aria-hidden="true" viewBox="0 0 21 21" fill="#2b0a12" shape-rendering="crispEdges"><path d="${d}"/>${eye(0, 0)}${eye(14, 0)}${eye(0, 14)}</svg>`;
})();

// Places to stay. Every one shows a cot inside and a listening phone with the
// grown-ups, close by. No yellow here: it means lost contact.
const cotIn = (x, y, k = 1) => `<g transform="translate(${x} ${y}) scale(${k})"><path d="M4 0v46M80 0v46M4 4h76M18 4v30M32 4v30M46 4v30M60 4v30" fill="none" stroke="#d9958a" stroke-width="5" stroke-linecap="round"/><path d="M28 34q4-17 24-16 20 1 23 16z" fill="#fbe3de"/><circle cx="22" cy="23" r="11" fill="#fce3db"/><path d="M11 21q1-11 12-10 10 0 10 9-9-6-22 1z" fill="#7e443f"/><path d="M16 25q2 2 4 0M24 25q2 2 4 0" fill="none" stroke="#5a2b2b" stroke-width="1.800" stroke-linecap="round"/><rect x="1" y="32" width="82" height="7" rx="3.500" fill="#d9958a"/></g>`;
const listening = (x, y, k = 1) => `<g transform="translate(${x} ${y}) scale(${k})"><rect width="38" height="66" rx="8" fill="#2b0a12"/><rect x="4" y="5" width="30" height="56" rx="5" fill="#000"/><circle cx="19" cy="33" r="14" fill="#43292a"/><circle cx="19" cy="33" r="11" fill="#f0998c"/></g>`;
const cup = (x, y, c) => `<path d="M${x} ${y}h20v10a8 8 0 0 1-8 8h-4a8 8 0 0 1-8-8z" fill="${c}"/><path d="M${x + 20} ${y + 3}h3a4 4 0 0 1 0 9h-3" fill="none" stroke="${c}" stroke-width="3"/>`;
const scene = (ground, inside) => `<svg aria-hidden="true" viewBox="0 0 300 300" preserveAspectRatio="xMidYMid slice"><rect width="300" height="300" fill="${ground}"/>${inside}</svg>`;

export const places = {
  sea: scene('#f0998c', `<circle cx="222" cy="150" r="46" fill="#fbe3de"/><rect y="150" width="300" height="150" fill="#b9605a"/><g stroke="#fbe3de" stroke-width="5" stroke-linecap="round" opacity=".75"><path d="M192 166h62M204 182h40M214 198h20"/></g>
<path d="M0 0h150v300H0z" fill="#fffaf8"/><path d="M150 0h10v300h-10z" fill="#e3b3a9"/><rect x="22" y="58" width="106" height="128" rx="8" fill="#2b0a12"/><rect x="29" y="65" width="92" height="114" rx="3" fill="#6b3a3c"/>${cotIn(33, 126, 1)}<path d="M29 65h20q2 60-20 96zM121 65h-20q-2 60 20 96z" fill="#f8c6bc"/><path d="M14 40h122l12 22H2z" fill="#ff5e4d"/><path d="M38 40h24l-3 22H30zM88 40h24l8 22H91z" fill="#fbe3de"/>
<rect y="222" width="300" height="78" fill="#2b0a12"/><g stroke="#2b0a12" stroke-width="6"><path d="M0 200h300" stroke-width="9"/><path d="M178 200v30M206 200v30M234 200v30M262 200v30M290 200v30M150 200v30M122 200v30M94 200v30M66 200v30M38 200v30M10 200v30"/></g>
<ellipse cx="214" cy="262" rx="76" ry="12" fill="#fbe3de"/><path d="M208 270h12v30h-12z" fill="#d9958a"/>${listening(196, 194)}${cup(156, 240, '#ff5e4d')}${cup(250, 240, '#f0998c')}`),
  grandparents: scene('#38201f', `<circle cx="252" cy="48" r="20" fill="#fbe3de"/><circle cx="244" cy="43" r="18" fill="#38201f"/><g fill="#c79e99"><circle cx="30" cy="40" r="2.500"/><circle cx="66" cy="78" r="2"/><circle cx="276" cy="110" r="2.500"/><circle cx="24" cy="120" r="2"/><circle cx="206" cy="24" r="2"/></g>
<rect y="262" width="300" height="38" fill="#1e0f12"/><rect x="196" y="44" width="24" height="60" fill="#b9605a"/><path d="M50 130L150 40l100 90v134H50z" fill="#f0998c"/><path d="M150 40l100 90v134h-40V94z" fill="#d9857a"/><path d="M32 140L150 34l118 106" fill="none" stroke="#fde8e3" stroke-width="14" stroke-linecap="round" stroke-linejoin="round"/>
<rect x="100" y="92" width="100" height="64" rx="8" fill="#6b3a3c" stroke="#fde8e3" stroke-width="6"/>${cotIn(112, 107, .92)}
<rect x="72" y="174" width="156" height="74" rx="6" fill="#fbe3de" stroke="#fde8e3" stroke-width="6"/><circle cx="104" cy="206" r="13" fill="#7e443f"/><circle cx="104" cy="196" r="9" fill="#c79e99"/><path d="M86 245q0-26 18-26t18 26z" fill="#b9605a"/><circle cx="196" cy="206" r="13" fill="#d9958a"/><path d="M183 203a13 13 0 0 1 26 0z" fill="#fff"/><path d="M178 245q0-26 18-26t18 26z" fill="#2b0a12"/><rect x="75" y="236" width="150" height="9" fill="#7e443f"/>${listening(136, 186, .78)}`),
  friends: scene('#f8c6bc', `<rect x="206" y="60" width="94" height="172" fill="#2b0a12"/><rect x="214" y="68" width="86" height="164" fill="#6b3a3c"/>${cotIn(218, 184, .92)}<path d="M206 60l-34 18v170l34-16z" fill="#b9605a"/><circle cx="182" cy="158" r="4" fill="#fbe3de"/><rect y="232" width="300" height="68" fill="#e9b3a8"/>
<path d="M88 0v54" stroke="#2b0a12" stroke-width="4"/><path d="M50 92q4-40 38-40t38 40z" fill="#ff5e4d"/><ellipse cx="88" cy="92" rx="38" ry="6" fill="#fbe3de"/>
<circle cx="34" cy="152" r="19" fill="#d9958a"/><path d="M14 150q0-24 21-22 20 0 19 20-18-10-40 2z" fill="#2b0a12"/><path d="M4 224q0-48 30-48t30 48z" fill="#b9605a"/><circle cx="142" cy="152" r="19" fill="#b97468"/><path d="M122 154q-3-28 20-27 23 0 20 27-6-14-20-14t-20 14z" fill="#7e443f"/><path d="M112 224q0-48 30-48t30 48z" fill="#2b0a12"/>
<rect x="-10" y="214" width="196" height="16" rx="8" fill="#7e443f"/><path d="M22 230v70M154 230v70" stroke="#7e443f" stroke-width="10"/>${listening(69, 148)}<ellipse cx="34" cy="212" rx="22" ry="5" fill="#fff"/><ellipse cx="142" cy="212" rx="22" ry="5" fill="#fff"/>`),
  garden: scene('#f8c6bc', `<circle cx="256" cy="46" r="24" fill="#fde8e3"/><rect y="226" width="300" height="74" fill="#d9857a"/><rect width="136" height="230" fill="#fffaf8"/><path d="M-6 30L144 0v26L-6 56z" fill="#b9605a"/><rect x="16" y="76" width="104" height="104" rx="8" fill="#2b0a12"/><rect x="23" y="83" width="90" height="90" rx="3" fill="#6b3a3c"/>${cotIn(28, 121, .96)}<path d="M23 83h16q0 44-16 74z" fill="#f0998c"/><rect x="10" y="180" width="116" height="9" rx="4" fill="#b9605a"/>
<path d="M206 104v146" stroke="#7e443f" stroke-width="7"/><path d="M130 122q12-62 76-62t76 62q-19-14-38 0-19-14-38 0-19-14-38 0-19-14-38 0z" fill="#ff5e4d"/><path d="M168 122q4-52 38-62 34 10 38 62-19-14-38 0-19-14-38 0z" fill="#fbe3de"/>
<path d="M150 212l22 34h70l36-52" fill="none" stroke="#2b0a12" stroke-width="9" stroke-linecap="round" stroke-linejoin="round"/><path d="M176 248l-8 30M238 248l10 30" stroke="#2b0a12" stroke-width="7" stroke-linecap="round"/><circle cx="262" cy="172" r="16" fill="#d9958a"/><path d="M246 170q0-20 18-19 17 1 15 19-14-9-33 0z" fill="#7e443f"/><path d="M256 190q18 4 12 18l-24 32h-60q-14-2-9-14h54z" fill="#2b0a12"/><rect x="104" y="250" width="58" height="8" rx="4" fill="#fbe3de"/><path d="M133 258v32" stroke="#fbe3de" stroke-width="7"/>${listening(114, 184)}`),
};

// The old phone, found between the things that live in a drawer.
export const drawer = (t) => `<svg aria-hidden="true" viewBox="0 0 640 560" preserveAspectRatio="xMidYMid slice"><rect x="-300" y="-300" width="1300" height="1200" fill="#b9605a"/><rect x="-300" y="-300" width="1300" height="336" fill="#fde8e3"/><rect x="-300" y="36" width="1300" height="12" fill="#8a4f4a"/>
<rect x="34" y="66" width="1000" height="420" rx="22" fill="#d9958a"/><rect x="56" y="88" width="1000" height="376" rx="12" fill="#6b3a3c"/><path d="M56 100a12 12 0 0 1 12-12h1000v30H86v346H68a12 12 0 0 1-12-12z" fill="#4b2529"/>
<circle cx="318" cy="268" r="172" fill="#83494a"/><circle cx="318" cy="268" r="140" fill="#9c5a58"/>
<g fill="none" stroke="#fbe3de" stroke-width="8" stroke-linecap="round"><path d="M128 208c-34-50 60-86 70-34s-86 66-72 14 98-32 74 22-64 20-62 62 24 56 8 92"/></g><g transform="rotate(12 146 380)"><rect x="126" y="360" width="38" height="46" rx="8" fill="#fbe3de"/><path d="M136 406v13M154 406v13" stroke="#c79e99" stroke-width="6"/></g>
<g transform="translate(508 178) rotate(-18)"><rect x="6" y="8" width="104" height="30" rx="7" fill="#4b2529"/><rect width="104" height="30" rx="7" fill="#ff5e4d"/><rect x="74" width="30" height="30" rx="7" fill="#2b0a12"/><rect x="104" y="9" width="7" height="12" rx="2" fill="#fbe3de"/></g><g transform="translate(520 222) rotate(-6)"><rect x="6" y="8" width="104" height="30" rx="7" fill="#4b2529"/><rect width="104" height="30" rx="7" fill="#ff5e4d"/><rect x="74" width="30" height="30" rx="7" fill="#2b0a12"/><rect x="104" y="9" width="7" height="12" rx="2" fill="#fbe3de"/></g>
<g transform="translate(494 372)"><circle r="30" fill="none" stroke="#fbe3de" stroke-width="7"/><g transform="rotate(24)" fill="#f8c6bc"><circle cx="54" cy="0" r="24"/><circle cx="50" cy="0" r="8" fill="#6b3a3c"/><path d="M74-7h66v14h-10v12h-12V7h-10v9H96V7H74z"/></g><g transform="rotate(78)" fill="#c79e99"><circle cx="50" cy="0" r="20"/><circle cx="46" cy="0" r="7" fill="#6b3a3c"/><path d="M66-6h26v12H66z"/></g></g>
<circle cx="452" cy="128" r="17" fill="#d9958a"/><circle cx="452" cy="128" r="11" fill="#c98379"/><circle cx="206" cy="428" r="14" fill="#fbe3de"/><circle cx="206" cy="428" r="4" fill="#6b3a3c"/><path d="M548 124l66-14" stroke="#fbe3de" stroke-width="10" stroke-linecap="round"/>
<g transform="rotate(-13 318 268)"><rect x="240" y="118" width="172" height="322" rx="30" fill="#4b2529"/><rect x="232" y="106" width="172" height="322" rx="30" fill="#2b0a12"/><rect x="242" y="116" width="152" height="302" rx="21" fill="#000"/><circle cx="318" cy="262" r="68" fill="#43292a"/><circle cx="318" cy="262" r="58" fill="#f0998c"/><text x="318" y="268" text-anchor="middle" font-size="19" font-weight="800" fill="#2b0a12">${esc(t.scr.listening)}</text><path d="M296 134h44" stroke="#4a2d32" stroke-width="6" stroke-linecap="round"/></g>
<rect x="-6" y="452" width="1100" height="112" rx="20" fill="#f0998c"/><rect x="-6" y="546" width="1100" height="18" fill="#d9857a"/><ellipse cx="322" cy="518" rx="44" ry="12" fill="#d9857a"/><circle cx="318" cy="504" r="24" fill="#2b0a12"/><circle cx="312" cy="498" r="8" fill="#6b3a3c"/></svg>`;
