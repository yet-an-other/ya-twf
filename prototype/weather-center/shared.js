// PROTOTYPE shared shell: cases, asset loading, BMFont renderer. Shared by index.html and face.html.
const L = WeatherCardLayout;
const HEROES = ['cloudy', 'partly_cloudy_day', 'partly_cloudy_night', 'clear_day', 'clear_night', 'rain', 'snow', 'sleet', 'fog', 'wind'];
const CASES = [
  // °C and km/h; null hides the field.
  { title: 'Your screenshot', t: 7, lo: 5, hi: 7, wind: 6, precip: 0, hero: 'cloudy' },
  { title: 'Single digits, light breeze', t: 3, lo: 1, hi: 8, wind: 4, precip: 10, hero: 'partly_cloudy_day' },
  { title: 'Mild, two digits', t: 18, lo: 12, hi: 24, wind: 15, precip: 20, hero: 'partly_cloudy_day' },
  { title: 'Hot', t: 34, lo: 24, hi: 38, wind: 22, precip: 5, hero: 'clear_day' },
  { title: 'Light frost', t: -3, lo: -6, hi: 1, wind: 9, precip: 30, hero: 'clear_night' },
  { title: 'Hard frost, two-digit negatives', t: -12, lo: -18, hi: -7, wind: 18, precip: 60, hero: 'snow' },
  { title: 'Deep cold', t: -25, lo: -31, hi: -19, wind: 12, precip: 0, hero: 'clear_night' },
  { title: 'Gale, rain certain', t: 8, lo: 6, hi: 11, wind: 85, precip: 100, hero: 'wind' },
  { title: 'Storm, three-digit wind', t: 14, lo: 10, hi: 17, wind: 120, precip: 100, hero: 'rain' },
  { title: 'No wind data', t: 7, lo: 5, hi: 7, wind: null, precip: 40, hero: 'fog' },
  { title: 'No rain chance (OpenWeather)', t: -12, lo: -18, hi: -7, wind: 18, precip: null, hero: 'sleet' },
  { title: 'No range', t: 7, lo: null, hi: null, wind: 6, precip: 0, hero: 'cloudy' },
  { title: 'Temperature only', t: -12, lo: null, hi: null, wind: null, precip: null, hero: 'snow' },
  { title: 'Worst case', t: -25, lo: -31, hi: -19, wind: 120, precip: 100, hero: 'snow' },
];
const $ = s => document.querySelector(s);
const hex = c => '#' + c.toString(16).padStart(6, '0');
const newCanvas = (w, h) => Object.assign(document.createElement('canvas'), { width: w, height: h });
const loadImage = src => new Promise((ok, fail) => { const im = new Image(); im.onload = () => ok(im); im.onerror = fail; im.src = src; });

function parseFnt(txt) {
  const font = { chars: {}, lineHeight: 0 };
  for (const line of txt.split('\n')) {
    const [tag, ...rest] = line.trim().split(/\s+/);
    const kv = {};
    for (const p of rest) { const i = p.indexOf('='); if (i > 0) kv[p.slice(0, i)] = +p.slice(i + 1); }
    if (tag === 'common') font.lineHeight = kv.lineHeight;
    if (tag === 'char') font.chars[kv.id] = { x: kv.x, y: kv.y, w: kv.width, h: kv.height, xo: kv.xoffset, yo: kv.yoffset, adv: kv.xadvance };
  }
  return font;
}

let FONTS = {}, ICONS = {}, BACK = {}, IMAGES = {};
const tinted = new Map();

async function loadAssets() {
  for (const [k, f] of Object.entries(ASSETS.fonts)) {
    const font = parseFnt(f.fnt), im = await loadImage(f.png);
    const c = newCanvas(im.width, im.height), g = c.getContext('2d');
    g.drawImage(im, 0, 0);
    const px = g.getImageData(0, 0, im.width, im.height);
    for (let i = 0; i < px.data.length; i += 4) { px.data[i + 3] = px.data[i]; px.data[i] = px.data[i + 1] = px.data[i + 2] = 255; }
    g.putImageData(px, 0, 0);
    font.mask = c;
    FONTS[k] = font;
  }
  for (const [k, src] of Object.entries(ASSETS.icons)) {
    const im = await loadImage(src);
    const c = newCanvas(im.width, im.height), g = c.getContext('2d');
    g.drawImage(im, 0, 0);
    const a = g.getImageData(0, 0, im.width, im.height).data;
    let inkL = im.width, inkR = 0;
    for (let y = 0; y < im.height; y++) for (let x = 0; x < im.width; x++) {
      if (a[(y * im.width + x) * 4 + 3] >= 40) { inkL = Math.min(inkL, x); inkR = Math.max(inkR, x + 1); }
    }
    ICONS[k] = { img: im, w: im.width, h: im.height, inkL, inkR };
  }
  ICONS.temp_cold = recolor(ICONS.temp, 0x38BDF8);
  for (const v of SIGN_VARIANTS) {
    ICONS[`temp_${v}_minus`] = signedThermo(v, 'minus');
    ICONS[`temp_${v}_plus`] = signedThermo(v, 'plus');
  }
  for (const [k, src] of Object.entries(ASSETS.backdrops)) BACK[k] = await loadImage(src);
  for (const [k, src] of Object.entries(ASSETS.images ?? {})) IMAGES[k] = await loadImage(src);
}

