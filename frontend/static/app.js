/* SpringExploit Console — front-end app
   Vanilla JS single-page dashboard talking to the local Python BFF at /api. */

'use strict';

const $ = (sel, root = document) => root.querySelector(sel);

const state = {
  pocs: null,
  pocsById: {},
  form: {
    targets: '',
    threads: 50,
    timeout: 10,
    retry: 1,
    proxy: '',
    redirect: false,
    h1: false,
    debug: false,
    authorized: false,
    mode: 'all',
    selectedPocs: new Set(),
  },
  view: null,
  timer: null,
  engine: { online: null, version: '' },
};

let routeToken = 0;
let coilSeq = 0;

/* ---------- Helpers ---------- */

function esc(value) {
  return String(value == null ? '' : value).replace(/[&<>"']/g, (c) => ({
    '&': '&amp;',
    '<': '&lt;',
    '>': '&gt;',
    '"': '&quot;',
    "'": '&#39;',
  }[c]));
}

function fmtInt(n) {
  return Number(n || 0).toLocaleString();
}

function clampInt(value, min, max, fallback) {
  const n = Number.parseInt(value, 10);
  if (Number.isNaN(n)) return fallback;
  return Math.min(max, Math.max(min, n));
}

function splitTargets(text) {
  return String(text || '')
    .split(/\r?\n/)
    .flatMap((line) => line.split(','))
    .map((s) => s.trim())
    .filter(Boolean);
}

function plural(n, one, many) {
  return `${n} ${n === 1 ? one : many}`;
}

function fmtClock(iso) {
  if (!iso) return '—';
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return '—';
  return d.toLocaleTimeString([], { hour12: false, hour: '2-digit', minute: '2-digit', second: '2-digit' });
}

function timeAgo(iso) {
  if (!iso) return '—';
  const t = new Date(iso).getTime();
  if (Number.isNaN(t)) return '—';
  const diff = Math.max(0, Date.now() - t);
  const s = Math.floor(diff / 1000);
  if (s < 5) return 'just now';
  if (s < 60) return `${s}s ago`;
  const m = Math.floor(s / 60);
  if (m < 60) return `${m}m ago`;
  const h = Math.floor(m / 60);
  if (h < 24) return `${h}h ago`;
  const d = Math.floor(h / 24);
  return `${d}d ago`;
}

function localDateTime(iso) {
  if (!iso) return '—';
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return '—';
  return d.toLocaleString([], {
    month: 'short', day: '2-digit', hour: '2-digit', minute: '2-digit', second: '2-digit', hour12: false,
  });
}

function fmtDuration(ms) {
  if (!ms || ms < 0) return '0s';
  const s = ms / 1000;
  if (s < 1) return `${Math.round(ms)}ms`;
  if (s < 60) return `${s.toFixed(s < 10 ? 1 : 0)}s`;
  const m = Math.floor(s / 60);
  const rs = Math.round(s % 60);
  if (m < 60) return `${m}m ${String(rs).padStart(2, '0')}s`;
  const h = Math.floor(m / 60);
  return `${h}h ${String(m % 60).padStart(2, '0')}m`;
}

function toast(message, kind = 'info') {
  const region = $('#toasts');
  if (!region) return;
  const node = document.createElement('div');
  node.className = 'toast' + (kind === 'error' ? ' toast-error' : kind === 'success' ? ' toast-success' : '');
  node.textContent = message;
  region.appendChild(node);
  setTimeout(() => {
    node.classList.add('is-leaving');
    setTimeout(() => node.remove(), 240);
  }, 3600);
}

function renderError(el, err) {
  const message = err && err.message ? err.message : String(err);
  el.innerHTML = `<div class="error-panel">
    <h2>The engine did not answer</h2>
    <p>${esc(message)}</p>
    <div style="display:flex; gap:9px; flex-wrap:wrap">
      <button class="btn btn-small btn-ink" data-action="retry-view">Try again</button>
      <a class="btn btn-small" href="#/overview">Back to overview</a>
    </div>
  </div>`;
}

async function api(path, opts = {}) {
  const init = { method: opts.method || 'GET', headers: {} };
  if (opts.body !== undefined) {
    init.headers['Content-Type'] = 'application/json';
    init.body = JSON.stringify(opts.body);
  }
  let res;
  try {
    res = await fetch('/api' + path, init);
  } catch (_) {
    throw new Error('Network error: could not reach the local API.');
  }
  const ct = res.headers.get('content-type') || '';
  let payload = null;
  if (ct.includes('application/json')) {
    try { payload = await res.json(); } catch (_) { payload = null; }
  } else {
    payload = await res.text();
  }
  if (!res.ok) {
    let msg = payload && typeof payload === 'object' ? payload.error : payload;
    if (!msg) msg = `Request failed (${res.status}).`;
    throw new Error(msg);
  }
  return payload;
}

async function ensurePocs(force = false) {
  if (state.pocs && !force) return state.pocs;
  const data = await api('/pocs');
  state.pocs = data.pocs || [];
  state.pocsById = Object.fromEntries(state.pocs.map((p) => [p.id, p]));
  return state.pocs;
}

function moduleLabel(id) {
  const m = state.pocsById[id];
  if (!m) return id;
  return m.cve && m.cve.toLowerCase() !== 'recon' ? m.cve : m.name;
}

/* ---------- Badges & status ---------- */

const STATUS_LABEL = {
  queued: 'Queued',
  running: 'Running',
  completed: 'Completed',
  cancelled: 'Cancelled',
  failed: 'Failed',
};

function statusPill(status, cancelRequested) {
  const s = ['queued', 'running', 'completed', 'cancelled', 'failed'].includes(status) ? status : 'failed';
  const label = cancelRequested && s === 'running' ? 'Stopping' : (STATUS_LABEL[s] || status);
  return `<span class="pill pill-${s}"><span class="pill-dot"></span>${esc(label)}</span>`;
}

const SEVERITIES = ['critical', 'high', 'medium', 'low', 'info'];

function sevClass(sev) {
  const s = String(sev || 'info').toLowerCase();
  return SEVERITIES.includes(s) ? s : 'info';
}

