#The MIT License (MIT)
#
#Copyright (c) 2026 rick barrette
#
#Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
#
#The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
#
#THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

class LinkdingBookmarksController < ApplicationController
  PER_PAGE = 50

  before_action :authorize_global
  before_action :require_configured
  before_action :load_tag_suggestions, only: [:new, :create]

  helper_method :bookmarks_filter_path

  # Browse and search, as in linkding: search words, and any number of picked tags (bookmarks need all of them).
  # The tag list narrows to the tags the matching bookmarks have.
  def index
    @query = params[:q].to_s.strip
    @picked = RedmineLinkding.parse_tags("#{params[:tags]} #{params[:tag]}")
    @can_add = RedmineLinkding.can_add?(User.current)
    search = [*@picked.map { |tag| "##{tag}" }, @query.presence].compact.join(' ')
    page = [params[:page].to_i, 1].max
    offset = (page - 1) * PER_PAGE

    if search.empty?
      @bookmarks, @count = RedmineLinkding.search('', limit: PER_PAGE, offset: offset)
      @tags = RedmineLinkding.tags
    else
      matching, @count = RedmineLinkding.search_all(search)
      @tags = RedmineLinkding.tags_of(matching, except: @picked)
      @bookmarks = if offset + PER_PAGE <= matching.size || matching.size >= @count
                     matching[offset, PER_PAGE] || []
                   else
                     RedmineLinkding.search(search, limit: PER_PAGE, offset: offset).first
                   end
    end
    @pages = Paginator.new(@count, PER_PAGE, page)
  rescue RedmineLinkding::Client::Error => e
    @error = e.message
    @bookmarks = []
    @tags = []
  end

  # From the bookmarks page, or a wiki list's Add bookmark (with its tags, and the page to go back to)
  def new
    @bookmark = { 'url' => params[:url].to_s, 'title' => params[:title].to_s, 'description' => '',
                  'tags' => RedmineLinkding.parse_tags(params[:tags]).join(' ') }
  end

  def create
    @bookmark = params.require(:bookmark).permit(:url, :title, :description, :tags).to_h
    url = @bookmark['url'].to_s.strip
    unless url.match?(%r{\Ahttps?://\S+\z}i)
      flash.now[:error] = l(:error_linkding_url_invalid)
      return render :new, status: :unprocessable_content
    end

    existing = RedmineLinkding.client.check(url)['bookmark']
    if existing
      @existing = LinkdingBookmark.new(existing)
      flash.now[:error] = l(:error_linkding_already_saved)
      return render :new, status: :unprocessable_content
    end

    saved = LinkdingBookmark.new(RedmineLinkding.client.create(bookmark_attributes(url)))
    RedmineLinkding.expire_cache
    flash[:notice] = l(:notice_linkding_bookmark_added, title: saved.title)
    redirect_back_or_default linkding_bookmarks_path
  rescue RedmineLinkding::Client::Error => e
    flash.now[:error] = e.message
    render :new, status: :unprocessable_content
  end

  # As the address is typed: the page's title and description to suggest, and whether it's already a bookmark
  def check
    url = params[:url].to_s.strip
    return render(json: {}) unless url.match?(%r{\Ahttps?://\S+\.\S+}i)

    data = RedmineLinkding.client.check(url)
    existing = data['bookmark'] && LinkdingBookmark.new(data['bookmark'])
    render json: {
      title: data.dig('metadata', 'title').to_s, description: data.dig('metadata', 'description').to_s,
      existing: existing && { title: existing.title, url: existing.safe_url }
    }
  rescue RedmineLinkding::Client::Error => e
    render json: { error: e.message }
  end

  private

  # Every tag in linkding, suggested as tags are typed. Without them the form still works.
  def load_tag_suggestions
    @tag_suggestions = RedmineLinkding.tags
  rescue RedmineLinkding::Client::Error
    @tag_suggestions = []
  end

  # The Bookmarks page with these tags picked, keeping the search words
  def bookmarks_filter_path(tags, query: @query)
    linkding_bookmarks_path(q: query.presence, tags: tags.join(' ').presence)
  end

  def require_configured
    return if RedmineLinkding.configured?

    render_error message: l(:error_linkding_not_configured), status: 503
  end

  def bookmark_attributes(url)
    { url: url, title: @bookmark['title'].to_s.strip, description: @bookmark['description'].to_s.strip,
      tag_names: RedmineLinkding.parse_tags(@bookmark['tags']),
      notes: l(:text_linkding_added_by, name: User.current.name),
      is_archived: false, unread: false, shared: false }
  end
end
