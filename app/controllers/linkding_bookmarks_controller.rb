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

  # A bookmark's buttons, by the button's name, and the bulk edit actions. Each needs one of the two permissions.
  SINGLE_ACTIONS = %w[archive unarchive remove mark_read mark_unread share unshare].freeze
  BULK_ACTIONS = %w[archive unarchive remove mark_read mark_unread share unshare add_tags remove_tags].freeze
  DELETE_ACTIONS = %w[remove].freeze

  before_action :authorize_global
  before_action :require_configured
  before_action :load_tag_suggestions, only: [:new, :create, :edit, :update]
  before_action :find_bookmark, only: [:show, :edit, :update, :asset]

  helper_method :bookmarks_filter_path

  # As linkding's bookmarks page: a view (active, archived, unread, untagged), search words, any number of picked
  # tags (bookmarks need all of them), a bundle, and sort/unread/shared options. The tag list narrows to the tags the
  # matching bookmarks have.
  def index
    @filter = RedmineLinkding::Filter.new(params.permit(:q, :tags, :tag, :sort, :unread, :shared, :bundle, :view))
    @user = User.current
    @profile = RedmineLinkding.profile
    page = [params[:page].to_i, 1].max
    offset = (page - 1) * PER_PAGE
    search = @filter.search
    options = @filter.api_options

    if @filter.narrowed?
      matching, @count = RedmineLinkding.search_all(search, **options)
      @tags = RedmineLinkding.tags_of(matching, except: @filter.tags)
      @bookmarks = if offset + PER_PAGE <= matching.size || matching.size >= @count
                     matching[offset, PER_PAGE] || []
                   else
                     RedmineLinkding.search(search, limit: PER_PAGE, offset: offset, **options).first
                   end
    else
      @bookmarks, @count = RedmineLinkding.search(search, limit: PER_PAGE, offset: offset, **options)
      @tags = RedmineLinkding.tags
    end
    @pages = Paginator.new(@count, PER_PAGE, page)
    @bundles = begin
      RedmineLinkding.bundles
    rescue RedmineLinkding::Client::Error
      []
    end
  rescue RedmineLinkding::Client::Error => e
    @error = e.message
    @bookmarks = []
    @tags = []
    @bundles = []
  end

  # A bookmark's details: everything about it, its snapshots and files, and its buttons
  def show
    @profile = RedmineLinkding.profile
    @assets = begin
      RedmineLinkding.client.assets(@linkding_bookmark.id)
    rescue RedmineLinkding::Client::Error
      []
    end
  end

  # From the bookmarks page, or a wiki list's Add bookmark (with its tags, and the page to go back to)
  def new
    @bookmark = { 'url' => params[:url].to_s, 'title' => params[:title].to_s, 'description' => '', 'notes' => '',
                  'tags' => RedmineLinkding.parse_tags(params[:tags]).join(' '), 'unread' => '0', 'shared' => '0' }
  end

  def create
    @bookmark = bookmark_params
    url = @bookmark['url'].to_s.strip
    return invalid_url(:new) unless valid_url?(url)

    existing = RedmineLinkding.client.check(url)['bookmark']
    return already_saved(:new, existing) if existing

    saved = LinkdingBookmark.new(RedmineLinkding.client.create(bookmark_attributes(url, added_by: true)))
    RedmineLinkding.expire_cache
    flash[:notice] = l(:notice_linkding_bookmark_added, title: saved.title)
    redirect_back_or_default linkding_bookmarks_path
  rescue RedmineLinkding::Client::Error => e
    flash.now[:error] = e.message
    render :new, status: :unprocessable_content
  end

  def edit
    @bookmark = { 'url' => @linkding_bookmark.url, 'title' => @linkding_bookmark.attributes['title'].to_s,
                  'description' => @linkding_bookmark.attributes['description'].to_s,
                  'notes' => @linkding_bookmark.notes, 'tags' => @linkding_bookmark.tag_names.join(' '),
                  'unread' => @linkding_bookmark.unread? ? '1' : '0', 'shared' => @linkding_bookmark.shared? ? '1' : '0' }
  end

  def update
    @bookmark = bookmark_params
    url = @bookmark['url'].to_s.strip
    return invalid_url(:edit) unless valid_url?(url)

    if url != @linkding_bookmark.url
      existing = RedmineLinkding.client.check(url)['bookmark']
      return already_saved(:edit, existing) if existing && existing['id'].to_i != @linkding_bookmark.id
    end

    saved = LinkdingBookmark.new(RedmineLinkding.client.update(@linkding_bookmark.id, bookmark_attributes(url)))
    RedmineLinkding.expire_cache
    flash[:notice] = l(:notice_linkding_bookmark_saved, title: saved.title)
    redirect_back_or_default linkding_bookmarks_path
  rescue RedmineLinkding::Client::Error => e
    flash.now[:error] = e.message
    render :edit, status: :unprocessable_content
  end

  # A bookmark's button (its name is the action, its value the bookmark), or bulk edit (bulk_action and the ticked
  # bookmark_ids). Goes back to the page it came from.
  def act
    name, ids = requested_action
    return render_403 unless name && action_allowed?(name)
    return redirect_back_or_default(linkding_bookmarks_path) if ids.empty?

    tags = RedmineLinkding.parse_tags(params[:bulk_tags])
    if %w[add_tags remove_tags].include?(name) && tags.empty?
      flash[:error] = l(:error_linkding_bulk_tags_missing)
      return redirect_back_or_default(linkding_bookmarks_path)
    end

    done = ids.count { |id| perform(name, id, tags) }
    RedmineLinkding.expire_cache
    if done == ids.size
      flash[:notice] = l(:"notice_linkding_#{name}", count: done)
    else
      flash[:error] = l(:error_linkding_some_failed, done: done, count: ids.size)
    end
    redirect_back_or_default linkding_bookmarks_path
  end

  # A snapshot or file linkding keeps for the bookmark. Always a download, never shown in Redmine's pages: a saved web
  # page could otherwise run its scripts as Redmine.
  def asset
    body, _type, name = RedmineLinkding.client.download_asset(@linkding_bookmark.id, params[:asset_id])
    send_data body, filename: name, type: 'application/octet-stream', disposition: 'attachment'
  rescue RedmineLinkding::Client::NotFound
    render_404
  rescue RedmineLinkding::Client::Error => e
    render_error message: e.message, status: 502
  end

  # As the address is typed: the page's title and description to suggest, and whether it's already a bookmark
  def check
    url = params[:url].to_s.strip
    return render(json: {}) unless url.match?(%r{\Ahttps?://\S+\.\S+}i)

    data = RedmineLinkding.client.check(url)
    existing = data['bookmark'] && LinkdingBookmark.new(data['bookmark'])
    existing = nil if existing && existing.id == params[:id].to_i
    render json: {
      title: data.dig('metadata', 'title').to_s, description: data.dig('metadata', 'description').to_s,
      existing: existing && { title: existing.title, url: existing.safe_url }
    }
  rescue RedmineLinkding::Client::Error => e
    render json: { error: e.message }
  end

  private

  def require_configured
    return if RedmineLinkding.configured?

    render_error message: l(:error_linkding_not_configured), status: 503
  end

  # Every tag in linkding, suggested as tags are typed. Without them the form still works.
  def load_tag_suggestions
    @tag_suggestions = RedmineLinkding.tags
  rescue RedmineLinkding::Client::Error
    @tag_suggestions = []
  end

  # Read fresh from linkding (not the cache), so the form and details show what's saved now
  def find_bookmark
    @linkding_bookmark = LinkdingBookmark.new(RedmineLinkding.client.bookmark(params[:id]))
  rescue RedmineLinkding::Client::NotFound
    render_404
  rescue RedmineLinkding::Client::Error => e
    render_error message: e.message, status: 502
  end

  # The Bookmarks page with these tags picked (or other changes), keeping the rest
  def bookmarks_filter_path(tags = nil, **changes)
    changes[:tags] = tags unless tags.nil?
    linkding_bookmarks_path((@filter || RedmineLinkding::Filter.new).to_params(**changes))
  end

  def bookmark_params
    params.require(:bookmark).permit(:url, :title, :description, :notes, :tags, :unread, :shared).to_h
  end

  def valid_url?(url)
    url.match?(%r{\Ahttps?://\S+\z}i)
  end

  def invalid_url(view)
    flash.now[:error] = l(:error_linkding_url_invalid)
    render view, status: :unprocessable_content
  end

  def already_saved(view, existing)
    @existing = LinkdingBookmark.new(existing)
    flash.now[:error] = l(:error_linkding_already_saved)
    render view, status: :unprocessable_content
  end

  def bookmark_attributes(url, added_by: false)
    notes = @bookmark['notes'].to_s.strip
    notes = [notes.presence, l(:text_linkding_added_by, name: User.current.name)].compact.join("\n\n") if added_by
    attributes = { url: url, title: @bookmark['title'].to_s.strip, description: @bookmark['description'].to_s.strip,
                   notes: notes, tag_names: RedmineLinkding.parse_tags(@bookmark['tags']),
                   unread: @bookmark['unread'] == '1' }
    attributes[:shared] = @bookmark['shared'] == '1' if RedmineLinkding.profile['enable_sharing']
    attributes[:is_archived] = false if added_by
    attributes
  end

  # [action name, bookmark ids] from a bookmark's button or bulk edit
  def requested_action
    single = SINGLE_ACTIONS.find { |name| params[name].present? }
    return [single, [params[single].to_i].select(&:positive?)] if single

    name = params[:bulk_action].to_s
    return [nil, []] unless BULK_ACTIONS.include?(name)

    [name, Array(params[:bookmark_ids]).map(&:to_i).select(&:positive?).uniq]
  end

  def action_allowed?(name)
    permission = DELETE_ACTIONS.include?(name) ? :delete_linkding_bookmarks : :edit_linkding_bookmarks
    User.current.allowed_to_globally?(permission)
  end

  def perform(name, id, tags)
    client = RedmineLinkding.client
    case name
    when 'archive' then client.archive(id)
    when 'unarchive' then client.unarchive(id)
    when 'remove' then client.delete(id)
    when 'mark_read' then client.update(id, unread: false)
    when 'mark_unread' then client.update(id, unread: true)
    when 'share' then client.update(id, shared: true)
    when 'unshare' then client.update(id, shared: false)
    when 'add_tags', 'remove_tags'
      current = Array(client.bookmark(id)['tag_names'])
      wanted = if name == 'add_tags'
                 (current + tags).uniq(&:downcase)
               else
                 current.reject { |tag| tags.any? { |t| t.casecmp?(tag) } }
               end
      client.update(id, tag_names: wanted) unless wanted == current
    end
    true
  rescue RedmineLinkding::Client::Error => e
    Rails.logger.warn "[redmine_linkding] #{name} #{id}: #{e.message}"
    false
  end
end