function sevBadge(sev) {
  const s = sevClass(sev);
  return `<span class="sev sev-${s}">${esc(s)}</span>`;
}

function stamp(sev) {
  const s = sevClass(sev);
  return `<span class="stamp sev-${s}">${esc(s === 'info' ? 'CHECK' : s)}</span>`;
}

/* ---------- Coil progress signature ---------- */

function coilMarkup(percent, opts = {}) {
  const width = 680;
  const height = 48;
  const loops = 15;
  const spacing = (width - 24) / loops;
  let ellipses = '';
  for (let i = 0; i < loops; i++) {
    const cx = 12 + spacing * (i + 0.5);
    ellipses += `<ellipse class="coil-ellipse" cx="${cx.toFixed(1)}" cy="24" rx="${(spacing * 0.82).toFixed(1)}" ry="16" transform="rotate(-16 ${cx.toFixed(1)} 24)"/>`;
  }
  if (opts.idle) {
    return `<svg class="coil-svg" viewBox="0 0 ${width} ${height}" preserveAspectRatio="none" aria-hidden="true"><g>${ellipses}</g></svg>`;
  }
  const pct = Math.max(0, Math.min(100, Number(percent) || 0));
  const clipId = `coilclip-${++coilSeq}`;
  const clipW = (width * pct / 100).toFixed(1);
  const beadX = Math.max(4, Math.min(width - 4, width * pct / 100));
  const complete = pct >= 100;
  const running = Boolean(opts.running) && !complete;
  return `<svg class="coil-svg" viewBox="0 0 ${width} ${height}" preserveAspectRatio="none" role="img" aria-label="Scan progress ${Math.round(pct)} percent">
    <defs><clipPath id="${clipId}"><rect x="0" y="0" width="${clipW}" height="${height}"/></clipPath></defs>
    <g class="coil-base">${ellipses}</g>
    <g class="coil-progress ${complete ? 'is-complete' : ''}" clip-path="url(#${clipId})">${ellipses}</g>
    <circle class="coil-bead ${complete ? 'is-complete' : ''} ${running ? 'is-running' : ''}" cx="${beadX.toFixed(1)}" cy="24" r="4.5"/>
  </svg>`;
}

function coilBlock(percent, opts = {}) {
  if (opts.idle) return `<div class="coil-wrap">${coilMarkup(0, { idle: true })}</div>`;
  const pct = Math.max(0, Math.min(100, Number(percent) || 0));
  return `<div class="coil-wrap">
    <div class="coil-head">
      <span class="coil-label">Scan progress</span>
      <span class="coil-pct">${Math.round(pct)}%</span>
    </div>
    ${coilMarkup(pct, { running: Boolean(opts.running) })}
  </div>`;
}

/* ---------- Shared fragments ---------- */

function logTail(run) {
  const logs = (run.logs || []).slice(-3);
  if (!logs.length) return '';
  return `<div class="log-tail">${logs.map((l) =>
    `<div class="log-tail-line"><span class="t">${fmtClock(l.time)}</span><span class="m">${esc(l.message)}</span></div>`
  ).join('')}</div>`;
}

function metricsHtml(stats) {
  const active = (stats.running || 0) + (stats.queued || 0);
  return `
    <div class="metric">
      <div class="metric-label"><span>Total runs</span><span>All time</span></div>
      <div class="metric-value">${fmtInt(stats.total_scans || 0)}</div>
      <div class="metric-sub">${stats.completed || 0} completed · ${stats.cancelled || 0} cancelled</div>
    </div>
    <div class="metric">
      <div class="metric-label"><span>Active</span><span>Now</span></div>
      <div class="metric-value ${active ? 'is-signal' : ''}">${fmtInt(active)}</div>
      <div class="metric-sub">${stats.running || 0} running · ${stats.queued || 0} queued</div>
    </div>
    <div class="metric">
      <div class="metric-label"><span>Findings</span><span>Recorded</span></div>
      <div class="metric-value ${stats.findings ? 'is-signal' : ''}">${fmtInt(stats.findings || 0)}</div>
      <div class="metric-sub">Across all scans</div>
    </div>
    <div class="metric">
      <div class="metric-label"><span>Targets tested</span><span>Completed</span></div>
      <div class="metric-value">${fmtInt(stats.targets_tested || 0)}</div>
      <div class="metric-sub">of ${fmtInt(stats.total_targets || 0)} queued targets</div>
    </div>`;
}

function runsTableHtml(scans) {
  if (!scans.length) {
    return `<div class="empty-state">
      <h3 class="empty-title">No runs yet</h3>
      <p class="empty-copy">Start a scan and it will appear here with live status, logs, and findings.</p>
      <a class="btn btn-small btn-ink" href="#/new">Configure a scan</a>
    </div>`;
  }
  const rows = scans.map((s) => {
    const targets = s.targets || [];
    const first = targets[0] || '—';
    const extra = s.total_targets > 1 ? ` <span class="muted">+${s.total_targets - 1}</span>` : '';
    const mods = s.all_modules
      ? `All <span class="muted">(${(s.modules || []).length})</span>`
      : `${(s.modules || []).length}`;
    const count = (s.findings || []).length;
    return `<tr data-run-id="${esc(s.id)}">
      <td class="mono">${esc(s.id)}</td>
      <td class="td-target" title="${esc(targets.join('\n'))}">${esc(first)}${extra}</td>
      <td>${mods}</td>
      <td>${statusPill(s.status, s.cancel_requested)}</td>
      <td class="num ${count ? 'has-findings' : ''}">${count}</td>
      <td class="mono">${timeAgo(s.started_at || s.created_at)}</td>
    </tr>`;
  }).join('');
  return `<div class="table-wrap"><table class="data-table">
    <thead><tr><th>Run</th><th>Scope</th><th>Modules</th><th>Status</th><th>Findings</th><th>Started</th></tr></thead>
    <tbody>${rows}</tbody>
  </table></div>`;
}

