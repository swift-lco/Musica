extension SoloPage {
    static let style = #"""
    :root { color-scheme: dark; --bg:#14161a; --panel:#1c1f25; --line:#333842; --text:#e8e6e1; --dim:#9a9ea8; --mark:#ffb454; }
    * { box-sizing:border-box; }
    body { margin:0 auto; padding:18px 22px 40px; max-width:1500px; background:var(--bg); color:var(--text); font:15px/1.45 system-ui,sans-serif; }
    header { display:flex; flex-wrap:wrap; gap:4px 20px; align-items:baseline; }
    h1 { font-size:21px; margin:0; font-weight:650; }
    #about { margin:0; color:var(--dim); }
    .bar { display:flex; flex-wrap:wrap; gap:10px 18px; align-items:center; margin:14px 0 10px; }
    .bar label { display:inline-flex; gap:7px; align-items:center; color:var(--dim); }
    button, select { font:inherit; color:var(--text); background:var(--panel); border:1px solid var(--line); border-radius:6px; padding:6px 11px; cursor:pointer; }
    button:hover, select:hover { border-color:var(--dim); }
    button:focus-visible, select:focus-visible, input:focus-visible, canvas:focus-visible { outline:2px solid var(--mark); outline-offset:2px; }
    #play { min-width:84px; background:var(--mark); color:#1b1303; border-color:var(--mark); font-weight:650; }
    button[aria-pressed=true] { border-color:var(--mark); color:var(--mark); }
    #clock { font-variant-numeric:tabular-nums; min-width:76px; }
    #speed { width:120px; accent-color:var(--mark); }
    canvas { display:block; width:100%; background:var(--panel); border-radius:8px; margin-top:8px; }
    #overview { cursor:pointer; } #roll { cursor:grab; touch-action:pan-y; } #roll.drag { cursor:grabbing; }
    #now { min-height:1.5em; margin:10px 0 0; font-variant-numeric:tabular-nums; }
    #now b { color:var(--mark); }
    .hint { color:var(--dim); font-size:13px; margin:12px 0 0; max-width:95ch; }
    """#

    static let controls = #"""
    <div class="bar">
      <button id="play">Play</button>
      <span id="clock"></span>
      <label>Speed <input id="speed" type="range" min="0.25" max="1" step="0.05" value="1"><span id="rate">100%</span></label>
      <label>Listen to <select id="source"></select></label>
      <button id="synth" aria-pressed="false">Synth voice</button>
      <button id="loop" aria-pressed="false">Loop phrase</button>
      <button id="previous" aria-label="Previous phrase">Previous</button>
      <button id="next" aria-label="Next phrase">Next</button>
    </div>
    <canvas id="overview" height="54" aria-label="Phrases of the solo"></canvas>
    <canvas id="roll" height="560" tabindex="0" aria-label="Pitch map with tab"></canvas>
    <p id="now" aria-live="off"></p>
    <div class="bar">
      <label>Tuning <select id="tuning"></select></label>
      <label>Hand position <select id="preference"></select></label>
      <label>Scale <select id="scale"></select></label>
      <label>Neck shows <select id="neckmode"><option value="phrase">this phrase</option><option value="scale">scale</option><option value="places">every place for the note</option></select></label>
      <label>Zoom <input id="zoom" type="range" min="60" max="420" value="190"></label>
    </div>
    <canvas id="neck" height="230" aria-label="Guitar neck"></canvas>
    <p class="hint">Space plays, the arrow keys move, L loops the phrase, [ and ] change speed. Drag the map to move through it. Pitches come from the recording; which string and fret was used does not, so the fingering is a proposal chosen for the least hand movement. Faint notes had weak evidence: check those by ear.</p>
    """#
}
