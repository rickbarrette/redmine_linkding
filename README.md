# Redmine Linkding

Puts the bookmarks from a [linkding](https://linkding.link) server inside Redmine, so staff find the shop's links in the same place as everything else.

## Features

* **Wiki lists.** `{{linkding(tag=suppliers)}}` on any wiki page (or issue, or anywhere Redmine formats text) shows the bookmarks with that tag: title, site, description and tags, newest first. Each link opens in a new tab.
  * `tag=suppliers paint`: bookmarks with all of these tags
  * `search=wiring diagram`: bookmarks with these words
  * `{{linkding(#suppliers paint)}}`: any linkding search
  * `limit=10`: show at most 10 (the default is set in the plugin's settings, 50 to start). A longer list ends with **See all**.
  * `add=no` hides **Add bookmark**; `tags=no` hides each bookmark's tags.
* **Redmine search.** Search has a **Bookmarks** type, so a search finds bookmarks next to issues and wiki pages. *All words* and *Search titles only* work as they do for the rest of Redmine.
* **Bookmarks page** (`/bookmarks`, **Bookmarks** in the top menu), laid out as linkding's own:
  * Each bookmark shows its title (in italics while unread), `#tags | description` on one line, its notes, and a line of actions: when it was added (linking to the Internet Archive snapshot if linkding saves them), **View**, **Edit**, **Archive**, **Remove**, and **Unread**, **Shared** and **Notes** where they apply. Preview images show when linkding has them.
  * It follows the linkding user's display settings: relative or absolute dates (or none), links in a new tab or the same one, favicons, the URL under the title, sharing, and notes always open.
  * Views as in linkding's menu: **Active**, **Archived**, **Unread** and **Untagged**.
  * Search as you type, with `#tag` suggestions in the search box. **Options** sorts (added, changed, title) and filters by unread and shared.
  * **Bundles** (linkding's saved searches) in the sidebar.
  * Tags in the sidebar, grouped by first letter as in linkding. Click tags in the sidebar or on a bookmark to pick several; the bookmarks must have all of them, and the sidebar then lists only the tags the matching bookmarks still have. Picked tags have an × to drop them. To narrow the tags, Redmine reads every matching bookmark (up to 1,000).
  * **Bulk edit**: tick bookmarks (or all on the page), then archive or unarchive, add or remove tags, mark as read or unread, share or unshare, or remove them.
  * Pages of 50.
* **View** shows everything about a bookmark: its address, tags, description, notes, dates, its Internet Archive snapshot, and the snapshots and files linkding keeps for it. Files always download; they never open inside Redmine, so a saved page's scripts can't run as Redmine.
* **Add bookmark**, from the Bookmarks page or a wiki list. A wiki list's tags are filled in, and saving goes back to the wiki page. As tags are typed, the tags linkding already has are suggested (arrow keys and Enter or Tab to pick, or tap one), leaving out those already entered. As the address is typed, the form says if it's already a bookmark and suggests the page's title. A title or description left blank is filled in by linkding from the web page. There are fields for notes (Markdown), *Mark as unread*, and *Share* when linkding has sharing on. The bookmark's notes also say who added it from Redmine.
* **Edit** has the same form, for the saved bookmark.

Staff don't need linkding accounts: Redmine reads and adds bookmarks with one API token, as that linkding user. Archived bookmarks don't show.

## Permissions

All four are global permissions, given through roles (**Administration › Roles and permissions**):

* **View bookmarks**: wiki lists, search results and the Bookmarks page. Without it, wiki lists show nothing and search has no Bookmarks type.
* **Add bookmarks**: the Add bookmark form.
* **Edit bookmarks**: edit, archive and unarchive, mark as read or unread, share and unshare, and bulk edit for those.
* **Delete bookmarks**: Remove, one at a time or in bulk edit.

## Setup

1. In linkding, create an API token: **Settings › Integrations › REST API** (name it e.g. *Redmine*).
2. In Redmine, **Administration › Plugins › Redmine Linkding plugin › Configure**: the linkding address (e.g. `https://links.example.com`, with its context path if it has one) and the token. The page then shows whether it connects.
   * Or set `LINKDING_URL` and `LINKDING_API_TOKEN` in Redmine's environment; they win over the settings.
3. Give roles the permissions above.

Lists and search results are kept for 5 minutes (configurable; 0 asks linkding every time). A bookmark added in Redmine shows right away; one added in linkding shows within that time. If linkding can't be reached, wiki lists say so and search leaves bookmarks out, without slowing pages: failures are remembered for a minute.

No database tables; nothing to migrate.

## Staff guide

The Bookmarks pages in `doc/` are shown in the wiki's staff guide when [redmine_qbo](https://github.com/rickbarrette/redmine_qbo) (2026.12.1 or later) is installed: they register through its `:qbo_docs` hook, with the settings figures they mention through `:qbo_doc_values`. Without redmine_qbo, nothing changes.

## Tests

```
rake redmine:plugins:test NAME=redmine_linkding
```

linkding is stubbed in the tests.

## Credits

The Bookmarks page follows the layout of [linkding](https://github.com/sissbruecker/linkding)'s own pages (MIT License).

## License

MIT