function latestFindingsHtml(findings) {
  if (!findings.length) {
    return `<div class="empty-state">
      <h3 class="empty-title">Quiet so far</h3>
      <p class="empty-copy">Findings saved by modules will show up here as soon as they are recorded.</p>
    </div>`;
  }
  return `<div class="finding-list">${findings.map((f) => {
    const meta = state.pocsById[f.poc];
    const title = meta ? meta.name : f.poc;
    const cve = meta && meta.cve && meta.cve.toLowerCase() !== 'recon' ? meta.cve : f.poc;
    return `<div class="finding-item">
      ${stamp(f.severity)}
      <div class="finding-main">
        <p class="finding-title">${esc(title)}<span class="mono">${esc(cve)}</span></p>
        <p class="finding-target">${esc(f.target)}</p>
        <a class="finding-link" href="#/run/${encodeURIComponent(f.scan_id)}">View run ${esc(f.scan_id)} →</a>
      </div>
    </div>`;
  }).join('')}</div>`;
}

/* ---------- Overview view ---------- */

function overviewSignalHtml(active) {
  if (!active) {
    return `<div class="signal-inner">
      <div class="signal-idle">
        <div>
          <h2 class="idle-title">Nothing on the <em>wire.</em></h2>
          <p class="idle-copy">No scan is running or queued. Configure your targets and modules, and the engine will take it from there.</p>
          <div class="idle-actions">
            <a class="btn btn-signal" href="#/new">New scan</a>
            <a class="btn btn-ghost" href="#/modules">Browse modules</a>
          </div>
        </div>
        <div class="idle-coil" aria-hidden="true">${coilMarkup(0, { idle: true })}</div>
      </div>
    </div>`;
  }
  const running = active.status === 'running';
  const targets = active.targets || [];
  const scope = targets.length > 1 ? `${targets[0]} +${targets.length - 1} more` : (targets[0] || '—');
  const modulesText = active.all_modules
    ? 'All modules · liveness pre-check'
    : plural((active.modules || []).length, 'module', 'modules');
  return `<div class="signal-inner">
    <div class="signal-top">
      <div>
        <div class="signal-id">
          ${statusPill(active.status, active.cancel_requested)}
          <code>${esc(active.id)}</code>
          <span class="signal-scope">${esc(modulesText)}</span>
        </div>
        <h2 class="signal-title">${running ? 'Scan in flight' : 'Scan queued'}</h2>
        <div class="signal-target">${esc(scope)}</div>
      </div>
      <div class="signal-actions">
        <a class="btn btn-ghost btn-small" href="#/run/${encodeURIComponent(active.id)}">Open run →</a>
        ${(running || active.status === 'queued') && !active.cancel_requested ? `<button class="btn btn-danger btn-small" data-action="cancel-run" data-id="${esc(active.id)}">Cancel</button>` : ''}
      </div>
    </div>
    ${coilBlock(active.progress || 0, { running })}
    <div class="signal-meta">
      <span>Started <b>${timeAgo(active.started_at || active.created_at)}</b></span>
      <span>Targets <b>${active.completed_targets || 0} / ${active.total_targets || 0}</b></span>
      <span>Findings <b>${(active.findings || []).length}</b></span>
      <span>Elapsed <b>${fmtDuration(active.elapsed_ms || 0)}</b></span>
      ${active.current_target ? `<span>Now <b>${esc(active.current_target)}</b></span>` : ''}
    </div>
    ${logTail(active)}
  </div>`;
}

function createOverviewView(isCurrent) {
  return {
    pollInterval: 2000,
    async mount(el) {
      el.innerHTML = `
        <section class="page-head">
          <p class="eyebrow">Command center</p>
          <h1>Operations <em>overview</em></h1>
          <p class="lede">Watch the engine work and review what it found. Every scan runs on this machine against targets you confirm are authorized.</p>
        </section>
        <section class="metrics" id="ov-metrics" aria-label="Scan metrics">${metricsHtml({})}</section>
        <section class="panel signal-panel" id="ov-signal"><div class="loading">Loading scan status</div></section>
        <div class="overview-grid">
          <section class="panel">
            <div class="panel-head"><h2 class="panel-title">Recent runs</h2><a class="btn btn-ghost btn-small" href="#/runs">All runs</a></div>
            <div id="ov-runs"><div class="loading">Loading runs</div></div>
          </section>
          <section class="panel">
            <div class="panel-head"><h2 class="panel-title">Latest findings</h2><span class="panel-hint" id="ov-findings-count"></span></div>
            <div id="ov-findings"><div class="loading">Loading findings</div></div>
          </section>
        </div>`;
      await this.poll();
    },
    async poll() {
      const [stats, scansData, findingsData] = await Promise.all([
        api('/stats'),
        api('/scans'),
        api('/findings?limit=5'),
      ]);
      if (!isCurrent()) return;
      let active = null;
      if (stats.active_scan_id) {
        try {
          active = await api('/scans/' + encodeURIComponent(stats.active_scan_id));
        } catch (_) {
          active = null;
        }
      }
      if (!isCurrent()) return;
      if (!active) {
        active = (scansData.scans || []).find((s) => s.status === 'queued') || null;
      }
      const metricsEl = $('#ov-metrics');
      if (metricsEl) metricsEl.innerHTML = metricsHtml(stats);
      const signalEl = $('#ov-signal');
      if (signalEl) signalEl.innerHTML = overviewSignalHtml(active);
      const runsEl = $('#ov-runs');
      if (runsEl) runsEl.innerHTML = runsTableHtml((scansData.scans || []).slice(0, 6));
      const findings = findingsData.findings || [];
      const findingsEl = $('#ov-findings');
      if (findingsEl) findingsEl.innerHTML = latestFindingsHtml(findings);
      const countEl = $('#ov-findings-count');
      if (countEl) countEl.textContent = stats.findings ? `${stats.findings} total` : '';
    },
    async onAction(action, el) {
      if (action === 'cancel-run') {
        const id = el.dataset.id;
        el.disabled = true;
        try {
          await api(`/scans/${encodeURIComponent(id)}/cancel`, { method: 'POST' });
          toast('Cancellation requested.', 'info');
          await this.poll();
        } catch (err) {
          toast(err.message, 'error');
          el.disabled = false;
        }
        return true;
      }
      return false;
    },
  };
}

/* ---------- New scan view ---------- */

