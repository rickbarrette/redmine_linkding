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

# Phases 1 to 4: views and options, edit, archive, remove, bulk edit, details and files
class LinkdingBookmarksManageTest < Redmine::ControllerTest
  include LinkdingTestHelper
  tests LinkdingBookmarksController
  fixtures(*LINKDING_FIXTURES)

  setup do
    setup_linkding
    client.stubs(:tags).returns([])
    client.stubs(:profile).returns({})
    client.stubs(:bundles).returns([])
  end
  teardown { teardown_linkding }

  def client = RedmineLinkding::Client.any_instance

  # Views, options, bundles

  test 'the Archived view lists archived bookmarks with Unarchive' do
    @request.session[:user_id] = 2
    client.expects(:bookmarks).with(q: '', limit: 100, offset: 0, archived: true)
          .returns(page_json(bookmark_json(1, 'Old').merge('is_archived' => true)))
    get :index, params: { view: 'archived' }
    assert_response :success
    assert_select '.linkding-views a.selected', text: 'Archived'
    assert_select 'button[name=unarchive][value="1"]'
    assert_select 'button[name=archive]', 0
    assert_select '#linkding-bulk-action option[value=unarchive]'
  end

  test 'sort and unread options and the Untagged view go to linkding' do
    @request.session[:user_id] = 3
    client.expects(:bookmarks).with(q: '!untagged', limit: 100, offset: 0, sort: 'title_asc', unread: 'yes').returns(page_json)
    get :index, params: { view: 'untagged', sort: 'title_asc', unread: 'yes' }
    assert_response :success
    assert_select 'details.linkding-options.changed'
    assert_select '#linkding-sort option[selected][value=title_asc]'
  end

  test 'bundles in the sidebar, and a picked bundle filters' do
    @request.session[:user_id] = 3
    client.stubs(:bundles).returns([{ 'id' => 2, 'name' => 'Paint shop', 'order' => 1 }, { 'id' => 1, 'name' => 'Brakes', 'order' => 0 }])
    client.expects(:bookmarks).with(q: '', limit: 100, offset: 0, bundle: 2).returns(page_json(bookmark_json(1, 'A')))
    get :index, params: { bundle: 2 }
    assert_select 'ul.linkding-bundles li', 2
    assert_select 'ul.linkding-bundles li:first-child', text: 'Brakes'
    assert_select 'ul.linkding-bundles li.selected a[href=?]', '/bookmarks', text: 'Paint shop'
    assert_select 'span.linkding-picked-bundle', text: /Paint shop/
  end

  test 'rows follow linkding: unread in italics, notes, date, and the profile display choices' do
    @request.session[:user_id] = 3
    client.stubs(:profile).returns('bookmark_link_target' => '_self', 'bookmark_date_display' => 'absolute', 'display_url' => true)
    client.stubs(:bookmarks).returns(page_json(bookmark_json(1, 'Read me', tags: ['a'], description: 'About').merge('unread' => true, 'notes' => '**bold** note')))
    get :index
    assert_select 'li.linkding-bookmark.unread .title a[href="https://example.com/1"]:not([target])'
    assert_select 'li.linkding-bookmark .url-path a', text: 'https://example.com/1'
    assert_select 'li.linkding-bookmark .description', text: /a\s*\|\s*About/
    assert_select 'li.linkding-bookmark .notes strong', text: 'bold'
    assert_select 'li.linkding-bookmark .actions span', text: '12/01/2026'
    assert_select 'li.linkding-bookmark .actions span', text: 'Unread'
    assert_select 'button.linkding-toggle-notes', text: 'Notes'
    # View-only: no edit or remove buttons, no bulk edit
    assert_select 'li.linkding-bookmark .actions a', text: 'Edit', count: 0
    assert_select 'button[name=remove]', 0
    assert_select '.linkding-bulk-toggle', 0
  end

  test 'the date links to the Internet Archive snapshot when linkding does' do
    @request.session[:user_id] = 3
    client.stubs(:profile).returns('web_archive_integration' => 'enabled')
    client.stubs(:bookmarks).returns(page_json(bookmark_json(1, 'A').merge('web_archive_snapshot_url' => 'https://web.archive.org/web/1/x')))
    get :index
    assert_select 'li.linkding-bookmark .actions a[href="https://web.archive.org/web/1/x"]', text: /ago/
  end

  test 'people who can edit and delete get the buttons and bulk edit' do
    @request.session[:user_id] = 2
    client.stubs(:bookmarks).returns(page_json(bookmark_json(1, 'A').merge('unread' => true)))
    get :index
    assert_select 'li.linkding-bookmark .actions a[href^="/bookmarks/1/edit"]', text: 'Edit'
    assert_select 'button[name=archive][value="1"]'
    assert_select 'button[name=remove][value="1"][data-linkding-confirm]'
    assert_select 'button[name=mark_read][value="1"]'
    assert_select '.linkding-bulk-toggle'
    assert_select 'input[type=checkbox][name="bookmark_ids[]"][value="1"]'
    assert_select '#linkding-bulk-action option[value=remove]'
  end

  # Edit

  test 'edit shows the saved bookmark' do
    @request.session[:user_id] = 2
    client.expects(:bookmark).with('5').returns(bookmark_json(5, 'Saved', tags: %w[a b]).merge('notes' => 'n', 'unread' => true))
    get :edit, params: { id: 5 }
    assert_response :success
    assert_select 'input[name=?][value=?]', 'bookmark[tags]', 'a b'
    assert_select 'textarea[name=?]', 'bookmark[notes]', text: 'n'
    assert_select 'input#bookmark_unread[checked]'
    assert_select 'input#bookmark_shared', 0
    assert_select 'form#linkding-new input[name=_method][value=patch]'
  end

  test 'update saves the changes' do
    @request.session[:user_id] = 2
    client.stubs(:bookmark).returns(bookmark_json(5, 'Saved'))
    client.expects(:check).never
    client.expects(:update).with(5, has_entries(title: 'New title', tag_names: %w[x y], notes: 'n', unread: true)).returns(bookmark_json(5, 'New title'))
    patch :update, params: { id: 5, bookmark: { url: 'https://example.com/5', title: 'New title', tags: 'x y', notes: 'n', unread: '1' }, back_url: '/bookmarks?tags=x' }
    assert_redirected_to '/bookmarks?tags=x'
    assert_equal 'Bookmark saved: New title', flash[:notice]
  end

  test 'update refuses an address another bookmark has' do
    @request.session[:user_id] = 2
    client.stubs(:bookmark).returns(bookmark_json(5, 'Saved'))
    client.stubs(:check).returns('bookmark' => bookmark_json(6, 'Other', url: 'https://example.com/6'))
    client.expects(:update).never
    patch :update, params: { id: 5, bookmark: { url: 'https://example.com/6' } }
    assert_response :unprocessable_content
    assert_select 'p.linkding-existing', text: /Other/
  end

  test 'shared is sent when linkding has sharing on' do
    @request.session[:user_id] = 2
    client.stubs(:profile).returns('enable_sharing' => true)
    client.stubs(:bookmark).returns(bookmark_json(5, 'Saved'))
    client.expects(:update).with(5, has_entry(shared: true)).returns(bookmark_json(5, 'Saved'))
    patch :update, params: { id: 5, bookmark: { url: 'https://example.com/5', shared: '1' } }
    assert_response :redirect
  end

  test 'editing needs the edit permission' do
    @request.session[:user_id] = 3
    get :edit, params: { id: 5 }
    assert_response :forbidden
    patch :update, params: { id: 5, bookmark: { url: 'https://example.com/5' } }
    assert_response :forbidden
  end

  test 'a bookmark linkding no longer has' do
    @request.session[:user_id] = 2
    client.stubs(:bookmark).raises(RedmineLinkding::Client::NotFound, 'gone')
    get :edit, params: { id: 5 }
    assert_response :not_found
  end

  # A bookmark's buttons

  test 'archive, mark as read and remove go back to the page' do
    @request.session[:user_id] = 2
    client.expects(:archive).with(4)
    post :act, params: { archive: '4', back_url: '/bookmarks?q=x' }
    assert_redirected_to '/bookmarks?q=x'
    assert_equal 'Bookmark archived', flash[:notice]

    client.expects(:update).with(4, unread: false)
    post :act, params: { mark_read: '4' }
    assert_equal 'Marked as read', flash[:notice]

    client.expects(:delete).with(4)
    post :act, params: { remove: '4' }
    assert_equal 'Bookmark removed', flash[:notice]
  end

  test 'edit without delete: can archive, cannot remove' do
    Role.find(2).add_permission!(:edit_linkding_bookmarks)
    @request.session[:user_id] = 3
    client.expects(:unarchive).with(4)
    post :act, params: { unarchive: '4' }
    assert_response :redirect
    client.expects(:delete).never
    post :act, params: { remove: '4' }
    assert_response :forbidden
  end

  test 'delete without edit: can remove, cannot archive' do
    Role.find(2).add_permission!(:delete_linkding_bookmarks)
    @request.session[:user_id] = 3
    client.expects(:delete).with(4)
    post :act, params: { remove: '4' }
    assert_response :redirect
    client.expects(:archive).never
    post :act, params: { archive: '4' }
    assert_response :forbidden
  end

  test 'view-only people get no actions' do
    @request.session[:user_id] = 3
    post :act, params: { archive: '4' }
    assert_response :forbidden
  end

  # Bulk edit

  test 'bulk archive' do
    @request.session[:user_id] = 2
    client.expects(:archive).with(1)
    client.expects(:archive).with(2)
    post :act, params: { bulk_action: 'archive', bookmark_ids: %w[1 2 2], bulk_execute: '1' }
    assert_equal '2 bookmarks archived', flash[:notice]
  end

  test 'bulk add and remove tags keep the other tags' do
    @request.session[:user_id] = 2
    client.stubs(:bookmark).with(1).returns(bookmark_json(1, 'A', tags: %w[paint]))
    client.stubs(:bookmark).with(2).returns(bookmark_json(2, 'B', tags: %w[Shop brakes]))
    client.expects(:update).with(1, tag_names: %w[paint shop])
    post :act, params: { bulk_action: 'add_tags', bulk_tags: 'shop', bookmark_ids: %w[1 2] }
    assert_equal 'Tags added to 2 bookmarks', flash[:notice]

    client.expects(:update).with(2, tag_names: %w[brakes])
    post :act, params: { bulk_action: 'remove_tags', bulk_tags: '#shop', bookmark_ids: %w[1 2] }
    assert_equal 'Tags removed from 2 bookmarks', flash[:notice]
  end

  test 'bulk tags need tags' do
    @request.session[:user_id] = 2
    client.expects(:update).never
    post :act, params: { bulk_action: 'add_tags', bulk_tags: ' ', bookmark_ids: %w[1] }
    assert_equal 'Enter the tags to add or remove', flash[:error]
  end

  test 'bulk says when some failed' do
    @request.session[:user_id] = 2
    client.stubs(:delete).with(1)
    client.stubs(:delete).with(2).raises(RedmineLinkding::Client::Error, 'no')
    post :act, params: { bulk_action: 'remove', bookmark_ids: %w[1 2] }
    assert_equal 'Done for 1 of 2 bookmarks; linkding refused the rest', flash[:error]
  end

  test 'unknown actions are refused' do
    @request.session[:user_id] = 2
    post :act, params: { bulk_action: 'explode', bookmark_ids: %w[1] }
    assert_response :forbidden
  end

  # Details and files

  test 'details show everything, with the files to download' do
    @request.session[:user_id] = 2
    client.stubs(:bookmark).returns(bookmark_json(7, 'Details', tags: ['a'], description: 'Desc').merge('notes' => 'Note *here*', 'unread' => true))
    client.expects(:assets).with(7).returns([{ 'id' => 3, 'display_name' => 'HTML snapshot', 'status' => 'complete', 'file_size' => 2048, 'date_created' => '2026-12-01T10:00:00Z' },
                                             { 'id' => 4, 'display_name' => 'Pending', 'status' => 'pending' }])
    get :show, params: { id: 7, back_url: '/bookmarks?tags=a' }
    assert_response :success
    assert_select 'h2', text: /Details/
    assert_select '.linkding-details-notes em', text: 'here'
    assert_select '.badge', text: 'Unread'
    assert_select 'ul.linkding-assets a[href="/bookmarks/7/assets/3"]', text: 'HTML snapshot'
    assert_select 'ul.linkding-assets span', text: /Pending \(pending\)/
    assert_select 'button[name=remove][formaction=?]', '/bookmarks/action?back_url=%2Fbookmarks%3Ftags%3Da'
  end

  test 'files always download, never open in Redmine' do
    @request.session[:user_id] = 3
    client.stubs(:bookmark).returns(bookmark_json(7, 'D'))
    client.expects(:download_asset).with(7, '3').returns(['<html><script>x</script></html>', 'text/html', 'snapshot.html'])
    get :asset, params: { id: 7, asset_id: 3 }
    assert_response :success
    assert_equal 'application/octet-stream', response.media_type
    assert_match(/attachment; filename="snapshot.html"/, response.headers['Content-Disposition'])
  end

  test 'details need the view permission' do
    @request.session[:user_id] = 4
    get :show, params: { id: 7 }
    assert_response :forbidden
  end
end
