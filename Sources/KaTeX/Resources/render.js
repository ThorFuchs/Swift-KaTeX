// One script for both engines: the WebKit page (artwork) and the JavaScriptCore context
// (HTML and MathML strings). Top-level code must not touch the DOM; only renderTeXBatch does.
'use strict';

// JavaScriptCore has no console; KaTeX's strict: 'warn' writes to it.
if (typeof console === 'undefined') {
  globalThis.console = { log() {}, warn() {}, error() {} };
}

// The single place that turns KaTeXOptions into KaTeX settings. A fresh macro table per
// call keeps \gdef and \global\def from leaking into later formulas.
function katexOptions(display, output, options) {
  const o = options || {};
  const macros = {};
  if (o.macros) {
    for (const name of Object.keys(o.macros)) { macros[name] = String(o.macros[name]); }
  }
  return {
    displayMode: display === true,
    output: output,
    throwOnError: true,
    trust: o.trust === true,
    strict: (o.strict === 'warn' || o.strict === 'error') ? o.strict : 'ignore',
    maxSize: typeof o.maxSize === 'number' ? o.maxSize : 50,
    maxExpand: typeof o.maxExpand === 'number' ? o.maxExpand : 1000,
    macros: macros,
  };
}

// A KaTeX ParseError carries the UTF-16 offset of the offending token as `position`.
function parseFailure(e) {
  const result = { error: String(e && e.message ? e.message : e) };
  if (e && typeof e.position === 'number') { result.position = e.position; }
  return result;
}

// Strings without layout: HTML ('htmlAndMathml') or MathML ('mathml'). Called with arguments only.
globalThis.katexToString = function (tex, display, output, options) {
  let markup;
  try {
    markup = katex.renderToString(tex, katexOptions(display, output, options));
  } catch (e) {
    return parseFailure(e);
  }
  if (output !== 'mathml') { return { markup: markup }; }
  const start = markup.indexOf('<math');
  const end = markup.lastIndexOf('</math>');
  if (start < 0 || end < start) { return { failure: 'no MathML in the result' }; }
  return { markup: markup.slice(start, end + '</math>'.length) };
};

// KaTeX fonts load lazily; a PDF made before they arrive misses glyphs. Load every face first.
const katexFaces = ['KaTeX_AMS', 'KaTeX_Caligraphic', 'KaTeX_Fraktur', 'KaTeX_Main', 'KaTeX_Math', 'KaTeX_SansSerif',
  'KaTeX_Script', 'KaTeX_Size1', 'KaTeX_Size2', 'KaTeX_Size3', 'KaTeX_Size4', 'KaTeX_Typewriter'];
let fontsLoaded = null;
function loadFonts() {
  if (!fontsLoaded) {
    const loads = [];
    for (const f of katexFaces) {
      for (const style of ['', 'italic ', 'bold ', 'italic bold ']) { loads.push(document.fonts.load(style + '16px "' + f + '"', 'x')); }
    }
    fontsLoaded = Promise.allSettled(loads);
  }
  return fontsLoaded;
}

// Lays out every item at fontPx, one row each, and measures them in one round trip.
// Items are { tex, display, color, options }; the colour is a normalized CSS rgba() string.
// Metrics are unrounded CSS pixels; the caller pads the PDF rectangle.
globalThis.renderTeXBatch = async function (items, fontPx) {
  await loadFonts();
  const root = document.getElementById('root');
  root.textContent = '';
  root.style.fontSize = fontPx + 'px';
  const entries = items.map(function (item) {
    const row = document.createElement('div');
    row.className = 'row';
    const box = document.createElement('span');
    box.className = 'box';
    box.style.color = item.color;
    const host = document.createElement('span');
    try {
      katex.render(item.tex, host, katexOptions(item.display, 'html', item.options));
    } catch (e) {
      return { failure: parseFailure(e) };
    }
    box.appendChild(host);
    const marker = document.createElement('span');
    marker.className = 'marker';
    box.appendChild(marker);
    row.appendChild(box);
    root.appendChild(row);
    return { box: box, marker: marker };
  });
  void root.offsetWidth; // force layout so any remaining face starts loading
  await document.fonts.ready;
  const results = entries.map(function (entry) {
    if (entry.failure) { return entry.failure; }
    const r = entry.box.getBoundingClientRect();
    const m = entry.marker.getBoundingClientRect();
    return { x: r.left + window.scrollX, y: r.top + window.scrollY, width: r.width, height: r.height, baseline: m.top - r.top };
  });
  return { results: results };
};

// Loads every font face ahead of the first formula. Called with arguments only.
globalThis.prewarmKaTeX = async function () {
  await loadFonts();
  return { ready: true };
};
