$ErrorActionPreference = 'Stop'

# Auto-detect whether run from 02_The_Revelatorium_Reader_App or repo root
if (Test-Path '.\index.html' -and (Split-Path (Get-Location).Path -Leaf) -eq '02_The_Revelatorium_Reader_App') {
    $appDir  = (Get-Location).Path
    $repoDir = Split-Path $appDir -Parent
} elseif (Test-Path '.\02_The_Revelatorium_Reader_App\index.html') {
    $repoDir = (Get-Location).Path
    $appDir  = (Resolve-Path '.\02_The_Revelatorium_Reader_App').Path
} elseif (Test-Path '.\index.html') {
    $appDir  = (Get-Location).Path
    $repoDir = $appDir
} else {
    throw "Could not find index.html. Run this script inside 02_The_Revelatorium_Reader_App or the repo root."
}

$indexPath = Join-Path $appDir 'index.html'
$swPath    = Join-Path $appDir 'sw.js'
$utf8NoBom = New-Object System.Text.UTF8Encoding $false

# 1. Archive old files cleanly into _archive/ (and keep _archive/ out of Git)
$stamp      = Get-Date -Format 'yyyyMMdd_HHmmss'
$archiveDir = Join-Path (Join-Path $repoDir '_archive') "reader_pre_v34_$stamp"
New-Item -ItemType Directory -Path $archiveDir -Force | Out-Null

Copy-Item $indexPath (Join-Path $archiveDir 'index.html') -Force
if (Test-Path $swPath) {
    Copy-Item $swPath (Join-Path $archiveDir 'sw.js') -Force
}
Write-Host "Archived old files to: $archiveDir" -ForegroundColor Cyan

$gitDir = Join-Path $repoDir '.git'
if (Test-Path $gitDir) {
    $gitignore = Join-Path $repoDir '.gitignore'
    $giContent = if (Test-Path $gitignore) { [System.IO.File]::ReadAllText($gitignore, [System.Text.Encoding]::UTF8) } else { '' }
    if ($giContent -notmatch '(?m)^_archive/?\s*$') {
        $prefix = if ($giContent.Length -gt 0 -and -not $giContent.EndsWith("`n")) { "`n" } else { '' }
        [System.IO.File]::WriteAllText($gitignore, $giContent + $prefix + "_archive/`n", $utf8NoBom)
        Write-Host "Added _archive/ to .gitignore" -ForegroundColor DarkCyan
    }
}

