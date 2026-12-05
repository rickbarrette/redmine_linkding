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
  module Macros
    Redmine::WikiFormatting::Macros.register do
      desc <<~DESC
        Lists bookmarks from linkding. Examples:

        * @{{linkding(tag=suppliers)}}@: bookmarks tagged suppliers (several tags: @tag=suppliers paint@, which need all of them)
        * @{{linkding(search=wiring diagram)}}@: bookmarks with these words
        * @{{linkding(#suppliers paint)}}@: any linkding search
        * @limit=10@ shows at most 10 (newest first), @add=no@ hides the Add bookmark link, @tags=no@ hides each bookmark's tags

        Only people with the View bookmarks permission see the list. Add bookmark (for those allowed to add) fills in the tags.
      DESC
      macro :linkding do |_obj, args|
        args, options = extract_macro_options(args, :tag, :search, :limit, :add, :tags)
        tags = RedmineLinkding.parse_tags(options[:tag])
        query = [*tags.map { |tag| "##{tag}" }, options[:search], *args].map { |part| part.to_s.strip }.compact_blank
                                                                         .join(' ')
        limit = options[:limit].present? ? options[:limit].to_i.clamp(1, RedmineLinkding::Client::MAX_LIMIT) : nil
        RedmineLinkding::Macros.render_list(
          self, query: query, tags: tags, limit: limit || RedmineLinkding.macro_limit,
                show_add: options[:add].to_s.downcase != 'no', show_tags: options[:tags].to_s.downcase != 'no'
        )
      end
    end

    def self.render_list(view, query:, tags:, limit:, show_add:, show_tags:)
      user = User.current
      return ''.html_safe unless RedmineLinkding.can_view?(user)
      return error(view, I18n.t(:error_linkding_not_configured)) unless RedmineLinkding.configured?

      bookmarks, total = RedmineLinkding.search(query, limit: limit)
      view.render(partial: 'linkding_bookmarks/macro',
                  locals: { bookmarks: bookmarks, total: total, query: query, tags: tags, show_tags: show_tags,
                            show_add: show_add && RedmineLinkding.can_add?(user) })
    rescue RedmineLinkding::Client::Error => e
      error(view, e.message)
    end

    def self.error(view, message)
      view.content_tag(:p, I18n.t(:label_linkding_unavailable, message: message), class: 'linkding-error')
    end
  end
end