function createNewScanView(isCurrent) {
  let formEl = null;

  function selectedSummary() {
    const f = state.form;
    return f.mode === 'all' ? 'All modules' : plural(f.selectedPocs.size, 'module', 'modules');
  }

  function updateFormState() {
    const f = state.form;
    const count = splitTargets(f.targets).length;
    const countEl = $('#target-count');
    if (countEl) countEl.textContent = plural(count, 'target', 'targets');
    const modulesOk = f.mode === 'all' || f.selectedPocs.size > 0;
    const ready = count > 0 && f.authorized && modulesOk;
    const startBtn = $('#start-btn');
    if (startBtn) startBtn.disabled = !ready;
    const note = $('#start-note');
    if (note) {
      if (count === 0) note.textContent = 'Add at least one target.';
      else if (!f.authorized) note.textContent = 'Confirm authorization to continue.';
      else if (!modulesOk) note.textContent = 'Select at least one module.';
      else note.textContent = `Ready: ${plural(count, 'target', 'targets')} · ${selectedSummary()}.`;
    }
  }

  function refreshModuleUI() {
    const f = state.form;
    const allBtn = $('.module-all');
    if (allBtn) allBtn.classList.toggle('is-active', f.mode === 'all');
    const list = $('#module-list');
    if (list) {
      list.classList.toggle('is-disabled', f.mode === 'all');
      list.querySelectorAll('input[data-poc]').forEach((cb) => {
        cb.checked = f.mode === 'custom' && f.selectedPocs.has(cb.dataset.poc);
      });
    }
    const sum = $('#module-summary');
    if (sum) sum.textContent = selectedSummary();
    updateFormState();
  }

  function modulesHtml() {
    const pocs = state.pocs || [];
    const f = state.form;
    return `<button type="button" class="module-all ${f.mode === 'all' ? 'is-active' : ''}" data-action="mode-all">
        <span class="radio-dot"></span>
        <span><strong>All modules</strong><span class="module-all-sub">Runs a liveness pre-check, then every built-in module.</span></span>
      </button>
      <div class="module-list ${f.mode === 'all' ? 'is-disabled' : ''}" id="module-list">
        ${pocs.map((p) => {
          const checked = f.mode === 'custom' && f.selectedPocs.has(p.id);
          return `<label class="module-item">
            <input type="checkbox" data-poc="${esc(p.id)}" ${checked ? 'checked' : ''}>
            <span class="module-info"><strong>${esc(p.id)}</strong><span>${esc(p.name)}</span></span>
            ${sevBadge(p.severity)}
          </label>`;
        }).join('')}
      </div>`;
  }

  async function mountForm(el) {
    el.innerHTML = `
      <section class="page-head">
        <p class="eyebrow">New scan</p>
        <h1>Configure a <em>scan</em></h1>
        <p class="lede">Point the engine at targets you are authorized to test, choose modules, tune the parameters, and launch the run.</p>
      </section>
      <div class="loading">Loading modules</div>`;
    try {
      await ensurePocs();
    } catch (err) {
      if (isCurrent()) renderError(el, err);
      return;
    }
    if (!isCurrent()) return;

    const f = state.form;
    el.innerHTML = `
      <section class="page-head">
        <p class="eyebrow">New scan</p>
        <h1>Configure a <em>scan</em></h1>
        <p class="lede">Point the engine at targets you are authorized to test, choose modules, tune the parameters, and launch the run.</p>
      </section>
      <form id="scan-form" class="scan-layout" novalidate>
        <div class="scan-main">
          <div class="form-error" id="form-error" role="alert"></div>
          <section class="panel">
            <div class="panel-head"><h2 class="panel-title">01 / Scope</h2><span class="panel-hint" id="target-count"></span></div>
            <div class="panel-body">
              <label class="field-label" for="targets">Targets</label>
              <textarea id="targets" name="targets" class="target-input" spellcheck="false" placeholder="http://192.168.1.20:8080/&#10;https://app.internal.example/&#10;10.0.10.0/24">${esc(f.targets)}</textarea>
              <p class="field-hint">One per line or comma separated. URLs, bare hostnames, or CIDR ranges — CIDRs expand to both http:// and https:// targets.</p>
              <label class="auth-check">
                <input type="checkbox" id="authorized" ${f.authorized ? 'checked' : ''}>
                <span><strong>I am authorized to test these targets.</strong><br>Only scan systems you own or have written permission to assess.</span>
              </label>
            </div>
          </section>
          <section class="panel">
            <div class="panel-head"><h2 class="panel-title">02 / Parameters</h2><span class="panel-hint">Per run</span></div>
            <div class="panel-body param-grid">
              <div class="field"><label for="threads">Threads</label><input id="threads" type="number" min="1" max="500" step="1" value="${esc(f.threads)}"><span class="field-hint">Concurrent targets</span></div>
              <div class="field"><label for="timeout">Timeout (s)</label><input id="timeout" type="number" min="1" max="120" step="1" value="${esc(f.timeout)}"><span class="field-hint">Per HTTP request</span></div>
              <div class="field"><label for="retry">Retries</label><input id="retry" type="number" min="0" max="5" step="1" value="${esc(f.retry)}"><span class="field-hint">Failed request retries</span></div>
              <div class="field field-wide"><label for="proxy">Proxy (optional)</label><input id="proxy" type="text" placeholder="http://127.0.0.1:8080 or socks5://127.0.0.1:1080" value="${esc(f.proxy)}"><span class="field-hint">Applied to every request made by the engine.</span></div>
              <div class="toggles">
                <label class="toggle"><input type="checkbox" id="redirect" ${f.redirect ? 'checked' : ''}>Follow redirects</label>
                <label class="toggle"><input type="checkbox" id="h1" ${f.h1 ? 'checked' : ''}>Force HTTP/1.1</label>
                <label class="toggle"><input type="checkbox" id="debug" ${f.debug ? 'checked' : ''}>Debug logging</label>
              </div>
            </div>
          </section>
          <div class="form-actions">
            <button type="submit" class="btn btn-signal btn-large" id="start-btn" disabled>Start scan →</button>
            <span class="form-note" id="start-note"></span>
          </div>
        </div>
        <aside class="scan-side">
          <section class="panel modules-panel">
            <div class="panel-head"><h2 class="panel-title">03 / Modules</h2><span class="panel-hint" id="module-summary"></span></div>
            <div class="panel-body">
              ${modulesHtml()}
              <p class="field-hint">Individual modules run directly without the liveness pre-check.</p>
            </div>
          </section>
        </aside>
      </form>`;

    formEl = $('#scan-form');

    const targetsEl = $('#targets');
    targetsEl.addEventListener('input', () => {
      state.form.targets = targetsEl.value;
      updateFormState();
    });

    const bindInput = (id, key, isCheckbox = false) => {
      const node = $('#' + id);
      if (!node) return;
      const handler = () => {
        state.form[key] = isCheckbox ? node.checked : node.value;
        updateFormState();
      };
      node.addEventListener(isCheckbox ? 'change' : 'input', handler);
    };
    bindInput('authorized', 'authorized', true);
    bindInput('threads', 'threads');
    bindInput('timeout', 'timeout');
    bindInput('retry', 'retry');
    bindInput('proxy', 'proxy');
    bindInput('redirect', 'redirect', true);
    bindInput('h1', 'h1', true);
    bindInput('debug', 'debug', true);

    const moduleList = $('#module-list');
    if (moduleList) {
      moduleList.addEventListener('change', (e) => {
        const cb = e.target.closest('input[data-poc]');
        if (!cb) return;
        if (state.form.mode === 'all') {
          state.form.mode = 'custom';
          state.form.selectedPocs = new Set([cb.dataset.poc]);
        } else if (cb.checked) {
          state.form.selectedPocs.add(cb.dataset.poc);
        } else {
          state.form.selectedPocs.delete(cb.dataset.poc);
        }
        refreshModuleUI();
      });
    }

    if (formEl) {
      formEl.addEventListener('submit', async (e) => {
        e.preventDefault();
        const errorEl = $('#form-error');
        const showError = (msg) => {
          if (!errorEl) return;
          errorEl.textContent = msg;
          errorEl.classList.add('is-visible');
          errorEl.scrollIntoView({ block: 'nearest', behavior: 'smooth' });
        };
        if (errorEl) errorEl.classList.remove('is-visible');

        const targets = splitTargets(state.form.targets);
        if (!state.form.authorized) {
          showError('Confirm that you are authorized to test these targets.');
          return;
        }
        if (!targets.length) {
          showError('Add at least one target to scan.');
          return;
        }
        if (state.form.mode !== 'all' && state.form.selectedPocs.size === 0) {
          showError('Select at least one module, or choose All modules.');
          return;
        }
        const proxy = String(state.form.proxy || '').trim();
        if (proxy && !/^(https?|socks5h?):\/\/[^/\s]+/i.test(proxy)) {
          showError('Proxy must look like http://127.0.0.1:8080 or socks5://127.0.0.1:1080.');
          return;
        }

        const payload = {
          targets,
          pocs: state.form.mode === 'all' ? [] : Array.from(state.form.selectedPocs),
          threads: clampInt(state.form.threads, 1, 500, 50),
          timeout: clampInt(state.form.timeout, 1, 120, 10),
          retry: clampInt(state.form.retry, 0, 5, 1),
          proxy,
          redirect: Boolean(state.form.redirect),
          h1: Boolean(state.form.h1),
          debug: Boolean(state.form.debug),
          authorized: true,
        };

        const btn = $('#start-btn');
        const original = btn ? btn.textContent : '';
        if (btn) {
          btn.disabled = true;
          btn.textContent = 'Queuing…';
        }
        try {
          const scan = await api('/scans', { method: 'POST', body: payload });
          state.form.authorized = false;
          toast(`Scan ${scan.id} queued.`, 'success');
          location.hash = '#/run/' + encodeURIComponent(scan.id);
        } catch (err) {
          showError(err.message);
          if (btn) {
            btn.textContent = original;
          }
          updateFormState();
        }
      });
    }

    refreshModuleUI();
  }

  return {
    async mount(el) {
      await mountForm(el);
    },
    onAction(action) {
      if (action === 'mode-all') {
        state.form.mode = 'all';
        refreshModuleUI();
        return true;
      }
      return false;
    },
  };
}

