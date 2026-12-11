#!/usr/bin/env python3
"""
add_cubit_companion_link.py
---------------------------
Upgrades `the_cubit_interactive_mobile_prototype_v2.html` inside `01_The_Cubit_Theory_App` with:
  1. PWA installability (`manifest.json`, `sw.js`, `icon.svg`, `apple-touch-icon.png`).
  2. Top-header `📖 Reader` pill button linking directly to `02_The_Revelatorium_Reader_App`
     (`../02_The_Revelatorium_Reader_App/index.html` by default, or any custom URL).
  3. Bidirectional Deep-Linking:
     - Incoming `?lesson=t1_l3` or `?term=cubit` opens that exact interactive lab or glossary card.
     - Outgoing `📖 Full Chapter` button in the Lesson Player opens the matching Book I/II Starrgram
       directly inside `02_The_Revelatorium_Reader_App`.
  4. Shared Glossary Stars (`revelatorium_shared_bookmarks_v1`) synced across both apps.
  5. Writes both `the_cubit_interactive_mobile_prototype_v2.html` and `index.html`.

Zero external dependencies (Python 3.9+ standard library only).

Usage (PowerShell):
  python add_cubit_companion_link.py
"""

from __future__ import annotations

import re
import shutil
from pathlib import Path


PWA_HEAD_TAGS = """  <meta name="theme-color" content="#060d10" />
  <meta name="apple-mobile-web-app-capable" content="yes" />
  <meta name="apple-mobile-web-app-status-bar-style" content="black-translucent" />
  <meta name="apple-mobile-web-app-title" content="The Cubit" />
  <link rel="manifest" href="manifest.json" />
  <link rel="icon" type="image/svg+xml" href="icon.svg" />
  <link rel="apple-touch-icon" sizes="180x180" href="apple-touch-icon.png" />
"""

NEW_HEADER_PILL = """      <div class="row" style="gap: 6px; flex-shrink: 0;">
        <button onclick="openCompanionReader()" class="progress-pill" style="cursor: pointer; border-color: rgba(16,185,129,0.45); color: #6ee7b7;" title="Switch to The Revelatorium Reader (Books I &amp; II)">
          📖 Reader
        </button>
        <div class="progress-pill" onclick="openCubitAppModal()" style="cursor: pointer;" title="Companion Reader Link &amp; Offline Copy">
          <span class="pulse-dot"></span>
          <span id="headerProgress">0/22 Lessons</span>
        </div>
      </div>"""

COMPANION_BLOCK_START = "<!-- CUBIT_COMPANION_BRIDGE_V2_START -->"
COMPANION_BLOCK_END = "<!-- CUBIT_COMPANION_BRIDGE_V2_END -->"

