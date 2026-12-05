#The MIT License (MIT)
#
#Copyright (c) 2026 rick barrette
#
#Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
#
#The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
#
#THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

require File.expand_path('../test_helper', __dir__)

class LinkdingBookmarksControllerTest < Redmine::ControllerTest
  include LinkdingTestHelper
  fixtures(*LINKDING_FIXTURES)

  setup do
    setup_linkding
    RedmineLinkding::Client.any_instance.stubs(:tags).returns([])
    RedmineLinkding::Client.any_instance.stubs(:profile).returns({})
    RedmineLinkding::Client.any_instance.stubs(:bundles).returns([])
  end
  teardown { teardown_linkding }

  def client = RedmineLinkding::Client.any_instance

  test 'index with nothing picked lists every tag' do
    @request.session[:user_id] = 3
    client.expects(:bookmarks).with(q: '', limit: 50, offset: 0).returns(page_json(bookmark_json(1, 'Paint supplier')))
    client.stubs(:tags).returns([{ 'name' => 'paint' }, { 'name' => 'Brakes' }])
    get :index
    assert_response :success
    assert_select 'li.linkding-bookmark a[href="https://example.com/1"]', text: 'Paint supplier'
    assert_select '.linkding-tag-cloud p.group a', 2
    assert_select '.linkding-tag-cloud a[href=?]', '/bookmarks?tags=Brakes', text: 'Brakes'
    assert_select 'a', text: 'Add bookmark', count: 0
  end

  test 'picked tags narrow the tag list to tags the matching bookmarks have' do
    @request.session[:user_id] = 3
    client.expects(:bookmarks).with(q: '#paint #suppliers urethane', limit: 100, offset: 0)
          .returns(page_json(bookmark_json(1, 'Paint supplier', tags: %w[paint suppliers primer]),
                             bookmark_json(2, 'Clear coat', tags: %w[Paint suppliers clear])))
    client.expects(:tags).never
    get :index, params: { q: 'urethane', tags: 'paint suppliers' }
    assert_response :success
    assert_select 'li.linkding-bookmark', 2
    assert_select '.linkding-tag-cloud p.group a', 2
    assert_select '.linkding-tag-cloud a[href=?]', '/bookmarks?q=urethane&tags=paint+suppliers+clear', text: 'clear'
    assert_select '.linkding-tag-cloud a', text: 'primer'
    assert_select '.linkding-tag-cloud .selected-tags a', text: '-paint'
    # Picked tags, each with an x that removes only it
    assert_select 'p.linkding-filter span.linkding-picked', 2
    assert_select 'p.linkding-filter a.linkding-picked-remove[href=?]', '/bookmarks?q=urethane&tags=suppliers'
    assert_select 'p.linkding-filter a.linkding-picked-remove[href=?]', '/bookmarks?q=urethane&tags=paint'
    assert_select 'input[name=tags][value=?]', 'paint suppliers'
    # A tag on a bookmark adds it to the picked ones
    assert_select 'li.linkding-bookmark .tags a[href=?]', '/bookmarks?q=urethane&tags=paint+suppliers+primer'
  end

  test 'says when the matching bookmarks have no other tags' do
    @request.session[:user_id] = 3
    client.stubs(:bookmarks).returns(page_json(bookmark_json(1, 'A', tags: ['paint'])))
    get :index, params: { tag: 'paint' }
    assert_select '.linkding-tag-cloud p.group', 0
    assert_select 'p.linkding-no-more-tags'
  end

  test 'search words alone narrow the tags too, reading every matching bookmark' do
    @request.session[:user_id] = 3
    client.expects(:bookmarks).with(q: 'paint', limit: 100, offset: 0)
          .returns(page_json(*(1..100).map { |i| bookmark_json(i, "B#{i}", tags: ['a']) }, count: 120))
    client.expects(:bookmarks).with(q: 'paint', limit: 100, offset: 100)
          .returns(page_json(*(101..120).map { |i| bookmark_json(i, "B#{i}", tags: ['b']) }, count: 120))
    get :index, params: { q: 'paint', page: 3 }
    assert_response :success
    assert_select '.linkding-tag-cloud p.group a', 2
    assert_select 'li.linkding-bookmark', 20
    assert_select 'li.linkding-bookmark a', text: 'B101'
  end

  test 'index pages through linkding' do
    @request.session[:user_id] = 2
    client.expects(:bookmarks).with(q: '', limit: 50, offset: 50).returns(page_json(bookmark_json(51, 'B'), count: 51))
    client.stubs(:tags).returns([])
    get :index, params: { page: 2 }
    assert_response :success
    assert_select 'span.pagination'
    assert_select '.contextual a', text: 'Add bookmark'
  end

  test 'index needs the view permission' do
    @request.session[:user_id] = 4
    get :index
    assert_response :forbidden
  end

  test 'index says when linkding is down' do
    @request.session[:user_id] = 3
    client.stubs(:bookmarks).raises(RedmineLinkding::Client::Error, "linkding didn't answer")
    get :index
    assert_response :success
    assert_select 'p.linkding-error', text: /didn't answer/
  end

  test 'not configured' do
    Setting.plugin_redmine_linkding = Setting.plugin_redmine_linkding.merge('url' => '')
    @request.session[:user_id] = 3
    get :index
    assert_response 503
  end

  test 'new fills in the tags from a wiki list' do
    @request.session[:user_id] = 2
    get :new, params: { tags: 'suppliers paint', back_url: '/projects/ecookbook/wiki' }
    assert_response :success
    assert_select 'input[name=?][value=?]', 'bookmark[tags]', 'suppliers paint'
    assert_select 'input[name=back_url][value=?]', '/projects/ecookbook/wiki'
  end

  test 'new suggests the tags linkding already has' do
    @request.session[:user_id] = 2
    client.stubs(:tags).returns([{ 'name' => 'suppliers' }, { 'name' => 'Brakes' }])
    get :new
    assert_select 'input#bookmark_tags[data-tags=?]', '["Brakes","suppliers"]'
    assert_select 'span#linkding-tag-suggestions'
  end

  test 'new still works when the tags cannot be read' do
    @request.session[:user_id] = 2
    client.stubs(:tags).raises(RedmineLinkding::Client::Error, 'down')
    get :new
    assert_response :success
    assert_select 'input#bookmark_tags[data-tags=?]', '[]'
  end

  test 'adding needs the add permission' do
    @request.session[:user_id] = 3
    get :new
    assert_response :forbidden
    post :create, params: { bookmark: { url: 'https://example.com' } }
    assert_response :forbidden
  end

  test 'create adds the bookmark with tags and who added it, then goes back' do
    @request.session[:user_id] = 2
    client.expects(:check).with('https://example.com/new').returns('bookmark' => nil, 'metadata' => {})
    client.expects(:create).with do |attrs|
      attrs[:url] == 'https://example.com/new' && attrs[:tag_names] == %w[suppliers paint] &&
        attrs[:title] == '' && attrs[:notes] == 'Added in Redmine by John Smith' && !attrs.key?(:shared) &&
        attrs[:unread] == false
    end.returns(bookmark_json(9, 'New page'))
    post :create, params: { bookmark: { url: ' https://example.com/new ', title: '', tags: 'suppliers, #paint' },
                            back_url: '/projects/ecookbook/wiki' }
    assert_redirected_to '/projects/ecookbook/wiki'
    assert_equal 'Bookmark added: New page', flash[:notice]
  end

  test 'create refuses an address that is already a bookmark' do
    @request.session[:user_id] = 2
    client.stubs(:check).returns('bookmark' => bookmark_json(3, 'Old one', url: 'https://example.com/old'))
    client.expects(:create).never
    post :create, params: { bookmark: { url: 'https://example.com/old' } }
    assert_response :unprocessable_content
    assert_select 'p.linkding-existing a[href="https://example.com/old"]', text: 'Old one'
  end

  test 'create refuses an address that is not a web address' do
    @request.session[:user_id] = 2
    client.expects(:check).never
    post :create, params: { bookmark: { url: 'javascript:alert(1)' } }
    assert_response :unprocessable_content
    assert_select '#flash_error', text: /http/
  end

  test 'create shows what linkding rejected' do
    @request.session[:user_id] = 2
    client.stubs(:check).returns('bookmark' => nil)
    client.stubs(:create).raises(RedmineLinkding::Client::Error, "linkding didn't accept it (url: bad)")
    post :create, params: { bookmark: { url: 'https://example.com/x', tags: 'a' } }
    assert_response :unprocessable_content
    assert_select 'input[name=?][value=?]', 'bookmark[tags]', 'a'
  end

  test 'check suggests the title and says if it is already a bookmark' do
    @request.session[:user_id] = 2
    client.expects(:check).with('https://example.com/a')
          .returns('bookmark' => bookmark_json(1, 'Saved'), 'metadata' => { 'title' => 'Page title' })
    get :check, params: { url: 'https://example.com/a' }, xhr: true
    json = response.parsed_body
    assert_equal 'Page title', json['title']
    assert_equal 'Saved', json.dig('existing', 'title')
  end
end