/* ---------- Runs view ---------- */

function createRunsView(isCurrent) {
  return {
    pollInterval: 2500,
    async mount(el) {
      el.innerHTML = `
        <section class="page-head">
          <p class="eyebrow">History</p>
          <h1>Run <em>history</em></h1>
          <p class="lede">Every scan the engine has executed, newest first. Open a run for live logs, findings, and saved output.</p>
        </section>
        <section class="panel"><div id="runs-body"><div class="loading">Loading runs</div></div></section>`;
      await this.poll();
    },
    async poll() {
      const data = await api('/scans');
      if (!isCurrent()) return;
      const body = $('#runs-body');
      if (body) body.innerHTML = runsTableHtml(data.scans || []);
    },
  };
}

/* ---------- Run detail view ---------- */

function runTitleHtml(run) {
  const map = {
    queued: 'Scan <em>queued.</em>',
    running: 'Scan <em>in flight.</em>',
    completed: 'Scan <em>complete.</em>',
    cancelled: 'Scan <em>cancelled.</em>',
    failed: 'Scan <em>failed.</em>',
  };
  return map[run.status] || 'Scan <em>status.</em>';
}

function runHeaderHtml(run) {
  const active = run.status === 'queued' || run.status === 'running';
  const modulesText = run.all_modules
    ? 'All modules · liveness pre-check'
    : plural((run.modules || []).length, 'module', 'modules');
  const scope = run.total_targets > 1
    ? plural(run.total_targets, 'target', 'targets')
    : ((run.targets || [])[0] || '—');
  const repeatBtn = !active
    ? `<button class="btn btn-ghost btn-small" data-action="repeat-run" data-id="${esc(run.id)}">Repeat scan</button>`
    : '';
  const resultBtn = run.result_available
    ? `<a class="btn btn-ghost btn-small" href="/api/scans/${encodeURIComponent(run.id)}/result" download>Download result</a>`
    : '';
  const queuedCancel = run.status === 'queued'
    ? `<button class="btn btn-danger btn-small" data-action="cancel-run" data-id="${esc(run.id)}">Cancel queued scan</button>`
    : '';
  const runningCancel = run.status === 'running' && !run.cancel_requested
    ? `<button class="btn btn-danger btn-small" data-action="cancel-run" data-id="${esc(run.id)}">Cancel scan</button>`
    : '';
  const deleteBtn = !active
    ? `<button class="btn btn-danger btn-small" data-action="delete-run" data-id="${esc(run.id)}">Delete</button>`
    : '';
  return `<div class="run-head-main">
      <a class="back-link" href="#/runs">← All runs</a>
      <p class="eyebrow">Run ${esc(run.id)}</p>
      <h1>${runTitleHtml(run)}</h1>
      <p class="lede">${esc(modulesText)} · ${esc(scope)} · started ${timeAgo(run.started_at || run.created_at)}</p>
      ${run.error ? `<div class="form-error is-visible" style="margin-top:14px">${esc(run.error)}</div>` : ''}
    </div>
    <div class="run-actions">${repeatBtn}${resultBtn}${queuedCancel}${runningCancel}${deleteBtn}</div>`;
}