COMPANION_MODAL_AND_SCRIPT = f"""
  {COMPANION_BLOCK_START}
  <div id="cubitLinkModal" class="hidden modal-backdrop" onclick="if(event.target===this) closeCubitAppModal()">
    <div class="sheet stack">
      <div style="width: 38px; height: 4px; border-radius: 99px; background: rgba(200,164,93,0.45); margin: 0 auto;"></div>
      <div class="row-between">
        <h3 style="font-family: var(--font-display); font-size: 16px; margin: 0;">Companion Reader &amp; Offline Setup</h3>
        <button onclick="closeCubitAppModal()" class="btn btn-ghost btn-sm">✕</button>
      </div>
      <div class="card emerald-aura stack-sm">
        <div style="font-size: 10.5px; text-transform: uppercase; font-weight: 700; color: #34d399;">Companion App Link (📖 Reader)</div>
        <p style="font-size: 11px; color: var(--text-sub); margin: 0; line-height: 1.45;">
          Defaults automatically to <code>../02_The_Revelatorium_Reader_App/index.html</code> (works both locally and on GitHub Pages). Override below with any hosted URL or direct download link:
        </p>
        <div class="row">
          <input id="readerUrlInput" class="search-input" type="url" placeholder="../02_The_Revelatorium_Reader_App/index.html" />
          <button onclick="saveReaderUrl()" class="btn btn-gold btn-sm" style="flex-shrink: 0;">Save</button>
        </div>
        <button onclick="openCompanionReader()" class="btn btn-emerald btn-sm" style="width: 100%;">
          Open The Revelatorium Reader →
        </button>
      </div>
      <div class="card stack-sm">
        <div style="font-size: 10.5px; text-transform: uppercase; font-weight: 700; color: var(--gold-light);">Portable Offline Copy</div>
        <button onclick="downloadCubitOfflineHtml()" class="btn btn-ghost btn-sm" style="width: 100%;">
          ⬇ Download Standalone The Cubit Copy (.html)
        </button>
      </div>
    </div>
  </div>

  <script>
    const CUBIT_READER_URL_KEY = 'the_cubit_companion_reader_url';
    const SHARED_BM_KEY = 'revelatorium_shared_bookmarks_v1';

    const LESSON_TO_READER_SECTION = {{
      t1_l1: 'book_1_starrgram_01',
      t1_l2: 'book_1_starrgram_03',
      t1_l3: 'book_1_starrgram_04',
      t1_l4: 'book_1_starrgram_05',
      t1_l5: 'book_1_starrgram_06',
      t2_l1: 'book_1_starrgram_07',
      t2_l2: 'book_1_starrgram_08',
      t2_l3: 'book_1_starrgram_09',
      t2_l4: 'book_1_starrgram_10',
      t2_l5: 'book_1_starrgram_12',
      t3_l1: 'book_2_starrgram_01',
      t3_l2: 'book_2_starrgram_03',
      t3_l3: 'book_2_starrgram_10',
      t3_l4: 'book_2_starrgram_21'
    }};

    function getCompanionReaderUrl(sectionId) {{
      let base = '../02_The_Revelatorium_Reader_App/index.html';
      try {{
        const saved = (localStorage.getItem(CUBIT_READER_URL_KEY) || '').trim();
        if (saved) base = saved;
      }} catch (e) {{}}
      if (sectionId) {{
        const sep = base.includes('?') ? '&' : '?';
        return `${{base}}${{sep}}section=${{encodeURIComponent(sectionId)}}`;
      }}
      return base;
    }}

    function openCompanionReader(sectionId) {{
      window.location.href = getCompanionReaderUrl(sectionId);
    }}

    function openCurrentLessonInReader() {{
      const secId = (typeof curLesson !== 'undefined' && curLesson) ? LESSON_TO_READER_SECTION[curLesson] : null;
      openCompanionReader(secId || '');
    }}

    function openCubitAppModal() {{
      const inp = document.getElementById('readerUrlInput');
      if (inp) {{
        try {{ inp.value = localStorage.getItem(CUBIT_READER_URL_KEY) || ''; }} catch (e) {{}}
      }}
      const modal = document.getElementById('cubitLinkModal');
      if (modal) modal.classList.remove('hidden');
    }}

    function closeCubitAppModal() {{
      const modal = document.getElementById('cubitLinkModal');
      if (modal) modal.classList.add('hidden');
    }}

    function saveReaderUrl() {{
      const val = (document.getElementById('readerUrlInput')?.value || '').trim();
      try {{ localStorage.setItem(CUBIT_READER_URL_KEY, val); }} catch (e) {{}}
      closeCubitAppModal();
    }}

    function downloadCubitOfflineHtml() {{
      const docHtml = '<!DOCTYPE html>\\n' + document.documentElement.outerHTML;
      const blob = new Blob([docHtml], {{ type: 'text/html;charset=utf-8' }});
      const a = document.createElement('a');
      a.href = URL.createObjectURL(blob);
      a.download = 'the_cubit_offline.html';
      a.click();
    }}

    // Sync shared glossary stars & handle incoming ?lesson= / ?term= deep-links
    window.addEventListener('DOMContentLoaded', () => {{
      try {{
        const sharedRaw = localStorage.getItem(SHARED_BM_KEY);
        if (sharedRaw && typeof state !== 'undefined') {{
          const sharedList = JSON.parse(sharedRaw);
          if (Array.isArray(sharedList)) {{
            state.bookmarks = Array.from(new Set([...(state.bookmarks || []), ...sharedList]));
            if (typeof saveState === 'function') saveState();
            if (typeof renderGlossary === 'function') renderGlossary();
          }}
        }}
        if (typeof toggleActiveBm === 'function') {{
          const origToggle = toggleActiveBm;
          window.toggleActiveBm = function() {{
            origToggle();
            try {{ localStorage.setItem(SHARED_BM_KEY, JSON.stringify(state.bookmarks || [])); }} catch (e) {{}}
          }};
        }}
      }} catch (e) {{}}

      // Add "📖 Full Text" button next to "Source" in Lesson Player header
      const srcBtn = document.querySelector('#playerOverlay button[onclick="jumpPlayerToSource()"]');
      if (srcBtn && !document.getElementById('playerReaderBtn')) {{
        const rBtn = document.createElement('button');
        rBtn.id = 'playerReaderBtn';
        rBtn.className = 'btn btn-ghost btn-sm';
        rBtn.style.cssText = 'color: #e8cc88; border-color: rgba(200,164,93,0.45);';
        rBtn.textContent = '📖 Read';
        rBtn.title = 'Read full Starrgram in The Revelatorium Reader';
        rBtn.onclick = openCurrentLessonInReader;
        srcBtn.parentElement.insertBefore(rBtn, srcBtn);
      }}

      // Handle incoming ?lesson= or ?term= deep-links
      const params = new URLSearchParams(window.location.search);
      const lessonId = params.get('lesson');
      const termId = params.get('term');
      if (lessonId && typeof openPlayer === 'function') {{
        setTimeout(() => openPlayer(lessonId), 120);
      }} else if (termId && typeof openGlossary === 'function') {{
        if (typeof switchTab === 'function') switchTab('glossary');
        setTimeout(() => openGlossary(termId), 120);
      }}
    }});

    if ('serviceWorker' in navigator && window.location.protocol.startsWith('http')) {{
      navigator.serviceWorker.register('./sw.js').catch(() => {{}});
    }}
  </script>
  {COMPANION_BLOCK_END}
"""