// Same sprite in another colour, alpha untouched. The orange thermometer is one hue plus lighter edge pixels;
// keep each pixel's lightness relative to the base orange (255,164,64).
function recolor(icon, color) {
  const c = newCanvas(icon.w, icon.h), g = c.getContext('2d');
  g.drawImage(icon.img, 0, 0);
  const px = g.getImageData(0, 0, icon.w, icon.h), d = px.data;
  const tr = (color >> 16) & 255, tg = (color >> 8) & 255, tb = color & 255;
  for (let i = 0; i < d.length; i += 4) {
    const t = Math.min(1, Math.max(0, (d[i + 1] - 164) / (255 - 164)));
    d[i] = tr + (255 - tr) * t; d[i + 1] = tg + (255 - tg) * t; d[i + 2] = tb + (255 - tb) * t;
  }
  g.putImageData(px, 0, 0);
  return { ...icon, img: c };
}

// Thermometer with the sign drawn into the sprite. The 10x20 sprite has a tube at x 2..7 (rows 0..11) and a bulb
// at x 0..9 (rows 12..19), so there is free space beside the tube. Signs use 2 px strokes: minus 6x2, plus 6x6.
const SIGN_VARIANTS = ['swap', 'left', 'shoulder', 'badge'];
const SIGN_COLOR = { minus: 0x38BDF8, plus: 0xFFA440 };
function signedThermo(variant, sign) {
  if (variant === 'swap') {
    // The sign replaces the thermometer: 10 px wide like the wind icon, centred on the digits (rows 8..9).
    const c = newCanvas(10, 20), g = c.getContext('2d');
    g.fillStyle = hex(SIGN_COLOR[sign]);
    g.fillRect(0, 8, 10, 2);
    if (sign === 'plus') g.fillRect(4, 4, 2, 10);
    return { img: c, w: 10, h: 20, inkL: 0, inkR: 10 };
  }
  const base = sign === 'minus' ? ICONS.temp_cold : ICONS.temp;
  // [canvas width, sprite x, sign box x, sign box y]
  const [w, ox, sx, sy] = {
    left: [15, 5, 0, 6],      // in front of the tube, above the bulb, centred on the digits
    shoulder: [15, 0, 9, 0],  // beside the top of the tube, raised like the unit
    badge: [12, 0, 6, 0],     // over the tube's top-right corner, 1 px cut around it
  }[variant];
  const c = newCanvas(w, base.h), g = c.getContext('2d');
  g.drawImage(base.img, ox, 0);
  const box = sign === 'minus' ? [sx, sy + 2, 6, 2] : [sx, sy, 6, 6];
  g.globalCompositeOperation = 'destination-out';
  g.fillRect(box[0] - 1, box[1] - 1, box[2] + 2, box[3] + 2);
  g.globalCompositeOperation = 'source-over';
  g.fillStyle = hex(SIGN_COLOR[sign]);
  if (sign === 'minus') g.fillRect(...box);
  else { g.fillRect(sx, sy + 2, 6, 2); g.fillRect(sx + 2, sy, 2, 6); }
  return { img: c, w, h: base.h, inkL: 0, inkR: w };
}

// Enlarged sheet of the thermometer variants: minus, plus, for each variant.
function drawIconSheet(canvas) {
  const z = 5, cols = [['colour only', 'temp_cold', 'temp'], ...SIGN_VARIANTS.map(v => [v, `temp_${v}_minus`, `temp_${v}_plus`])];
  canvas.width = cols.length * 200; canvas.height = 20 * z + 34;
  const g = canvas.getContext('2d');
  g.fillStyle = '#0b1a26'; g.fillRect(0, 0, canvas.width, canvas.height);
  g.imageSmoothingEnabled = false;
  g.font = '12px system-ui, sans-serif'; g.fillStyle = '#98a4b0'; g.textAlign = 'center';
  cols.forEach(([label, a, b], i) => {
    const x0 = i * 200 + 20;
    g.drawImage(ICONS[a].img, x0, 8, ICONS[a].w * z, 20 * z);
    g.drawImage(ICONS[b].img, x0 + 90, 8, ICONS[b].w * z, 20 * z);
    g.fillText(label === 'swap' ? 'instead of thermometer' : label, x0 + 80, 20 * z + 26);
  });
}

