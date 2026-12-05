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

class LinkdingBookmarkTest < ActiveSupport::TestCase
  include LinkdingTestHelper
  fixtures(*LINKDING_FIXTURES)

  setup { setup_linkding }
  teardown { teardown_linkding }

  test 'title and description fall back to what linkding read from the page' do
    bookmark = LinkdingBookmark.new('id' => 1, 'url' => 'https://www.example.com/x', 'title' => '',
                                    'website_title' => 'From page', 'website_description' => 'About')
    assert_equal 'From page', bookmark.title
    assert_equal 'About', bookmark.description
    assert_equal 'example.com', bookmark.domain
    assert_equal 'https://example.com/x', LinkdingBookmark.new('url' => 'https://example.com/x').title
  end

  test 'only http links and favicons are used' do
    assert_nil LinkdingBookmark.new('url' => 'javascript:alert(1)').safe_url
    assert_equal '', LinkdingBookmark.new('url' => 'javascript:alert(1)').event_url
    assert_nil LinkdingBookmark.new('favicon_url' => 'javascript:x').favicon_url
    assert_equal 'http://ld/static/a.png', LinkdingBookmark.new('favicon_url' => 'http://ld/static/a.png').favicon_url
  end

  test 'search asks linkding once for all words, ranked by date added' do
    RedmineLinkding::Client.any_instance.expects(:bookmarks).with(q: 'paint "two part"', limit: 100, offset: 0)
                           .returns(page_json(bookmark_json(7, 'Paint', added: '2026-12-02T00:00:00Z')))
    ranks = LinkdingBookmark.search_result_ranks_and_ids(['paint', 'two part'], jsmith, nil, all_words: true)
    assert_equal [[Time.utc(2026, 12, 2).to_i, 7]], ranks
  end

  test 'search for any word asks once per word and drops repeats' do
    client = RedmineLinkding::Client.any_instance
    client.expects(:bookmarks).with(q: 'paint', limit: 100, offset: 0)
          .returns(page_json(bookmark_json(1, 'Paint'), bookmark_json(2, 'Paint and wiring')))
    client.expects(:bookmarks).with(q: 'wiring', limit: 100, offset: 0)
          .returns(page_json(bookmark_json(2, 'Paint and wiring')))
    ids = LinkdingBookmark.search_result_ranks_and_ids(%w[paint wiring], jsmith, nil, all_words: false).map(&:last)
    assert_equal [1, 2], ids.sort
  end

  test 'titles only keeps bookmarks whose title has the words' do
    RedmineLinkding::Client.any_instance.stubs(:bookmarks)
                           .returns(page_json(bookmark_json(1, 'Paint chart'), bookmark_json(2, 'Supplier',
                                                                                              description: 'paint')))
    ids = LinkdingBookmark.search_result_ranks_and_ids(['paint'], jsmith, nil, all_words: true, titles_only: true)
    assert_equal [1], ids.map(&:last)
  end

  test 'search finds nothing without permission, for attachments only, or when linkding fails' do
    RedmineLinkding::Client.any_instance.expects(:bookmarks).never
    assert_equal [], LinkdingBookmark.search_result_ranks_and_ids(['paint'], rhill, nil, {})
    assert_equal [], LinkdingBookmark.search_result_ranks_and_ids(['paint'], jsmith, nil, attachments: 'only')
    Setting.plugin_redmine_linkding = Setting.plugin_redmine_linkding.merge('token' => '')
    assert_equal [], LinkdingBookmark.search_result_ranks_and_ids(['paint'], jsmith, nil, {})
  end

  test 'a linkding error gives no results instead of breaking search' do
    RedmineLinkding::Client.any_instance.stubs(:bookmarks).raises(RedmineLinkding::Client::Error, 'down')
    assert_equal [], LinkdingBookmark.search_result_ranks_and_ids(['paint'], jsmith, nil, {})
  end

  test 'results load from what search remembered, else from linkding' do
    Rails.cache.stubs(:read).returns(nil)
    Rails.cache.stubs(:read).with(['redmine_linkding', 'bookmark', RedmineLinkding.generation, 'https://links.example.test', 1])
         .returns(bookmark_json(1, 'Remembered'))
    RedmineLinkding::Client.any_instance.expects(:bookmark).with(2).returns(bookmark_json(2, 'Fetched'))
    RedmineLinkding::Client.any_instance.expects(:bookmark).with(3).raises(RedmineLinkding::Client::Error, 'gone')
    assert_equal %w[Remembered Fetched], LinkdingBookmark.search_results_from_ids([1, 2, 3]).map(&:title)
  end

  test 'tags are split on spaces and commas, without # and repeats' do
    assert_equal %w[tires Suppliers paint], RedmineLinkding.parse_tags('tires, Suppliers  #paint TIRES')
    assert_equal [], RedmineLinkding.parse_tags(nil)
  end

  test 'the search type is offered only to people who can view bookmarks' do
    User.current = dlopper
    assert_includes Redmine::Search.available_search_types, 'linkding_bookmarks'
    User.current = rhill
    assert_not_includes Redmine::Search.available_search_types, 'linkding_bookmarks'
    assert_includes Redmine::Search.available_search_types, 'issues'
  end
end
