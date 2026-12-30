extension SoloPage {
    /// Scoped to the page's own parts, so it can stand inside another page.
    public static let style = #"""
    .solo { color-scheme:dark; --bg:#14161a; --panel:#1c1f25; --line:#333842; --text:#e8e6e1; --dim:#9a9ea8; --mark:#ffb454; padding:14px 18px 18px; background:var(--bg); color:var(--text); font:15px/1.45 system-ui,sans-serif; border-radius:12px; }
    .solo, .solo * { box-sizing:border-box; }
    .solo #solo-about { margin:0; color:var(--dim); }
    .solo__bar { display:flex; flex-wrap:wrap; gap:10px 18px; align-items:center; margin:14px 0 10px; }
    .solo__bar label { display:inline-flex; gap:7px; align-items:center; color:var(--dim); }
    .solo button, .solo select { font:inherit; color:var(--text); background:var(--panel); border:1px solid var(--line); border-radius:6px; padding:6px 11px; cursor:pointer; max-width:100%; }
    .solo button:hover, .solo select:hover { border-color:var(--dim); }
    .solo button:focus-visible, .solo select:focus-visible, .solo input:focus-visible, .solo canvas:focus-visible { outline:2px solid var(--mark); outline-offset:2px; }
    .solo #solo-play { min-width:84px; background:var(--mark); color:#1b1303; border-color:var(--mark); font-weight:650; }
    .solo button[aria-pressed=true] { border-color:var(--mark); color:var(--mark); }
    #solo-clock { font-variant-numeric:tabular-nums; min-width:76px; }
    #solo-speed { width:120px; } .solo input[type=range] { accent-color:var(--mark); }
    .solo canvas { display:block; width:100%; background:var(--panel); border-radius:8px; margin-top:8px; }
    #solo-overview { cursor:pointer; } #solo-roll { cursor:grab; touch-action:pan-y; } #solo-roll.drag { cursor:grabbing; }
    .solo #solo-now { min-height:1.5em; margin:10px 0 0; font-variant-numeric:tabular-nums; }
    .solo__marked { display:flex; flex-wrap:wrap; gap:8px 12px; align-items:center; min-height:38px; margin-top:4px; color:var(--dim); font-variant-numeric:tabular-nums; }
    .solo button:disabled { visibility:hidden; }
    .solo #solo-rewind { display:inline-flex; align-items:center; align-self:stretch; }
    #solo-roll.marking { cursor:crosshair; }
    #solo-now b { color:var(--mark); }
    .solo .solo__hint { color:var(--dim); font-size:13px; margin:12px 0 0; max-width:95ch; }
    """#

    static let controls = #"""
    <div class="solo__bar">
      <button id="solo-play">Play</button>
      <span id="solo-clock"></span>
      <label>Speed <input id="solo-speed" type="range" min="0.25" max="1" step="0.05" value="1"><span id="solo-rate">100%</span></label>
      <label>Listen to <select id="solo-source"></select></label>
      <button id="solo-synth" aria-pressed="false">Synth voice</button>
      <button id="solo-loop" aria-pressed="false">Loop phrase</button>
      <button id="solo-rewind" aria-label="Back to the start" title="Back to the start (Home)"><svg viewBox="0 0 16 16" width="14" height="14" aria-hidden="true"><path d="M3 3h2v10H3zM14 3v10L6 8z" fill="currentColor"/></svg></button>
      <button id="solo-previous" aria-label="Previous phrase">Previous</button>
      <button id="solo-next" aria-label="Next phrase">Next</button>
      <button id="solo-mark" aria-pressed="false" title="Drag over the map to mark a stretch (M)">Mark</button>
    </div>
    <canvas id="solo-overview" height="54" aria-label="Phrases of the solo"></canvas>
    <canvas id="solo-roll" height="560" tabindex="0" aria-label="Pitch map with tab"></canvas>
    <p id="solo-now" aria-live="off"></p>
    <div class="solo__marked"><span id="solo-marked">Click a note to mark it.</span> <button id="solo-copy" disabled>Copy</button> <button id="solo-clear" disabled>Clear</button></div>
    <div class="solo__bar">
      <label>Tuning <select id="solo-tuning"></select></label>
      <label>Hand position <select id="solo-preference"></select></label>
      <label>Scale <select id="solo-scale"></select></label>
      <label>Neck shows <select id="solo-neckmode"><option value="phrase">this phrase</option><option value="scale">scale</option><option value="places">every place for the note</option></select></label>
      <label>Zoom <input id="solo-zoom" type="range" min="60" max="420" value="190"></label>
    </div>
    <canvas id="solo-neck" height="230" aria-label="Guitar neck"></canvas>
    <p class="solo__hint">Space plays, the arrow keys move, Home goes to the start, L loops the phrase or the marked stretch, [ and ] change speed. Drag the map to move through it. Click a note to mark it; with Mark on, or Shift held, drag to mark a stretch, and Shift-click to extend it. Copy takes its exact times and notes along. Pitches come from the recording; which string and fret was used does not, so the fingering is a proposal chosen for the least hand movement. Faint notes are doubtful: check those by ear. A green line under a fret number means the hand was seen there on video. A dashed pink line with a question mark may be a missing note.</p>
    """#
}
