#The MIT License (MIT)
#
#Copyright (c) 2026 rick barrette
#
#Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
#
#The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
#
#THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

# A bookmark read from linkding (not stored in Redmine). It answers Redmine's search for the "linkding_bookmarks"
# type, and gives search results the event_* methods the results page shows.
class LinkdingBookmark
  attr_reader :attributes

  # Results Redmine search asks linkding for, per word searched
  SEARCH_LIMIT = 100

  def initialize(attributes)
    @attributes = attributes.to_h.stringify_keys
  end

  def id = attributes['id'].to_i
  def url = attributes['url'].to_s
  def notes = attributes['notes'].to_s
  def unread? = attributes['unread'] == true
  def shared? = attributes['shared'] == true
  def archived? = attributes['is_archived'] == true
  def tag_names = Array(attributes['tag_names'])

  def title
    attributes['title'].presence || attributes['website_title'].presence || url
  end

  def description
    attributes['description'].presence || attributes['website_description'].to_s
  end

  def domain
    URI.parse(url).host.to_s.delete_prefix('www.')
  rescue URI::InvalidURIError
    ''
  end

  def added_at = time('date_added')
  def modified_at = time('date_modified')

  # Only http(s) links are made clickable, so a bookmark can't run javascript: in Redmine
  def safe_url
    url if url.match?(%r{\Ahttps?://}i)
  end

  def favicon_url = web_url(attributes['favicon_url'])
  def preview_image_url = web_url(attributes['preview_image_url'])
  def web_archive_url = web_url(attributes['web_archive_snapshot_url'])

  # What Redmine's search results page shows
  def event_type = 'link'
  def event_title = title
  def event_url = safe_url || ''
  def event_datetime = added_at || Time.zone.at(0)
  def project = nil

  def event_description
    [description.presence, domain.presence, tag_names.map { |tag| "##{tag}" }.join(' ').presence].compact.join(' · ')
  end

  def to_param = id.to_s

  private

  def time(key)
    Time.zone.parse(attributes[key].to_s) if attributes[key].present?
  rescue ArgumentError
    nil
  end

  def web_url(value)
    value.to_s if value.to_s.match?(%r{\Ahttps?://}i)
  end

  public

  class << self
    # Redmine search: [[rank, id], ...] with the date added as the rank, as Redmine's own types use their dates.
    # Bookmarks aren't in projects, and search for attachments only skips them.
    def search_result_ranks_and_ids(tokens, user = User.current, _projects = nil, options = {})
      return [] unless RedmineLinkding.can_view?(user) && RedmineLinkding.configured?
      return [] if tokens.blank? || options[:attachments].to_s == 'only'

      found = search_matches(tokens, all_words: options[:all_words] != false, titles_only: options[:titles_only])
      found.each { |bookmark| remember(bookmark) }
      found.map { |bookmark| [bookmark.event_datetime.to_i, bookmark.id] }
    rescue RedmineLinkding::Client::Error => e
      Rails.logger.warn "[redmine_linkding] search: #{e.message}"
      []
    end

    # The results page loads the bookmarks found above; they're remembered for a while, else asked for one by one
    def search_results_from_ids(ids)
      ids.filter_map do |id|
        attrs = Rails.cache.read(remember_key(id)) || RedmineLinkding.client.bookmark(id)
        new(attrs)
      rescue RedmineLinkding::Client::Error
        nil
      end
    end

    private

    # linkding finds bookmarks that have every word of its query. "Any word" asks once per word.
    def search_matches(tokens, all_words:, titles_only:)
      queries = all_words ? [tokens.map { |token| quote(token) }.join(' ')] : tokens.map { |token| quote(token) }
      found = queries.flat_map { |query| RedmineLinkding.search(query, limit: SEARCH_LIMIT).first }.uniq(&:id)
      return found unless titles_only

      found.select do |bookmark|
        title = bookmark.title.downcase
        matches = tokens.map { |token| title.include?(token.downcase) }
        all_words ? matches.all? : matches.any?
      end
    end

    # A token with a space came from "quoted words": linkding searches a quoted phrase as one
    def quote(token)
      token.include?(' ') ? %("#{token.delete('"')}") : token
    end

    def remember(bookmark)
      Rails.cache.write(remember_key(bookmark.id), bookmark.attributes, expires_in: 1.hour)
    end

    def remember_key(id)
      ['redmine_linkding', 'bookmark', RedmineLinkding.generation, RedmineLinkding.url, id.to_i]
    end
  end
end
