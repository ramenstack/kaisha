/* @ds-bundle: {"format":4,"namespace":"MinimalApp","components":[]} */
/* Minimal App II helpers. Plain DOM, no framework: the components are CSS classes in bundle.css.
   MinimalApp.icon(name)   -> an inline 16px line icon (1.5 stroke, round joins) as an SVG string
   MinimalApp.boot(root)   -> swaps <i data-i="name"> for icons and paints [data-mix] composition pies
   MinimalApp.duo(id, opt) -> renders <template id> once per theme (dark, light), side by side or stacked */
(function () {
  var M = {};
  var P = {
    discover: '<circle cx="8" cy="8" r="6.25"/><path d="M10.6 5.4 9.3 9.3 5.4 10.6 6.7 6.7z"/>',
    library: '<circle cx="8" cy="8" r="6.25"/><circle cx="8" cy="8" r="1.75"/>',
    crate: '<path d="M1.75 3h12.5v2.75H1.75z"/><path d="M2.75 5.75v7.25h10.5V5.75"/><path d="M6.25 8.5h3.5"/>',
    playlist: '<path d="M2.25 4h8.5M2.25 8h8.5M2.25 12h4.5"/><circle cx="11" cy="12" r="1.75"/><path d="M12.75 12V7.25l1.5-.5"/>',
    import: '<path d="M8 2.25v7.5M5 6.75l3 3 3-3"/><path d="M2.25 10.25v3.5h11.5v-3.5"/>',
    sleeve: '<rect x="3.25" y="2.25" width="9.5" height="11.5" rx="1"/><path d="M5.75 2.25v11.5"/>',
    search: '<circle cx="7" cy="7" r="4.75"/><path d="m10.5 10.5 3.25 3.25"/>',
    filter: '<path d="M2.25 3h11.5L9.25 8.25v5l-2.5-1.25V8.25z"/>',
    list: '<path d="M5.75 4h8M5.75 8h8M5.75 12h8M2.25 4h.5M2.25 8h.5M2.25 12h.5"/>',
    grid: '<rect x="2.25" y="2.25" width="4.5" height="4.5" rx="1"/><rect x="9.25" y="2.25" width="4.5" height="4.5" rx="1"/><rect x="2.25" y="9.25" width="4.5" height="4.5" rx="1"/><rect x="9.25" y="9.25" width="4.5" height="4.5" rx="1"/>',
    'chevron-down': '<path d="m4.5 6.25 3.5 3.5 3.5-3.5"/>',
    'chevron-up': '<path d="m4.5 9.75 3.5-3.5 3.5 3.5"/>',
    'chevron-left': '<path d="m9.75 4.5-3.5 3.5 3.5 3.5"/>',
    'chevron-right': '<path d="m6.25 4.5 3.5 3.5-3.5 3.5"/>',
    updown: '<path d="m5.25 6 2.75-2.75L10.75 6M5.25 10 8 12.75 10.75 10"/>',
    plus: '<path d="M8 3.25v9.5M3.25 8h9.5"/>',
    x: '<path d="m4.25 4.25 7.5 7.5M11.75 4.25l-7.5 7.5"/>',
    settings: '<path d="M2.25 4.5h6M11.75 4.5h2M2.25 11.5h2M7.75 11.5h6"/><circle cx="10" cy="4.5" r="1.75"/><circle cx="6" cy="11.5" r="1.75"/>',
    inbox: '<path d="M2.25 9.25 4 3.25h8l1.75 6v4.5H2.25z"/><path d="M2.25 9.25h3.5l.75 1.5h3l.75-1.5h3.5"/>',
    star: '<path d="m8 2.25 1.75 3.6 3.95.55-2.85 2.8.7 3.95L8 11.3l-3.55 1.85.7-3.95L2.3 6.4l3.95-.55z"/>',
    alert: '<circle cx="8" cy="8" r="6.25"/><path d="M8 4.75v3.75M8 10.9v.1"/>',
    check: '<path d="m3.5 8.25 3 3 6-6.5"/>',
    refresh: '<path d="M13.25 8A5.25 5.25 0 1 1 11.7 4.3"/><path d="M13.25 2.5v2.75H10.5"/>',
    scan: '<path d="M2.25 5.25v-3h3M10.75 2.25h3v3M13.75 10.75v3h-3M5.25 13.75h-3v-3M5 8h6"/>',
    more: '<circle cx="3.5" cy="8" r=".6"/><circle cx="8" cy="8" r=".6"/><circle cx="12.5" cy="8" r=".6"/>',
    tag: '<path d="M2.25 2.25h5.5l6 6-5.5 5.5-6-6z"/><circle cx="5.25" cy="5.25" r=".6"/>',
    move: '<path d="M2.25 5.5h9.5M9 2.75l2.75 2.75L9 8.25M13.75 10.5h-9.5M7 7.75 4.25 10.5 7 13.25"/>',
    external: '<path d="M9.25 2.25h4.5v4.5M13.75 2.25 7.5 8.5M11.75 9.5v4.25h-9.5v-9.5H6.5"/>'
  };
  M.icon = function (name, cls) {
    return '<svg class="ma-i' + (cls ? ' ' + cls : '') + '" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true" focusable="false">' + (P[name] || '') + '</svg>';
  };
  M.iconNames = Object.keys(P);
  M.icons = function (root) {
    (root || document).querySelectorAll('i[data-i]').forEach(function (el) {
      var holder = document.createElement('span');
      holder.innerHTML = M.icon(el.getAttribute('data-i'), el.className);
      el.replaceWith(holder.firstChild);
    });
  };
  var HUES = { cream: 1, sky: 1, stone: 1, coral: 1, sage: 1 };
  /* data-mix="cream 50 sky 30 stone 20": hue, share, hue, share ... */
  M.pies = function (root) {
    (root || document).querySelectorAll('[data-mix]').forEach(function (el) {
      var parts = el.getAttribute('data-mix').trim().split(/\s+/), total = 0, at = 0, stops = [], i, share;
      for (i = 0; i + 1 < parts.length; i += 2) if (HUES[parts[i]]) total += Number(parts[i + 1]) || 0;
      if (!total) return;
      for (i = 0; i + 1 < parts.length; i += 2) {
        if (!HUES[parts[i]]) continue;
        share = Number(parts[i + 1]) || 0;
        stops.push('var(--ma-hue-' + parts[i] + ') ' + (at / total * 100).toFixed(2) + '% ' + ((at + share) / total * 100).toFixed(2) + '%');
        at += share;
      }
      el.style.background = 'conic-gradient(' + stops.join(', ') + ')';
    });
  };
  M.boot = function (root) { M.icons(root); M.pies(root); return root; };
  M.duo = function (templateId, opt) {
    opt = opt || {};
    var tpl = document.getElementById(templateId);
    var host = opt.mount || document.getElementById('root') || document.body;
    var wrap = document.createElement('div');
    wrap.className = 'ma-duo' + (opt.stack ? ' ma-duo--stack' : '');
    ['dark', 'light'].forEach(function (theme) {
      var pane = document.createElement('div');
      pane.className = 'ma-pane ma-root';
      pane.setAttribute('data-theme', theme);
      var label = document.createElement('div');
      label.className = 'ma-pane__label';
      label.textContent = theme === 'dark' ? 'Dark' : 'Light';
      pane.appendChild(label);
      pane.appendChild(tpl.content.cloneNode(true));
      wrap.appendChild(pane);
    });
    host.appendChild(wrap);
    return M.boot(wrap);
  };
  window.MinimalApp = Object.assign(window.MinimalApp || {}, M);
})();