function runSignalHtml(run) {
  const running = run.status === 'running';
  const pct = run.status === 'completed' ? 100 : (run.progress || 0);
  const targets = run.targets || [];
  return `<div class="signal-top">
      <div>
        <div class="signal-id">
          ${statusPill(run.status, run.cancel_requested)}
          <code>${esc(run.id)}</code>
          ${run.all_modules ? '<span class="signal-scope">All modules</span>' : ''}
        </div>
        <div class="signal-target">${esc(targets[0] || '—')}${run.total_targets > 1 ? ` <span class="muted">+${run.total_targets - 1} more</span>` : ''}</div>
      </div>
    </div>
    ${coilBlock(pct, { running })}
    <div class="signal-meta">
      <span>Started <b>${run.started_at ? localDateTime(run.started_at) : '—'}</b></span>
      <span>Elapsed <b>${fmtDuration(run.elapsed_ms || 0)}</b></span>
      <span>Targets <b>${run.completed_targets || 0} / ${run.total_targets || 0}</b></span>
      <span>Findings <b>${(run.findings || []).length}</b></span>
      ${run.current_target ? `<span>Now <b>${esc(run.current_target)}</b></span>` : ''}
    </div>`;
}

function runFindingsHtml(run) {
  const findings = run.findings || [];
  if (!findings.length) {
    const active = run.status === 'running' || run.status === 'queued';
    return `<div class="empty-state">
      <h3 class="empty-title">No findings recorded</h3>
      <p class="empty-copy">${active
        ? 'Findings appear here as modules save their results.'
        : 'This run did not save any findings. Check the engine log below for request details.'}</p>
    </div>`;
  }
  return `<div class="findings-list">${findings.map((f) => {
    const meta = state.pocsById[f.poc];
    const title = meta ? meta.name : f.poc;
    const cve = meta && meta.cve && meta.cve.toLowerCase() !== 'recon' ? meta.cve : f.poc;
    return `<article class="finding-card">
      ${stamp(f.severity)}
      <div>
        <div class="finding-meta">
          <strong>${esc(title)}</strong><span class="dot">·</span>
          <span>${esc(cve)}</span><span class="dot">·</span>
          <span>${timeAgo(f.created_at)}</span>
        </div>
        <p class="finding-target">${esc(f.target)}</p>
        <p class="finding-detail">${esc(f.detail)}</p>
      </div>
    </article>`;
  }).join('')}</div>`;
}

function logsHtml(run) {
  const logs = run.logs || [];
  if (!logs.length) {
    return `<div class="terminal-empty">${run.status === 'queued' ? 'Waiting for an engine worker…' : 'No log output yet.'}</div>`;
  }
  return logs.map((l) => {
    const raw = String(l.level || 'info').toLowerCase();
    const known = ['warning', 'warn', 'error', 'fatal', 'panic', 'debug', 'trace'].includes(raw);
    const cls = known ? raw : 'info';
    const label = raw === 'warning' ? 'warn' : raw;
    return `<div class="log-line level-${cls}">
      <span class="log-time">${fmtClock(l.time)}</span>
      <span class="log-level">${esc(label)}</span>
      <span class="log-msg">${esc(l.message)}</span>
    </div>`;
  }).join('');
}

function terminalStateHtml(run) {
  const active = run.status === 'queued' || run.status === 'running';
  return `<span class="live-indicator ${active ? '' : 'is-idle'}"><i></i>${active ? 'Live' : 'Stopped'}</span>`;
}

function runConfigHtml(run) {
  const req = run.request || {};
  const paramRows = [
    ['Threads', req.threads],
    ['Timeout', `${req.timeout}s`],
    ['Retries', req.retry],
    ['Proxy', req.proxy || 'direct'],
    ['Redirects', req.redirect ? 'follow' : 'manual'],
    ['HTTP/1.1', req.h1 ? 'forced' : 'auto'],
    ['Debug log', req.debug ? 'on' : 'off'],
    ['Result file', run.result_available ? 'saved' : 'none'],
  ].map(([k, v]) =>
    `<div class="kv-row"><span class="kv-key">${esc(k)}</span><span class="kv-val">${esc(v)}</span></div>`
  ).join('');
  const modules = (run.modules || []).map((id) => {
    const meta = state.pocsById[id];
    const spring = meta && meta.category === 'spring';
    return `<span class="chip ${spring ? 'is-spring' : ''}">${esc(moduleLabel(id))}</span>`;
  }).join('');
  const targets = (run.targets || []).map((t, i) =>
    `<li><span class="t-index">${String(i + 1).padStart(2, '0')}</span><span>${esc(t)}</span></li>`
  ).join('');
  return `<div class="panel-head"><h2 class="panel-title">Run configuration</h2><span class="panel-hint">${run.all_modules ? 'All modules' : 'Custom'}</span></div>
    <div class="panel-body">
      <div class="kv-list">${paramRows}</div>
      <p class="field-label spaced">Modules</p>
      <div class="chip-list">${modules}</div>
      <p class="field-label spaced">Targets · ${(run.targets || []).length}</p>
      <ul class="target-list">${targets}</ul>
    </div>`;
}