function glyphs(font, color) {
  const key = font + color;
  if (!tinted.has(key)) {
    const m = FONTS[font].mask, c = newCanvas(m.width, m.height), g = c.getContext('2d');
    g.drawImage(m, 0, 0);
    g.globalCompositeOperation = 'source-in';
    g.fillStyle = hex(color);
    g.fillRect(0, 0, m.width, m.height);
    tinted.set(key, c);
  }
  return tinted.get(key);
}

function textW(s, font) {
  let w = 0;
  for (const ch of s) w += FONTS[font].chars[ch.codePointAt(0)]?.adv ?? 0;
  return w;
}

const env = { textW, icon: id => ICONS[id] };

function drawText(g, font, x, cy, s, color, align) {
  const f = FONTS[font], atlas = glyphs(font, color), w = textW(s, font);
  // The simulator lands right-justified text 1 px further right (the font's 1 px glyph spacing is not counted).
  let pen = align === 'R' ? x - w + 1 : align === 'C' ? x - Math.trunc(w / 2) : x;
  const top = cy - Math.floor((f.lineHeight - 1) / 2); // matches the simulator's TEXT_JUSTIFY_VCENTER to the pixel
  for (const ch of s) {
    const gl = f.chars[ch.codePointAt(0)];
    if (!gl) continue;
    if (gl.w && gl.h) g.drawImage(atlas, gl.x, gl.y, gl.w, gl.h, pen + gl.xo, top + gl.yo, gl.w, gl.h);
    pen += gl.adv;
  }
}

function drawOp(g, op) {
  if (op.k === 'bmp') g.drawImage(ICONS[op.id].img, op.x, op.y);
  else if (op.k === 'txt') drawText(g, op.font, op.x, op.cy, op.s, op.color, op.align);
  else if (op.k === 'rect') { g.fillStyle = hex(op.color); g.fillRect(op.x, op.y, op.w, op.h); }
  else if (op.k === 'circ') { g.fillStyle = hex(op.color); g.beginPath(); g.arc(op.x + .5, op.y + .5, op.r + .5, 0, Math.PI * 2); g.fill(); }
}

// Gaps the eye sees: icon's visible right edge -> first block row, and each block row -> its right obstacle.
function gapsOf(lay) {
  const out = [], hero = ICONS[lay.heroId], inkR = lay.heroX + hero.inkR;
  const first = lay.rows.find(r => !r.inColumn && !r.m.hidden);
  if (first) out.push({ side: 'left', cy: first.cy, a: inkR, b: first.m.x, px: first.m.x - inkR, label: `icon ↔ ${first.name}` });
  for (const r of lay.rows) {
    if (r.inColumn || r.m.hidden) continue;
    out.push({ side: 'right', cy: r.cy, a: r.m.end, b: r.obstacle, px: r.obstacle - r.m.end, label: `${r.name} ↔ ${r.obstacleName}` });
  }
  return out;
}

function heroInkRight(mode) {
  if (mode === 'box') return () => L.HERO_W;
  if (mode === 'max') { const m = Math.max(...HEROES.map(h => ICONS['wx_lg_' + h].inkR)); return () => m; }
  return id => ICONS[id].inkR;
}

function layouts(c, o) {
  const d = { ...c, hero: 'wx_lg_' + (o.hero === 'case' ? c.hero : o.hero) };
  const P = { gap: o.gap, inset: o.inset, labelGap: 6, signMode: o.minus, plus: o.plus, heroInkRight: heroInkRight(o.inkMode) };
  const a = L.today(d, env, o.units), b = L.proposed(d, env, o.units, P);
  a.heroId = b.heroId = d.hero;
  return [a, b];
}

function describe(c, o) {
  const f = o.units.temp === 'F', fmtT = v => v == null ? '–' : Math.round(f ? v * 9 / 5 + 32 : v) + '°';
  const k = { kmh: 1, mph: 0.62137119, ms: 1 / 3.6, kn: 0.5399568 }[o.units.wind];
  const parts = [fmtT(c.t)];
  if (c.lo != null && c.hi != null) parts.push(`range ${fmtT(c.lo)} to ${fmtT(c.hi)}`);
  parts.push(c.wind != null ? `wind ${Math.round(c.wind * k)}` : 'no wind');
  parts.push(c.precip != null ? `rain ${c.precip}%` : 'no rain chance');
  return parts.join(' · ');
}
