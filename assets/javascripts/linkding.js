// Bookmarks: hide favicons that don't load, notes, confirmations, bulk edit, live search, tag suggestions, and the
// Add bookmark form's address check. Handlers are on the document, so they keep working after live search swaps
// the results.
(function () {
  'use strict';

  document.addEventListener('error', function (event) {
    var img = event.target;
    if (img && img.classList && (img.classList.contains('favicon') || img.classList.contains('preview-image'))) img.remove();
  }, true);

  // Notes under a bookmark
  document.addEventListener('click', function (event) {
    var button = event.target.closest && event.target.closest('.linkding-toggle-notes');
    if (!button) return;
    var item = button.closest('li.linkding-bookmark');
    var open = item.classList.toggle('show-notes');
    button.setAttribute('aria-expanded', open ? 'true' : 'false');
  });

  // "Remove this bookmark?" and the like. redmine_dark_mode's dialog when it's installed (dark in dark mode; it takes
  // a callback), else the browser's.
  function confirmThen(message, event, proceed) {
    if (window.RedmineDarkMode && typeof window.RedmineDarkMode.confirm === 'function') {
      event.preventDefault();
      window.RedmineDarkMode.confirm(message, proceed);
    } else if (!window.confirm(message)) {
      event.preventDefault();
    }
  }

  document.addEventListener('click', function (event) {
    var button = event.target.closest && event.target.closest('button[data-linkding-confirm]');
    if (!button) return;
    confirmThen(button.dataset.linkdingConfirm, event, function () { button.form.requestSubmit(button); });
  });

  // Bulk edit: the toggle shows tick boxes and the bar; the bar's action needs at least one ticked
  function bulkForm() { return document.getElementById('linkding-list-form'); }
  var bulkMode = false;

  function applyBulkMode() {
    var form = bulkForm(), toggle = document.querySelector('.linkding-bulk-toggle');
    if (toggle) toggle.setAttribute('aria-pressed', bulkMode ? 'true' : 'false');
    if (!form) return;
    form.classList.toggle('bulk-mode', bulkMode);
    var bar = form.querySelector('.linkding-bulk-bar');
    if (bar) bar.hidden = !bulkMode;
    updateBulk();
  }

  function updateBulk() {
    var form = bulkForm();
    if (!form) return;
    var boxes = form.querySelectorAll('input[name="bookmark_ids[]"]');
    var ticked = form.querySelectorAll('input[name="bookmark_ids[]"]:checked').length;
    var all = document.getElementById('linkding-bulk-all');
    if (all) { all.checked = ticked > 0 && ticked === boxes.length; all.indeterminate = ticked > 0 && ticked < boxes.length; }
    var execute = document.getElementById('linkding-bulk-execute');
    if (execute) execute.disabled = ticked === 0;
    var count = form.querySelector('.linkding-bulk-count');
    if (count) count.textContent = ticked ? count.dataset.template.replace('__COUNT__', ticked) : '';
    var action = document.getElementById('linkding-bulk-action');
    var tags = form.querySelector('.linkding-bulk-tags');
    if (action && tags) tags.hidden = !/^(add|remove)_tags$/.test(action.value);
  }

  document.addEventListener('click', function (event) {
    if (event.target.closest && event.target.closest('.linkding-bulk-toggle')) {
      bulkMode = !bulkMode;
      if (!bulkMode && bulkForm()) bulkForm().querySelectorAll('input[name="bookmark_ids[]"]').forEach(function (b) { b.checked = false; });
      applyBulkMode();
    }
  });

  document.addEventListener('change', function (event) {
    var form = bulkForm();
    if (!form || !form.contains(event.target)) return;
    if (event.target.id === 'linkding-bulk-all') {
      form.querySelectorAll('input[name="bookmark_ids[]"]').forEach(function (b) { b.checked = event.target.checked; });
    }
    updateBulk();
  });

  document.addEventListener('submit', function (event) {
    var form = event.target, submitter = event.submitter;
    if (form.id !== 'linkding-list-form' || !submitter || submitter.name !== 'bulk_execute') return;
    if (form.dataset.confirmed) { delete form.dataset.confirmed; return; }
    var option = document.getElementById('linkding-bulk-action').selectedOptions[0];
    if (!option || !option.dataset.linkdingConfirm) return;
    confirmThen(option.dataset.linkdingConfirm, event, function () { form.dataset.confirmed = '1'; form.requestSubmit(submitter); });
  });

  // Live search: as words are typed, the results and the tag list update without leaving the page
  var liveTimer, liveRequest = 0;

  // The search form's address without empty fields and default options
  function searchUrl(form) {
    var params = new URLSearchParams();
    new FormData(form).forEach(function (value, key) { if (String(value).trim() !== '') params.append(key, String(value).trim()); });
    if (params.get('sort') === 'added_desc') params.delete('sort');
    ['unread', 'shared'].forEach(function (k) { if (params.get(k) === 'off') params.delete(k); });
    var query = params.toString();
    return form.action + (query ? '?' + query : '');
  }

  document.addEventListener('submit', function (event) {
    if (event.target.id !== 'linkding-search') return;
    event.preventDefault();
    window.location.href = searchUrl(event.target);
  });

  function liveSearch(input) {
    var form = input.form, url = searchUrl(form);
    var request = ++liveRequest;
    fetch(url, { headers: { 'Accept': 'text/html' }, credentials: 'same-origin' })
      .then(function (r) { return r.ok ? r.text() : Promise.reject(r.status); })
      .then(function (html) {
        if (request !== liveRequest) return;
        var doc = new DOMParser().parseFromString(html, 'text/html');
        ['linkding-results', 'linkding-sidebar'].forEach(function (id) {
          var fresh = doc.getElementById(id), current = document.getElementById(id);
          if (fresh && current) current.replaceWith(fresh);
        });
        history.replaceState(null, '', url);
        applyBulkMode();
        setUpTagSuggestions();
      })
      .catch(function () { /* the Search button still works */ });
  }

  document.addEventListener('input', function (event) {
    var input = event.target;
    if (!input.dataset || input.dataset.liveSearch !== '1') return;
    clearTimeout(liveTimer);
    liveTimer = setTimeout(function () { liveSearch(input); }, 400);
  });

  // Tag suggestions for a field: the word at the cursor is matched against existing tags. With data-tag-prefix="#"
  // (the search box), only words starting with # are tags, and the # is kept.
  function setUpTagSuggestions() {
    document.querySelectorAll('.linkding-tag-input input[data-tags]').forEach(function (input) {
      if (input.dataset.ready) return;
      input.dataset.ready = '1';
      var list = document.getElementById(input.getAttribute('aria-controls'));
      var tags = [];
      try { tags = JSON.parse(input.dataset.tags || '[]'); } catch (e) { tags = []; }
      if (!list || !tags.length) return;
      var prefix = input.dataset.tagPrefix || '', MAX = 12, items = [], active = -1;

      function currentWord() {
        var value = input.value, pos = input.selectionStart == null ? value.length : input.selectionStart;
        var start = pos, end = pos;
        while (start > 0 && !/[\s,]/.test(value[start - 1])) start--;
        while (end < value.length && !/[\s,]/.test(value[end])) end++;
        var word = value.slice(start, end);
        if (prefix && word.indexOf(prefix) !== 0) return null;
        return { start: start, end: end, text: word.replace(/^#/, '') };
      }

      function entered(except) {
        return input.value.split(/[\s,]+/)
          .filter(function (t) { return !prefix || t.indexOf(prefix) === 0; })
          .map(function (t) { return t.replace(/^#/, '').toLowerCase(); })
          .filter(function (t) { return t && t !== except; });
      }

      function close() {
        list.hidden = true; list.innerHTML = ''; items = []; active = -1;
        input.setAttribute('aria-expanded', 'false'); input.removeAttribute('aria-activedescendant');
      }

      function highlight(i) {
        active = i;
        items.forEach(function (li, n) { li.classList.toggle('active', n === i); li.setAttribute('aria-selected', n === i); });
        if (i >= 0) { input.setAttribute('aria-activedescendant', items[i].id); items[i].scrollIntoView({ block: 'nearest' }); }
      }

      function open() {
        var word = currentWord();
        if (!word || !word.text) return close();
        var q = word.text.toLowerCase(), have = entered(q), starts = [], contains = [];
        tags.forEach(function (tag) {
          var t = tag.toLowerCase();
          if (t === q || have.indexOf(t) >= 0) return;
          if (t.indexOf(q) === 0) starts.push(tag); else if (t.indexOf(q) > 0) contains.push(tag);
        });
        var found = starts.concat(contains).slice(0, MAX);
        if (!found.length) return close();
        list.innerHTML = '';
        items = found.map(function (tag, n) {
          var li = document.createElement('span'), at = tag.toLowerCase().indexOf(q);
          li.id = list.id + '-' + n; li.setAttribute('role', 'option'); li.dataset.tag = tag;
          li.appendChild(document.createTextNode('#' + tag.slice(0, at)));
          var b = document.createElement('b'); b.textContent = tag.slice(at, at + q.length); li.appendChild(b);
          li.appendChild(document.createTextNode(tag.slice(at + q.length)));
          li.addEventListener('mousedown', function (e) { e.preventDefault(); pick(tag); });
          list.appendChild(li);
          return li;
        });
        list.hidden = false; input.setAttribute('aria-expanded', 'true');
        highlight(0);
      }

      function pick(tag) {
        var word = currentWord(), value = input.value;
        if (!word) return close();
        var after = value.slice(word.end).replace(/^[\s,]*/, '');
        input.value = value.slice(0, word.start) + prefix + tag + ' ' + after;
        var pos = word.start + prefix.length + tag.length + 1;
        input.setSelectionRange(pos, pos);
        close();
        input.focus();
        input.dispatchEvent(new Event('input', { bubbles: true }));
      }

      input.addEventListener('input', open);
      input.addEventListener('blur', close);
      input.addEventListener('keydown', function (e) {
        if (list.hidden) { if (e.key === 'ArrowDown') { open(); if (!list.hidden) e.preventDefault(); } return; }
        if (e.key === 'ArrowDown') { highlight((active + 1) % items.length); e.preventDefault(); }
        else if (e.key === 'ArrowUp') { highlight((active - 1 + items.length) % items.length); e.preventDefault(); }
        else if ((e.key === 'Enter' || e.key === 'Tab') && active >= 0) { pick(items[active].dataset.tag); e.preventDefault(); }
        else if (e.key === 'Escape') { close(); e.preventDefault(); }
      });
    });
  }

  // Add/edit form: as the address is typed, suggest the page's title and say if it's already a bookmark
  function setUpAddressCheck() {
    var form = document.getElementById('linkding-new');
    if (!form || form.dataset.ready) return;
    form.dataset.ready = '1';
    var url = document.getElementById('bookmark_url');
    var title = document.getElementById('bookmark_title');
    var description = document.getElementById('bookmark_description');
    var status = document.getElementById('linkding-check');
    var timer, last = url.value.trim();

    function check() {
      var value = url.value.trim();
      if (value === last || !/^https?:\/\/\S+\.\S+/i.test(value)) return;
      last = value;
      status.hidden = false;
      status.className = 'linkding-check';
      status.textContent = status.dataset.checking || '…';
      var checkUrl = form.dataset.checkUrl;
      fetch(checkUrl + (checkUrl.indexOf('?') >= 0 ? '&' : '?') + 'url=' + encodeURIComponent(value), {
        headers: { 'Accept': 'application/json', 'X-Requested-With': 'XMLHttpRequest' }, credentials: 'same-origin'
      }).then(function (r) { return r.json(); }).then(function (data) {
        if (value !== url.value.trim()) return;
        status.textContent = '';
        status.hidden = true;
        if (data.title) title.placeholder = data.title;
        if (data.description) description.placeholder = data.description;
        if (data.existing) {
          status.hidden = false;
          status.className = 'linkding-check exists';
          status.textContent = form.dataset.existsText + ' ';
          var link = document.createElement(data.existing.url ? 'a' : 'span');
          link.textContent = data.existing.title;
          if (data.existing.url) { link.href = data.existing.url; link.target = '_blank'; link.rel = 'noopener noreferrer'; }
          status.appendChild(link);
        }
      }).catch(function () { status.hidden = true; });
    }

    url.addEventListener('input', function () { clearTimeout(timer); timer = setTimeout(check, 600); });
    url.addEventListener('change', check);
    // A new bookmark's prefilled address is checked straight away; an edited one only once it changes
    if (url.value && !form.dataset.editing) { last = ''; check(); }
  }

  // Close the search options when clicking elsewhere
  document.addEventListener('click', function (event) {
    document.querySelectorAll('details.linkding-options[open]').forEach(function (d) {
      if (!d.contains(event.target)) d.removeAttribute('open');
    });
  });

  function setUp() { setUpAddressCheck(); setUpTagSuggestions(); applyBulkMode(); }

  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', setUp);
  else setUp();
})();
