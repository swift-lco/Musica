extension SoloPage {
    /// Does nothing on a page without a solo.
    public static let script = #"""
    (() => {
      'use strict';
      const $ = id => document.getElementById('solo-' + id);
      if (!$('data')) return;
      const D = JSON.parse($('data').textContent);
      const NAMES = ['C','C♯','D','E♭','E','F','F♯','G','A♭','A','B♭','B'];
      const COLORS = ['#e8705f','#e0a13c','#c9cf52','#5fc98a','#5aaef0','#c08cf5'];
      const STEPS = { major:[0,2,4,5,7,9,11], minor:[0,2,3,5,7,8,10], dorian:[0,2,3,5,7,9,10], mixolydian:[0,2,4,5,7,9,10], phrygian:[0,1,3,5,7,8,10], lydian:[0,2,4,6,7,9,11], 'harmonic minor':[0,2,3,5,7,8,11] };
      const DEGREES = ['1','♭2','2','♭3','3','4','♭5','5','♭6','6','♭7','7'];
      const name = m => NAMES[((m % 12) + 12) % 12] + (Math.floor(m / 12) - 1);
      const clockText = t => { t = Math.max(0, t + D.origin); return Math.floor(t / 60) + ':' + (t % 60).toFixed(1).padStart(4, '0'); };

      const notes = D.notes.map((n, i) => {
        const gestures = n.gestures.map(g => {
          const kind = Object.keys(g.kind)[0], value = g.kind[kind];
          return { kind, amount: value._0, rate: value.rate, depth: value.depth, start: g.start, duration: g.duration };
        });
        const bend = Math.max(0, ...gestures.filter(g => g.kind === 'bend' || g.kind === 'prebend').map(g => g.amount));
        return { i, t: n.start, d: n.duration, m: n.note.value, curve: n.curve, legato: n.attack === 'legato', gestures, bend, strength: n.strength, agreement: n.agreement, seen: D.sightings.some(s => n.start + n.duration / 2 >= s.start && n.start + n.duration / 2 < s.end), doubtful: n.agreement == null ? n.strength < 0.6 : n.agreement < 0.65 };
      });
      const bass = D.bass.map(n => ({ t: n.start, d: n.duration, m: n.note.value }));

      // May be missing from the notes: some readings hear them, most do not.
      const candidates = D.candidates.map(n => ({ t: n.start, d: n.duration, m: n.note.value, curve: n.curve, agreement: n.agreement }));

      const phrases = D.phrases;

      const state = { t: 0, playing: false, loop: false, phrase: null, rate: 1, zoom: 190, synth: false, fingering: D.fingerings[0], scale: null, neck: 'phrase', marking: false, mark: null };

      // Sound
      const audio = new Audio();
      audio.preload = 'auto';
      let silent = true, wall = 0, context, oscillator, gain;
      D.audio.forEach((a, i) => $('source').add(new Option(a.name, i)));
      $('source').add(new Option('nothing', 'none'));
      // A served recording is fetched whole, so that seeking and looping do
      // not depend on the server answering range requests.
      const loaded = {};
      const address = async v => {
        const path = D.audio[v].path.split('/').map(encodeURIComponent).join('/');
        if (location.protocol === 'file:') return path;
        if (!loaded[v]) {
          const answer = await fetch(path);
          if (!answer.ok) throw new Error(path + ' (' + answer.status + ')');
          loaded[v] = URL.createObjectURL(await answer.blob());
        }
        return loaded[v];
      };
      const failed = what => { $('now').textContent = 'The audio file could not be opened: ' + what; play(false); silent = true; $('source').value = 'none'; };
      const pick = async () => {
        const v = $('source').value;
        audio.pause();
        silent = true;
        if (v !== 'none') {
          let source;
          try { source = await address(v); } catch (e) { if ($('source').value === v) failed(e.message); return; }
          if ($('source').value !== v) return;
          audio.src = source;
          audio.preservesPitch = true;
          // The clock runs on by itself until the recording has caught up.
          audio.addEventListener('loadedmetadata', () => { if ($('source').value !== v) return; silent = false; audio.currentTime = D.audioOffset + state.t; audio.playbackRate = state.rate; if (state.playing) audio.play(); }, { once: true });
        }
      };
      audio.addEventListener('error', () => failed(decodeURIComponent(audio.src)));
      const seek = t => { state.t = Math.min(D.duration, Math.max(0, t)); if (!silent && audio.readyState) audio.currentTime = D.audioOffset + state.t; };
      const play = on => {
        state.playing = on;
        $('play').textContent = on ? 'Pause' : 'Play';
        wall = performance.now();
        if (!silent) on ? audio.play().catch(e => { state.playing = false; $('play').textContent = 'Play'; $('now').textContent = 'Playback was blocked: ' + e.message; }) : audio.pause();
        if (!on && gain) gain.gain.setTargetAtTime(0, context.currentTime, 0.01);
      };
      const voice = () => {
        if (!state.synth) { if (gain) gain.gain.setTargetAtTime(0, context.currentTime, 0.01); return; }
        if (!context) {
          context = new AudioContext(); oscillator = context.createOscillator(); gain = context.createGain();
          oscillator.type = 'triangle'; gain.gain.value = 0; oscillator.connect(gain).connect(context.destination); oscillator.start();
        }
        const n = noteAt(state.t);
        if (n && state.playing) {
          oscillator.frequency.setTargetAtTime(440 * 2 ** ((pitchAt(n, state.t) - 69) / 12), context.currentTime, 0.004);
          // A dip before the next note keeps repeated notes apart.
          gain.gain.setTargetAtTime(n.t + n.d - state.t < 0.02 ? 0.02 : 0.22, context.currentTime, 0.006);
        } else gain.gain.setTargetAtTime(0, context.currentTime, 0.01);
      };

      const noteAt = t => { let a = 0, b = notes.length - 1, r = null; while (a <= b) { const c = (a + b) >> 1; if (notes[c].t <= t) { r = notes[c]; a = c + 1; } else b = c - 1; } return r && t < r.t + r.d ? r : null; };
      const pitchAt = (n, t) => n.curve[Math.min(n.curve.length - 1, Math.max(0, Math.floor((t - n.t) / n.d * n.curve.length)))];
      const phraseAt = t => phrases.find(p => t < p.end + 0.02) || phrases[phrases.length - 1];
      const step = n => state.fingering.placement.steps[n.i];
      const inScale = m => state.scale && STEPS[state.scale.mode].includes(((m - state.scale.tonic) % 12 + 12) % 12);
      const degree = m => DEGREES[((m - state.scale.tonic) % 12 + 12) % 12];

      // Drawing
      const fit = c => {
        const w = c.clientWidth, h = +c.getAttribute('data-h') || +c.getAttribute('height'), r = devicePixelRatio || 1;
        c.setAttribute('data-h', h);
        if (c.width !== Math.round(w * r)) { c.width = Math.round(w * r); }
        if (c.height !== Math.round(h * r)) { c.height = Math.round(h * r); c.style.height = h + 'px'; }
        const g = c.getContext('2d'); g.setTransform(r, 0, 0, r, 0, 0); g.clearRect(0, 0, w, h); return [g, w, h];
      };
      const tops = notes.map(n => Math.max(...n.curve));
      const LOW = Math.min(...notes.map(n => n.m)) - 2, HIGH = Math.ceil(Math.max(...tops)) + 2;
      const color = n => { const s = step(n); return s ? COLORS[s.position.string] : '#888'; };

      const overview = () => {
        const [g, w, h] = fit($('overview')), x = t => t / D.duration * w, y = m => h - 5 - (m - LOW) / (HIGH - LOW) * (h - 10), p = phraseAt(state.t);
        phrases.forEach((q, i) => { g.fillStyle = q === (state.loop ? state.phrase : p) ? '#ffb45433' : i % 2 ? '#ffffff0c' : '#ffffff05'; g.fillRect(x(q.start), 0, Math.max(2, x(q.end) - x(q.start)), h); });
        for (const n of notes) { g.fillStyle = color(n); g.fillRect(x(n.t), y(n.m + n.bend) - 1, Math.max(1.5, x(n.d) - 0.5), 2.5); }
        if (state.mark) { g.fillStyle = '#7fd4ff55'; g.fillRect(x(state.mark.start), 0, Math.max(2, x(state.mark.end) - x(state.mark.start)), h); }
        g.fillStyle = '#ffb454'; g.fillRect(x(state.t) - 1, 0, 2, h);
      };

      // Where the last frame drew things: what a click on the map hits.
      let view = null;
      const roll = () => {
        const [g, w, h] = fit($('roll')), z = state.zoom, left = 46, now = left + (w - left) * 0.3;
        const tabTop = h - 176, tabGap = 19, bassY = h - 28, top = 10, bottom = tabTop - 30;
        const x = t => now + (t - state.t) * z, y = m => bottom - (m - LOW) / (HIGH - LOW) * (bottom - top);
        view = { left, now, z, y, line: s => line(s) };
        const from = state.t - (now - left) / z - 1, to = state.t + (w - now) / z + 0.2;
        g.font = '11px system-ui'; g.textBaseline = 'middle';
        const row = (bottom - top) / (HIGH - LOW);
        for (let m = LOW; m <= HIGH; m++) {
          const tonic = state.scale && ((m - state.scale.tonic) % 12 + 12) % 12 === 0;
          if (inScale(m)) { g.fillStyle = tonic ? '#ffb4541f' : '#ffffff0a'; g.fillRect(left, y(m) - row / 2, w, row); }
        }
        for (let t = Math.max(0, Math.ceil(from)); t < Math.min(to, D.duration); t++) { g.fillStyle = '#ffffff12'; g.fillRect(x(t), top, 1, h - top); g.fillStyle = '#9a9ea8'; g.textAlign = 'left'; g.fillText(clockText(t).replace(/\.0$/, ''), x(t) + 3, tabTop - 17); }
        if (state.loop && state.phrase) { g.fillStyle = '#ffb45414'; g.fillRect(x(state.phrase.start), top, (state.phrase.end - state.phrase.start) * z, h); }

        if (state.mark) { const a = x(state.mark.start), b = x(state.mark.end); g.fillStyle = '#7fd4ff22'; g.fillRect(a, top, Math.max(2, b - a), h); g.fillStyle = '#7fd4ff'; g.fillRect(a - 1, top, 1.5, h); g.fillRect(b, top, 1.5, h); }

        // Tab lines
        const strings = state.fingering.strings.length, line = s => tabTop + (strings - 1 - s) * tabGap;
        for (let s = 0; s < strings; s++) { g.fillStyle = '#4a505c'; g.fillRect(left, line(s), w, 1); }

        let written = -Infinity;
        for (const n of notes) {
          if (n.t + n.d < from || n.t > to) continue;
          const c = color(n), active = state.t >= n.t && state.t < n.t + n.d;
          g.globalAlpha = n.doubtful ? 0.45 : 1;
          g.strokeStyle = c; g.lineWidth = active ? 5 : 3; g.lineJoin = 'round'; g.lineCap = 'round';
          g.beginPath(); n.curve.forEach((p, i) => { const px = x(n.t + (i + 0.5) / n.curve.length * n.d), py = y(p); i ? g.lineTo(px, py) : g.moveTo(px, py); }); g.stroke();
          if (n.bend) { g.setLineDash([2, 4]); g.lineWidth = 1; g.beginPath(); g.moveTo(x(n.t), y(n.m)); g.lineTo(x(n.t + n.d), y(n.m)); g.stroke(); g.setLineDash([]); }
          const caption = name(n.m) + (n.bend > 0.6 ? ' → ' + name(n.m + Math.round(n.bend)) : '');
          if (n.d * z > 22 && x(n.t) > written) { written = x(n.t) + g.measureText(caption).width + 4; g.fillStyle = c; g.textAlign = 'left'; g.fillText(caption, x(n.t), Math.min(bottom + 8, y(Math.min(n.m, ...n.curve)) + 13)); }

          const s = step(n), following = notes[n.i + 1] ? x(notes[n.i + 1].t) : Infinity;
          if (s) {
            const py = line(s.position.string), px = x(n.t), label = String(s.position.fret);
            g.font = (active ? '700 16px' : '600 13px') + ' system-ui'; g.textAlign = 'left';
            const tw = g.measureText(label).width;
            g.fillStyle = '#1c1f25'; g.globalAlpha = 1; g.fillRect(px - 1, py - 8, tw + 3, 17); g.globalAlpha = n.doubtful ? 0.55 : 1;
            g.fillStyle = active ? '#ffb454' : '#e8e6e1'; g.fillText(label, px, py + 1);
            if (n.seen && state.fingering.preference === 'natural') { g.fillStyle = '#5fc98a'; g.fillRect(px, py + 8, tw, 1.5); }
            g.font = '10px system-ui'; g.fillStyle = c; g.strokeStyle = c; g.lineWidth = 1.4;
            const end = x(n.t + n.d);
            for (const e of n.gestures) {
              const ex = Math.max(px + tw + 3, x(n.t + e.start));
              if ((e.kind === 'bend' || e.kind === 'prebend') && e.amount >= 0.6) {
                const tx = Math.min(Math.max(ex + 8, x(n.t + e.start + e.duration)), ex + 40);
                g.beginPath(); g.moveTo(px + tw + 2, py); g.quadraticCurveTo(tx, py, tx, py - 11); g.stroke();
                g.beginPath(); g.moveTo(tx - 3, py - 9); g.lineTo(tx, py - 14); g.lineTo(tx + 3, py - 9); g.fill();
                const q = Math.round(e.amount) / 2; if (tx + 6 < following) g.fillText(q === 1 ? 'full' : q === 0.5 ? '½' : q === 1.5 ? '1½' : String(q), tx + 4, py - 10);
              } else if (e.kind === 'vibrato') {
                g.beginPath(); for (let v = ex; v < x(n.t + e.start + e.duration); v += 2) { const vy = py - 10 + Math.sin(v / 2.4) * 2.4; v === ex ? g.moveTo(v, vy) : g.lineTo(v, vy); } g.stroke();
              } else if (e.kind === 'slide') { g.beginPath(); g.moveTo(px + tw + 2, py + 4); g.lineTo(Math.max(end, px + tw + 10), py - 4); g.stroke(); }
            }
            const prev = notes[n.i - 1], ps = prev && step(prev);
            if (n.legato && ps && ps.position.string === s.position.string && ps.position.fret !== s.position.fret) { const sx = x(prev.t) + 6; g.beginPath(); g.moveTo(sx, py - 9); g.quadraticCurveTo((sx + px) / 2, py - 16, px + 4, py - 9); g.stroke(); }
          }
          g.font = '11px system-ui'; g.globalAlpha = 1;
        }

        for (const n of candidates) {
          if (n.t + n.d < from || n.t > to) continue;
          g.strokeStyle = '#ff7ab8'; g.lineWidth = 2; g.setLineDash([3, 4]); g.lineCap = 'butt';
          g.beginPath(); n.curve.forEach((p, i) => { const px = x(n.t + (i + 0.5) / n.curve.length * n.d), py = y(p); i ? g.lineTo(px, py) : g.moveTo(px, py); }); g.stroke(); g.setLineDash([]);
          g.fillStyle = '#ff7ab8'; g.textAlign = 'left'; g.fillText(name(n.m) + '?', x(n.t), y(Math.max(...n.curve)) - 10);
        }

        for (const b of bass) { if (b.t + b.d < from || b.t > to) continue; g.fillStyle = '#5a6372'; g.fillRect(x(b.t), bassY - 9, Math.max(2, b.d * z - 1), 18); if (b.d * z > 15) { g.fillStyle = '#e8e6e1'; g.textAlign = 'left'; g.fillText(NAMES[b.m % 12], x(b.t) + 3, bassY + 1); } }

        g.fillStyle = '#1c1f25'; g.fillRect(0, 0, left, h); g.textAlign = 'right';
        // Home notes first, then whatever still fits between them.
        const isHome = m => ((m - state.scale.tonic) % 12 + 12) % 12 === 0, placed = [];
        if (state.scale) for (const m of Array.from({ length: HIGH - LOW + 1 }, (_, i) => LOW + i).filter(inScale).sort((a, b) => isHome(b) - isHome(a) || a - b)) { if (placed.some(p => Math.abs(y(p) - y(m)) < 12)) continue; placed.push(m); g.fillStyle = ((m - state.scale.tonic) % 12 + 12) % 12 === 0 ? '#ffb454' : '#9a9ea8'; g.fillText(name(m), left - 6, y(m)); }
        for (let s = 0; s < strings; s++) { g.fillStyle = COLORS[s]; g.fillText(NAMES[state.fingering.strings[s].value % 12], left - 6, line(s) + 1); }
        g.fillStyle = '#9a9ea8'; g.fillText('bass', left - 6, bassY + 1);
        g.fillStyle = '#ffb454'; g.fillRect(now - 1, top, 2, h - top - 6);
      };

      const neck = () => {
        const [g, w, h] = fit($('neck')), f = state.fingering, frets = f.frets, count = f.strings.length, left = 46, right = 14, top = 24, gap = (h - top - 34) / (count - 1);
        // Real fret spacing, eased a little so the high frets stay readable.
        const pos = k => { const real = (1 - 2 ** (-k / 12)) / (1 - 2 ** (-frets / 12)); return left + 26 + (w - left - right - 26) * (0.55 * real + 0.45 * k / frets); };
        const mid = k => k === 0 ? left + 10 : (pos(k - 1) + pos(k)) / 2, sy = s => top + (count - 1 - s) * gap;
        for (const k of [3, 5, 7, 9, 12, 15, 17, 19, 21]) { g.fillStyle = '#ffffff14'; g.beginPath(); if (k === 12) { g.arc(mid(k), top + gap * 1.5, 7, 0, 7); g.arc(mid(k), top + gap * 3.5, 7, 0, 7); } else g.arc(mid(k), top + gap * (count - 1) / 2, 7, 0, 7); g.fill(); }
        for (let k = 0; k <= frets; k++) { g.fillStyle = k ? '#555c69' : '#d8d3c6'; g.fillRect(pos(k) - (k ? 0 : 2), top - 4, k ? 1.5 : 4, gap * (count - 1) + 8); if (k) { g.fillStyle = '#9a9ea8'; g.font = '11px system-ui'; g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillText(k, mid(k), h - 12); } }
        for (let s = 0; s < count; s++) { g.fillStyle = '#8b8f98'; g.fillRect(left, sy(s) - (count - s) * 0.2, w - left - right, 0.8 + (count - s) * 0.4); g.fillStyle = COLORS[s]; g.textAlign = 'right'; g.fillText(name(f.strings[s].value), left - 8, sy(s)); }
        const dot = (s, k, fill, text, r = 10, ink = '#14161a') => { g.fillStyle = fill; g.beginPath(); g.arc(mid(k), sy(s), r, 0, 7); g.fill(); if (text) { g.fillStyle = ink; g.font = '600 10.5px system-ui'; g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillText(text, mid(k), sy(s) + 0.5); } };
        const current = noteAt(state.t), upcoming = notes.find(n => n.t > state.t), here = current || upcoming, p = state.loop && state.phrase || phraseAt(state.t);
        const st = here && step(here);
        if (st) { g.fillStyle = '#ffb45417'; const a = st.hand > 1 ? pos(st.hand - 1) : pos(0); g.fillRect(a, top - 14, pos(Math.min(frets, st.hand + 3)) - a, gap * (count - 1) + 28); }
        if (state.neck === 'scale' && state.scale) for (let s = 0; s < count; s++) for (let k = 0; k <= frets; k++) { const m = f.strings[s].value + k; if (inScale(m)) dot(s, k, degree(m) === '1' ? '#b98238' : '#4d5563', degree(m), 9, '#fff'); }
        if (state.neck === 'phrase') { const seen = new Set(); for (const n of notes) { const q = step(n); if (!q || n.t + n.d < p.start || n.t > p.end) continue; const key = q.position.string + ':' + q.position.fret; if (seen.has(key)) continue; seen.add(key); dot(q.position.string, q.position.fret, '#4d5563', NAMES[n.m % 12], 9, '#fff'); } }
        if (state.neck === 'places' && here) for (let s = 0; s < count; s++) { const k = here.m - f.strings[s].value; if (k >= 0 && k <= frets) dot(s, k, '#4d5563', NAMES[here.m % 12], 9, '#fff'); }
        if (upcoming && step(upcoming)) { const q = step(upcoming).position; g.strokeStyle = COLORS[q.string]; g.lineWidth = 2; g.beginPath(); g.arc(mid(q.fret), sy(q.string), 12.5, 0, 7); g.stroke(); }
        if (current && step(current)) {
          const q = step(current).position, push = Math.max(0, pitchAt(current, state.t) - current.m), lift = (q.string > 2 ? 1 : -1) * Math.min(push, 3.5) * gap * 0.22;
          if (push > 0.2) { g.strokeStyle = COLORS[q.string]; g.lineWidth = 2.5; g.beginPath(); g.moveTo(pos(0), sy(q.string)); g.lineTo(mid(q.fret), sy(q.string) + lift); g.lineTo(w - right, sy(q.string)); g.stroke(); }
          g.save(); g.translate(0, push > 0.2 ? lift : 0); dot(q.string, q.fret, COLORS[q.string], NAMES[current.m % 12], 13); g.restore();
          if (push > 0.35) { g.fillStyle = '#ffb454'; g.font = '700 13px system-ui'; g.textAlign = 'center'; g.fillText('↑ ' + push.toFixed(1), mid(q.fret), top - 12); }
        }
      };

      let shown = '';
      const label = () => {
        $('clock').textContent = clockText(state.t);
        const n = noteAt(state.t);
        let text = '';
        if (n) {
          const s = step(n), b = bass.filter(b => b.t <= state.t + 0.02).pop();
          text = `<b>${name(n.m)}</b>` + (s ? `, string ${state.fingering.strings.length - s.position.string} fret ${s.position.fret}` : '') + (state.scale ? `, degree ${degree(n.m + Math.round(n.bend))}` : '') + (b ? `, over ${NAMES[b.m % 12]} in the bass` : '');
          for (const e of n.gestures) text += e.kind === 'bend' ? `, bend to ${name(n.m + Math.round(e.amount))} in ${e.duration.toFixed(2)} s` : e.kind === 'prebend' ? `, struck bent to ${name(n.m + Math.round(e.amount))}` : e.kind === 'release' ? ', let down' : e.kind === 'vibrato' ? `, vibrato ${e.rate.toFixed(1)} per second, ${Math.round(e.depth)} cents wide` : `, slide to ${name(e.amount.value)}`;
          if (n.doubtful) text += ' (doubtful, check by ear)';
          if (n.seen && state.fingering.preference === 'natural') text += ', hand seen here';
        }
        if (text !== shown && (text || !state.playing)) { $('now').innerHTML = text; shown = text; }
      };

      const frame = () => {
        if (state.playing) {
          const nowWall = performance.now();
          // The audio clock advances in steps; run on between them.
          const next = state.t + (nowWall - wall) / 1000 * state.rate;
          wall = nowWall;
          if (silent) state.t = next;
          else { const heard = audio.currentTime - D.audioOffset; state.t = Math.abs(heard - next) > 0.06 ? heard : next + (heard - next) * 0.1; }
          if (state.loop && state.phrase && state.t > state.phrase.end + 0.15) seek(state.phrase.start - 0.15);
          if (state.t >= D.duration) { play(false); seek(0); }
        }
        voice(); overview(); roll(); neck(); label();
        requestAnimationFrame(frame);
      };

      const choose = () => { state.fingering = D.fingerings.find(f => f.tuning === $('tuning').value && f.preference === $('preference').value); };
      [...new Set(D.fingerings.map(f => f.tuning))].forEach(t => { const f = D.fingerings.find(f => f.tuning === t); $('tuning').add(new Option(t + ' (' + f.strings.map(s => NAMES[s.value % 12]).join(' ') + ')', t)); });
      [['natural', D.sightings.length ? 'as seen, or least movement' : 'least movement'], ['low', 'near the nut'], ['high', 'up the neck']].forEach(([v, l]) => $('preference').add(new Option(l, v)));
      D.keys.forEach((k, i) => $('scale').add(new Option(NAMES[k.scale.tonic.semitone] + ' ' + k.scale.mode + ', ' + Math.round(k.coverage * 100) + '% of the notes', i)));
      const scale = () => { const k = D.keys[$('scale').value]; state.scale = k ? { tonic: k.scale.tonic.semitone, mode: k.scale.mode } : null; };
      scale();
      const jump = by => { const p = phraseAt(state.t), i = phrases.indexOf(p), q = phrases[Math.min(phrases.length - 1, Math.max(0, by < 0 && state.t > p.start + 0.6 ? i : i + by))]; state.phrase = q; seek(q.start - 0.05); };
      const loop = () => { state.loop = !state.loop; state.phrase = state.mark && state.mark.end - state.mark.start > 0.05 ? state.mark : phraseAt(state.t); $('loop').setAttribute('aria-pressed', state.loop); };
      const speed = v => { state.rate = Math.min(1, Math.max(0.25, v)); $('speed').value = state.rate; $('rate').textContent = Math.round(state.rate * 100) + '%'; audio.playbackRate = state.rate; };

      $('about').textContent = (D.keys[0] ? NAMES[D.keys[0].scale.tonic.semitone] + ' ' + D.keys[0].scale.mode + ', ' : '') + notes.length + ' notes, ' + phrases.length + ' phrases, tuned ' + (D.detune >= 0 ? '+' : '') + Math.round(D.detune) + ' cents';
      $('play').onclick = () => play(!state.playing);
      $('speed').oninput = e => speed(+e.target.value);
      $('zoom').oninput = e => { state.zoom = +e.target.value; };
      $('source').onchange = pick;
      $('synth').onclick = () => { state.synth = !state.synth; $('synth').setAttribute('aria-pressed', state.synth); if (context) context.resume(); };
      $('loop').onclick = loop;
      $('previous').onclick = () => jump(-1);
      $('next').onclick = () => jump(1);
      $('tuning').onchange = $('preference').onchange = choose;
      $('scale').onchange = scale;
      $('neckmode').onchange = e => { state.neck = e.target.value; };
      $('overview').onclick = e => { seek(e.offsetX / $('overview').clientWidth * D.duration); state.phrase = phraseAt(state.t); };

      // Marking: a note or a stretch, to copy with its exact times.
      const exact = t => { t = Math.round(Math.max(0, t + D.origin) * 1000); return Math.floor(t / 60000) + ':' + String(Math.floor(t % 60000 / 1000)).padStart(2, '0') + '.' + String(t % 1000).padStart(3, '0'); };
      const inside = (n, m) => n.t < m.end - 0.001 && n.t + n.d > m.start + 0.001;
      const mark = (a, b) => {
        state.mark = a === null ? null : { start: Math.max(0, Math.min(a, b)), end: Math.min(D.duration, Math.max(a, b)) };
        const m = state.mark, found = m ? notes.filter(n => inside(n, m)) : [];
        $('marked').textContent = !m ? 'Click a note to mark it.' : 'Marked ' + exact(m.start) + ' to ' + exact(m.end) + ', ' + (found.length === 1 ? 'note ' + (found[0].i + 1) + ', ' + name(found[0].m) : found.length ? 'notes ' + (found[0].i + 1) + ' to ' + (found[found.length - 1].i + 1) : 'no notes');
        $('copy').disabled = $('clear').disabled = !m;
        $('copy').textContent = 'Copy';
      };
      const markText = () => {
        const m = state.mark, f = state.fingering;
        const gesture = e => ({ bend: () => 'bend +' + e.amount.toFixed(2), prebend: () => 'prebend +' + e.amount.toFixed(2), release: () => 'release to +' + e.amount.toFixed(2), vibrato: () => 'vibrato ' + e.rate.toFixed(1) + ' Hz ' + Math.round(e.depth) + ' cents', slide: () => 'slide to ' + name(e.amount.value) })[e.kind]() + ' at +' + e.start.toFixed(3) + ' s for ' + e.duration.toFixed(3) + ' s';
        const place = n => { const s = step(n); return s ? 'string ' + (f.strings.length - s.position.string) + ' fret ' + s.position.fret + (n.seen && f.preference === 'natural' ? ' (hand seen)' : '') : 'no place'; };
        const link = location.href.split('#')[0] + '#' + m.start.toFixed(3) + '-' + m.end.toFixed(3);
        const heard = notes.filter(n => inside(n, m)), under = bass.filter(n => inside(n, m));
        return [
          D.title + ', ' + exact(m.start) + ' to ' + exact(m.end) + ' (' + m.start.toFixed(3) + ' to ' + m.end.toFixed(3) + ' s in the solo)',
          link,
          'Fingering: ' + f.tuning + ', ' + f.preference,
          ...(heard.length ? heard.map(n => ['note ' + (n.i + 1), exact(n.t), n.d.toFixed(3) + ' s', name(n.m), place(n), n.legato ? 'legato' : 'picked', ...n.gestures.map(gesture), 'evidence ' + n.strength.toFixed(2), ...(n.agreement == null ? [] : ['agreement ' + Math.round(n.agreement * 100) + '%'])].join(' | ')) : ['no notes']),
          ...candidates.filter(n => inside(n, m)).map(n => ['maybe missing', exact(n.t), n.d.toFixed(3) + ' s', name(n.m), 'agreement ' + Math.round(n.agreement * 100) + '%'].join(' | ')),
          ...(under.length ? ['Bass: ' + under.map(n => NAMES[n.m % 12] + ' ' + exact(n.t)).join(', ')] : []),
        ].join('\n');
      };
      const copied = () => { $('copy').textContent = 'Copied'; };
      const copy = async () => {
        if (!state.mark) return;
        try { await navigator.clipboard.writeText(markText()); copied(); }
        catch { document.execCommand('copy'); }
      };
      // Also ⌘C, unless text on the page is selected.
      document.addEventListener('copy', e => {
        if (!state.mark || String(getSelection()) || e.target.matches && e.target.matches('input, textarea')) return;
        e.clipboardData.setData('text/plain', markText()); e.preventDefault(); copied();
      });
      const timeAt = e => state.t + (e.offsetX - view.now) / view.z;
      const noteUnder = e => {
        if (!view || e.offsetX < view.left) return null;
        const t = timeAt(e), slack = 6 / view.z;
        let best = null, nearest = 10;
        for (const n of notes) {
          const s = step(n), off = Math.max(n.t - t, t - n.t - n.d, 0);
          if (off <= slack) { const d = Math.abs(e.offsetY - view.y(pitchAt(n, t))) + off * view.z / 2; if (d < nearest) { nearest = d; best = n; } }
          // A fret number is wider than a short note.
          if (s && t > n.t - slack && t < Math.max(n.t + n.d, n.t + 18 / view.z)) { const d = Math.abs(e.offsetY - view.line(s.position.string)) + (t > n.t + n.d ? 1 : 0); if (d < nearest) { nearest = d; best = n; } }
        }
        return best;
      };
      const marking = on => { state.marking = on; $('mark').setAttribute('aria-pressed', on); $('roll').classList.toggle('marking', on); };
      let grab = null;
      $('roll').onpointerdown = e => {
        if (e.button) return;
        const marks = state.marking || e.shiftKey;
        // The map stands still while a stretch is marked.
        if (marks && state.playing) play(false);
        grab = { x: e.clientX, t: state.t, at: timeAt(e), marks, moved: false };
        $('roll').setPointerCapture(e.pointerId);
        if (!marks) $('roll').classList.add('drag');
      };
      $('roll').onpointermove = e => {
        if (!grab) return;
        if (Math.abs(e.clientX - grab.x) > 3) grab.moved = true;
        if (!grab.moved) return;
        if (grab.marks) mark(grab.at, timeAt(e)); else seek(grab.t - (e.clientX - grab.x) / state.zoom);
      };
      $('roll').onpointerup = e => {
        if (grab && !grab.moved) {
          const n = noteUnder(e), m = state.mark;
          if (n && e.shiftKey && m) mark(Math.min(m.start, n.t), Math.max(m.end, n.t + n.d));
          else if (n) mark(n.t, n.t + n.d);
          else mark(null);
        }
        grab = null; $('roll').classList.remove('drag');
      };
      $('roll').onpointercancel = () => { grab = null; $('roll').classList.remove('drag'); };
      // Shift would select the page's text up to here.
      $('roll').onmousedown = e => { if (e.shiftKey) e.preventDefault(); };
      $('mark').onclick = () => marking(!state.marking);
      $('copy').onclick = copy;
      $('clear').onclick = () => mark(null);
      const rewind = () => { seek(0); state.phrase = phraseAt(0); };
      $('rewind').onclick = rewind;
      // Give the keys back to the player once a choice is made.
      for (const s of document.querySelectorAll('.solo select')) s.addEventListener('change', () => s.blur());
      addEventListener('keydown', e => {
        if (e.target.matches('select, textarea, [contenteditable], input:not([type=range])') || e.metaKey || e.ctrlKey || e.altKey) return;
        if (e.key === ' ') { if (e.target.tagName === 'BUTTON') e.target.blur(); play(!state.playing); }
        else if (e.target.tagName === 'INPUT') return;
        else if (e.key === 'ArrowLeft') seek(state.t - 0.5);
        else if (e.key === 'ArrowRight') seek(state.t + 0.5);
        else if (e.key === 'Home') rewind();
        else if (e.key === 'm' || e.key === 'M') marking(!state.marking);
        else if (e.key === 'Escape' && state.mark) mark(null);
        else if (e.key === 'l' || e.key === 'L') loop();
        else if (e.key === '[') speed(state.rate - 0.05);
        else if (e.key === ']') speed(state.rate + 0.05);
        else return;
        e.preventDefault();
      });
      // `#12.3` is a moment, `#12.3-14.8` a marked stretch.
      const start = () => { const at = /^#(\d+(?:\.\d+)?)(?:-(\d+(?:\.\d+)?))?$/.exec(location.hash); if (!at) return; if (at[2]) mark(+at[1], +at[2]); seek(+at[1]); state.phrase = phraseAt(state.t); };
      addEventListener('hashchange', start);
      start();
      if (D.audio.length) pick();
      frame();
    })();
    """#
}
