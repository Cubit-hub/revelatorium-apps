$ErrorActionPreference = 'Stop'

# Auto-detect whether run from 02_The_Revelatorium_Reader_App or repo root
$targetDir = if (Test-Path '.\index.html') {
    (Get-Location).Path
} elseif (Test-Path '.\02_The_Revelatorium_Reader_App\index.html') {
    (Resolve-Path '.\02_The_Revelatorium_Reader_App').Path
} else {
    throw "Could not find index.html. Run this script from 02_The_Revelatorium_Reader_App or the repo root."
}

$indexPath = Join-Path $targetDir 'index.html'
$swPath    = Join-Path $targetDir 'sw.js'
$archiveDir = Join-Path $targetDir 'archive'

# 1. Archive old files with timestamp
if (-not (Test-Path $archiveDir)) {
    New-Item -ItemType Directory -Path $archiveDir | Out-Null
}
$stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
Copy-Item $indexPath (Join-Path $archiveDir "index_pre_v34_$stamp.html") -Force
if (Test-Path $swPath) {
    Copy-Item $swPath (Join-Path $archiveDir "sw_pre_v34_$stamp.js") -Force
}
Write-Host "Archived old files to: $archiveDir" -ForegroundColor Cyan

# 2. New patched audio script (single-quoted here-string prevents PowerShell from altering $ or `)
$newScript = @'
<script id="suiteMobileAudioV33">
(function() {
  if (window.__suiteMobileAudioV33Installed) return;
  window.__suiteMobileAudioV33Installed = true;

  const IS_READER = !!document.getElementById('readerOverlay');
  const IS_THEORY = !!document.getElementById('playerOverlay');
  if (!IS_READER && !IS_THEORY) return;

  const AUDIO_PREF_KEY = 'revelatorium_suite_audio_v26';
  const SOLF_9 = [174, 285, 396, 417, 528, 639, 741, 852, 963];
  const SOLF_TAPER = [0.052, 0.045, 0.039, 0.033, 0.030, 0.023, 0.018, 0.014, 0.011];
  const UNDERLAY_MIN_AUDIBLE_SCALE = 0.0035;

  let ctx33 = null;
  let master33 = null;
  let duck33 = null;
  let limiter33 = null;
  let silentKeepAliveEl = null;
  let silentWavUrl = null;
  let remoteAudioEl = null;
  let loadedRemoteUrl = '';
  let resolvedSanctuaryUrl = null;
  let activeGraph = null;
  let activeTrackId = 'none';
  let duckIv = null;
  let lastDuckState = null;
  let unDuckTimer = null;

  function buildSilentWavUrl33() {
    if (silentWavUrl) return silentWavUrl;
    const sr = 44100, frames = sr * 10;
    const ab = new ArrayBuffer(44 + frames * 2);
    const v = new DataView(ab);
    const w = (o, s) => { for (let i = 0; i < s.length; i++) v.setUint8(o + i, s.charCodeAt(i)); };
    w(0, 'RIFF'); v.setUint32(4, 36 + frames * 2, true); w(8, 'WAVE');
    w(12, 'fmt '); v.setUint32(16, 16, true); v.setUint16(20, 1, true);
    v.setUint16(22, 1, true); v.setUint32(24, sr, true); v.setUint32(28, sr * 2, true);
    v.setUint16(32, 2, true); v.setUint16(34, 16, true); w(36, 'data'); v.setUint32(40, frames * 2, true);
    silentWavUrl = URL.createObjectURL(new Blob([ab], { type: 'audio/wav' }));
    return silentWavUrl;
  }

  function getPrefs33() {
    try {
      return {
        sfxEnabled: false,
        readerTrack: 'none',
        theoryTrack: 'none',
        ambientVol: 0.30,
        droneHz: 432,
        solfUnderlay: true,
        ...(JSON.parse(localStorage.getItem(AUDIO_PREF_KEY) || '{}'))
      };
    } catch (_e) {
      return { sfxEnabled: false, readerTrack: 'none', theoryTrack: 'none', ambientVol: 0.30, droneHz: 432, solfUnderlay: true };
    }
  }
  function savePrefs33(patch) {
    const p = { ...getPrefs33(), ...patch };
    try { localStorage.setItem(AUDIO_PREF_KEY, JSON.stringify(p)); } catch (_e) {}
    return p;
  }
  function setSavedTrack33(id) {
    if (IS_READER) savePrefs33({ readerTrack: id });
    else savePrefs33({ theoryTrack: id });
  }

  function isVoicePlaying33() {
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

  function getBaseVol33() {
    const raw = Math.max(0.05, Math.min(0.95, Number(getPrefs33().ambientVol) || 0.30));
    const trackTrim = (activeTrackId === 'solfeggio_9') ? 1.0 : 0.68;
    return raw * trackTrim;
  }

  function getRemoteTargetVol33() {
    const base = getBaseVol33();
    return isVoicePlaying33() ? base * 0.28 : base;
  }

  function activateMediaPlaybackSession33() {
    try {
      if (navigator.audioSession && navigator.audioSession.type !== 'playback') {
        navigator.audioSession.type = 'playback';
      }
    } catch (_e) {}
    try {
      if (!silentKeepAliveEl) {
        silentKeepAliveEl = document.createElement('audio');
        silentKeepAliveEl.src = buildSilentWavUrl33();
        silentKeepAliveEl.loop = true;
        silentKeepAliveEl.playsInline = true;
        silentKeepAliveEl.setAttribute('playsinline', '');
        silentKeepAliveEl.setAttribute('webkit-playsinline', '');
        silentKeepAliveEl.volume = 0.01;
      }
      if (silentKeepAliveEl.paused) {
        const p = silentKeepAliveEl.play();
        if (p && typeof p.catch === 'function') p.catch(() => {});
      }
    } catch (_e) {}
  }

  function ensureUnifiedCtx33() {
    activateMediaPlaybackSession33();
    const AC = window.AudioContext || window.webkitAudioContext;
    if (!AC) return null;
    if (!ctx33) {
      try { ctx33 = new AC({ latencyHint: 'playback' }); }
      catch (_e) { ctx33 = new AC(); }

      master33 = ctx33.createGain();
      duck33 = ctx33.createGain();
      limiter33 = ctx33.createDynamicsCompressor();
      limiter33.threshold.value = -2.0;
      limiter33.knee.value = 6;
      limiter33.ratio.value = 3;
      limiter33.attack.value = 0.01;
      limiter33.release.value = 0.25;

      master33.gain.value = 0.0001;
      duck33.gain.value = 1.0;
      master33.connect(duck33);
      duck33.connect(limiter33);
      limiter33.connect(ctx33.destination);

      try {
        const b = ctx33.createBuffer(1, 1, 22050);
        const s = ctx33.createBufferSource();
        s.buffer = b; s.connect(master33); s.start(0);
      } catch (_e) {}
    }
    if (ctx33.state === 'suspended' || ctx33.state === 'interrupted') {
      ctx33.resume().catch(() => {});
    }
    return ctx33;
  }

  ['touchstart', 'pointerdown', 'click'].forEach((evt) => {
    window.addEventListener(evt, () => {
      if (ctx33 && (ctx33.state === 'suspended' || ctx33.state === 'interrupted') && activeTrackId !== 'none') {
        ctx33.resume().catch(() => {});
      }
    }, { passive: true, capture: true });
  });

  async function preResolveSanctuaryUrl33() {
    const candidates = [];
    const mUrl = IS_READER ? './audiobook_manifest.json' : '../02_The_Revelatorium_Reader_App/audiobook_manifest.json';
    try {
      const r = await fetch(mUrl, { cache: 'no-cache' });
      if (r && r.ok) {
        const m = await r.json();
        const b = ((typeof state !== 'undefined' && state && state.audiobookBaseUrl) || (m && m.baseUrl) || '').replace(/\/?$/, '/');
        if (m && m.ambient && m.ambient.emerald_sanctuary) {
          const u = m.ambient.emerald_sanctuary;
          candidates.push(/^https?:\/\//i.test(u) || u.startsWith('.') || u.startsWith('/') ? u : b + u);
        }
        if (/^https?:\/\//i.test(b)) candidates.push(b + 'emerald_sanctuary.mp3');
      }
    } catch (_e) {}
    if (IS_READER) {
      candidates.push('./audio/emerald_sanctuary.mp3');
      candidates.push('./audio/01_Emerald_Beatific_Sanctuary_9Solfeggio.wav');
    } else {
      candidates.push('../02_The_Revelatorium_Reader_App/audio/emerald_sanctuary.mp3');
      candidates.push('../02_The_Revelatorium_Reader_App/audio/01_Emerald_Beatific_Sanctuary_9Solfeggio.wav');
    }
    for (const url of Array.from(new Set(candidates))) {
      try {
        const head = await fetch(url, { method: 'HEAD' });
        const ct = (head && head.headers && head.headers.get('content-type')) || '';
        if (head && head.ok && /audio|octet-stream/i.test(ct)) {
          resolvedSanctuaryUrl = url;
          break;
        }
      } catch (_e) {}
    }
  }

  function makeNoiseBuf33(ctx, kind) {
    const sr = ctx.sampleRate;
    const loopLen = sr * 6;
    const fadeLen = Math.floor(sr * 0.5);
    const raw = new Float32Array(loopLen + fadeLen);

    if (kind === 'brown') {
      let last = 0;
      for (let i = 0; i < raw.length; i++) {
        const w = Math.random() * 2 - 1;
        last = (last + 0.02 * w) / 1.02;
        raw[i] = last * 2.8;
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
        raw[i] = (b0 + b1 + b2 + b3 + b4 + b5 + b6 + w * 0.5362) * 0.04;
        b6 = w * 0.115926;
      }
    }

    const buf = ctx.createBuffer(1, loopLen, sr);
    const out = buf.getChannelData(0);
    out.set(raw.subarray(0, loopLen));
    for (let i = 0; i < fadeLen; i++) {
      const t = i / fadeLen;
      out[i] = out[i] * t + raw[loopLen + i] * (1 - t);
    }
    return buf;
  }

  function addUltraLowSolf9Underlay33(ctx, dest, nodes, scaleMult) {
    const bus = ctx.createGain();
    bus.gain.value = (typeof scaleMult === 'number') ? scaleMult : UNDERLAY_MIN_AUDIBLE_SCALE;
    bus.connect(dest);
    nodes.push(bus);

    SOLF_9.forEach((hz, idx) => {
      const o = ctx.createOscillator(), g = ctx.createGain();
      o.type = 'sine';
      o.frequency.value = hz;
      g.gain.value = (SOLF_TAPER[idx] || 0.015) * 0.85;
      o.connect(g);
      g.connect(bus);
      o.start();
      nodes.push(o, g);
    });
  }

  function buildPureSolfeggio9Track33(ctx, dest, nodes) {
    SOLF_9.forEach((hz, idx) => {
      const o = ctx.createOscillator(), g = ctx.createGain();
      o.type = 'sine';
      o.frequency.value = hz;
      g.gain.value = (SOLF_TAPER[idx] || 0.015) * 1.15;
      o.connect(g);
      g.connect(dest);
      o.start();
      nodes.push(o, g);
    });
  }

  function buildUnifiedTrack33(ctx, trackId, dest) {
    const nodes = [], timers = [], p = getPrefs33();
    const tGain = ctx.createGain(); tGain.gain.value = 1.0; tGain.connect(dest); nodes.push(tGain);

    const regOsc = (freq, type, gainVal, target) => {
      const o = ctx.createOscillator(), g = ctx.createGain();
      o.type = type; o.frequency.value = freq; g.gain.value = gainVal;
      o.connect(g); g.connect(target || tGain); o.start(); nodes.push(o, g);
    };
    const regChime = (freq, dur, peak, target) => {
      const now = ctx.currentTime;
      const o = ctx.createOscillator(), g = ctx.createGain();
      o.type = 'sine'; o.frequency.setValueAtTime(freq, now);
      g.gain.setValueAtTime(0.0001, now);
      g.gain.linearRampToValueAtTime(peak, now + 0.035);
      g.gain.exponentialRampToValueAtTime(0.0001, now + dur);
      o.connect(g); g.connect(target || tGain);
      o.onended = () => { try { o.disconnect(); g.disconnect(); } catch (_e) {} };
      o.start(now); o.stop(now + dur + 0.05);
    };

    if (trackId === 'solfeggio_9') {
      buildPureSolfeggio9Track33(ctx, tGain, nodes);
    } else if (trackId === 'emerald_sanctuary') {
      const lp = ctx.createBiquadFilter(); lp.type = 'lowpass'; lp.frequency.value = 1150;
      lp.connect(tGain); nodes.push(lp);
      [132, 198, 264, 330, 396, 528].forEach((f, i) => regOsc(f, i < 3 ? 'sine' : 'triangle', i < 2 ? 0.075 : 0.032, lp));
      addUltraLowSolf9Underlay33(ctx, tGain, nodes, UNDERLAY_MIN_AUDIBLE_SCALE);
      const harp = [528, 396, 660, 495, 440, 792];
      regChime(528, 2.8, 0.048, lp);
      timers.push(setInterval(() => { if (ctx.state === 'running') regChime(harp[Math.floor(Math.random() * harp.length)], 3.0, 0.048, lp); }, 2400));
    } else if (trackId === 'harmonic_drone') {
      const baseHz = Number(p.droneHz) || 432;
      const lp = ctx.createBiquadFilter(); lp.type = 'lowpass'; lp.frequency.value = 880;
      lp.connect(tGain); nodes.push(lp);
      regOsc(baseHz / 2, 'sine', 0.12, lp); regOsc(baseHz, 'sine', 0.065, lp);
      regOsc(baseHz * 1.002, 'sine', 0.036, lp); regOsc((baseHz / 2) * 1.5, 'sine', 0.034, lp);
    } else if (trackId === 'heavenly_pad') {
      const lp = ctx.createBiquadFilter(); lp.type = 'lowpass'; lp.frequency.value = 520;
      lp.connect(tGain); nodes.push(lp);
      [130.81, 196.0, 261.63, 392.0, 523.25].forEach((f, idx) => {
        regOsc(f, idx < 2 ? 'sine' : 'triangle', idx < 2 ? 0.085 : 0.034, lp);
        regOsc(f * 1.003, 'sine', 0.026, lp);
      });
    } else if (trackId === 'celestial_harp') {
      const lp = ctx.createBiquadFilter(); lp.type = 'lowpass'; lp.frequency.value = 1750;
      lp.connect(tGain); nodes.push(lp);
      regOsc(130.81, 'sine', 0.055, lp); regOsc(196.0, 'sine', 0.036, lp);
      const scale = [261.63, 293.66, 329.63, 392.0, 440.0, 523.25, 659.25, 783.99];
      regChime(392.0, 2.5, 0.055, lp);
      timers.push(setInterval(() => { if (ctx.state === 'running') regChime(scale[Math.floor(Math.random() * scale.length)], 2.6, 0.058, lp); }, 1900));
    } else if (trackId === 'fireplace') {
      const src = ctx.createBufferSource(); src.buffer = makeNoiseBuf33(ctx, 'brown'); src.loop = true;
      const lp = ctx.createBiquadFilter(); lp.type = 'lowpass'; lp.frequency.value = 210;
      const rg = ctx.createGain(); rg.gain.value = 0.48;
      src.connect(lp); lp.connect(rg); rg.connect(tGain); src.start(); nodes.push(src, lp, rg);
      const popBuf = makeNoiseBuf33(ctx, 'pink');
      timers.push(setInterval(() => {
        if (ctx.state !== 'running' || Math.random() > 0.55) return;
        const now = ctx.currentTime, ps = ctx.createBufferSource(); ps.buffer = popBuf;
        const bp = ctx.createBiquadFilter(); bp.type = 'bandpass'; bp.frequency.value = 1400 + Math.random() * 2000; bp.Q.value = 3.0;
        const pg = ctx.createGain(); pg.gain.setValueAtTime(0.0001, now);
        pg.gain.linearRampToValueAtTime(0.15 + Math.random() * 0.16, now + 0.003);
        pg.gain.exponentialRampToValueAtTime(0.0001, now + 0.03);
        ps.connect(bp); bp.connect(pg); pg.connect(tGain);
        ps.onended = () => { try { ps.disconnect(); bp.disconnect(); pg.disconnect(); } catch (_e) {} };
        ps.start(now, Math.random() * 4.5, 0.07);
      }, 270));
    } else if (trackId === 'gentle_rain') {
      const src = ctx.createBufferSource(); src.buffer = makeNoiseBuf33(ctx, 'pink'); src.loop = true;
      const lp = ctx.createBiquadFilter(); lp.type = 'lowpass'; lp.frequency.value = 1250;
      const hp = ctx.createBiquadFilter(); hp.type = 'highpass'; hp.frequency.value = 140;
      const g = ctx.createGain(); g.gain.value = 0.45;
      src.connect(hp); hp.connect(lp); lp.connect(g); g.connect(tGain); src.start(); nodes.push(src, hp, lp, g);
    } else if (trackId === 'night_wind') {
      const src = ctx.createBufferSource(); src.buffer = makeNoiseBuf33(ctx, 'pink'); src.loop = true;
      const bp = ctx.createBiquadFilter(); bp.type = 'bandpass'; bp.frequency.value = 380; bp.Q.value = 2.4;
      const wg = ctx.createGain(); wg.gain.value = 0.44;
      src.connect(bp); bp.connect(wg); wg.connect(tGain); src.start(); nodes.push(src, bp, wg);
      const notes = [523.25, 659.25, 783.99, 987.77];
      timers.push(setInterval(() => { if (ctx.state === 'running' && Math.random() <= 0.45) regChime(notes[Math.floor(Math.random() * notes.length)], 3.2, 0.028, tGain); }, 3200));
    } else if (trackId === 'cosmic_pulse') {
      const lp = ctx.createBiquadFilter(); lp.type = 'lowpass'; lp.frequency.value = 920; lp.connect(tGain); nodes.push(lp);
      regOsc(110.0, 'sine', 0.095, lp); regOsc(164.81, 'triangle', 0.034, lp);
      const arp = [220.0, 261.63, 329.63, 392.0, 329.63, 261.63]; let st = 0; regChime(arp[0], 0.9, 0.048, lp);
      timers.push(setInterval(() => { if (ctx.state === 'running') { st++; regChime(arp[st % arp.length], 0.9, 0.048, lp); } }, 620));
    } else if (trackId === 'crystalline_matrix') {
      const lp = ctx.createBiquadFilter(); lp.type = 'lowpass'; lp.frequency.value = 2000; lp.connect(tGain); nodes.push(lp);
      regOsc(146.83, 'sine', 0.072, lp);
      const notes = [293.66, 369.99, 440.0, 587.33, 659.25, 880.0]; let st = 0; regChime(notes[0], 1.5, 0.044, lp);
      timers.push(setInterval(() => { if (ctx.state === 'running') { st++; regChime(notes[st % notes.length], 1.5, 0.044, lp); } }, 860));
    } else if (trackId === 'deep_space') {
      const lp = ctx.createBiquadFilter(); lp.type = 'lowpass'; lp.frequency.value = 680; lp.connect(tGain); nodes.push(lp);
      [82.41, 123.47, 164.81, 246.94, 329.63].forEach((f, i) => regOsc(f, i < 2 ? 'sine' : 'triangle', i < 2 ? 0.088 : 0.028, lp));
    }

    if (p.solfUnderlay !== false && trackId !== 'harmonic_drone' && trackId !== 'solfeggio_9' && trackId !== 'emerald_sanctuary' && trackId !== 'none') {
      addUltraLowSolf9Underlay33(ctx, tGain, nodes, UNDERLAY_MIN_AUDIBLE_SCALE);
    }

    return {
      stop: () => {
        timers.forEach((t) => clearInterval(t));
        nodes.forEach((n) => {
          try { if (typeof n.stop === 'function') n.stop(); } catch (_e) {}
          try { if (typeof n.disconnect === 'function') n.disconnect(); } catch (_e) {}
        });
      }
    };
  }

  function syncDuck33() {
    if (!ctx33 || !duck33 || !activeGraph) return;
    const speaking = isVoicePlaying33();
    if (speaking) {
      if (unDuckTimer) { clearTimeout(unDuckTimer); unDuckTimer = null; }
      if (lastDuckState !== true) {
        lastDuckState = true;
        const now = ctx33.currentTime;
        try {
          duck33.gain.cancelScheduledValues(now);
          duck33.gain.setTargetAtTime(0.28, now, 0.18);
        } catch (_e) {}
      }
    } else if (lastDuckState !== false && !unDuckTimer) {
      unDuckTimer = setTimeout(() => {
        unDuckTimer = null;
        if (!ctx33 || !duck33 || !activeGraph || isVoicePlaying33()) return;
        lastDuckState = false;
        const now = ctx33.currentTime;
        try {
          duck33.gain.cancelScheduledValues(now);
          duck33.gain.setTargetAtTime(1.0, now, 0.35);
        } catch (_e) {}
      }, 600);
    }
  }

  function stopUnifiedAudio33() {
    if (duckIv) { clearInterval(duckIv); duckIv = null; }
    if (unDuckTimer) { clearTimeout(unDuckTimer); unDuckTimer = null; }
    lastDuckState = null;
    if (activeGraph) { try { activeGraph.stop(); } catch (_e) {} activeGraph = null; }
    if (remoteAudioEl) { try { remoteAudioEl.pause(); } catch (_e) {} }
    if (silentKeepAliveEl && activeTrackId === 'none') { try { silentKeepAliveEl.pause(); } catch (_e) {} }
  }

  const origSetAmb33 = window.V26_setAmbientTrack;
  window.V26_setAmbientTrack = function(trackId) {
    if (typeof origSetAmb33 === 'function' && activeTrackId === 'none') {
      try { origSetAmb33('none'); } catch (_e) {}
    }
    activeTrackId = trackId || 'none';
    setSavedTrack33(activeTrackId);

    if (activeTrackId === 'none') {
      if (ctx33 && master33 && activeGraph) {
        const old = activeGraph; activeGraph = null;
        const now = ctx33.currentTime;
        try {
          master33.gain.cancelScheduledValues(now);
          master33.gain.setValueAtTime(Math.max(0.0001, master33.gain.value), now);
          master33.gain.linearRampToValueAtTime(0.0001, now + 0.65);
        } catch (_e) {}
        setTimeout(() => { try { old.stop(); } catch (_e) {} }, 700);
      }
      if (remoteAudioEl) { try { remoteAudioEl.pause(); } catch (_e) {} }
      if (duckIv) { clearInterval(duckIv); duckIv = null; }
      if (unDuckTimer) { clearTimeout(unDuckTimer); unDuckTimer = null; }
      lastDuckState = null;
      if (silentKeepAliveEl) { try { silentKeepAliveEl.pause(); } catch (_e) {} }
      syncMobileAudioUI33();
      return;
    }

    stopUnifiedAudio33();
    const ctx = ensureUnifiedCtx33();
    if (!ctx) return;

    if (activeTrackId === 'emerald_sanctuary' && resolvedSanctuaryUrl) {
      if (!remoteAudioEl) {
        remoteAudioEl = document.createElement('audio');
        remoteAudioEl.loop = true; remoteAudioEl.playsInline = true;
        remoteAudioEl.setAttribute('playsinline', ''); remoteAudioEl.setAttribute('webkit-playsinline', '');
      }
      if (loadedRemoteUrl !== resolvedSanctuaryUrl) {
        loadedRemoteUrl = resolvedSanctuaryUrl;
        remoteAudioEl.src = resolvedSanctuaryUrl;
      }
      remoteAudioEl.volume = getRemoteTargetVol33();
      const pr = remoteAudioEl.play();
      if (pr && typeof pr.catch === 'function') {
        pr.catch(() => {
          if (activeTrackId === 'emerald_sanctuary' && !activeGraph) {
            activeGraph = buildUnifiedTrack33(ctx, 'emerald_sanctuary', master33);
            const now = ctx.currentTime;
            master33.gain.cancelScheduledValues(now);
            master33.gain.setValueAtTime(0.0001, now);
            master33.gain.linearRampToValueAtTime(getBaseVol33(), now + 0.9);
            duck33.gain.setValueAtTime(isVoicePlaying33() ? 0.28 : 1.0, now);
            lastDuckState = isVoicePlaying33();
            duckIv = setInterval(syncDuck33, 300);
          }
        });
      }
      duckIv = setInterval(() => {
        if (!remoteAudioEl || remoteAudioEl.paused) return;
        const t = getRemoteTargetVol33();
        if (Math.abs(t - remoteAudioEl.volume) < 0.005) return;
        remoteAudioEl.volume = Math.max(0, Math.min(1, remoteAudioEl.volume + (t - remoteAudioEl.volume) * 0.25));
      }, 150);
    } else {
      activeGraph = buildUnifiedTrack33(ctx, activeTrackId, master33);
      const now = ctx.currentTime;
      const vol = getBaseVol33();
      const speaking = isVoicePlaying33();
      lastDuckState = speaking;
      try {
        duck33.gain.cancelScheduledValues(now);
        duck33.gain.setValueAtTime(speaking ? 0.28 : 1.0, now);
        master33.gain.cancelScheduledValues(now);
        master33.gain.setValueAtTime(0.0001, now);
        master33.gain.linearRampToValueAtTime(vol, now + 0.85);
      } catch (_e) {}
      duckIv = setInterval(syncDuck33, 300);
    }

    syncMobileAudioUI33();
    setTimeout(syncMobileAudioUI33, 260);
  };

  window.V26_setAmbientVol = function(val) {
    const v = Math.max(0.05, Math.min(0.95, Number(val) / 100));
    savePrefs33({ ambientVol: v });
    if (ctx33 && master33 && activeGraph) {
      const now = ctx33.currentTime;
      try {
        master33.gain.cancelScheduledValues(now);
        master33.gain.setTargetAtTime(getBaseVol33(), now, 0.08);
      } catch (_e) {}
    }
    if (remoteAudioEl && !remoteAudioEl.paused) remoteAudioEl.volume = getRemoteTargetVol33();
  };

  window.V26_setDroneHz = function(hz) {
    savePrefs33({ droneHz: hz });
    if (activeTrackId === 'harmonic_drone') window.V26_setAmbientTrack('harmonic_drone');
    else syncMobileAudioUI33();
  };

  window.V27_toggleSolfUnderlay = function() {
    const cur = getPrefs33().solfUnderlay !== false;
    savePrefs33({ solfUnderlay: !cur });
    if (activeTrackId !== 'none' && activeTrackId !== 'harmonic_drone' && activeTrackId !== 'solfeggio_9' && activeTrackId !== 'emerald_sanctuary') {
      window.V26_setAmbientTrack(activeTrackId);
    } else {
      syncMobileAudioUI33();
    }
  };

  window.V30_testChime = function() {
    const ctx = ensureUnifiedCtx33();
    if (!ctx) return;
    const now = ctx.currentTime;
    [528, 792].forEach((hz, i) => {
      const o = ctx.createOscillator(), g = ctx.createGain();
      o.type = 'sine'; o.frequency.value = hz;
      g.gain.setValueAtTime(0.0001, now + i * 0.12);
      g.gain.linearRampToValueAtTime(0.20, now + i * 0.12 + 0.02);
      g.gain.exponentialRampToValueAtTime(0.0001, now + i * 0.12 + 0.7);
      o.connect(g); g.connect(limiter33 || ctx.destination);
      o.onended = () => { try { o.disconnect(); g.disconnect(); } catch (_e) {} };
      o.start(now + i * 0.12); o.stop(now + i * 0.12 + 0.75);
    });
    setTimeout(syncMobileAudioUI33, 120);
  };

  const QUICK_PILLS_READER = [
    { id: 'none', label: '\u23F9 Off' },
    { id: 'emerald_sanctuary', label: '\u2726 Sanctuary' },
    { id: 'solfeggio_9', label: '\u25CE 9-Solfeggio' },
    { id: 'heavenly_pad', label: '\u2728 Heavenly' },
    { id: 'fireplace', label: '\uD83D\uDD25 Fireplace' },
    { id: 'gentle_rain', label: '\uD83C\uDF27 Rain' },
    { id: 'harmonic_drone', label: '\u25CE Grounding' }
  ];
  const QUICK_PILLS_THEORY = [
    { id: 'none', label: '\u23F9 Off' },
    { id: 'emerald_sanctuary', label: '\u2726 Sanctuary' },
    { id: 'cosmic_pulse', label: '\u25C8 Pulse' },
    { id: 'crystalline_matrix', label: '\u2B21 Matrix' },
    { id: 'solfeggio_9', label: '\u25CE 9-Solfeggio' },
    { id: 'gentle_rain', label: '\uD83C\uDF27 Rain' }
  ];

  function getAudioStatusText33() {
    if (activeTrackId === 'none') return 'Standby \u00B7 Tap a soundscape above';
    const st = ctx33 ? ctx33.state : 'ready';
    if (remoteAudioEl && !remoteAudioEl.paused) return '\u25CF Playing (Media Audio)';
    if (st === 'running') return activeTrackId === 'solfeggio_9' ? '\u25CF Playing (Pure 9-Solfeggio)' : '\u25CF Playing (Smooth Playback)';
    return '\u26A0 Audio paused \u2014 tap pill again';
  }

  function syncMobileAudioUI33() {
    const isPlaying = activeTrackId && activeTrackId !== 'none';
    const sel = document.getElementById('v26TrackSelect'); if (sel) sel.value = activeTrackId;
    const hdr = document.getElementById('headerSoundToggle');
    if (hdr) {
      hdr.classList.toggle('sound-active', isPlaying || !!getPrefs33().sfxEnabled);
      hdr.textContent = isPlaying ? '\uD83C\uDFB5 On' : '\uD83C\uDFB5';
    }
    const bedBtn = document.getElementById('v27SolfBedBtn');
    if (bedBtn) {
      const on = getPrefs33().solfUnderlay !== false;
      bedBtn.classList.toggle('on', on);
      bedBtn.textContent = on ? '\u25CE 9-Solf Bed: On' : '9-Solf Bed: Off';
    }
    const hzRow = document.getElementById('v26DroneHzRow');
    if (hzRow) {
      hzRow.classList.toggle('hidden', activeTrackId !== 'harmonic_drone');
      hzRow.querySelectorAll('[data-hz]').forEach((b) => b.classList.toggle('on', Number(b.dataset.hz) === Number(getPrefs33().droneHz)));
    }
    document.querySelectorAll('.v29-track-pill').forEach((btn) => btn.classList.toggle('active', btn.dataset.track === activeTrackId));
    document.querySelectorAll('.v29-overlay-music-btn').forEach((btn) => {
      btn.classList.toggle('sound-active', isPlaying);
      btn.textContent = isPlaying ? '\uD83C\uDFB5 On' : '\uD83C\uDFB5';
    });
    const statusTxt = getAudioStatusText33();
    document.querySelectorAll('.v30-status-txt').forEach((el) => {
      el.textContent = statusTxt;
      el.style.color = isPlaying && ctx33 && ctx33.state === 'running' ? '#6ee7b7' : 'var(--text-muted)';
    });
  }

  function buildPillsMarkup33() {
    const list = IS_READER ? QUICK_PILLS_READER : QUICK_PILLS_THEORY;
    return list.map((it) =>
      `<button type="button" class="v29-track-pill" data-track="${it.id}" onclick="V26_setAmbientTrack('${it.id}')">${it.label}</button>`
    ).join('');
  }

  window.V29_openSoundSheet = function() {
    ensureUnifiedCtx33();
    let bd = document.getElementById('v29SoundSheetBackdrop');
    if (!bd) {
      bd = document.createElement('div');
      bd.id = 'v29SoundSheetBackdrop';
      bd.className = 'v29-mobile-sheet-backdrop hidden';
      bd.onclick = (e) => { if (e.target === bd) bd.classList.add('hidden'); };
      const volPct = Math.round((Number(getPrefs33().ambientVol) || 0.30) * 100);
      bd.innerHTML = `
        <div class="v29-mobile-sheet">
          <div class="row-between">
            <strong style="font-family:var(--font-display); font-size:14px; color:var(--gold-light);">\uD83C\uDFB5 Soundscapes &amp; 9-Solfeggio</strong>
            <button type="button" class="btn btn-ghost btn-sm" onclick="document.getElementById('v29SoundSheetBackdrop').classList.add('hidden')">Done</button>
          </div>
          <div class="v29-pill-grid">${buildPillsMarkup33()}</div>
          <div class="row-between" style="gap:8px; padding-top:4px;">
            <span style="font-size:11px; color:var(--text-muted); font-weight:700;">Volume</span>
            <input type="range" style="flex:1; accent-color:var(--gold);" min="5" max="95" value="${volPct}" oninput="V26_setAmbientVol(this.value)" />
          </div>
          <div class="v30-status-row">
            <span class="v30-status-txt">Standby</span>
            <button type="button" onclick="V30_testChime()" class="v26-chip-btn">\uD83D\uDD14 Test Chime</button>
          </div>
        </div>`;
      document.body.appendChild(bd);
    }
    bd.classList.remove('hidden');
    syncMobileAudioUI33();
  };

  function mountMobileAudioUpgrades33() {
    const drawer = document.getElementById('v26SoundDrawer');
    if (drawer && !document.getElementById('v29DrawerPills')) {
      const grid = document.createElement('div');
      grid.id = 'v29DrawerPills'; grid.className = 'v29-pill-grid'; grid.innerHTML = buildPillsMarkup33();
      drawer.insertBefore(grid, drawer.children[1] || null);
    }
    if (drawer && !document.getElementById('v30DrawerStatusRow')) {
      const st = document.createElement('div');
      st.id = 'v30DrawerStatusRow'; st.className = 'v30-status-row';
      st.innerHTML = `<span class="v30-status-txt">Standby</span><button type="button" onclick="V30_testChime()" class="v26-chip-btn">\uD83D\uDD14 Test Chime</button>`;
      drawer.appendChild(st);
    }
    if (IS_READER) {
      const ttsBtn = document.getElementById('ttsHeaderBtn');
      if (ttsBtn && ttsBtn.parentElement && !document.getElementById('v29ReaderOverlayMusicBtn')) {
        const b = document.createElement('button');
        b.id = 'v29ReaderOverlayMusicBtn'; b.type = 'button'; b.className = 'btn btn-ghost btn-sm v29-overlay-music-btn';
        b.title = 'Open Soundscapes & 9-Solfeggio Music'; b.textContent = '\uD83C\uDFB5'; b.onclick = window.V29_openSoundSheet;
        ttsBtn.parentElement.insertBefore(b, ttsBtn);
      }
    }
    if (IS_THEORY) {
      const srcBtn = document.querySelector('#playerOverlay button[onclick="jumpPlayerToSource()"]');
      if (srcBtn && srcBtn.parentElement && !document.getElementById('v29TheoryOverlayMusicBtn')) {
        const b = document.createElement('button');
        b.id = 'v29TheoryOverlayMusicBtn'; b.type = 'button'; b.className = 'btn btn-ghost btn-sm v29-overlay-music-btn';
        b.title = 'Open Soundscapes & 9-Solfeggio Music'; b.textContent = '\uD83C\uDFB5'; b.onclick = window.V29_openSoundSheet;
        srcBtn.parentElement.insertBefore(b, srcBtn);
      }
    }
    activeTrackId = 'none';
    syncMobileAudioUI33();
  }

  function bootV33() { preResolveSanctuaryUrl33(); mountMobileAudioUpgrades33(); }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', () => setTimeout(bootV33, 260));
  else setTimeout(bootV33, 260);
})();
</script>
'@

# 3. Patch index.html (UTF-8 without BOM)
$utf8NoBom = New-Object System.Text.UTF8Encoding $false
$html = [System.IO.File]::ReadAllText($indexPath, [System.Text.Encoding]::UTF8)
$pattern = '(?s)<script id="suiteMobileAudioV33">.*?</script>'

if ($html -notmatch $pattern) {
    throw "Could not find <script id=`"suiteMobileAudioV33`"> in $indexPath. No files were modified."
}

$updatedHtml = [regex]::Replace($html, $pattern, { param($m) $newScript }, 1)
[System.IO.File]::WriteAllText($indexPath, $updatedHtml, $utf8NoBom)
Write-Host "Updated: $indexPath" -ForegroundColor Green

# 4. Bump sw.js cache version v33 -> v34
if (Test-Path $swPath) {
    $sw = [System.IO.File]::ReadAllText($swPath, [System.Text.Encoding]::UTF8)
    $updatedSw = $sw -replace 'revelatorium-reader-pwa-v33', 'revelatorium-reader-pwa-v34'
    [System.IO.File]::WriteAllText($swPath, $updatedSw, $utf8NoBom)
    Write-Host "Bumped cache version in: $swPath (v34)" -ForegroundColor Green
}

Write-Host "`nDone! Next, run:" -ForegroundColor Yellow
Write-Host "  git add ."
Write-Host '  git commit -m "Fix background audio chopping (v34)"'
Write-Host "  git push"