function createRunDetailView(id, isCurrent) {
  let current = null;
  let hashes = {};
  let firstRender = true;

  function renderShell(el) {
    el.innerHTML = `
      <div id="run-header"></div>
      <section class="panel signal-panel"><div class="signal-inner" id="run-signal"></div></section>
      <div class="run-grid">
        <div class="run-main">
          <section class="panel">
            <div class="panel-head"><h2 class="panel-title">Findings</h2><span class="panel-hint" id="run-findings-count"></span></div>
            <div id="run-findings"></div>
          </section>
          <section class="terminal-panel">
            <div class="terminal-head">
              <h2 class="terminal-title">Engine log</h2>
              <span id="run-terminal-state"></span>
            </div>
            <div class="terminal-body" id="run-logs"></div>
          </section>
        </div>
        <aside class="run-aside">
          <section class="panel" id="run-config"></section>
          <div class="note-strip">
            <span class="mark">NOTE</span>
            <span>All scans are executed by the local Go engine. Verify authorization for every target before running a scan.</span>
          </div>
        </aside>
      </div>`;
  }

  function update(el, run) {
    const next = {
      header: runHeaderHtml(run),
      signal: runSignalHtml(run),
      findings: runFindingsHtml(run),
      config: runConfigHtml(run),
    };
    const headerEl = $('#run-header', el);
    if (headerEl && hashes.header !== next.header) {
      headerEl.innerHTML = next.header;
      hashes.header = next.header;
    }
    const signalEl = $('#run-signal', el);
    if (signalEl && hashes.signal !== next.signal) {
      signalEl.innerHTML = next.signal;
      hashes.signal = next.signal;
    }
    const findingsEl = $('#run-findings', el);
    if (findingsEl && hashes.findings !== next.findings) {
      findingsEl.innerHTML = next.findings;
      hashes.findings = next.findings;
    }
    const configEl = $('#run-config', el);
    if (configEl && hashes.config !== next.config) {
      configEl.innerHTML = next.config;
      hashes.config = next.config;
    }
    const countEl = $('#run-findings-count', el);
    if (countEl) countEl.textContent = plural((run.findings || []).length, 'finding', 'findings');
    const stateEl = $('#run-terminal-state', el);
    if (stateEl) stateEl.innerHTML = terminalStateHtml(run);

    const logsEl = $('#run-logs', el);
    if (logsEl) {
      const html = logsHtml(run);
      if (hashes.logs !== html) {
        const stick = logsEl.scrollHeight - logsEl.scrollTop - logsEl.clientHeight < 48;
        logsEl.innerHTML = html;
        if (stick || firstRender) logsEl.scrollTop = logsEl.scrollHeight;
        hashes.logs = html;
      }
    }
    firstRender = false;
  }

  function stopPollingIfActive(view) {
    if (state.view === view && state.timer) {
      clearInterval(state.timer);
      state.timer = null;
    }
  }

  return {
    pollInterval: 1200,
    async mount(el) {
      el.innerHTML = '<div class="loading">Loading run</div>';
      await this.poll();
      if (!isCurrent() || !current) return;
      el.innerHTML = '';
      renderShell(el);
      hashes = {};
      firstRender = true;
      update(el, current);
    },
    async poll() {
      let run;
      try {
        run = await api('/scans/' + encodeURIComponent(id));
      } catch (err) {
        if (!isCurrent()) return;
        if (!current) {
          renderError($('#view'), err);
        }
        return;
      }
      if (!isCurrent()) return;
      current = run;
      const el = $('#view');
      if (!el) return;
      if (!$('#run-header', el)) return; // initial mount renders after this fetch
      update(el, run);
      if (run.status === 'completed' || run.status === 'cancelled' || run.status === 'failed') {
        this.done = true;
        stopPollingIfActive(this);
      }
    },
    async onAction(action, el) {
      if (action === 'cancel-run') {
        const runId = el.dataset.id;
        el.disabled = true;
        try {
          await api(`/scans/${encodeURIComponent(runId)}/cancel`, { method: 'POST' });
          toast('Cancellation requested.', 'info');
          await this.poll();
        } catch (err) {
          toast(err.message, 'error');
          el.disabled = false;
        }
        return true;
      }
      if (action === 'delete-run') {
        if (!window.confirm('Delete this run and its saved result file?')) return true;
        try {
          await api('/scans/' + encodeURIComponent(el.dataset.id), { method: 'DELETE' });
          toast('Run deleted.', 'success');
          location.hash = '#/runs';
        } catch (err) {
          toast(err.message, 'error');
        }
        return true;
      }
      if (action === 'repeat-run') {
        const run = current;
        if (!run) return true;
        const f = state.form;
        const rawTargets = run.request && run.request.targets && run.request.targets.length
          ? run.request.targets
          : (run.targets || []);
        f.targets = rawTargets.join('\n');
        f.threads = (run.request && run.request.threads) || 50;
        f.timeout = (run.request && run.request.timeout) || 10;
        f.retry = (run.request && run.request.retry != null) ? run.request.retry : 1;
        f.proxy = (run.request && run.request.proxy) || '';
        f.redirect = Boolean(run.request && run.request.redirect);
        f.h1 = Boolean(run.request && run.request.h1);
        f.debug = Boolean(run.request && run.request.debug);
        f.authorized = false;
        if (run.all_modules) {
          f.mode = 'all';
          f.selectedPocs = new Set();
        } else {
          f.mode = 'custom';
          f.selectedPocs = new Set(run.modules || []);
        }
        location.hash = '#/new';
        return true;
      }
      return false;
    },
  };
}

/* ---------- Modules view ---------- */

