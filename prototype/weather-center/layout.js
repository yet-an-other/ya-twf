// PROTOTYPE layout module (pure, no DOM). Shared by index.html and face.html.
// env.textW(text, font) ~ dc.getTextWidthInPixels; env.icon(id) -> {w, h}. Output: draw ops plus geometry for the guides.
const WeatherCardLayout = (() => {
  const SLOT_X = 222, SLOT_Y = 224, SLOT_W = 218, SLOT_H = 68; // createTopCard(TILE_WEATHER)
  const RIGHT = SLOT_X + SLOT_W;                                // 440: pinned by the bezel, so growth goes left
  const HERO_W = 67, HERO_INSET = 12, HERO_GAP = 8, MIN_HERO_GAP = 4, ICON_TOP = 5;
  const METRIC_ICON_W = 10, VALUE_GAP = 2, COLUMN_GAP = 2;
  const PRECIP_W = 56, PRECIP_100_W = 63;
  const RANGE_W = 65, RANGE_BAR_H = 4, RANGE_SLICES = 8;
  const COLOR = { low: 0x38BDF8, mid: 0xE5D36C, high: 0xFA8C16, hot: 0xF04444, halo: 0x070B12, dot: 0xFFFFFF, value: 0xF2F6FA, sub: 0x9EB5C3 };

  // UnitFormatter port. Inputs are °C and km/h.
  function formatter(units) {
    const f = units.temp === 'F';
    const tempValue = c => String(Math.round(f ? c * 9 / 5 + 32 : c) || 0);
    const k = { kmh: 1, mph: 0.62137119, ms: 1 / 3.6, kn: 0.5399568 }[units.wind];
    return {
      tempValue, tempUnit: f ? '°F' : '°C', shortTemp: c => tempValue(c) + '°',
      windValue: kmh => String(Math.round(Math.max(0, kmh) * k)),
      windUnit: { kmh: 'km', mph: 'mph', ms: 'm/s', kn: 'kn' }[units.wind],
      precipValue: p => String(Math.round(Math.min(100, Math.max(0, p)))),
    };
  }

  const rect = (x, y, w, h, color) => ({ k: 'rect', x, y, w, h, color });

  function lerpColor(a, b, step, max) {
    if (max <= 0 || step <= 0) return a;
    if (step >= max) return b;
    const ch = s => { const c0 = (a >> s) & 255, c1 = (b >> s) & 255; return c0 + Math.trunc((c1 - c0) * step / max); };
    return (ch(16) << 16) | (ch(8) << 8) | ch(0);
  }

  function metricWidth(env, value, unit, icon) {
    return env.icon(icon).w + 2 * VALUE_GAP + env.textW(value, 'md') + env.textW(unit, 'sm');
  }

  // _drawMetric port. allowShrink=true is today's valMd -> valTight -> uiSm fallback.
  function metric(ops, env, left, right, cy, value, unit, icon, centered, allowShrink) {
    const ic = env.icon(icon), unitW = env.textW(unit, 'sm');
    const avail = right - left - ic.w - 2 * VALUE_GAP - unitW;
    let font = 'md', w = env.textW(value, font);
    if (allowShrink && w > avail) { font = 'tight'; w = env.textW(value, font); }
    if (allowShrink && w > avail) { font = 'sm'; w = env.textW(value, font); }
    if (w > avail) return { hidden: true };
    const x = centered ? left + Math.trunc((avail - w) / 2) : left;
    const small = font === 'sm';
    ops.push({ k: 'bmp', id: icon, x, y: cy + (small ? 6 : 11) - ic.h });
    const tx = x + ic.w + VALUE_GAP;
    ops.push({ k: 'txt', font, x: tx, cy: cy + (font === 'md' ? 2 : 0), s: value, color: COLOR.value });
    ops.push({ k: 'txt', font: 'sm', x: tx + w + VALUE_GAP, cy: small ? cy : cy - 4, s: unit, color: COLOR.sub });
    return { x, end: tx + w + VALUE_GAP + unitW, font };
  }

  function tempRange(ops, barX, rightEdge, tempCy, t, lo, hi, loT, hiT) {
    const barW = rightEdge - barX, hc = hi > 30 ? COLOR.hot : COLOR.high;
    ops.push({ k: 'txt', font: 'sm', x: barX, cy: tempCy - 5, s: loT, color: COLOR.low });
    ops.push({ k: 'txt', font: 'sm', x: rightEdge, cy: tempCy - 5, s: hiT, color: hc, align: 'R' });
    const barY = tempCy + 6;
    ops.push(rect(barX, barY + 1, 1, RANGE_BAR_H - 2, COLOR.low), rect(barX + barW - 1, barY + 1, 1, RANGE_BAR_H - 2, hc));
    const innerX = barX + 1, innerW = barW - 2, maxStep = (RANGE_SLICES - 1) * 2, mid = maxStep / 2;
    for (let i = 0; i < RANGE_SLICES; i++) {
      const sx0 = innerX + Math.trunc(innerW * i / RANGE_SLICES), sx1 = innerX + Math.trunc(innerW * (i + 1) / RANGE_SLICES);
      const step = i * 2;
      const color = step <= mid ? lerpColor(COLOR.low, COLOR.mid, step, mid) : lerpColor(COLOR.mid, hc, step - mid, maxStep - mid);
      if (sx1 > sx0) ops.push(rect(sx0, barY, sx1 - sx0, RANGE_BAR_H, color));
    }
    const frac = hi > lo ? Math.min(1, Math.max(0, (t - lo) / (hi - lo))) : 0.5;
    const dotX = barX + 4 + Math.round(frac * (barW - 8)), dotY = barY + RANGE_BAR_H / 2;
    ops.push({ k: 'circ', x: dotX, y: dotY, r: 4, color: COLOR.halo }, { k: 'circ', x: dotX, y: dotY, r: 2, color: COLOR.dot });
  }

  function common(d, units) {
    const f = formatter(units);
    const wind = d.wind != null ? f.windValue(d.wind) : null;
    const precip = d.precip != null ? f.precipValue(d.precip) : null;
    const hasSec = wind != null || precip != null;
    const hasRange = d.lo != null && d.hi != null && d.hi >= d.lo;
    return { f, wind, precip, hasRange, tempCy: SLOT_Y + (hasSec ? 18 : SLOT_H / 2), secCy: SLOT_Y + 54 };
  }

  // ---- Today: straight port of WeatherTile._drawWideCard for card_top. ----
  function today(d, env, units) {
    const { f, wind, precip, hasRange, tempCy, secCy } = common(d, units);
    const ops = [], notes = [];
    let tempRight = RIGHT, rangeX = null;
    if (hasRange) {
      let loT = f.shortTemp(d.lo), hiT = f.shortTemp(d.hi);
      const barX = RIGHT - RANGE_W, avail = RIGHT - 1 - barX - 4;
      let lw = env.textW(loT, 'sm') + env.textW(hiT, 'sm');
      if (lw > avail) {
        loT = f.tempValue(d.lo); hiT = f.tempValue(d.hi);
        lw = env.textW(loT, 'sm') + env.textW(hiT, 'sm');
        notes.push(['warn', 'range drops ° signs']);
      }
      if (lw <= avail) { tempRange(ops, barX, RIGHT - 1, tempCy, d.t, d.lo, d.hi, loT, hiT); tempRight = barX - COLUMN_GAP; rangeX = barX; }
      else notes.push(['bad', 'range hidden']);
    }
    const precipLeft = RIGHT - (precip != null && precip.length === 3 ? PRECIP_100_W : PRECIP_W);
    const windRight = precip != null ? precipLeft - COLUMN_GAP : RIGHT;
    const tv = f.tempValue(d.t), tu = f.tempUnit, wu = wind != null ? f.windUnit : '';
    const limit = (r, v, u) => r - METRIC_ICON_W - 2 * VALUE_GAP - env.textW(v, 'md') - env.textW(u, 'sm');
    const tempLimit = limit(tempRight, tv, tu), windLimit = wind == null ? RIGHT : limit(windRight, wind, wu);
    const lim = Math.min(tempLimit, windLimit) - 2;
    const preferred = SLOT_X + HERO_INSET + HERO_W + HERO_GAP, minimum = SLOT_X + HERO_W + MIN_HERO_GAP;
    const left = lim < minimum ? minimum : Math.min(lim, preferred);
    const heroX = Math.max(SLOT_X, left - HERO_W - HERO_GAP);
    const down = heroX < SLOT_X + HERO_INSET ? 2 : 0;
    if (down) notes.push(['warn', 'icon pushed left']);
    const heroY = SLOT_Y + ICON_TOP + down;
    ops.push({ k: 'bmp', id: d.hero, x: heroX, y: heroY });

    const rows = [];
    const tm = metric(ops, env, left, tempRight, tempCy, tv, tu, 'temp', false, true);
    rows.push({ name: 'temp', cy: tempCy, m: tm, obstacle: rangeX ?? RIGHT, obstacleName: rangeX != null ? 'range' : 'edge' });
    const wm = wind != null ? metric(ops, env, left, windRight, secCy, wind, wu, 'wind', false, true) : null;
    const pm = precip != null ? metric(ops, env, wind != null ? precipLeft : left, RIGHT, secCy, precip, '%', 'precip', true, true) : null;
    if (wm) rows.push({ name: 'wind', cy: secCy, m: wm, obstacle: pm && !pm.hidden ? pm.x : RIGHT, obstacleName: pm && !pm.hidden ? 'rain' : 'edge' });
    else if (pm) rows.push({ name: 'rain', cy: secCy, m: pm, obstacle: RIGHT, obstacleName: 'edge' });
    if (wm && pm) rows.push({ name: 'rain', cy: secCy, m: pm, inColumn: true });
    for (const r of rows) {
      if (r.m.hidden) notes.push(['bad', `${r.name} hidden`]);
      else if (r.m.font !== 'md') notes.push(['bad', `${r.name} in ${r.m.font === 'tight' ? 'narrower' : 'small'} font`]);
    }
    return { ops, notes, rows, slotX: SLOT_X, heroX, heroY, ext: 0 };
  }

  // ---- Proposal ----
  // P = { gap, inset, labelGap, signMode, plus, heroInkRight(id) }.
  // 0. signMode: 'sign' keeps the text minus. Otherwise the minus moves into the thermometer icon, which turns blue:
  //    'icon' = colour only, 'swap' = a 10 px sign instead of the thermometer (lines up with the wind icon),
  //    'left' / 'shoulder' / 'badge' = a drawn sign in the sprite. plus adds '+' above zero; zero keeps the thermometer.
  // 1. Pin the right column (range, rain) to the slot edge. The range widens to fit its labels instead of dropping the ° signs.
  // 2. Block = temp row + second row (wind, or rain when there is no wind), sharing one left x and always in valMd.
  // 3. Centre the block: gap from the icon = tightest gap to the right column.
  // 4. If either gap would fall below P.gap, move the slot's left edge out by the shortfall. The icon keeps its inset.
  function proposed(d, env, units, P) {
    const { f, wind, precip, hasRange, tempCy, secCy } = common(d, units);
    const ops = [], notes = [];
    let tv = f.tempValue(d.t), tempIcon = 'temp';
    if (P.signMode !== 'sign') {
      if (tv.startsWith('-')) { tv = tv.slice(1); tempIcon = P.signMode === 'icon' ? 'temp_cold' : `temp_${P.signMode}_minus`; }
      else if (P.plus && P.signMode !== 'icon' && tv !== '0') tempIcon = `temp_${P.signMode}_plus`;
    }
    const tu = f.tempUnit, wu = wind != null ? f.windUnit : '';

    let range = null, tempObstacle = RIGHT;
    if (hasRange) {
      const loT = f.shortTemp(d.lo), hiT = f.shortTemp(d.hi);
      const w = Math.max(RANGE_W, env.textW(loT, 'sm') + P.labelGap + env.textW(hiT, 'sm') + 1);
      range = { x: RIGHT - w, loT, hiT };
      tempObstacle = range.x;
      if (w > RANGE_W) notes.push(['info', `range ${w - RANGE_W}px wider`]);
    }

    const tempW = metricWidth(env, tv, tu, tempIcon);
    const precipW = precip != null ? metricWidth(env, precip, '%', 'precip') : 0;
    let second = null, precipCol = null;
    if (wind != null) {
      let obstacle = RIGHT;
      if (precip != null) {
        const col = Math.max(precip.length === 3 ? PRECIP_100_W : PRECIP_W, precipW);
        precipCol = RIGHT - col;
        obstacle = precipCol + Math.trunc((col - precipW) / 2);
      }
      second = { w: metricWidth(env, wind, wu, 'wind'), obstacle };
    } else if (precip != null) {
      second = { w: precipW, obstacle: RIGHT };
    }

    // Furthest-right left x where every block row still touches its obstacle.
    let room = tempObstacle - tempW;
    if (second) room = Math.min(room, second.obstacle - second.w);
    const inkR = P.heroInkRight(d.hero);
    let heroX = SLOT_X + P.inset;
    const space = room - (heroX + inkR);         // sum of the two gaps
    const ext = Math.max(0, 2 * P.gap - space);
    heroX -= ext;
    const left = heroX + inkR + (ext > 0 ? P.gap : Math.trunc(space / 2));
    const heroY = SLOT_Y + ICON_TOP;

    if (range) tempRange(ops, range.x, RIGHT - 1, tempCy, d.t, d.lo, d.hi, range.loT, range.hiT);
    ops.push({ k: 'bmp', id: d.hero, x: heroX, y: heroY });
    const rows = [];
    const tm = metric(ops, env, left, Infinity, tempCy, tv, tu, tempIcon, false, false);
    rows.push({ name: 'temp', cy: tempCy, m: tm, obstacle: tempObstacle, obstacleName: range ? 'range' : 'edge' });
    if (wind != null) {
      const wm = metric(ops, env, left, Infinity, secCy, wind, wu, 'wind', false, false);
      const pm = precip != null ? metric(ops, env, precipCol, RIGHT, secCy, precip, '%', 'precip', true, false) : null;
      rows.push({ name: 'wind', cy: secCy, m: wm, obstacle: second.obstacle, obstacleName: pm ? 'rain' : 'edge' });
      if (pm) rows.push({ name: 'rain', cy: secCy, m: pm, inColumn: true });
    } else if (precip != null) {
      const pm = metric(ops, env, left, Infinity, secCy, precip, '%', 'precip', false, false);
      rows.push({ name: 'rain', cy: secCy, m: pm, obstacle: RIGHT, obstacleName: 'edge' });
    }
    if (ext > 0) notes.push(['warn', `card grows ${ext}px left`]);
    return { ops, notes, rows, slotX: SLOT_X - ext, heroX, heroY, ext };
  }

  return { today, proposed, SLOT_X, SLOT_Y, SLOT_W, SLOT_H, RIGHT, HERO_W };
})();
