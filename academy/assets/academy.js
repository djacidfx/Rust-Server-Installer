/* Plugin Development Academy: progressive enhancement. The pages work without this script. */
(function () {
  'use strict';
  var doc = document;
  doc.documentElement.classList.add('ac-js');
  var KEY = 'wcAcademy.progress.v1';
  var store = null;
  try { store = window.localStorage; store.setItem('wcAcademy.test', '1'); store.removeItem('wcAcademy.test'); } catch (e) { store = null; }

  function done() {
    if (!store) return [];
    try { return JSON.parse(store.getItem(KEY) || '[]'); } catch (e) { return []; }
  }
  function saveDone(list) { if (store) { try { store.setItem(KEY, JSON.stringify(list)); } catch (e) {} } }
  function $(s, r) { return (r || doc).querySelector(s); }
  function $$(s, r) { return Array.prototype.slice.call((r || doc).querySelectorAll(s)); }

  // Copy buttons.
  $$('.ac-code').forEach(function (fig) {
    var cap = $('figcaption', fig), pre = $('pre', fig);
    if (!cap || !pre || !navigator.clipboard) return;
    var b = doc.createElement('button');
    b.type = 'button'; b.className = 'ac-copy'; b.textContent = 'Copy';
    b.setAttribute('aria-label', 'Copy this code to the clipboard');
    b.addEventListener('click', function () {
      navigator.clipboard.writeText(pre.textContent).then(function () {
        b.textContent = 'Copied'; setTimeout(function () { b.textContent = 'Copy'; }, 1800);
      }, function () { b.textContent = 'Copy failed'; });
    });
    cap.appendChild(b);
  });

  // Knowledge checks.
  $$('[data-check]').forEach(function (form) {
    var btn = $('.ac-check-btn', form), out = $('.ac-check-result', form);
    btn.hidden = false;
    btn.addEventListener('click', function () {
      var picked = $('input:checked', form);
      if (!picked) { out.textContent = 'Choose an answer first.'; out.className = 'ac-check-result'; return; }
      var ok = picked.getAttribute('data-correct') === '1';
      out.textContent = ok ? 'Correct.' : 'Not quite. Read the explanation below and try again.';
      out.className = 'ac-check-result ' + (ok ? 'ac-ok' : 'ac-bad');
    });
  });

  // Mobile course menu.
  var toggle = $('.ac-toggle'), nav = $('#ac-nav');
  if (toggle && nav) {
    toggle.hidden = false;
    toggle.addEventListener('click', function () {
      var open = nav.classList.toggle('ac-open');
      toggle.setAttribute('aria-expanded', open ? 'true' : 'false');
    });
    doc.addEventListener('keydown', function (e) {
      if (e.key === 'Escape' && nav.classList.contains('ac-open')) { nav.classList.remove('ac-open'); toggle.setAttribute('aria-expanded', 'false'); toggle.focus(); }
    });
  }

  // Progress.
  var finished = done();
  function paintProgress() {
    $$('.ac-nav-top ~ details li[data-id], .ac-lessons li[data-id]').forEach(function (li) {
      li.classList.toggle('ac-done-lesson', finished.indexOf(li.getAttribute('data-id')) >= 0);
    });
    var total = (window.ACADEMY_INDEX || []).filter(function (x) { return x.t === 'lesson'; }).length;
    $$('.ac-progress-line').forEach(function (p) {
      p.hidden = false;
      p.textContent = store ? ('Progress saved on this device: ' + finished.length + ' of ' + (total || '?') + ' lessons complete.')
        : 'Progress tracking is unavailable in this browser setting, so completion is not remembered.';
    });
  }
  var mark = $('.ac-mark');
  if (mark && store) {
    mark.hidden = false;
    var id = mark.getAttribute('data-id');
    var sync = function () {
      var isDone = finished.indexOf(id) >= 0;
      mark.textContent = isDone ? 'Completed. Click to undo' : 'Mark this lesson complete';
      mark.setAttribute('aria-pressed', isDone ? 'true' : 'false');
    };
    mark.addEventListener('click', function () {
      var i = finished.indexOf(id);
      if (i >= 0) finished.splice(i, 1); else finished.push(id);
      saveDone(finished); sync(); paintProgress();
    });
    sync();
  }
  paintProgress();

  // Filters in the navigation and on the landing page.
  function applyFilters() {
    var d = ($('#ac-f-diff') || {}).value || '', f = ($('#ac-f-fw') || {}).value || '';
    $$('li[data-d]').forEach(function (li) {
      var okD = !d || li.getAttribute('data-d') === d;
      var okF = !f || li.getAttribute('data-f') === f || li.getAttribute('data-f') === 'b' && (f === 'o' || f === 'c');
      li.hidden = !(okD && okF);
    });
    $$('[data-module]').forEach(function (m) { m.hidden = !$('li:not([hidden])', m); });
  }
  var fbox = $('.ac-filters');
  if (fbox) {
    fbox.hidden = false;
    $$('select', fbox).forEach(function (s) { s.addEventListener('change', applyFilters); });
  }

  // Search over the local index.
  function runSearch(q, box) {
    var idx = window.ACADEMY_INDEX || [];
    q = q.trim().toLowerCase();
    box.textContent = '';
    if (q.length < 2) { box.hidden = true; return; }
    var words = q.split(/\s+/), hits = [];
    idx.forEach(function (it) {
      var title = (it.id + ' ' + it.title).toLowerCase(), body = (it.x || '').toLowerCase(), score = 0;
      for (var i = 0; i < words.length; i++) {
        var w = words[i];
        if (title.indexOf(w) >= 0) score += 5; else if (body.indexOf(w) >= 0) score += 1; else return;
      }
      hits.push([score, it]);
    });
    hits.sort(function (a, b) { return b[0] - a[0]; });
    box.hidden = false;
    if (!hits.length) { box.textContent = 'No matches.'; return; }
    var base = (window.ACADEMY_ROOT || '');
    hits.slice(0, 12).forEach(function (h) {
      var a = doc.createElement('a'), it = h[1];
      a.href = base + it.u + (base.slice(-1) === '/' || base === '' ? '' : '');
      a.innerHTML = '';
      a.appendChild(doc.createTextNode(it.id + ' ' + it.title));
      var s = doc.createElement('small'); s.textContent = it.t + ' - ' + it.m; a.appendChild(s);
      box.appendChild(a);
    });
  }
  function wireSearch(inputSel, boxSel) {
    var input = $(inputSel), box = $(boxSel);
    if (!input || !box || !window.ACADEMY_INDEX) return;
    input.hidden = false;
    input.addEventListener('input', function () { runSearch(input.value, box); });
  }
  // The index stores paths relative to the Academy root; find that root from the stylesheet link.
  var css = $('link[href$="assets/academy.css"]');
  if (css) { window.ACADEMY_ROOT = css.getAttribute('href').replace(/assets\/academy\.css$/, ''); }
  if (window.ACADEMY_ROOT !== undefined) {
    var suffix = /^https?:|^\//.test(window.ACADEMY_ROOT) ? '/' : '/index.html';
    var rawRunSearch = runSearch;
    runSearch = function (q, box) {
      rawRunSearch(q, box);
      $$('a', box).forEach(function (a) {
        var u = a.getAttribute('href'), hash = '';
        var h = u.indexOf('#'); if (h >= 0) { hash = u.slice(h); u = u.slice(0, h); }
        a.setAttribute('href', u.replace(/\/?$/, '') + suffix + hash);
      });
    };
  }
  wireSearch('#ac-search', '#ac-results');
  wireSearch('#ac-search2', '#ac-results2');
  doc.addEventListener('keydown', function (e) {
    if (e.key === '/' && !/input|textarea|select/i.test((e.target.tagName || ''))) {
      var s = $('#ac-search2') || $('#ac-search');
      if (s && !s.hidden) { e.preventDefault(); s.focus(); }
    }
  });

  // Hook reference filter.
  var hf = $('#hook-filter');
  if (hf) {
    var hw = $('#hook-fw'), hc = $('#hook-count');
    hf.hidden = false; hw.hidden = false;
    var run = function () {
      var q = hf.value.trim().toLowerCase(), fw = hw.value, n = 0;
      $$('.ac-hook').forEach(function (s) {
        var ok = (!q || s.getAttribute('data-text').indexOf(q) >= 0) && (!fw || (' ' + s.getAttribute('data-fw') + ' ').indexOf(' ' + fw + ' ') >= 0);
        s.hidden = !ok; if (ok) n++;
      });
      hc.textContent = n + ' hooks shown';
    };
    hf.addEventListener('input', run); hw.addEventListener('change', run); run();
  }

  // Offline dark-mode toggle.
  var tb = $('#ac-theme');
  if (tb) {
    tb.hidden = false;
    var root = doc.documentElement;
    tb.addEventListener('click', function () {
      var dark = root.classList.toggle('dark');
      try { localStorage.setItem('ac-theme', dark ? 'dark' : 'light'); } catch (e) {}
    });
  }
})();