function createModulesView(isCurrent) {
  return {
    async mount(el) {
      el.innerHTML = `
        <section class="page-head">
          <p class="eyebrow">Arsenal</p>
          <h1>Built-in <em>modules</em></h1>
          <p class="lede">The modules that ship with the engine. Choose one to preload it in a new scan.</p>
        </section>
        <div class="loading">Loading modules</div>`;
      try {
        await ensurePocs();
      } catch (err) {
        if (isCurrent()) renderError(el, err);
        return;
      }
      if (!isCurrent()) return;
      const pocs = state.pocs || [];
      const vulnerabilityCount = pocs.filter((p) => p.id !== 'ISAlIVEURL').length;
      el.innerHTML = `
        <section class="page-head">
          <p class="eyebrow">Arsenal</p>
          <h1>Built-in <em>modules</em></h1>
          <p class="lede">The engine ships with one liveness probe and ${plural(vulnerabilityCount, 'vulnerability module', 'vulnerability modules')}. Choose one to preload it in a new scan.</p>
        </section>
        <div class="module-grid">
          ${pocs.map((p) => `<article class="module-card">
            <div class="module-card-top">${sevBadge(p.severity)}<span class="module-card-id">${esc(p.id)}</span></div>
            <p class="module-card-cve">${esc(p.cve)}</p>
            <h3>${esc(p.name)}</h3>
            <p class="module-card-desc">${esc(p.description)}</p>
            <div class="module-card-tags">${(p.tags || []).map((t) => `<span class="tag">${esc(t)}</span>`).join('')}</div>
            <div class="module-card-actions"><button class="btn btn-ghost btn-small" data-action="use-module" data-poc="${esc(p.id)}">Use in scan →</button></div>
          </article>`).join('')}
        </div>
        <div class="note-strip">
          <span class="mark">HOW IT RUNS</span>
          <span>“All modules” first performs a liveness HEAD probe, then runs every vulnerability module against targets that respond. Selecting individual modules runs them directly without that pre-check.</span>
        </div>`;
    },
    onAction(action, el) {
      if (action === 'use-module') {
        const f = state.form;
        f.mode = 'custom';
        f.selectedPocs = new Set([el.dataset.poc]);
        f.authorized = false;
        location.hash = '#/new';
        return true;
      }
      return false;
    },
  };
}

/* ---------- Routing & boot ---------- */

function parseHash() {
  const raw = location.hash.replace(/^#\/?/, '').replace(/\/+$/, '');
  if (!raw) return { name: 'overview' };
  const parts = raw.split('/');
  if (parts[0] === 'run' && parts[1]) {
    return { name: 'run', id: decodeURIComponent(parts[1]) };
  }
  if (['overview', 'new', 'runs', 'modules'].includes(parts[0])) {
    return { name: parts[0] };
  }
  return { name: 'overview' };
}

function setActiveNav(name) {
  const key = name === 'run' ? 'runs' : name;
  document.querySelectorAll('.nav-link').forEach((a) => {
    const active = a.dataset.nav === key;
    a.classList.toggle('is-active', active);
    if (active) a.setAttribute('aria-current', 'page');
    else a.removeAttribute('aria-current');
  });
}

function setCrumbs(text) {
  const el = $('#crumbs');
  if (el) el.textContent = text;
}

async function renderRoute() {
  clearInterval(state.timer);
  state.timer = null;

  if (state.view && state.view.unmount) {
    try { state.view.unmount(); } catch (_) { /* ignore */ }
  }

  const token = ++routeToken;
  const route = parseHash();
  setActiveNav(route.name);

  const viewEl = $('#view');
  viewEl.innerHTML = '';
  const isCurrent = () => token === routeToken;

  let view;
  switch (route.name) {
    case 'new':
      view = createNewScanView(isCurrent);
      setCrumbs('/ new scan');
      document.title = 'New scan · SpringExploit Console';
      break;
    case 'runs':
      view = createRunsView(isCurrent);
      setCrumbs('/ runs');
      document.title = 'Runs · SpringExploit Console';
      break;
    case 'run':
      view = createRunDetailView(route.id, isCurrent);
      setCrumbs('/ runs / ' + route.id);
      document.title = route.id + ' · SpringExploit Console';
      break;
    case 'modules':
      view = createModulesView(isCurrent);
      setCrumbs('/ modules');
      document.title = 'Modules · SpringExploit Console';
      break;
    default:
      view = createOverviewView(isCurrent);
      setCrumbs('/ overview');
      document.title = 'SpringExploit Console';
  }

  state.view = view;
  try {
    await view.mount(viewEl);
  } catch (err) {
    if (isCurrent()) renderError(viewEl, err);
  }

  if (isCurrent() && view.poll && !view.done && (view.pollInterval || 1500)) {
    state.timer = setInterval(() => {
      if (token !== routeToken) return;
      if (view.polling) return;
      view.polling = true;
      Promise.resolve(view.poll())
        .catch(() => {})
        .finally(() => { view.polling = false; });
    }, view.pollInterval || 1500);
  }
}

window.addEventListener('hashchange', renderRoute);

document.addEventListener('click', async (e) => {
  const actionEl = e.target.closest('[data-action]');
  if (actionEl) {
    const action = actionEl.dataset.action;
    if (action === 'retry-view') {
      e.preventDefault();
      await renderRoute();
      return;
    }
    if (state.view && state.view.onAction) {
      try {
        const handled = await state.view.onAction(action, actionEl, e);
        if (handled) {
          e.preventDefault();
          return;
        }
      } catch (err) {
        toast(err.message || String(err), 'error');
      }
    }
  }
  const runRow = e.target.closest('tr[data-run-id]');
  if (runRow && !e.target.closest('a,button,input,label')) {
    location.hash = '#/run/' + encodeURIComponent(runRow.dataset.runId);
  }
});

async function checkEngine() {
  const chip = $('#engine-state');
  const label = $('#engine-label');
  if (!chip || !label) return;
  try {
    const data = await api('/health');
    state.engine = { online: true, version: data.version || '' };
    chip.dataset.state = 'online';
    label.textContent = `Engine online${data.version ? ' · v' + data.version : ''}`;
  } catch (_) {
    state.engine = { online: false, version: '' };
    chip.dataset.state = 'offline';
    label.textContent = 'Engine offline';
  }
}

function tickClock() {
  const el = $('#clock');
  if (!el) return;
  el.textContent = new Date().toLocaleTimeString([], {
    hour12: false, hour: '2-digit', minute: '2-digit', second: '2-digit',
  });
}

async function init() {
  tickClock();
  setInterval(tickClock, 1000);
  await Promise.allSettled([checkEngine(), ensurePocs()]);
  await renderRoute();
  setInterval(checkEngine, 6000);
}

init();
