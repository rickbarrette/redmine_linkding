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
  # What the Bookmarks page shows, read from its URL: the view (as linkding's Bookmarks menu: active, archived,
  # unread, untagged), search words, picked tags, a bundle, and the search options (sort, unread, shared)
  class Filter
    SORTS = %w[added_desc added_asc modified_desc modified_asc title_asc title_desc].freeze
    STATES = %w[off yes no].freeze
    VIEWS = %w[active archived unread untagged].freeze
    DEFAULT_SORT = 'added_desc'

    attr_reader :query, :tags, :sort, :unread, :shared, :bundle, :view

    def initialize(params = {})
      params = params.to_h.with_indifferent_access
      @query = params[:q].to_s.strip
      @tags = RedmineLinkding.parse_tags("#{params[:tags]} #{params[:tag]}")
      @sort = SORTS.include?(params[:sort]) ? params[:sort] : DEFAULT_SORT
      @unread = STATES.include?(params[:unread]) ? params[:unread] : 'off'
      @shared = STATES.include?(params[:shared]) ? params[:shared] : 'off'
      @bundle = params[:bundle].to_s.match?(/\A\d+\z/) ? params[:bundle].to_i : nil
      @view = VIEWS.include?(params[:view]) ? params[:view] : 'active'
    end

    def archived? = view == 'archived'

    # The linkding search: picked tags as #tags, the words, and !untagged for the Untagged view
    def search
      parts = tags.map { |tag| "##{tag}" }
      parts << query if query.present?
      parts << '!untagged' if view == 'untagged'
      parts.join(' ')
    end

    # The rest of what linkding's list is asked for
    def api_options
      options = { archived: archived?, sort: (sort unless sort == DEFAULT_SORT),
                  unread: (view == 'unread' ? 'yes' : unread).then { |state| state unless state == 'off' },
                  shared: (shared unless shared == 'off'), bundle: bundle }
      options.compact.reject { |_key, value| value == false }
    end

    # Anything that leaves bookmarks out (the tag list then narrows to the ones left)
    def narrowed?
      search.present? || api_options.except(:sort).any?
    end

    # Search options changed from linkding's defaults (shown on the options button)
    def options_changed?
      sort != DEFAULT_SORT || unread != 'off' || shared != 'off'
    end

    # URL parameters for this page, with some changed: to_params(tags: [...]), to_params(view: 'archived', page: nil)
    def to_params(**changes)
      params = { view: (view unless view == 'active'), q: query.presence, tags: tags,
                 bundle: bundle, sort: (sort unless sort == DEFAULT_SORT),
                 unread: (unread unless unread == 'off'), shared: (shared unless shared == 'off') }.merge(changes)
      params[:tags] = Array(params[:tags]).join(' ') if params.key?(:tags)
      params.delete(:view) if params[:view] == 'active'
      params.compact_blank
    end
  end
end
