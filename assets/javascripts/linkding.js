// Bookmark lists: hide favicons that don't load. Add bookmark: as the address is typed, suggest the page's title
// and say if it's already a bookmark.
(function () {
  document.addEventListener('error', function (event) {
    var img = event.target;
    if (img && img.classList && img.classList.contains('linkding-favicon')) img.remove();
  }, true);

  function setUpForm() {
    var form = document.getElementById('linkding-new');
    if (!form || form.dataset.ready) return;
    form.dataset.ready = '1';
    var url = document.getElementById('bookmark_url');
    var title = document.getElementById('bookmark_title');
    var description = document.getElementById('bookmark_description');
    var status = document.getElementById('linkding-check');
    var timer, last;

    function check() {
      var value = url.value.trim();
      if (value === last || !/^https?:\/\/\S+\.\S+/i.test(value)) return;
      last = value;
      status.hidden = false;
      status.className = 'linkding-check';
      status.textContent = status.dataset.checking || '…';
      fetch(form.dataset.checkUrl + '?url=' + encodeURIComponent(value), {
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
    if (url.value) check();
  }

  // Tags field: suggest existing tags for the word being typed (the one at the cursor), as linkding does
  function setUpTagSuggestions() {
    var input = document.getElementById('bookmark_tags');
    var list = document.getElementById('linkding-tag-suggestions');
    if (!input || !list || input.dataset.ready) return;
    input.dataset.ready = '1';
    var tags = [];
    try { tags = JSON.parse(input.dataset.tags || '[]'); } catch (e) { tags = []; }
    if (!tags.length) return;
    var MAX = 12, items = [], active = -1;

    // The word around the cursor: its start, end and text
    function currentWord() {
      var value = input.value, pos = input.selectionStart == null ? value.length : input.selectionStart;
      var start = pos, end = pos;
      while (start > 0 && !/[\s,]/.test(value[start - 1])) start--;
      while (end < value.length && !/[\s,]/.test(value[end])) end++;
      return { start: start, end: end, text: value.slice(start, end).replace(/^#/, '') };
    }

    function entered(except) {
      return input.value.split(/[\s,]+/).map(function (t) { return t.replace(/^#/, '').toLowerCase(); })
        .filter(function (t, i, all) { return t && t !== except; });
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
      var word = currentWord(), q = word.text.toLowerCase();
      if (!q) return close();
      var have = entered(q);
      var starts = [], contains = [];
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
        li.id = 'linkding-tag-suggestion-' + n; li.setAttribute('role', 'option'); li.dataset.tag = tag;
        li.appendChild(document.createTextNode('#' + tag.slice(0, at)));
        var b = document.createElement('b'); b.textContent = tag.slice(at, at + q.length); li.appendChild(b);
        li.appendChild(document.createTextNode(tag.slice(at + q.length)));
        // mousedown, not click: keeps the focus in the field
        li.addEventListener('mousedown', function (e) { e.preventDefault(); pick(tag); });
        list.appendChild(li);
        return li;
      });
      list.hidden = false; input.setAttribute('aria-expanded', 'true');
      highlight(0);
    }

    // Replace the word being typed with the tag, followed by a space for the next one
    function pick(tag) {
      var word = currentWord(), value = input.value;
      var after = value.slice(word.end).replace(/^[\s,]*/, '');
      input.value = value.slice(0, word.start) + tag + ' ' + after;
      var pos = word.start + tag.length + 1;
      input.setSelectionRange(pos, pos);
      close();
      input.focus();
    }

    input.addEventListener('input', open);
    input.addEventListener('blur', close);
    input.addEventListener('keydown', function (e) {
      if (list.hidden) { if (e.key === 'ArrowDown') { open(); e.preventDefault(); } return; }
      if (e.key === 'ArrowDown') { highlight((active + 1) % items.length); e.preventDefault(); }
      else if (e.key === 'ArrowUp') { highlight((active - 1 + items.length) % items.length); e.preventDefault(); }
      else if ((e.key === 'Enter' || e.key === 'Tab') && active >= 0) { pick(items[active].dataset.tag); e.preventDefault(); }
      else if (e.key === 'Escape') { close(); e.preventDefault(); }
    });
  }

  function setUp() { setUpForm(); setUpTagSuggestions(); }

  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', setUp);
  else setUp();
})();