def main() -> int:
    cubit_dir = Path(__file__).resolve().parent
    src_file = cubit_dir / "the_cubit_interactive_mobile_prototype_v2.html"
    idx_file = cubit_dir / "index.html"

    if not src_file.exists():
        print(f"Error: {src_file.name} not found in {cubit_dir}")
        return 1

    html = src_file.read_text(encoding="utf-8")

    bak_file = cubit_dir / "the_cubit_interactive_mobile_prototype_v2.bak.html"
    if not bak_file.exists():
        shutil.copy2(src_file, bak_file)

    # Inject or update PWA head tags
    if 'rel="manifest"' not in html and "</title>" in html:
        html = html.replace("</title>", "</title>\n" + PWA_HEAD_TAGS, 1)
    elif 'apple-touch-icon.png' not in html:
        html = html.replace(
            '<link rel="apple-touch-icon" href="icon.svg" />',
            '<link rel="apple-touch-icon" sizes="180x180" href="apple-touch-icon.png" />',
            1,
        )

    # Inject top-bar header pill if missing
    if "openCompanionReader()" not in html:
        html = re.sub(
            r'<div class="progress-pill">\s*<span class="pulse-dot"></span>\s*<span id="headerProgress">0/22 Lessons</span>\s*</div>',
            NEW_HEADER_PILL.strip(),
            html,
            count=1,
        )

    # Remove previous bridge block if re-running, then insert v2 bridge cleanly
    html = re.sub(
        r'<!-- CUBIT_COMPANION_BRIDGE_V2_START -->[\s\S]*?<!-- CUBIT_COMPANION_BRIDGE_V2_END -->',
        '',
        html,
    )
    html = re.sub(
        r'\s*<div id="cubitLinkModal"[\s\S]*?</script>\s*(?=</body>)',
        '\n',
        html,
    )
    if "</body>" in html:
        html = html.replace("</body>", COMPANION_MODAL_AND_SCRIPT + "\n</body>", 1)

    src_file.write_text(html, encoding="utf-8")
    idx_file.write_text(html, encoding="utf-8")
    print(f"Updated {src_file.name} and {idx_file.name} with 📖 Reader deep-links, shared bookmarks & PWA support.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
