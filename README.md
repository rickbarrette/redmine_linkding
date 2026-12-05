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
* **Bookmarks page** (`/bookmarks`, in the menu under the header on pages outside a project, next to Projects and Activity): search and pages of 50. Tags filter as in linkding: click tags in the sidebar (or on a bookmark) to pick several, and the bookmarks must have all of them. The sidebar then lists only the tags the matching bookmarks still have, and each picked tag has an × to drop it. To narrow the tags, Redmine reads every matching bookmark (up to 1,000).
* **Add bookmark**, from the Bookmarks page or a wiki list. A wiki list's tags are filled in, and saving goes back to the wiki page. As tags are typed, the tags linkding already has are suggested (arrow keys and Enter or Tab to pick, or tap one), leaving out those already entered. As the address is typed, the form says if it's already a bookmark and suggests the page's title. A title or description left blank is filled in by linkding from the web page. The bookmark's notes say who added it from Redmine.

Staff don't need linkding accounts: Redmine reads and adds bookmarks with one API token, as that linkding user. Archived bookmarks don't show.

## Permissions

Both are global permissions, given through roles (**Administration › Roles and permissions**):

* **View bookmarks**: wiki lists, search results and the Bookmarks page. Without it, wiki lists show nothing and search has no Bookmarks type.
* **Add bookmarks**: the Add bookmark form.

## Setup

1. In linkding, create an API token: **Settings › Integrations › REST API** (name it e.g. *Redmine*).
2. In Redmine, **Administration › Plugins › Redmine Linkding plugin › Configure**: the linkding address (e.g. `https://links.example.com`, with its context path if it has one) and the token. The page then shows whether it connects.
   * Or set `LINKDING_URL` and `LINKDING_API_TOKEN` in Redmine's environment; they win over the settings.
3. Give roles the permissions above.

Lists and search results are kept for 5 minutes (configurable; 0 asks linkding every time). A bookmark added in Redmine shows right away; one added in linkding shows within that time. If linkding can't be reached, wiki lists say so and search leaves bookmarks out, without slowing pages: failures are remembered for a minute.

No database tables; nothing to migrate.

## Tests

```
rake redmine:plugins:test NAME=redmine_linkding
```

linkding is stubbed in the tests.

## License

MIT
