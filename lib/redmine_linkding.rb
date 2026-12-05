#The MIT License (MIT)
#
#Copyright (c) 2026 rick barrette
#
#Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
#
#The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
#
#THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

module RedmineLinkding
  DEFAULTS = {
    # The linkding server, e.g. https://links.example.com (with its context path, if it has one)
    'url' => '',
    # A linkding API token (linkding: Settings › Integrations). Every bookmark is read and added as its user.
    'token' => '',
    # Bookmark lists and search results are kept this long before linkding is asked again
    'cache_minutes' => '5',
    # Most bookmarks a wiki list shows when the macro doesn't say
    'macro_limit' => '50'
  }.freeze

  # The search type: Redmine turns it into the LinkdingBookmark class, and the label_linkding_bookmark_plural label
  SEARCH_TYPE = 'linkding_bookmarks'

  def self.setup
    Redmine::Search.map { |search| search.register SEARCH_TYPE.to_sym }
    Redmine::Search.singleton_class.prepend RedmineLinkding::SearchTypesPatch
    RedmineLinkding::Hooks
    RedmineLinkding::Macros
    RedmineLinkding::DocsHookListener
  end

  def self.settings
    DEFAULTS.merge((Setting.plugin_redmine_linkding || {}).to_h.compact_blank)
  end

  # LINKDING_URL and LINKDING_API_TOKEN in the environment (e.g. set in Portainer) win over the plugin's settings
  def self.url
    (ENV['LINKDING_URL'].presence || settings['url']).to_s.strip.chomp('/')
  end

  def self.token
    (ENV['LINKDING_API_TOKEN'].presence || settings['token']).to_s.strip
  end

  def self.token_from_env?
    ENV['LINKDING_API_TOKEN'].present?
  end

  def self.url_from_env?
    ENV['LINKDING_URL'].present?
  end

  def self.configured?
    url.present? && token.present?
  end

  def self.cache_ttl
    settings['cache_minutes'].to_i.clamp(0, 24 * 60).minutes
  end

  def self.macro_limit
    settings['macro_limit'].to_i.clamp(1, Client::MAX_LIMIT)
  end

  def self.client
    Client.new(url: url, token: token)
  end

  def self.can_view?(user)
    allowed?(user, :view_linkding_bookmarks)
  end

  def self.can_add?(user)
    allowed?(user, :add_linkding_bookmarks)
  end

  def self.allowed?(user, permission)
    user.is_a?(User) && user.logged? && user.active? && user.allowed_to_globally?(permission)
  end

  # Cached linkding answers. The generation goes up when someone adds a bookmark, so every list shows it right away.
  # Failures are cached for a minute too, so a linkding that is down doesn't slow every wiki page.
  def self.cached(*key)
    return yield if cache_ttl.zero?

    full_key = ['redmine_linkding', generation, Digest::SHA256.hexdigest("#{url}|#{token}")[0, 12], *key]
    result = Rails.cache.fetch(full_key, expires_in: cache_ttl) do
      yield
    rescue Client::Error => e
      Rails.cache.write(full_key, { error: e.message }, expires_in: 1.minute)
      raise
    end
    raise Client::Error, result[:error] if result.is_a?(Hash) && result.key?(:error)

    result
  end

  def self.generation
    Rails.cache.fetch('redmine_linkding/generation') { 1 }
  end

  def self.expire_cache
    Rails.cache.write('redmine_linkding/generation', generation + 1)
  end

  # Bookmarks matching a linkding search ("#tag words"), newest first: [bookmarks, total count]. Options are the
  # client's: archived: true, sort:, unread:, shared:, bundle:.
  def self.search(query, limit:, offset: 0, **options)
    data = cached('bookmarks', query.to_s, limit, offset, options.sort.to_h) do
      client.bookmarks(q: query, limit: limit, offset: offset, **options)
    end
    bookmarks = Array(data['results']).map { |attrs| LinkdingBookmark.new(attrs) }
    [bookmarks, data['count'].to_i]
  end

  # Most bookmarks read to work out which tags the matching ones have (linkding can't say)
  ALL_MATCHING_CAP = 1000

  # Every bookmark matching the search, up to ALL_MATCHING_CAP: [bookmarks, total count]
  def self.search_all(query, **options)
    data = cached('all', query.to_s, options.sort.to_h) do
      first = client.bookmarks(q: query, limit: Client::MAX_LIMIT, offset: 0, **options)
      results = Array(first['results'])
      total = first['count'].to_i
      while results.size < [total, ALL_MATCHING_CAP].min
        page = Array(client.bookmarks(q: query, limit: Client::MAX_LIMIT, offset: results.size, **options)['results'])
        break if page.empty?

        results.concat(page)
      end
      { 'count' => total, 'results' => results }
    end
    [data['results'].map { |attrs| LinkdingBookmark.new(attrs) }, data['count']]
  end

  def self.bookmark(id)
    LinkdingBookmark.new(cached('bookmark', id.to_i) { client.bookmark(id) })
  end

  def self.tags
    cached('tags') { client.tags }.map { |tag| tag['name'] }.compact.sort_by(&:downcase)
  end

  # linkding's bundles (saved searches): [{"id" => 1, "name" => "Paint"}, ...] in linkding's order
  def self.bundles
    cached('bundles') { client.bundles }.sort_by { |bundle| bundle['order'].to_i }
  end

  PROFILE_DEFAULTS = { 'bookmark_date_display' => 'relative', 'bookmark_link_target' => '_blank',
                       'web_archive_integration' => 'disabled', 'enable_sharing' => false,
                       'enable_favicons' => false, 'display_url' => false, 'permanent_notes' => false }.freeze

  # How the token's linkding user shows bookmarks (date style, link target, favicons, URLs, sharing, notes), so the
  # Bookmarks page looks as linkding does for them. linkding's defaults if it can't be read.
  def self.profile
    PROFILE_DEFAULTS.merge(cached('profile') { client.profile })
  rescue Client::Error
    PROFILE_DEFAULTS
  end

  # Bookmark notes are Markdown in linkding. Redmine's CommonMark formatter shows them (it sanitizes the HTML).
  # Without it, Redmine's null formatter shows them as escaped text.
  def self.notes_html(text)
    return ''.html_safe if text.blank?

    Redmine::WikiFormatting.formatter_for('common_mark').new(text.to_s).to_html.html_safe
  end

  # The tags on these bookmarks, leaving out the ones already picked
  def self.tags_of(bookmarks, except: [])
    picked = except.map(&:downcase)
    bookmarks.flat_map(&:tag_names).uniq(&:downcase).reject { |tag| picked.include?(tag.downcase) }
             .sort_by(&:downcase)
  end

  # "tires, Suppliers  #paint tires" => ["tires", "Suppliers", "paint"]: linkding tags have no spaces, and it
  # matches them without regard to case
  def self.parse_tags(text)
    text.to_s.split(/[\s,]+/).map { |tag| tag.delete_prefix('#') }.compact_blank.uniq(&:downcase)
  end
end