# 2. Slim V26 replacement: PWA Install, Update Toast & Unified Backup ONLY (zero legacy audio)
$cleanV26Block = @'
<!-- SUITE_V26_SHARED_JS_START -->
<script id="suitePwaAndBackupV34">
(function() {
  if (window.__suitePwaBackupV34Installed) return;
  window.__suitePwaBackupV34Installed = true;

  const AUDIO_PREF_KEY = 'revelatorium_suite_audio_v26';
  let deferredInstallPrompt = null;
  const isStandalone = () =>
    (window.matchMedia && window.matchMedia('(display-mode: standalone)').matches) ||
    window.navigator.standalone === true;
  const isIOS = () => /iPad|iPhone|iPod/.test(navigator.userAgent) && !window.MSStream;

  window.addEventListener('beforeinstallprompt', (e) => {
    e.preventDefault();
    deferredInstallPrompt = e;
    syncInstallButtons();
  });
  window.addEventListener('appinstalled', () => {
    deferredInstallPrompt = null;
    syncInstallButtons();
  });

  function showIosInstallModal() {
    let modal = document.getElementById('v26IosModal');
    if (!modal) {
      modal = document.createElement('div');
      modal.id = 'v26IosModal';
      modal.className = 'v26-ios-backdrop';
      modal.onclick = (e) => { if (e.target === modal) modal.classList.add('hidden'); };
      modal.innerHTML = `
        <div class="v26-ios-card">
          <div class="row-between">
            <strong style="font-family:var(--font-display); font-size:15px; color:var(--gold-light);">Install on iPhone / iPad</strong>
            <button type="button" class="btn btn-ghost btn-sm" onclick="document.getElementById('v26IosModal').classList.add('hidden')">\u2715</button>
          </div>
          <div style="font-size:12px; color:var(--text-sub); line-height:1.55;">
            1. Tap the Safari <strong>Share</strong> icon (square with upward arrow) at the bottom of your screen.<br/>
            2. Scroll down and tap <strong>Add to Home Screen</strong>.<br/>
            3. Tap <strong>Add</strong> \u2014 the app will launch full-screen offline!
          </div>
        </div>`;
      document.body.appendChild(modal);
    }
    modal.classList.remove('hidden');
  }

  window.V26_triggerInstall = async function() {
    if (deferredInstallPrompt) {
      deferredInstallPrompt.prompt();
      try { await deferredInstallPrompt.userChoice; } catch (_e) {}
      deferredInstallPrompt = null;
      syncInstallButtons();
      return;
    }
    if (isIOS()) { showIosInstallModal(); return; }
    alert('To install: open your browser menu (three dots) and click "Install App" or "Add to Home Screen".');
  };

  function syncInstallButtons() {
    const installed = isStandalone();
    document.querySelectorAll('.v26-install-btn').forEach(btn => {
      btn.classList.toggle('hidden', installed);
      if (deferredInstallPrompt) btn.textContent = '\u2B07 Install App Now (One-Click)';
      else if (isIOS()) btn.textContent = '\u2B07 Install on iPhone / iPad';
      else btn.textContent = '\u2B07 Install Offline App (PWA)';
    });
  }

  function showUpdateReadyToast() {
    let toast = document.getElementById('v27UpdateToast');
    if (!toast) {
      toast = document.createElement('button');
      toast.id = 'v27UpdateToast';
      toast.type = 'button';
      toast.className = 'v27-update-toast';
      toast.textContent = '\u2726 New update ready \u2014 Tap to Refresh';
      toast.onclick = () => window.location.reload();
      document.body.appendChild(toast);
    }
    toast.classList.remove('hidden');
  }

  function watchServiceWorkerUpdates() {
    if (!('serviceWorker' in navigator) || !window.location.protocol.startsWith('http')) return;
    let hadController = !!navigator.serviceWorker.controller;
    navigator.serviceWorker.addEventListener('controllerchange', () => {
      if (hadController) showUpdateReadyToast();
      hadController = true;
    });
    navigator.serviceWorker.getRegistration().then(reg => {
      if (!reg) return;
      if (reg.waiting && hadController) showUpdateReadyToast();
      reg.addEventListener('updatefound', () => {
        const nw = reg.installing;
        if (!nw) return;
        nw.addEventListener('statechange', () => {
          if (nw.state === 'installed' && navigator.serviceWorker.controller) {
            showUpdateReadyToast();
          }
        });
      });
    }).catch(() => {});
  }

  const BACKUP_KEYS = [
    'the_cubit_v5_state',
    'revelatorium_reader_v1_state',
    'revelatorium_shared_bookmarks_v1',
    'revelatorium_shared_theme_v1',
    AUDIO_PREF_KEY,
    'revelatorium_v27_wide_spacing'
  ];

  window.V26_exportSuiteBackup = function() {
    const dump = {
      app: 'The Revelatorium Companion Suite',
      schema: 'suite_backup_v27',
      exportedAt: new Date().toISOString(),
      storage: {}
    };
    BACKUP_KEYS.forEach(k => {
      try {
        const val = localStorage.getItem(k);
        if (val != null) dump.storage[k] = val;
      } catch (_e) {}
    });
    const stamp = new Date().toISOString().slice(0, 10);
    const blob = new Blob([JSON.stringify(dump, null, 2)], { type: 'application/json;charset=utf-8' });
    const a = document.createElement('a');
    a.href = URL.createObjectURL(blob);
    a.download = `Revelatorium_Suite_Backup_${stamp}.json`;
    a.click();
    setTimeout(() => URL.revokeObjectURL(a.href), 3000);
  };

  window.V26_importSuiteBackup = async function(fileList) {
    if (!fileList || !fileList.length) return;
    try {
      const text = await fileList[0].text();
      const parsed = JSON.parse(text);
      if (!parsed || !parsed.storage || typeof parsed.storage !== 'object') {
        alert('Invalid backup file. Please select a Revelatorium_Suite_Backup_*.json file.');
        return;
      }
      let restored = 0;
      BACKUP_KEYS.forEach(k => {
        if (typeof parsed.storage[k] === 'string') {
          localStorage.setItem(k, parsed.storage[k]);
          restored++;
        }
      });
      if (restored > 0) {
        alert(`Restored ${restored} progress records cleanly! Reloading to apply...`);
        window.location.reload();
      } else {
        alert('No matching progress entries found in that backup file.');
      }
    } catch (err) {
      alert('Could not read backup file: ' + ((err && err.message) || err));
    }
  };

  function mountInstallAndBackupCards() {
    const readerSheet = document.querySelector('#settingsModal .sheet');
    if (readerSheet && !document.getElementById('v26ReaderBackupCard')) {
      const card = document.createElement('div');
      card.id = 'v26ReaderBackupCard';
      card.className = 'card stack-sm';
      card.innerHTML = `
        <div style="font-size:10.5px; text-transform:uppercase; font-weight:700; color:var(--gold-light);">Install App &amp; Suite Progress Backup</div>
        <p style="font-size:11px; color:var(--text-muted); margin:0; line-height:1.4;">
          Save all mastered lessons, badges, daily reading pace, bookmarks, and notes into one portable JSON file.
        </p>
        <button type="button" onclick="V26_triggerInstall()" class="btn btn-gold btn-sm v26-install-btn" style="width:100%;">\u2B07 Install Offline App (PWA)</button>
        <div class="grid-2">
          <button type="button" onclick="V26_exportSuiteBackup()" class="btn btn-emerald btn-sm">\u2B07 Export Backup</button>
          <label class="btn btn-ghost btn-sm" style="cursor:pointer; text-align:center;">
            \u2B06 Restore Backup
            <input type="file" accept=".json" class="hidden" onchange="V26_importSuiteBackup(this.files)" />
          </label>
        </div>`;
      readerSheet.appendChild(card);
    }
    syncInstallButtons();
  }

  function bootPwa() {
    mountInstallAndBackupCards();
    watchServiceWorkerUpdates();
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', () => setTimeout(bootPwa, 140));
  else setTimeout(bootPwa, 140);
})();
</script>
<!-- SUITE_V26_SHARED_JS_END -->
'@

# 3. Slim V28 replacement: Chapter Audiobook Durations ONLY (zero legacy audio)
$cleanV28Block = @'
<!-- SUITE_V28_JS_START -->
<script id="readerDurationsV34">
(function() {
  if (window.__readerDurationsV34Installed) return;
  window.__readerDurationsV34Installed = true;
  if (!document.getElementById('readerOverlay')) return;

  let durManifest = null;

  function fmtHoursMins(totalSecs) {
    const s = Math.max(0, Math.round(Number(totalSecs) || 0));
    if (s <= 0) return '0m';
    const hrs = Math.floor(s / 3600);
    const mins = Math.round((s % 3600) / 60);
    return hrs > 0 ? `${hrs}h ${mins}m` : `${Math.max(1, mins)}m`;
  }

  async function refreshDurations() {
    try {
      const r = await fetch('./audiobook_manifest.json', { cache: 'no-cache' });
      if (r && r.ok) durManifest = await r.json();
    } catch (_e) {}
    decorateBookDurations();
  }

  function decorateBookDurations() {
    if (!durManifest || !durManifest.tracks || typeof CORPUS === 'undefined') return;
    const tracks = durManifest.tracks;
    const readSet = new Set((typeof state !== 'undefined' && Array.isArray(state.readChunks)) ? state.readChunks : []);

    const calcBookRem = (bookNum) => {
      let totalSec = 0, remSec = 0;
      (CORPUS.sections || []).filter(s => s.book_num === bookNum).forEach(sec => {
        const tr = tracks[sec.section_id];
        if (!tr || !Number(tr.duration_sec)) return;
        const d = Number(tr.duration_sec);
        totalSec += d;
        const allRead = (sec.chunks || []).length > 0 && sec.chunks.every(c => readSet.has(c.cid));
        if (!allRead) remSec += d;
      });
      return { totalSec, remSec };
    };

    const b1 = calcBookRem(1);
    const b2 = calcBookRem(2);
    const audioBar = document.getElementById('v26BookAudioBar');
    if (audioBar && (b1.totalSec > 0 || b2.totalSec > 0)) {
      let remEl = document.getElementById('v28HoursRemaining');
      if (!remEl) {
        remEl = document.createElement('div');
        remEl.id = 'v28HoursRemaining';
        remEl.style.cssText = 'font-size:10.5px; color:var(--emerald); font-weight:700;';
        const targetRow = audioBar.children[1];
        if (targetRow) targetRow.insertAdjacentElement('afterend', remEl);
        else audioBar.appendChild(remEl);
      }
      const parts = [];
      if (b1.totalSec > 0) parts.push(`Book I: ${fmtHoursMins(b1.remSec)} left (${fmtHoursMins(b1.totalSec)} total)`);
      if (b2.totalSec > 0) parts.push(`Book II: ${fmtHoursMins(b2.remSec)} left (${fmtHoursMins(b2.totalSec)} total)`);
      remEl.textContent = '\u23F1 ' + parts.join(' \u00B7 ');
    }

    const listEl = document.getElementById('sectionsList');
    if (listEl) {
      Array.from(listEl.children).forEach(card => {
        const readBtn = card.querySelector('button[onclick*="openReaderAtSection"]');
        if (!readBtn) return;
        const m = String(readBtn.getAttribute('onclick') || '').match(/openReaderAtSection\((\d+),/);
        if (!m) return;
        const sec = CORPUS.sections[Number(m[1])];
        if (!sec) return;
        const tr = tracks[sec.section_id];
        if (!tr || !Number(tr.duration_sec)) return;
        const dlBtn = card.querySelector('.v26-mp3-btn');
        const durLbl = tr.duration_label || fmtHoursMins(tr.duration_sec);
        if (dlBtn && !dlBtn.dataset.v28Dur) {
          dlBtn.dataset.v28Dur = '1';
          dlBtn.textContent = `\uD83C\uDFA7 ${durLbl} \u00B7 \u2B07`;
          dlBtn.title = `Download MP3 (${durLbl}${tr.size_mb ? ', ' + tr.size_mb + ' MB' : ''})`;
        }
      });
    }
  }

  const prevRenderBooks = window.renderBooksList;
  if (typeof prevRenderBooks === 'function') {
    window.renderBooksList = function() {
      const out = prevRenderBooks.apply(this, arguments);
      setTimeout(decorateBookDurations, 20);
      return out;
    };
  }

  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', () => setTimeout(refreshDurations, 220));
  else setTimeout(refreshDurations, 220);
})();
</script>
<!-- SUITE_V28_JS_END -->
'@

# 4. Single clean, uncluttered Audio Engine (v34):
#    - Zero 9-Solfeggio underlay behind other tracks
#    - Pure standalone 9-Solfeggio Resonance (174-963 Hz)
#    - Zero compressor/limiter distortion, zero 0.5s keep-alive WAV
#    - Separate tGain (fade), masterGain (volume), duckGain (speech ducking)
#    - Cached crossfaded 6s noise buffers + 300ms silent pre-buffer
#    - Single unified UI sync (dropdown, quick pills, overlay sheet, header icon)
$cleanAudioV34Block = @'
<!-- SUITE_V29_JS_START -->
<script id="suiteAudioV34">
(function() {
  if (window.__suiteAudioV34Installed) return;
  window.__suiteAudioV34Installed = true;

  const IS_READER = !!document.getElementById('readerOverlay');
  const IS_THEORY = !!document.getElementById('playerOverlay');
  if (!IS_READER && !IS_THEORY) return;

  const AUDIO_PREF_KEY = 'revelatorium_suite_audio_v26';
  const SOLF_9 = [174, 285, 396, 417, 528, 639, 741, 852, 963];
  const SOLF_TAPER = [0.052, 0.045, 0.039, 0.033, 0.030, 0.023, 0.018, 0.014, 0.011];
  const STARTUP_PREBUF_SEC = 0.30;

  const READER_TRACKS = [
    { id: 'none', label: 'Off (Silence)' },
    { id: 'emerald_sanctuary', label: '\u2726 Emerald Beatific Sanctuary' },
    { id: 'solfeggio_9', label: '\u25CE 9-Solfeggio Resonance (174\u2013963 Hz)' },
    { id: 'harmonic_drone', label: '\u25CE Harmonic Grounding Drone' },
    { id: 'heavenly_pad', label: '\u2728 Heavenly Pad' },
    { id: 'celestial_harp', label: '\u2728 Celestial Harp & Shimmer' },
    { id: 'fireplace', label: '\uD83D\uDD25 Crackling Fireplace' },
    { id: 'gentle_rain', label: '\uD83C\uDF27 Gentle Rain' },
    { id: 'night_wind', label: '\uD83C\uDF19 Night Wind & Soft Chimes' }
  ];

  const QUICK_PILLS = [
    { id: 'none', label: '\u23F9 Off' },
    { id: 'emerald_sanctuary', label: '\u2726 Sanctuary' },
    { id: 'solfeggio_9', label: '\u25CE 9-Solfeggio' },
    { id: 'heavenly_pad', label: '\u2728 Heavenly' },
    { id: 'fireplace', label: '\uD83D\uDD25 Fireplace' },
    { id: 'gentle_rain', label: '\uD83C\uDF27 Rain' },
    { id: 'harmonic_drone', label: '\u25CE Grounding' }
  ];

  let prefs = {
    sfxEnabled: false,
    readerTrack: 'none',
    theoryTrack: 'none',
    ambientVol: 0.30,
    droneHz: 432,
    wakeLockEnabled: false
  };

  function loadPrefs() {
    try {
      const raw = localStorage.getItem(AUDIO_PREF_KEY);
      if (raw) prefs = { ...prefs, ...JSON.parse(raw) };
    } catch (_e) {}
  }
  function savePrefs() {
    try { localStorage.setItem(AUDIO_PREF_KEY, JSON.stringify(prefs)); } catch (_e) {}
  }
  loadPrefs();

  let ctx = null;
  let masterGain = null;
  let duckGain = null;
  let activeGraph = null;
  let activeTrackId = 'none';
  let switchToken = 0;
  let duckIv = null;
  let lastDuckState = null;
  let unDuckTimer = null;
  let lastSliderTick = 0;
  let wakeLockSentinel = null;
  const noiseCache = new Map();

  function isVoicePlaying() {
    try {
      if (typeof window.speechSynthesis !== 'undefined' && window.speechSynthesis.speaking && !window.speechSynthesis.paused) {
        return true;
      }
    } catch (_e) {}
    if (typeof ttsState !== 'undefined' && ttsState && ttsState.active && !ttsState.paused) return true;
    const abBtn = document.getElementById('abPlayBtn');
    if (abBtn && String(abBtn.textContent || '').includes('Pause')) return true;
    return false;
  }

  function getBaseVol() {
    const raw = Math.max(0.05, Math.min(0.95, Number(prefs.ambientVol) || 0.30));
    const trim = (activeTrackId === 'solfeggio_9') ? 0.90 : 0.62;
    return raw * trim;
  }

  function ensureCtx() {
    try {
      if (navigator.audioSession && navigator.audioSession.type !== 'playback') {
        navigator.audioSession.type = 'playback';
      }
    } catch (_e) {}

    const AC = window.AudioContext || window.webkitAudioContext;
    if (!AC) return null;

    if (!ctx) {
      try { ctx = new AC({ latencyHint: 'playback' }); }
      catch (_e) { ctx = new AC(); }

      masterGain = ctx.createGain();
      duckGain = ctx.createGain();
      masterGain.gain.value = getBaseVol();
      duckGain.gain.value = 1.0;

      // Pure linear gain path (no compressor/limiter pumping or distortion)
      masterGain.connect(duckGain);
      duckGain.connect(ctx.destination);
    }

    if (ctx.state === 'suspended' || ctx.state === 'interrupted') {
      ctx.resume().catch(() => {});
    }
    return ctx;
  }

  // Resume AudioContext cleanly if mobile OS suspends it
  ['touchstart', 'pointerdown', 'click'].forEach((evt) => {
    window.addEventListener(evt, () => {
      if (ctx && (ctx.state === 'suspended' || ctx.state === 'interrupted') && activeTrackId !== 'none') {
        ctx.resume().catch(() => {});
      }
    }, { passive: true, capture: true });
  });

  // Cached 6-second seamlessly crossfaded noise buffer (zero loop click, zero rebuild stutter)
  function getNoiseBuffer(ac, kind) {
    const key = `${kind}_${ac.sampleRate}`;
    if (noiseCache.has(key)) return noiseCache.get(key);

    const sr = ac.sampleRate;
    const loopLen = sr * 6;
    const fadeLen = Math.floor(sr * 0.5);
    const raw = new Float32Array(loopLen + fadeLen);

    if (kind === 'brown') {
      let last = 0;
      for (let i = 0; i < raw.length; i++) {
        const w = Math.random() * 2 - 1;
        last = (last + 0.02 * w) / 1.02;
        raw[i] = last * 2.4;
      }
    } else {
      let b0 = 0, b1 = 0, b2 = 0, b3 = 0, b4 = 0, b5 = 0, b6 = 0;
      for (let i = 0; i < raw.length; i++) {
        const w = Math.random() * 2 - 1;
        b0 = 0.99886 * b0 + w * 0.0555179;
        b1 = 0.99332 * b1 + w * 0.0750759;
        b2 = 0.96900 * b2 + w * 0.1538520;
        b3 = 0.86650 * b3 + w * 0.3104856;
        b4 = 0.55000 * b4 + w * 0.5329522;
        b5 = -0.7616 * b5 - w * 0.0168980;
        raw[i] = (b0 + b1 + b2 + b3 + b4 + b5 + b6 + w * 0.5362) * 0.036;
        b6 = w * 0.115926;
      }
    }

    const buf = ac.createBuffer(1, loopLen, sr);
    const out = buf.getChannelData(0);
    out.set(raw.subarray(0, loopLen));
    for (let i = 0; i < fadeLen; i++) {
      const t = i / fadeLen;
      out[i] = out[i] * t + raw[loopLen + i] * (1 - t);
    }

    noiseCache.set(key, buf);
    return buf;
  }

  // Optional tactile UI Clicks (shares the single AudioContext)
  function playUiTone(freq, dur, vol, type, endFreq) {
    if (!prefs.sfxEnabled) return;
    const ac = ensureCtx();
    if (!ac) return;
    const now = ac.currentTime;
    const o = ac.createOscillator();
    const g = ac.createGain();
    o.type = type || 'sine';
    o.frequency.setValueAtTime(freq, now);
    if (endFreq) o.frequency.exponentialRampToValueAtTime(endFreq, now + dur);
    g.gain.setValueAtTime(0.0001, now);
    g.gain.linearRampToValueAtTime(vol, now + 0.008);
    g.gain.exponentialRampToValueAtTime(0.0001, now + dur);
    o.connect(g);
    g.connect(ac.destination);
    o.onended = () => { try { o.disconnect(); g.disconnect(); } catch (_e) {} };
    o.start(now);
    o.stop(now + dur + 0.02);
  }

  const SFX = {
    click: () => playUiTone(520, 0.045, 0.045, 'sine', 340),
    tick: () => {
      const now = Date.now();
      if (now - lastSliderTick < 65) return;
      lastSliderTick = now;
      playUiTone(680, 0.024, 0.028, 'triangle', 540);
    },
    ok: () => {
      playUiTone(523.25, 0.18, 0.05, 'sine');
      setTimeout(() => playUiTone(783.99, 0.28, 0.055, 'sine'), 85);
    },
    bad: () => playUiTone(210, 0.14, 0.045, 'triangle', 155),
    badge: () => {
      [523.25, 659.25, 783.99, 1046.5].forEach((f, idx) => {
        setTimeout(() => playUiTone(f, 0.55, 0.045, 'sine'), idx * 95);
      });
    }
  };
  window.V26_SFX = SFX;

  document.addEventListener('click', (e) => {
    if (!prefs.sfxEnabled) return;
    const btn = e.target && e.target.closest('button, .queue-item');
    if (btn) SFX.click();
  }, true);

  document.addEventListener('input', (e) => {
    if (!prefs.sfxEnabled) return;
    if (e.target && e.target.type === 'range') SFX.tick();
  }, true);

  function buildTrackGraph(ac, trackId, dest) {
    const nodes = [];
    const timers = [];
    const tGain = ac.createGain();
    const t0 = ac.currentTime + STARTUP_PREBUF_SEC;
    tGain.gain.setValueAtTime(0.0001, ac.currentTime);
    tGain.gain.setValueAtTime(0.0001, t0);
    tGain.gain.linearRampToValueAtTime(1.0, t0 + 0.85);
    tGain.connect(dest);
    nodes.push(tGain);

    const regOsc = (freq, type, gainVal, target) => {
      const o = ac.createOscillator(), g = ac.createGain();
      o.type = type;
      o.frequency.value = freq;
      g.gain.value = gainVal;
      o.connect(g);
      g.connect(target || tGain);
      o.start(t0);
      nodes.push(o, g);
    };

    const regChime = (freq, dur, peak, target, startAt) => {
      const st = startAt || ac.currentTime;
      const o = ac.createOscillator(), g = ac.createGain();
      o.type = 'sine';
      o.frequency.setValueAtTime(freq, st);
      g.gain.setValueAtTime(0.0001, st);
      g.gain.linearRampToValueAtTime(peak, st + 0.04);
      g.gain.exponentialRampToValueAtTime(0.0001, st + dur);
      o.connect(g);
      g.connect(target || tGain);
      o.onended = () => { try { o.disconnect(); g.disconnect(); } catch (_e) {} };
      o.start(st);
      o.stop(st + dur + 0.05);
    };

    if (trackId === 'solfeggio_9') {
      // Strictly pure 9 Solfeggio sine tones only (174-963 Hz)
      SOLF_9.forEach((hz, idx) => {
        regOsc(hz, 'sine', (SOLF_TAPER[idx] || 0.015) * 0.95, tGain);
      });
    } else if (trackId === 'emerald_sanctuary') {
      // Pure warm 528 Hz sanctuary pad + soft harp (ZERO 9-Solfeggio underlay)
      const lp = ac.createBiquadFilter();
      lp.type = 'lowpass';
      lp.frequency.value = 1150;
      lp.connect(tGain);
      nodes.push(lp);
      [132, 198, 264, 330, 396, 528].forEach((f, i) => {
        regOsc(f, i < 3 ? 'sine' : 'triangle', i < 2 ? 0.072 : 0.028, lp);
      });
      const harp = [528, 396, 660, 495, 440, 792];
      regChime(528, 2.8, 0.042, lp, t0 + 0.2);
      timers.push(setInterval(() => {
        if (ac.state === 'running') regChime(harp[Math.floor(Math.random() * harp.length)], 3.0, 0.042, lp);
      }, 2400));
    } else if (trackId === 'harmonic_drone') {
      const baseHz = Number(prefs.droneHz) || 432;
      const lp = ac.createBiquadFilter();
      lp.type = 'lowpass';
      lp.frequency.value = 880;
      lp.connect(tGain);
      nodes.push(lp);
      regOsc(baseHz / 2, 'sine', 0.11, lp);
      regOsc(baseHz, 'sine', 0.06, lp);
      regOsc(baseHz * 1.002, 'sine', 0.032, lp);
      regOsc((baseHz / 2) * 1.5, 'sine', 0.03, lp);
    } else if (trackId === 'heavenly_pad') {
      const lp = ac.createBiquadFilter();
      lp.type = 'lowpass';
      lp.frequency.value = 540;
      lp.connect(tGain);
      nodes.push(lp);
      [130.81, 196.0, 261.63, 392.0, 523.25].forEach((f, idx) => {
        regOsc(f, idx < 2 ? 'sine' : 'triangle', idx < 2 ? 0.08 : 0.03, lp);
        regOsc(f * 1.003, 'sine', 0.024, lp);
      });
    } else if (trackId === 'celestial_harp') {
      const lp = ac.createBiquadFilter();
      lp.type = 'lowpass';
      lp.frequency.value = 1750;
      lp.connect(tGain);
      nodes.push(lp);
      regOsc(130.81, 'sine', 0.052, lp);
      regOsc(196.0, 'sine', 0.034, lp);
      const scale = [261.63, 293.66, 329.63, 392.0, 440.0, 523.25, 659.25, 783.99];
      regChime(392.0, 2.5, 0.05, lp, t0 + 0.15);
      timers.push(setInterval(() => {
        if (ac.state === 'running') regChime(scale[Math.floor(Math.random() * scale.length)], 2.6, 0.052, lp);
      }, 1900));
    } else if (trackId === 'fireplace') {
      const src = ac.createBufferSource();
      src.buffer = getNoiseBuffer(ac, 'brown');
      src.loop = true;
      const lp = ac.createBiquadFilter();
      lp.type = 'lowpass';
      lp.frequency.value = 210;
      const rg = ac.createGain();
      rg.gain.value = 0.44;
      src.connect(lp); lp.connect(rg); rg.connect(tGain);
      src.start(t0);
      nodes.push(src, lp, rg);

      const popBuf = getNoiseBuffer(ac, 'pink');
      timers.push(setInterval(() => {
        if (ac.state !== 'running' || Math.random() > 0.52) return;
        const now = ac.currentTime;
        const ps = ac.createBufferSource();
        ps.buffer = popBuf;
        const bp = ac.createBiquadFilter();
        bp.type = 'bandpass';
        bp.frequency.value = 1400 + Math.random() * 2000;
        bp.Q.value = 3.0;
        const pg = ac.createGain();
        pg.gain.setValueAtTime(0.0001, now);
        pg.gain.linearRampToValueAtTime(0.11 + Math.random() * 0.12, now + 0.003);
        pg.gain.exponentialRampToValueAtTime(0.0001, now + 0.03);
        ps.connect(bp); bp.connect(pg); pg.connect(tGain);
        ps.onended = () => { try { ps.disconnect(); bp.disconnect(); pg.disconnect(); } catch (_e) {} };
        ps.start(now, Math.random() * 4.5, 0.06);
      }, 280));
    } else if (trackId === 'gentle_rain') {
      const src = ac.createBufferSource();
      src.buffer = getNoiseBuffer(ac, 'pink');
      src.loop = true;
      const hp = ac.createBiquadFilter();
      hp.type = 'highpass';
      hp.frequency.value = 140;
      const lp = ac.createBiquadFilter();
      lp.type = 'lowpass';
      lp.frequency.value = 1250;
      const g = ac.createGain();
      g.gain.value = 0.44;
      src.connect(hp); hp.connect(lp); lp.connect(g); g.connect(tGain);
      src.start(t0);
      nodes.push(src, hp, lp, g);
    } else if (trackId === 'night_wind') {
      const src = ac.createBufferSource();
      src.buffer = getNoiseBuffer(ac, 'pink');
      src.loop = true;
      const bp = ac.createBiquadFilter();
      bp.type = 'bandpass';
      bp.frequency.value = 380;
      bp.Q.value = 2.4;
      const wg = ac.createGain();
      wg.gain.value = 0.42;
      src.connect(bp); bp.connect(wg); wg.connect(tGain);
      src.start(t0);
      nodes.push(src, bp, wg);

      const notes = [523.25, 659.25, 783.99, 987.77];
      timers.push(setInterval(() => {
        if (ac.state === 'running' && Math.random() <= 0.45) {
          regChime(notes[Math.floor(Math.random() * notes.length)], 3.2, 0.025, tGain);
        }
      }, 3200));
    }

    let stopped = false;
    const hardStop = () => {
      if (stopped) return;
      stopped = true;
      timers.forEach((t) => clearInterval(t));
      nodes.forEach((n) => {
        try { if (typeof n.stop === 'function') n.stop(); } catch (_e) {}
        try { if (typeof n.disconnect === 'function') n.disconnect(); } catch (_e) {}
      });
    };

    return {
      stop: hardStop,
      fadeOutAndStop: (durSec) => {
        timers.forEach((t) => clearInterval(t));
        const d = durSec || 0.35;
        try {
          const now = ac.currentTime;
          tGain.gain.cancelScheduledValues(now);
          tGain.gain.setValueAtTime(Math.max(0.0001, tGain.gain.value), now);
          tGain.gain.linearRampToValueAtTime(0.0001, now + d);
        } catch (_e) {}
        setTimeout(hardStop, Math.round(d * 1000) + 60);
      }
    };
  }

  // Isolated voice ducking on duckGain (never collides with fade-in or volume slider)
  function syncDuck() {
    if (!ctx || !duckGain || !activeGraph) return;
    const speaking = isVoicePlaying();
    if (speaking) {
      if (unDuckTimer) { clearTimeout(unDuckTimer); unDuckTimer = null; }
      if (lastDuckState !== true) {
        lastDuckState = true;
        const now = ctx.currentTime;
        try {
          duckGain.gain.cancelScheduledValues(now);
          duckGain.gain.setTargetAtTime(0.28, now, 0.18);
        } catch (_e) {}
      }
    } else if (lastDuckState !== false && !unDuckTimer) {
      unDuckTimer = setTimeout(() => {
        unDuckTimer = null;
        if (!ctx || !duckGain || !activeGraph || isVoicePlaying()) return;
        lastDuckState = false;
        const now = ctx.currentTime;
        try {
          duckGain.gain.cancelScheduledValues(now);
          duckGain.gain.setTargetAtTime(1.0, now, 0.35);
        } catch (_e) {}
      }, 600);
    }
  }

  function clearDuckLoop() {
    if (duckIv) { clearInterval(duckIv); duckIv = null; }
    if (unDuckTimer) { clearTimeout(unDuckTimer); unDuckTimer = null; }
    lastDuckState = null;
  }

  function setAmbientTrack(trackId) {
    const tok = ++switchToken;
    const nextId = trackId || 'none';
    activeTrackId = nextId;
    if (IS_READER) prefs.readerTrack = nextId;
    else prefs.theoryTrack = nextId;
    savePrefs();

    // Smoothly fade out any currently playing graph on its own tGain
    if (activeGraph) {
      const old = activeGraph;
      activeGraph = null;
      old.fadeOutAndStop(nextId === 'none' ? 0.50 : 0.25);
    }
    clearDuckLoop();

    if (nextId === 'none') {
      syncUI();
      return;
    }

    const ac = ensureCtx();
    if (!ac || tok !== switchToken) { syncUI(); return; }

    const now = ac.currentTime;
    const speaking = isVoicePlaying();
    lastDuckState = speaking;
    try {
      masterGain.gain.cancelScheduledValues(now);
      masterGain.gain.setValueAtTime(getBaseVol(), now);
      duckGain.gain.cancelScheduledValues(now);
      duckGain.gain.setValueAtTime(speaking ? 0.28 : 1.0, now);
    } catch (_e) {}

    activeGraph = buildTrackGraph(ac, nextId, masterGain);
    duckIv = setInterval(syncDuck, 300);

    syncUI();
    setTimeout(syncUI, 380);
  }

  window.V26_setAmbientTrack = setAmbientTrack;

  window.V26_setAmbientVol = function(val) {
    prefs.ambientVol = Math.max(0.05, Math.min(0.95, Number(val) / 100));
    savePrefs();
    if (ctx && masterGain) {
      const now = ctx.currentTime;
      try {
        masterGain.gain.cancelScheduledValues(now);
        masterGain.gain.setTargetAtTime(getBaseVol(), now, 0.06);
      } catch (_e) {}
    }
    const pct = Math.round(prefs.ambientVol * 100);
    document.querySelectorAll('.v34-vol-slider').forEach(el => {
      if (Number(el.value) !== pct) el.value = String(pct);
    });
  };

  window.V26_toggleSfx = function() {
    prefs.sfxEnabled = !prefs.sfxEnabled;
    savePrefs();
    if (prefs.sfxEnabled) SFX.ok();
    syncUI();
  };

  window.V26_setDroneHz = function(hz) {
    prefs.droneHz = Number(hz) || 432;
    savePrefs();
    if (activeTrackId === 'harmonic_drone') setAmbientTrack('harmonic_drone');
    else syncUI();
  };

  async function syncWakeLock() {
    if (!('wakeLock' in navigator)) return;
    try {
      if (prefs.wakeLockEnabled && !document.hidden) {
        if (!wakeLockSentinel) wakeLockSentinel = await navigator.wakeLock.request('screen');
      } else if (wakeLockSentinel) {
        await wakeLockSentinel.release();
        wakeLockSentinel = null;
      }
    } catch (_e) { wakeLockSentinel = null; }
  }
  window.V26_toggleWakeLock = function() {
    prefs.wakeLockEnabled = !prefs.wakeLockEnabled;
    savePrefs();
    syncWakeLock();
    syncUI();
  };
  document.addEventListener('visibilitychange', syncWakeLock);

  window.V30_testChime = function() {
    const ac = ensureCtx();
    if (!ac) return;
    const now = ac.currentTime;
    [528, 792].forEach((hz, i) => {
      const o = ac.createOscillator(), g = ac.createGain();
      o.type = 'sine';
      o.frequency.value = hz;
      g.gain.setValueAtTime(0.0001, now + i * 0.12);
      g.gain.linearRampToValueAtTime(0.16, now + i * 0.12 + 0.02);
      g.gain.exponentialRampToValueAtTime(0.0001, now + i * 0.12 + 0.7);
      o.connect(g);
      g.connect(ac.destination);
      o.onended = () => { try { o.disconnect(); g.disconnect(); } catch (_e) {} };
      o.start(now + i * 0.12);
      o.stop(now + i * 0.12 + 0.75);
    });
    setTimeout(syncUI, 120);
  };

  function getStatusText() {
    if (activeTrackId === 'none') return 'Standby \u00B7 Tap a soundscape above';
    const st = ctx ? ctx.state : 'ready';
    if (st === 'running') {
      return activeTrackId === 'solfeggio_9'
        ? '\u25CF Playing (Pure 9-Solfeggio)'
        : '\u25CF Playing (Pure Audio)';
    }
    return '\u26A0 Audio paused \u2014 tap soundscape again';
  }

  function syncUI() {
    const isPlaying = activeTrackId !== 'none';
    const sel = document.getElementById('v26TrackSelect');
    if (sel) sel.value = activeTrackId;

    const hdr = document.getElementById('headerSoundToggle');
    if (hdr) {
      hdr.classList.toggle('sound-active', isPlaying || !!prefs.sfxEnabled);
      hdr.textContent = isPlaying ? '\uD83C\uDFB5 On' : '\uD83C\uDFB5';
    }

    const sfxBtn = document.getElementById('v26SfxBtn');
    if (sfxBtn) {
      sfxBtn.classList.toggle('on', !!prefs.sfxEnabled);
      sfxBtn.textContent = prefs.sfxEnabled ? '\u2713 Clicks: On' : 'Clicks: Off';
    }

    const wlBtn = document.getElementById('v26WakeBtn');
    if (wlBtn) {
      wlBtn.classList.toggle('on', !!prefs.wakeLockEnabled);
      wlBtn.textContent = prefs.wakeLockEnabled ? '\u2713 Keep Awake' : 'Wake Lock: Off';
    }

    const hzRow = document.getElementById('v26DroneHzRow');
    if (hzRow) {
      hzRow.classList.toggle('hidden', activeTrackId !== 'harmonic_drone');
      hzRow.querySelectorAll('[data-hz]').forEach(b => {
        b.classList.toggle('on', Number(b.dataset.hz) === Number(prefs.droneHz));
      });
    }

    document.querySelectorAll('.v29-track-pill').forEach(btn => {
      btn.classList.toggle('active', btn.dataset.track === activeTrackId);
    });

    document.querySelectorAll('.v29-overlay-music-btn').forEach(btn => {
      btn.classList.toggle('sound-active', isPlaying);
      btn.textContent = isPlaying ? '\uD83C\uDFB5 On' : '\uD83C\uDFB5';
    });

    const pct = Math.round((Number(prefs.ambientVol) || 0.30) * 100);
    document.querySelectorAll('.v34-vol-slider').forEach(el => {
      if (Number(el.value) !== pct) el.value = String(pct);
    });

    const statusTxt = getStatusText();
    document.querySelectorAll('.v30-status-txt').forEach(el => {
      el.textContent = statusTxt;
      el.style.color = isPlaying && ctx && ctx.state === 'running' ? '#6ee7b7' : 'var(--text-muted)';
    });
  }

  function buildPillsMarkup() {
    return QUICK_PILLS.map(it =>
      `<button type="button" class="v29-track-pill" data-track="${it.id}" onclick="V26_setAmbientTrack('${it.id}')">${it.label}</button>`
    ).join('');
  }

  window.V29_openSoundSheet = function() {
    ensureCtx();
    let bd = document.getElementById('v29SoundSheetBackdrop');
    if (!bd) {
      bd = document.createElement('div');
      bd.id = 'v29SoundSheetBackdrop';
      bd.className = 'v29-mobile-sheet-backdrop hidden';
      bd.onclick = (e) => { if (e.target === bd) bd.classList.add('hidden'); };
      const volPct = Math.round((Number(prefs.ambientVol) || 0.30) * 100);
      bd.innerHTML = `
        <div class="v29-mobile-sheet">
          <div class="row-between">
            <strong style="font-family:var(--font-display); font-size:14px; color:var(--gold-light);">\uD83C\uDFB5 Soundscapes &amp; 9-Solfeggio</strong>
            <button type="button" class="btn btn-ghost btn-sm" onclick="document.getElementById('v29SoundSheetBackdrop').classList.add('hidden')">Done</button>
          </div>
          <div class="v29-pill-grid">${buildPillsMarkup()}</div>
          <div class="row-between" style="gap:8px; padding-top:4px;">
            <span style="font-size:11px; color:var(--text-muted); font-weight:700;">Volume</span>
            <input type="range" class="v34-vol-slider" style="flex:1; accent-color:var(--gold);" min="5" max="95" value="${volPct}" oninput="V26_setAmbientVol(this.value)" />
          </div>
          <div class="v30-status-row">
            <span class="v30-status-txt">Standby</span>
            <button type="button" onclick="V30_testChime()" class="v26-chip-btn">\uD83D\uDD14 Test Chime</button>
          </div>
        </div>`;
      document.body.appendChild(bd);
    }
    bd.classList.remove('hidden');
    syncUI();
  };

  function mountSoundUI() {
    const appHeader = document.querySelector('#phoneFrame > header.app-header');
    if (appHeader && !document.getElementById('headerSoundToggle')) {
      const rightRow = appHeader.querySelector('.row');
      const btn = document.createElement('button');
      btn.id = 'headerSoundToggle';
      btn.type = 'button';
      btn.className = 'progress-pill';
      btn.style.cursor = 'pointer';
      btn.title = 'Ambient Soundscapes, 9-Solfeggio & UI Clicks';
      btn.textContent = '\uD83C\uDFB5';
      if (rightRow) rightRow.insertBefore(btn, rightRow.firstChild);
      else appHeader.appendChild(btn);

      const volPct = Math.round((Number(prefs.ambientVol) || 0.30) * 100);
      const drawer = document.createElement('div');
      drawer.id = 'v26SoundDrawer';
      drawer.className = 'v26-sound-drawer hidden';
      drawer.innerHTML = `
        <div class="v26-sound-row">
          <span style="font-size:10px; font-weight:700; text-transform:uppercase; color:var(--gold-light);">Soundscape</span>
          <select id="v26TrackSelect" class="v26-select" onchange="V26_setAmbientTrack(this.value)">
            ${READER_TRACKS.map(t => `<option value="${t.id}">${t.label}</option>`).join('')}
          </select>
          <input type="range" class="v26-vol v34-vol-slider" min="5" max="95" value="${volPct}" oninput="V26_setAmbientVol(this.value)" title="Ambient Volume" />
        </div>
        <div id="v29DrawerPills" class="v29-pill-grid">${buildPillsMarkup()}</div>
        <div id="v26DroneHzRow" class="v26-sound-row hidden">
          <span style="font-size:10px; color:var(--text-muted); font-weight:700;">Grounding Frequency:</span>
          <div class="row" style="gap:4px;">
            <button type="button" data-hz="396" onclick="V26_setDroneHz(396)" class="v26-chip-btn">396 Hz</button>
            <button type="button" data-hz="432" onclick="V26_setDroneHz(432)" class="v26-chip-btn">432 Hz</button>
            <button type="button" data-hz="528" onclick="V26_setDroneHz(528)" class="v26-chip-btn">528 Hz</button>
          </div>
        </div>
        <div class="v26-sound-row">
          <button type="button" id="v26SfxBtn" onclick="V26_toggleSfx()" class="v26-chip-btn">Clicks: Off</button>
          <button type="button" id="v26WakeBtn" onclick="V26_toggleWakeLock()" class="v26-chip-btn">Wake Lock: Off</button>
        </div>
        <div id="v30DrawerStatusRow" class="v30-status-row">
          <span class="v30-status-txt">Standby</span>
          <button type="button" onclick="V30_testChime()" class="v26-chip-btn">\uD83D\uDD14 Test Chime</button>
        </div>`;

      const themeDrawer = document.getElementById('suiteThemeDrawer');
      (themeDrawer || appHeader).insertAdjacentElement('afterend', drawer);
      btn.onclick = () => {
        drawer.classList.toggle('hidden');
        syncUI();
      };
    }

    const ttsBtn = document.getElementById('ttsHeaderBtn');
    if (ttsBtn && ttsBtn.parentElement && !document.getElementById('v29ReaderOverlayMusicBtn')) {
      const b = document.createElement('button');
      b.id = 'v29ReaderOverlayMusicBtn';
      b.type = 'button';
      b.className = 'btn btn-ghost btn-sm v29-overlay-music-btn';
      b.title = 'Open Soundscapes & 9-Solfeggio Music';
      b.textContent = '\uD83C\uDFB5';
      b.onclick = window.V29_openSoundSheet;
      ttsBtn.parentElement.insertBefore(b, ttsBtn);
    }

    activeTrackId = 'none';
    syncUI();
  }

  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', () => setTimeout(mountSoundUI, 150));
  else setTimeout(mountSoundUI, 150);
})();
</script>
<!-- SUITE_V29_JS_END -->
'@

# 5. Apply all 3 replacements safely using MatchEvaluator (preserves JS ${...} literally)
$html = [System.IO.File]::ReadAllText($indexPath, [System.Text.Encoding]::UTF8)
$oldBytes = [System.Text.Encoding]::UTF8.GetByteCount($html)

function Replace-MarkerBlock {
    param([string]$Text, [string]$StartMarker, [string]$EndMarker, [string]$Replacement)
    $pat = '(?s)' + [regex]::Escape($StartMarker) + '.*?' + [regex]::Escape($EndMarker)
    if ($Text -notmatch $pat) {
        throw "Could not find marker block $StartMarker ... $EndMarker in $indexPath. Aborting with no changes."
    }
    $eval = [System.Text.RegularExpressions.MatchEvaluator]{ param($m) $Replacement }
    return [regex]::Replace($Text, $pat, $eval, 1)
}

$html = Replace-MarkerBlock $html '<!-- SUITE_V26_SHARED_JS_START -->' '<!-- SUITE_V26_SHARED_JS_END -->' $cleanV26Block
$html = Replace-MarkerBlock $html '<!-- SUITE_V28_JS_START -->'        '<!-- SUITE_V28_JS_END -->'        $cleanV28Block
$html = Replace-MarkerBlock $html '<!-- SUITE_V29_JS_START -->'        '<!-- SUITE_V29_JS_END -->'        $cleanAudioV34Block

# Sanity-check balanced <script> tags before writing
$openScripts  = ([regex]::Matches($html, '<script\b', 'IgnoreCase')).Count
$closeScripts = ([regex]::Matches($html, '</script>', 'IgnoreCase')).Count
if ($openScripts -ne $closeScripts) {
    throw "Script tag mismatch ($openScripts open vs $closeScripts close). Aborting without modifying index.html."
}

[System.IO.File]::WriteAllText($indexPath, $html, $utf8NoBom)
$newBytes = [System.Text.Encoding]::UTF8.GetByteCount($html)
$savedKB  = [math]::Round(($oldBytes - $newBytes) / 1024, 1)
Write-Host "Patched $indexPath cleanly (removed $savedKB KB of stacked audio clutter)." -ForegroundColor Green

# 6. Bump sw.js cache version so installed PWAs pick up the clean build immediately
if (Test-Path $swPath) {
    $sw = [System.IO.File]::ReadAllText($swPath, [System.Text.Encoding]::UTF8)
    $updatedSw = [regex]::Replace($sw, "revelatorium-reader-pwa-v[0-9a-zA-Z_-]+", 'revelatorium-reader-pwa-v34-clean', 1)
    [System.IO.File]::WriteAllText($swPath, $updatedSw, $utf8NoBom)
    Write-Host "Bumped sw.js cache name -> revelatorium-reader-pwa-v34-clean" -ForegroundColor Green
}

Write-Host "`nAll checks passed! Next, test locally or push to GitHub:" -ForegroundColor Yellow
Write-Host "  git status"
Write-Host "  git add 02_The_Revelatorium_Reader_App/index.html 02_The_Revelatorium_Reader_App/sw.js .gitignore"
Write-Host '  git commit -m "Reader v34: strip stacked audio clutter and 9-Solfeggio underlay"'
Write-Host "  git push"