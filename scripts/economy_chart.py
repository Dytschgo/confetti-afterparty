"""Offline views of the economy report. All routes and counterfactuals come from the CLI."""

import json


def render(report: dict) -> str:
    """Return one standalone document. Omit the raw transaction log from the inline copy."""
    if type(report["schema_version"]) is not int or report["schema_version"] != 2:
        raise ValueError("Unsupported economy report schema")
    cash = report["cash"]
    lines = [{k: v for k, v in line.items() if k != "events"} for line in cash["lines"]]
    data = dict(report, cash=dict(cash, lines=lines))
    payload = json.dumps(data, separators=(",", ":"), allow_nan=False)
    # HTML parses script end tags even inside inert JSON strings. Keep all
    # game-supplied text out of both the HTML tokenizer and executable JS.
    payload = payload.replace("<", r"\u003c").replace(">", r"\u003e").replace("&", r"\u0026")
    return _DOCUMENT.replace("__REPORT__", payload)


_DOCUMENT = r"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="color-scheme" content="light dark">
<title>Confetti Afterparty · Skill points and equipment</title>
<style>
:root {
  --ink:var(--foreground, CanvasText);
  --paper:var(--background, Canvas);
  --quiet:color-mix(in srgb, var(--ink) 71%, var(--paper));
  --hair:var(--border, color-mix(in srgb, var(--ink) 16%, transparent));
  --choice:var(--chart-2, var(--viz-series-1, light-dark(#00736d,#37d5bc)));
  --other:var(--chart-4, var(--viz-series-2, light-dark(#8045bd,#c7a1f4)));
  --target:var(--chart-3, var(--viz-series-3, light-dark(#b96600,#f5bc52)));
  --good:color-mix(in srgb, var(--success,var(--choice)) 58%, var(--ink));
  --bad:color-mix(in srgb, var(--destructive,light-dark(#c33,#ff7171)) 70%, var(--ink));
}
body {color:var(--ink); font:var(--font-size-base,14px)/1.42 var(--font-sans,system-ui,sans-serif)}
main {max-width:960px; margin:auto; overflow-wrap:anywhere; font-variant-numeric:tabular-nums}
* {box-sizing:border-box}
h1,h2,h3,p,ul {margin:0}
h1,h2 {font-size:1.32em; line-height:1.25; letter-spacing:-.02em; font-weight:650}
h3 {font-size:1.07em; font-weight:620; margin:0 0 5px}
.views {display:flex; gap:4px; margin-bottom:14px}
.views button {min-width:0; font:inherit; color:inherit; background:transparent; font-weight:500;
  padding:7px 13px; border:0; border-radius:var(--radius,8px)}
.views button[aria-pressed="true"] {background:var(--primary,var(--ink));
  color:var(--primary-foreground,var(--paper)); font-weight:650}
.sub {margin-top:5px; color:var(--quiet); font-size:.93em}
#measurement {margin-bottom:12px; font-size:.94em}
#gear-summary {font-weight:400}
.pair {display:grid; grid-template-columns:repeat(2,minmax(0,1fr)); gap:10px 22px; margin-top:14px}
.fields {gap:9px 14px; margin:11px 0}
.form-label {font-size:.91em; color:var(--quiet); display:grid; gap:4px; min-width:0}
select {width:100%; min-width:0; max-width:100%; font:inherit; font-size:1.08em; color:var(--ink);
  border:1px solid var(--hair); padding:6px 8px; border-radius:var(--radius,8px);
  background-color:var(--card,Canvas)}
.summary {display:flex; align-items:baseline; gap:6px 22px; flex-wrap:wrap; margin:9px 0}
.summary span {display:inline-flex; align-items:baseline; gap:6px; flex-wrap:wrap}
.summary strong {font-size:1.22em; font-weight:620}
.summary small {color:var(--quiet); font-size:.91em}
.legend {display:flex; gap:4px 18px; flex-wrap:wrap; font-size:.9em; margin:12px 0 3px}
.legend span {display:flex; gap:6px; align-items:center}
.legend span::before {content:""; width:22px; flex:none; border-top:3px solid var(--choice)}
.legend span:nth-child(2)::before {border-top:2px dashed var(--other)}
.legend span:nth-child(3)::before {border-top:2px dotted var(--target)}
.plot {display:block; width:100%; height:225px; font-size:12px; touch-action:pan-y}
.readout {display:flex; align-items:center; flex-wrap:wrap; gap:5px 12px; font-size:.94em}
.readout label {display:flex; align-items:center; gap:8px; max-width:100%}
.readout select {width:auto; flex:1; max-width:210px}
.readout output {flex:1 1 210px}
table {border-collapse:collapse; width:100%; font-size:.93em; line-height:1.26}
th,td {text-align:right; padding:5px 4px; border-bottom:1px solid var(--hair); font-weight:400}
th:first-child,td:first-child {padding-left:0; text-align:left}
th:last-child,td:last-child {padding-right:0}
thead th {color:var(--quiet); font-size:.94em; font-weight:500; vertical-align:bottom; overflow-wrap:normal}
tbody tr:last-child > * {border:0}
.selected {background:color-mix(in srgb,var(--choice) 10%,transparent)}
.selected th,.selected td {font-weight:600}
.positive {color:var(--good)}
.negative {color:var(--bad)}
.positive,.negative {font-weight:550}
.mt {margin-top:15px}
.bar {display:block; position:relative; height:8px; background:color-mix(in srgb,var(--ink) 7%,transparent)}
.bar i {display:block; position:absolute; height:8px; background:var(--choice)}
.bar .deficit {background:var(--bad)}
.bar .optional {background:var(--other)}
.bar-cell {width:22%}
.money-bar {width:20%}
#builds td,#timing td,.cash td,#repriced td:not(:last-child) {white-space:nowrap}
#scenarios td,#sources td,#limits td {white-space:nowrap}
.change {white-space:nowrap; font-size:.95em}
.cash td:last-child {white-space:normal}
.cash td:last-child,#builds td:last-child {min-width:5em}
#repriced small {font:inherit; color:var(--quiet)}
#minimum td:nth-last-child(-n+2),#cap-result td:nth-child(2),#cap-result td:nth-child(3) {white-space:nowrap}
.cash-choice span {min-width:0}
.cash-choice {display:flex; align-items:center; gap:6px}
input {margin:0; accent-color:var(--choice); flex:none}
details {margin-top:10px; font-size:.94em}
summary {font-weight:550; padding:4px 0}
li + li {margin-top:4px}
ul {padding:5px 0 0 1.35em}
.narrow {display:none}
@media(min-width:980px) {main {margin-block:28px}}
@media(max-width:640px) {
  .pair {grid-template-columns:minmax(0,1fr)}
  .summary {display:grid; grid-template-columns:repeat(auto-fit,minmax(90px,1fr)); align-items:start; gap:7px}
  .summary > span {display:grid; gap:0}
  .summary small {font-size:.87em}
  .summary strong {font-size:1.12em}
  .change {display:block}
  .wide {display:none}
  .narrow {display:block}
  .cash th:first-child {width:39%}
  .cash td:last-child {width:25%}
  .cash .bar {margin-top:5px}
  table {font-size:.9em}
  td,th {padding:6px 3px}
  #repriced th:first-child {width:38%}
  #repriced small {white-space:nowrap}
  .legend {gap:4px 12px}
  .legend span::before {width:17px}
  .readout label, .readout select {width:100%; max-width:none}
}
@media(pointer:coarse) {
  select,summary,.cash-choice,.views button {min-height:44px}
  select {font-size:16px}
  summary {align-content:center}
}
</style>
</head>
<body>
<main id="economy">
<noscript>Enable JavaScript to compare the captured economy routes.</noscript>
<div class="views" role="group" aria-label="Economy report">
  <button type="button" aria-controls="skills-view" aria-pressed="true">Skill points</button>
  <button type="button" aria-controls="cash-view" aria-pressed="false">Cash &amp; equipment</button>
</div>
<aside id="measurement" hidden>
  <strong>Balance experiment</strong>
  <ul id="measurement-notes"></ul>
</aside>
<section id="skills-view" aria-labelledby="sp-title">
  <h1 id="sp-title">Skill points by checkpoint</h1>
  <div class="pair fields">
    <label class="form-label">Route or reward change<select id="route"></select></label>
    <label class="form-label">Build to save for<select id="goal"></select></label>
  </div>
  <div class="summary" aria-live="polite" id="totals"></div>
  <p class="sub" id="route-description"></p>
  <div class="legend"><span id="chosen"></span><span id="reference"></span><span id="price"></span></div>
  <svg id="sp-plot" class="plot" role="img" aria-label="Cumulative skill points in door order"></svg>
  <div class="readout">
    <label>Through <select id="checkpoint"></select></label>
    <output id="point" aria-live="polite"></output>
  </div>
  <p id="gains" class="sub"></p>
  <h3 class="mt">What you can spend before the first fight</h3>
  <table id="timing" aria-label="Skill points by percentage of the Works swept"></table>
  <p class="sub">Each build starts from scratch. The detonator grants any missing Works SP as the arena opens, in time for a retry.</p>
  <div class="pair">
    <div>
      <h3>Where the points come from</h3>
      <table id="sources" aria-label="Skill points earned through the first victory"></table>
      <p class="sub">All SP includes every reward at current rates.</p>
      <details><summary>Current reward rules</summary><ul id="rules"></ul></details>
    </div>
    <div>
      <h3>When you can afford each build</h3>
      <table id="builds" aria-label="Separate build budgets and earliest affordable checkpoints"></table>
      <p class="sub">The cheapest max kit uses neighboring actives and their linked passives.</p>
      <details id="bill"><summary>Upgrades in the selected build</summary>
        <p class="sub" id="build-description"></p>
        <table id="skills" aria-label="Skill purchases in this build"></table>
        <table class="mt" id="loadouts" aria-label="Cost distribution for maxed boss loadouts"></table>
      </details>
    </div>
  </div>
  <div id="rewards">
    <h3 class="mt">How reward changes affect the budget</h3>
    <p class="sub">Fresh campaigns only. Changing starting SP or later rewards can invalidate existing saves without migration, even if total SP stays the same. Parentheses show the SP change for the same route.</p>
    <table id="changes" aria-label="Skill points under proposed rewards"></table>
  </div>
  <details><summary>Compare every route under current rules</summary>
    <table id="scenarios" aria-label="Skill point budgets by route"></table>
    <p class="sub" id="arcade"></p>
  </details>
  <details id="mix"><summary>Try a mix of wins and collections</summary>
    <p class="sub" id="mix-rules"></p>
    <div class="pair fields">
      <label class="form-label">First wins<select id="wins"></select></label>
      <label class="form-label">Completed sets<select id="sets"></select></label>
    </div>
    <div class="summary" aria-live="polite" id="mix-totals"></div>
    <p class="sub" id="mix-note"></p>
    <details id="frontier"><summary>Minimum wins to finish the full tree</summary>
      <p class="sub" id="frontier-note"></p><table id="limits" aria-label="Minimum wins by completed sets"></table>
    </details>
  </details>
</section>
<section id="cash-view" aria-labelledby="cash-title" hidden>
  <h2 id="cash-title">Cash and equipment after a full sweep</h2>
  <p class="sub" id="cash-scope"></p>
  <table class="cash" id="strategies" aria-label="Equipment strategies at full clear"></table>
  <h3 class="mt">Equipment purchases by room end</h3>
  <div class="legend"><span id="strategy"></span><span id="peer"></span><span id="kit"></span></div>
  <svg id="cash-plot" class="plot" role="img" aria-label="Cumulative purchases in door order"></svg>
  <div class="readout">
    <label>Shop stop <select id="stop"></select></label>
    <output id="shopping" aria-live="polite"></output>
  </div>
  <p class="sub" id="receipt"></p>
  <details id="gear">
    <summary>Fitted equipment <span class="sub" id="gear-summary" aria-live="polite"></span></summary>
    <p class="sub" id="gear-note"></p>
    <table id="gear-levels" aria-label="Equipment at the selected checkpoint"></table>
  </details>
  <div id="income">
    <h3 class="mt">Which Luck and Tip Jar limits fund both boss aids?</h3>
    <p class="sub" id="income-scope"></p>
    <table id="minimum" aria-label="Lowest income upgrade cost by Works checkpoint"></table>
    <details>
      <summary>Test other Luck and Tip Jar limits</summary>
      <div class="pair fields">
        <label class="form-label">Luck limit<select id="luck"></select></label>
        <label class="form-label">Tip Jar limit<select id="tips"></select></label>
      </div>
      <div aria-live="polite">
        <table id="cap-result" aria-label="Observed results with these income limits"></table>
      </div>
    </details>
  </div>
  <div id="stress">
    <h3 class="mt">What if prices change?</h3>
    <p class="sub">Income and purchase order stay fixed. The margin compares full-sweep earnings with all gear. A missed payment stops the route. Lower prices cannot add purchases the shopper skipped.</p>
    <table id="repriced" aria-label="Projected equipment cost and first blocked purchase"></table>
  </div>
  <details id="prices"><summary>Equipment prices and optional costs</summary>
    <div class="pair">
      <table id="tracks" aria-label="All purchases on each equipment track"></table>
      <div>
        <table id="extras" aria-label="Optional purchases outside the equipment budget"></table>
        <p class="sub">Optional purchases have their own unlock requirements. The equipment totals exclude them.</p>
      </div>
    </div>
  </details>
</section>
<details id="assumptions"><summary>Simulation assumptions and source</summary>
  <ul id="notes"></ul><p class="sub" id="source"></p>
</details>
</main>
<script type="application/json" id="report">__REPORT__</script>
<script>
(() => {
'use strict';
const root = document.getElementById('economy');
const el = id => root.querySelector('#' + id);
const {sp, cash, source, notes, measurement_notes: warnings = []} =
  JSON.parse(document.getElementById('report').textContent);
const views = root.querySelectorAll('.views button');
for (const button of views) {
  button.onclick = () => {
    for (const item of views) {
      item.setAttribute('aria-pressed', String(item === button));
      el(item.getAttribute('aria-controls')).hidden = item !== button;
    }
  };
}
const number = value => value.toLocaleString('en-US');
const sign = value => value > 0 ? '+' : value < 0 ? '−' : '';
const signed = value => sign(value) + number(Math.abs(value));
const dollars = value => (value < 0 ? '−' : '') + '$' + number(Math.abs(value));
const direction = value => value > 0 ? 'positive' : value < 0 ? 'negative' : '';
function node(tag, content = '', className = '') {
  const item = document.createElement(tag);
  item.className = className;
  item.append(content);
  return item;
}
function table(id, headings) {
  const element = el(id);
  element.replaceChildren();
  const row = element.createTHead().insertRow();
  for (const title of headings) {
    const cell = typeof title === 'string' ? node('th', title) : title;
    cell.scope = 'col';
    row.append(cell);
  }
  return element.createTBody();
}
function addRow(body, values, selected = false) {
  const row = body.insertRow();
  if (selected) row.className = 'selected';
  const label = node('th', values[0]);
  label.scope = 'row';
  row.append(label);
  for (const value of values.slice(1)) {
    row.append(value instanceof HTMLTableCellElement ? value : node('td', value));
  }
}
function bar(value, max, min = 0, style = '') {
  const track = node('span', '', 'bar'), fill = node('i', '', value < 0 ? 'deficit' : style);
  track.setAttribute('aria-hidden', 'true');
  const scale = 100 / (max - min || 1);
  fill.style.left = (Math.min(value, 0) - min) * scale + '%';
  fill.style.width = Math.abs(value) * scale + '%';
  track.append(fill);
  return track;
}
function options(select, items) {
  select.replaceChildren(...items.map(item => new Option(item.label, item.id)));
}
const route = el('route'), goal = el('goal'), checkpoint = el('checkpoint');
const byId = (lines, id) => lines.find(line => line.id === id);
const measured = line => line.kind === 'measured';
const main = sp.lines.find(measured);
const full = byId(sp.goals, 'full_tree') || sp.goals.at(-1);
const shortGoal = g => ({
  afterglow:'Afterglow', boss_slots:'Cheapest max boss loadout',
  afterglow_three_max:'Afterglow + max trio', afterglow_boss:'Afterglow + max boss kit'
})[g.id] || g.label;
const shortName = step => step.id.replaceAll('_',' ').replace(/\b\w/g, c => c.toUpperCase());
function place(name) {
  if (!name) return 'Out of reach';
  const stage = main.steps.find(s => name === s.label || name.startsWith(s.label + ' '));
  if (!stage) return name;
  return stage.id === 'boss' ? 'After win' : shortName(stage) + name.slice(stage.label.length);
}
for (const kind of ['measured','projection']) {
  const group = node('optgroup');
  group.label = kind === 'measured' ? 'Current rewards' : 'What if?';
  options(group, sp.lines.filter(line => line.kind === kind).map(line =>
    ({id:line.id,label:ruleLabel(line,true)})));
  if (group.children.length) route.append(group);
}
options(goal, sp.goals.map(g => ({id:g.id, label:shortGoal(g) + ' · ' + g.cost + ' SP'})));
goal.value = (byId(sp.goals, 'boss_slots') || full).id;
options(checkpoint, main.steps);
checkpoint.selectedIndex = main.steps.length - 2;
// Place marks in CSS pixels so both the text and the hit map survive a resize.
function draw(plot, line, compare, target, unit, index, select) {
  const w = plot.clientWidth, bottom = plot.clientHeight - 51, top = 14;
  if (!w) return;
  function mark(tag, attrs, text = '') {
    const item = document.createElementNS(plot.namespaceURI, tag);
    for (const [key, value] of Object.entries(attrs)) item.setAttribute(key, value);
    item.textContent = text;
    plot.append(item);
    return item;
  }
  const last = line.steps.length - 1;
  const max = Math.max(target, line.total, compare.total, 1);
  const power = 10 ** Math.floor(Math.log10(max / 4));
  const tick = Math.max(1, [1,2,2.5,5,10].find(n => n * power >= max / 4) * power);
  const edge = 15 + number(max).length * 7;
  const x = i => edge + (w - 2 * edge) * i / last;
  const y = points => bottom - (bottom - top) * points / max;
  const rule = (x1, y1, x2, y2, stroke, dash = '') =>
    mark('line', {x1, y1, x2, y2, stroke, 'stroke-dasharray':dash});
  const label = (x, y, text, anchor = 'middle', fill = 'var(--quiet)') =>
    mark('text', {x,y,fill,'text-anchor':anchor}, text);
  plot.replaceChildren();
  plot.setAttribute('aria-label', unit+' in campaign order. ' + line.label + ' ends at ' +
    line.total + ', ' + compare.label + ' at ' + compare.total + '. Goal ' + target + '.');
  for (let points = 0; points <= max; points += tick) {
    if (Math.abs(y(points) - y(target)) < 15) continue;
    rule(x(0),y(points),x(last),y(points),'var(--hair)');
    label(x(0)-8, y(points)+4, number(points), 'end');
  }
  rule(x(0),y(target),x(last),y(target),'var(--target)','3 3');
  label(x(0)-8, y(target)+4, number(target), 'end', 'var(--ink)').setAttribute('font-weight',600);
  if (index >= 0) rule(x(index),top,x(index),bottom,'var(--quiet)','2 3');
  const end = y(line.total), other = y(compare.total);
  let dy = Math.max(0, 16 - Math.abs(end - other)) / 2;
  if (end < other) dy = -dy;
  for (const [row,primary] of [[compare,false],[line,true]]) {
    const ink = primary ? 'var(--choice)' : 'var(--other)';
    const points = row.steps.map((step, i) => x(i) + ',' + y(step.points)).join(' ');
    if (primary) {
      mark('polygon', {points:x(0)+','+bottom+' '+points+' '+x(last)+','+bottom,fill:ink,opacity:.08});
    }
    mark('polyline', {points,fill:'none',stroke:ink,'stroke-width':primary ? 2.8 : 2,
      'stroke-dasharray':primary ? '' : '5 4', 'stroke-linejoin':'round'});
    row.steps.forEach((step,i) => {
      const cx = x(i), cy = y(step.points), r = i === index ? 5 : 3;
      if (primary) mark('circle',{cx,cy,r,fill:ink});
      else mark('rect',{x:cx-r,y:cy-r,width:2*r,height:2*r,fill:ink});
    });
    if (end !== other) label(x(last)+7, y(row.total)+4+(primary ? dy : -dy), number(row.total),
      'start','color-mix(in srgb, '+ink+' 65%, var(--ink))').setAttribute('font-weight',600);
  }
  if (end === other) label(x(last)+7, end+4, number(line.total), 'start', 'var(--ink)');
  // Use both label rows before dropping an intermediate name on narrow screens.
  const taken = [[],[]];
  for (const i of new Set([index, 0, last, ...line.steps.keys()])) {
    if (i < 0) continue;
    const name = shortName(line.steps[i]);
    const item = label(x(i), bottom + 24, name, 'middle', i === index ? 'var(--ink)' : 'var(--quiet)');
    if (i === index) item.setAttribute('font-weight',650);
    const width = item.getComputedTextLength(), left = Math.max(0,Math.min(w-width,x(i)-width/2));
    const lane = [i%2,1-i%2].find(n => taken[n].every(([a,b]) => left+width+6 < a || left > b+6));
    if (lane === undefined || width > w) { item.remove(); continue; }
    item.setAttribute('x', left+width/2);
    item.setAttribute('y', bottom+24+lane*18);
    taken[lane].push([left,left+width]);
  }
  plot.onclick = event => {
    const at = event.clientX - plot.getBoundingClientRect().left;
    select(Math.max(0,Math.min(last,Math.round((at - edge)/(x(1)-edge)))));
  };
}
function inspect() {
  const line = byId(sp.lines,route.value), build = byId(sp.goals,goal.value);
  const baseline = byId(sp.lines,line.baseline_id);
  const compare = baseline && baseline !== line ? baseline :
    line === main ? sp.lines.filter(measured).reduce((a,b) => a.total > b.total ? a : b) : main;
  const index = checkpoint.selectedIndex, step = line.steps[index];
  el('chosen').textContent = ruleLabel(line,true);
  el('reference').textContent = compare.label;
  el('price').textContent = 'Goal · ' + build.cost + ' SP';
  el('point').replaceChildren(node('strong', step.points+' SP'), ' · '+signed(step.delta)+' here · ' +
    signed(step.points-compare.steps[index].points) + ' vs ' + compare.label);
  const gains = [];
  for (const item of sp.sources) {
    const points = step.sources[item.id] - (line.steps[index-1]?.sources[item.id] ?? 0);
    if (points) gains.push(item.label+' '+signed(points)+' SP');
  }
  el('gains').textContent = gains.join(' · ') || 'No new points at this checkpoint.';
  draw(el('sp-plot'),{...line,label:ruleLabel(line)},compare,build.cost,'Skill points',index,i => {
    checkpoint.selectedIndex = i;
    inspect();
  });
}
checkpoint.onchange = inspect;
new ResizeObserver(inspect).observe(el('sp-plot'));
function pointsLeft(points, cost) {
  const diff = points - cost;
  return node('span', diff ? number(Math.abs(diff)) + (diff > 0 ? ' spare' : ' short') : 'exact',
    direction(diff));
}
function budget(totals, line, build) {
  totals.replaceChildren();
  for (const [label, points] of [['Works cleared',line.pre_boss],['After victory',line.total]]) {
    const metric = node('span',node('small',label));
    metric.append(node('strong', number(points)+' SP'),pointsLeft(points,build.cost));
    totals.append(metric);
  }
}
// Use the CLI's enumerated outcomes. A set can depend on multiple wins.
const wins = el('wins'), sets = el('sets');
function showMix() {
  const line = byId(sp.lines,route.value);
  const selected = r => r.wins === +wins.value && r.sets === +sets.value;
  const base = sp.mixes.find(selected);
  const row = line.mixes?.find(selected) || base;
  const build = byId(sp.goals,goal.value);
  budget(el('mix-totals'),row,build);
  el('mix-rules').textContent = (line.mixes ? 'Projected rewards · '+ruleLabel(line,true) : 'Current rewards') +
    '. Counts include required sets. Some sets need every win in one arcade.';
  el('mix-note').textContent = row.wins + (row.wins === 1 ? ' win and ' : ' wins and ') +
    row.sets + (row.sets === 1 ? ' set · ' : ' sets · ') +
    shortGoal(build) + ' costs ' + build.cost + ' SP.' +
    (row === base ? '' : ' Compared with current rewards, '+signed(row.pre_boss-base.pre_boss)+
      ' SP through Works and '+signed(row.total-base.total)+' SP after the win.');
}
function legalSets() {
  const allowed = sp.mixes.filter(row => row.wins === +wins.value).map(row => row.sets);
  const previous = +sets.value;
  for (const option of sets.options) {
    option.disabled = !allowed.includes(+option.value);
    option.textContent = option.value + (option.disabled ? ' · unavailable with these wins' : '');
  }
  sets.value = allowed.includes(previous) ? previous : Math.max(...allowed);
  showMix();
}
el('mix').hidden = !sp.mixes?.length;
if (sp.mixes?.length) {
  for (const select of [wins,sets]) {
    const counts = new Set(sp.mixes.map(row => row[select.id]));
    for (const count of [...counts].sort((a,b) => a-b)) select.add(new Option(count,count));
  }
  wins.onchange = legalSets;
  sets.onchange = showMix;
}
function difference(value, base) {
  const cell = node('td',number(value));
  if (base != null) cell.append(' ',node('span','('+signed(value-base)+')','change '+direction(value-base)));
  return cell;
}
function ruleLabel(line, compact = false) {
  if (measured(line) || !line.rewards) return line.label;
  const base = byId(sp.lines,line.baseline_id);
  const before = (base || main).rewards;
  const changes = Object.keys(line.rewards).filter(k => line.rewards[k] !== before[k]);
  if (!changes.length) return line.label;
  const name = base && !line.selected ? base.label : line.wins+' wins, '+line.sets+' sets';
  const labels = changes.map(key => {
    const award = key === 'clear' ? (compact ? 'quarters, clears & boss' :
      'quarter marks, room clears and first boss win') : key.replaceAll('_',' ');
    return award+' '+(compact ? '' : before[key]+' → ')+line.rewards[key]+
      (key === 'clear' && !compact ? ' SP each' : '');
  });
  return [name,...labels].join(' · ');
}
function showSkills(event) {
  const line = byId(sp.lines,route.value), build = byId(sp.goals,goal.value);
  budget(el('totals'),line,build);
  const first = node('span',node('small','First affordable'));
  first.append(node('strong',place(line.reached[build.id])));
  el('totals').append(first);
  el('route-description').textContent = (measured(line) ? '' : 'Fresh campaign projection · ') + line.description;
  const ceiling = line.completion_total ?? byId(sp.lines,'full')?.total;
  if (ceiling < full.cost) {
    el('route-description').append(' ',node('strong','All rewards give '+number(ceiling)+' SP, '+
      number(full.cost-ceiling)+' short of the full tree.','negative'));
  }
  const baseline = byId(sp.lines,line.baseline_id);
  if (event?.target === route && baseline && !measured(line)) {
    const i = line.steps.findIndex((step,index) => step.points !== baseline.steps[index].points);
    if (i >= 0) checkpoint.selectedIndex = i;
  }
  inspect();
  let body = table('timing',['Works swept',...line.works.map(step => step.pct+'%')]);
  addRow(body,['First attempt',...line.works.map(step => step.points)]);
  addRow(body,['SP vs goal',...line.works.map(step =>
    node('td', signed(step.points-build.cost), direction(step.points-build.cost)))]);
  if (sp.loadout_count) {
    addRow(body,['Max kits funded (of '+sp.loadout_count+')',...line.works.map(step => step.affordable_loadouts)]);
  }
  addRow(body,['At detonation',...line.works.map(step => signed(step.catch_up))]);
  const earned = line.steps.at(-1).sources;
  const max = Math.max(...Object.values(earned));
  body = table('sources',['Through victory','','Count','SP','All SP']);
  for (const item of sp.sources) {
    const points = earned[item.id];
    const amount = bar(points,max,0,item.optional ? 'optional' : '');
    addRow(body,[item.label,node('td',amount,'bar-cell'),line.counts[item.id],number(points),item.points]);
  }
  body = table('builds',['Build','SP','First affordable']);
  for (const g of sp.goals) addRow(body,[shortGoal(g),g.cost,place(line.reached[g.id])],g === build);
  el('bill').hidden = !build.steps?.length;
  if (build.steps?.length) {
    el('build-description').textContent = build.label + ' · ' + build.cost + ' SP';
    const items = new Map();
    for (const step of build.steps) {
      for (const id of step.unlocks || []) {
        const skill = byId(full.steps || [],id);
        items.set(id,{name:skill?.name ?? shortName({id}),cost:0,rank:'Free unlock'});
      }
      const item = items.get(step.id) || {name:step.name, cost:0};
      item.cost += step.cost;
      item.rank = step.rank;
      items.set(step.id,item);
    }
    body = table('skills',['Skill','Rank','SP spent']);
    for (const item of items.values()) addRow(body,[item.name,item.rank,item.cost]);
  }
  const current = sp.lines.filter(measured), tests = sp.lines.filter(row => !measured(row));
  const arcade = current.some(row => row.arcade_cash != null);
  el('arcade').textContent = arcade ? 'Arcade prizes are separate from the paper and foil simulation.' : '';
  body = table('scenarios',['Route','Wins','Sets','Works clear','After win',...(arcade ? ['Arcade cash'] : [])]);
  for (const option of current) {
    addRow(body,[option.label,option.wins,option.sets,option.pre_boss,option.total,
      ...(arcade ? [option.arcade_cash == null ? '—' : dollars(option.arcade_cash)] : [])],option === line);
  }
  el('rewards').hidden = !tests.length;
  body = table('changes',['Tested rules','Start','Works clear','After win']);
  for (const test of tests) {
    const base = byId(sp.lines,test.baseline_id);
    const pair = base || sp.mixes?.find(r => r.wins === test.wins && r.sets === test.sets);
    addRow(body,[ruleLabel(test), difference(test.steps[0].points,base?.steps[0].points),
      difference(test.pre_boss,pair?.pre_boss),difference(test.total,pair?.total)],test === line);
  }
  if (sp.mixes?.length) {
    if (!event || event.target === route) {
      wins.value = line.wins;
      sets.value = line.sets;
    }
    legalSets();
  }
  const limits = line.frontier || sp.frontier;
  el('frontier').hidden = !limits?.length;
  if (limits?.length) {
    el('frontier-note').textContent = full.cost+' SP · ' +
      (line.frontier ? 'Projected rewards for '+ruleLabel(line,true) : 'Current rewards') +
      '. A dash means the tree is out of reach.';
    body = table('limits',['Sets completed','Works clear','After first win']);
    for (const item of limits) addRow(body,[item.sets,item.pre_boss_wins ?? '—',item.wins ?? '—']);
  }
}
route.onchange = goal.onchange = showSkills;
for (const item of sp.sources) {
  const li = node('li',node('strong',item.label + ' '));
  li.append(item.rule + (item.optional ? ' (optional)' : ''));
  el('rules').append(li);
}
if (sp.loadouts?.length) {
  const body = table('loadouts',['Cost from scratch','Maxed boss kits']);
  for (const bin of sp.loadouts) addRow(body,[bin.cost+' SP',bin.count]);
}
showSkills();
const strategies = cash.lines.filter(measured), projections = cash.lines.filter(line => !measured(line));
const stop = el('stop');
// Keep the same checkpoint across strategies, even if only one shopper stopped there.
const percents = [...new Set(strategies.flatMap(line => line.works.map(s => s.pct)))].sort((a,b) => a-b);
const stops = [...strategies[0].steps.slice(0,-1),
  ...percents.map(pct => ({id:'works-'+pct,label:'Works '+number(pct)+'%',worksPct:pct}))];
options(stop,stops);
stop.value = strategies[0].steps.at(-2).id;
function atStop(line, place) {
  return place.worksPct == null ? byId(line.steps,place.id) : line.works.find(s => s.pct === place.worksPct);
}
function fittedLevel(level, part) {
  if (!part || !part[0]) return number(level);
  const fraction = part[1] === 2 ? '½' : part[0] === 1 ? '⅓' : '⅔';
  return (level ? number(level) : '') + fraction;
}
function showGear(line, step, compare, peer) {
  el('gear').hidden = !step?.levels || !cash.tracks?.length;
  el('gear-levels').replaceChildren();
  el('gear-summary').textContent = el('gear-note').textContent = '';
  if (el('gear').hidden) return;
  const level = (s,id) => fittedLevel(s.levels[id],s.partials[id]);
  const focus = cash.tracks.filter(t => ['motor','bag','pull','tips','luck'].includes(t.id));
  el('gear-summary').textContent = ' · '+focus.map(t => t.label+' '+level(step,t.id)).join(' · ');
  el('gear-note').textContent = '½, ⅓ and ⅔ show how much of the next tier is installed. Each payment improves the equipment.' +
    (peer ? '' : ' '+compare.label+' has no recorded stop here.');
  const columns = peer ? [step,peer] : [step];
  const body = table('gear-levels',['Level',line.label,...(peer ? [compare.label] : [])]);
  function row(label, read) {
    const values = columns.map(read);
    addRow(body,[label,...values],peer && values[0] !== values[1]);
  }
  for (const track of cash.tracks) row(track.label,s => level(s,track.id));
  if (step.tunes != null) row('Vacuum tuning steps',s => s.tunes);
  row('Bag capacity',s => number(s.capacity));
  if (step.cents_per_piece != null) row('Sale per piece',s => '$'+(s.cents_per_piece/100).toFixed(2));
  if (step.foil_per_find != null) row('Cash per foil find',s => dollars(s.foil_per_find));
  row('Nominal pieces per second',s => number(Math.round(s.rate)));
}
function purchases(line) {
  return {label:line.label,total:line.steps.at(-1).bought,
    steps:line.steps.map(step => ({id:step.id,points:step.bought}))};
}
function shop(line) {
  const compare = line === strategies[0] ? byId(strategies,'bank') || strategies.at(-1) : strategies[0];
  el('strategy').textContent = line.label;
  el('peer').textContent = compare.label;
  el('kit').textContent = 'All gear · ' + cash.purchases;
  const chosenStop = stop.value, visits = stops.map(place => atStop(line,place));
  for (const [i,option] of [...stop.options].entries()) {
    option.disabled = !visits[i];
    option.textContent = stops[i].label + (visits[i] ? '' : ' · no stop');
  }
  stop.value = chosenStop;
  stop.onchange = () => {
    const pos = stop.selectedIndex, place = stops[pos], s = visits[pos];
    const peer = atStop(compare,place);
    const last = line.steps.length-1;
    const index = pos < last ? pos : pos === stops.length-1 ? last : -1;
    showGear(line,s,compare,peer);
    if (s) {
      el('shopping').replaceChildren(node('strong',s.bought+' of '+cash.purchases+' purchases'),
        ' · '+dollars(s.balance)+' left',peer ?
          ' · '+signed(s.bought-peer.bought)+' purchases vs '+compare.label : '');
      el('receipt').textContent = line.label + ' · ' + dollars(s.gross)+' earned ('+dollars(s.base)+
        ' base, '+dollars(s.tips)+' tips, '+dollars(s.foil)+' foil) · '+dollars(s.spent)+' spent' +
        (s.pending ? ' · '+dollars(s.pending)+' unsold' : '');
    } else {
      const recorded = stops.filter((p,i) => p.worksPct != null && visits[i]);
      const before = recorded.filter(p => p.worksPct < place.worksPct).at(-1);
      const after = recorded.find(p => p.worksPct > place.worksPct);
      el('shopping').textContent = 'No shop stop recorded at '+place.label+' for this strategy.';
      el('receipt').textContent = line.label+' · Nearby stops include '+
        [before,after].filter(Boolean).map(p => p.label).join(' and ')+'.';
    }
    draw(el('cash-plot'),purchases(line),purchases(compare),cash.purchases,'Equipment purchases',index,i => {
      stop.selectedIndex = i === last ? stops.length-1 : i;
      stop.onchange();
    });
  };
  stop.onchange();
}
el('cash-scope').textContent = dollars(cash.cost)+' for '+cash.purchases+' purchases across '+cash.tiers+' tiers. ' +
  'Every shopper saves for the vacuum first. Full sweeps count only paper sales, tips and foil.';
// When a route leaves equipment unbought the full-kit margin and the wallet
// balance differ. Keep the bar comparison on one basis for every strategy.
const unfinished = strategies.some(line => !line.complete_at);
if (unfinished) {
  el('cash-title').textContent = 'Cash against the full equipment cost';
  el('cash-scope').append(' Margins deduct the full price, including any missing upgrades. ' +
    'Select a shop stop to see cash on hand.');
}
const rows = table('strategies',['Buying strategy',node('th','Earned','wide'),
  ...(unfinished ? [node('th','Cash left','wide')] : []),
  node('th','','wide money-bar'),unfinished ? 'Margin' : 'Cash left','All gear']);
const min = Math.min(0,...strategies.map(line => line.margin));
const max = Math.max(0,...strategies.map(line => line.margin));
for (const line of strategies) {
  const radio = document.createElement('input');
  radio.type = 'radio';
  radio.name = 'strategy';
  radio.value = line.id;
  radio.checked = line === strategies[0];
  const label = node('label',radio,'cash-choice');
  label.append(node('span',line.label));
  const amount = node('td',dollars(line.margin),line.margin < 0 ? 'negative' : '');
  amount.append(node('div',bar(line.margin,max,min),'narrow'));
  addRow(rows,[label,node('td',dollars(line.gross),'wide'),
    ...(unfinished ? [node('td',dollars(line.balance),'wide')] : []),node('td',bar(line.margin,max,min),'wide'),
    amount,line.complete_at ? place(line.complete_at) : line.bought+' of '+cash.purchases+' bought'],radio.checked);
  radio.onchange = () => {
    for (const row of rows.rows) row.classList.toggle('selected',row.contains(radio));
    shop(line);
  };
}
shop(strategies[0]);
new ResizeObserver(() => stop.onchange()).observe(el('cash-plot'));
const grid = cash.income_grid;
el('income').hidden = !grid?.length;
if (grid?.length) {
  const aids = cash.optional_costs.tonic + cash.optional_costs.second_try;
  const other = cash.tracks.filter(t => !['luck','tips'].includes(t.id)).length;
  el('income-scope').textContent = 'Each cheapest-first run sells the whole bag at the chosen Works checkpoint. ' +
    'To qualify, reach both whole-tier limits, finish all '+other+' other tracks and keep '+dollars(aids)+' for both aids.';
  const best = table('minimum',['Works swept','Luck','Tip Jar','Invested','Before aids']);
  const endpoints = [...new Set(grid.map(row => row.pct))].sort((a,b) => a-b);
  for (const pct of endpoints) {
    const choices = grid.filter(row => row.pct === pct && row.best);
    for (const row of choices) addRow(best,[number(pct)+'%',row.luck_level,row.tips_level,
      dollars(row.investment),dollars(row.balance)]);
    if (!choices.length) {
      const cell = node('td','No tested pair qualifies.');
      cell.colSpan = 4;
      addRow(best,[number(pct)+'%',cell]);
    }
  }
  const luck = el('luck'), tips = el('tips');
  function incomeLevel(row, id) {
    const level = row[id+'_level'], parts = byId(cash.tracks,id).parts;
    const whole = parts.slice(0,level).reduce((sum,count) => sum + count,0);
    return fittedLevel(level,[row[id+'_steps'] - whole,parts[level]]);
  }
  function compareCaps() {
    const body = table('cap-result',['Works swept','Invested','Before aids','Result']);
    for (const pct of endpoints) {
      const row = grid.find(r => r.pct === pct && r.luck === +luck.value && r.tips === +tips.value);
      const status = !row.caps_reached ? 'Reached Luck '+incomeLevel(row,'luck')+', Tip Jar '+incomeLevel(row,'tips') :
        !row.other_complete ? 'Other gear incomplete' :
        !row.aids_affordable ? dollars(aids-row.balance)+' short' :
        row.best ? 'Lowest cost' : 'Both aids covered';
      addRow(body,[number(pct)+'%',dollars(row.investment),dollars(row.balance),status],row.best);
    }
  }
  const initial = grid.find(row => row.best) || grid[0];
  for (const select of [luck,tips]) {
    const counts = new Set(grid.map(row => row[select.id]));
    for (const count of [...counts].sort((a,b) => a-b)) select.add(new Option(count,count));
    select.value = initial[select.id];
    select.onchange = compareCaps;
  }
  compareCaps();
}
el('stress').hidden = !projections.length;
if (projections.length) {
  const body = table('repriced',['Change',node('th','Gear cost','wide'),'Margin','Outcome']);
  for (const line of projections) {
    const label = node('span',line.label);
    label.append(node('small',dollars(line.cost)+' cost','narrow'));
    const outcome = line.first_infeasible || (line.complete_at ? 'All gear at '+place(line.complete_at) :
      line.bought+' of '+cash.purchases+' bought');
    addRow(body,[label,node('td',dollars(line.cost),'wide'),dollars(line.margin),
      node('td',outcome,line.first_infeasible ? 'negative' : '')]);
  }
}
el('prices').hidden = !cash.tracks?.length;
if (cash.tracks?.length) {
  const tracks = table('tracks',['Equipment','Tiers','Purchases','Total']);
  for (const t of cash.tracks) addRow(tracks,[t.label,t.tiers,t.purchases,dollars(t.cost)]);
  const extras = table('extras',['Optional purchase','Price']);
  for (const [id,cost] of Object.entries(cash.optional_costs)) addRow(extras,[shortName({id}),dollars(cost)]);
}
el('measurement').hidden = !warnings.length;
for (const note of warnings) el('measurement-notes').append(node('li',note));
for (const note of notes) if (!warnings.includes(note)) el('notes').append(node('li',note));
const capture = source.mode === 'reuse' ? 'Reused capture' : source.mode + ' capture';
el('source').textContent = [source.engine,capture,source.revision,source.fingerprint].join(' · ');
})();
</script>
</body>
</html>
"""
