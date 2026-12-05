# Bookmark lists on wiki pages

Any wiki page, issue or other text Redmine formats can show a list of bookmarks, for example a *Suppliers* page with the suppliers' sites. The list always shows what's in linkding, so it never goes stale.

Write the list with the `linkding` macro:

| You write | It shows |
|--|--|
| `{{linkding(tag=suppliers)}}` | bookmarks tagged *suppliers* |
| `{{linkding(tag=suppliers paint)}}` | bookmarks with both tags |
| `{{linkding(search=wiring diagram)}}` | bookmarks with these words |
| `{{linkding(#suppliers paint)}}` | any linkding search |

Add any of these after a comma, for example `{{linkding(tag=suppliers, limit=10)}}`:

* `limit=10` shows at most 10 bookmarks. Without it, a list shows up to {{qbo_value(linkding.macro_limit)}}. A longer list ends with **See all**.
* `add=no` hides **Add bookmark** under the list.
* `tags=no` hides each bookmark's tags.

The newest bookmarks come first, and each link opens in a new tab. If linkding can't be reached, the list says so.
