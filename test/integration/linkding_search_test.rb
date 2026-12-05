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

class LinkdingSearchTest < Redmine::IntegrationTest
  include LinkdingTestHelper
  fixtures(*LINKDING_FIXTURES)

  setup { setup_linkding }
  teardown { teardown_linkding }

  test 'Redmine search shows bookmarks next to issues' do
    RedmineLinkding::Client.any_instance.stubs(:bookmarks)
                           .returns(page_json(bookmark_json(4, 'Torque spec charts', tags: ['reference'])))
    log_user('dlopper', 'foo')
    get '/search', params: { q: 'torque' }
    assert_response :success
    assert_select '#search-types input[name=linkding_bookmarks]'
    assert_select 'dt.link a[href="https://example.com/4"]', text: 'Torque spec charts'
    assert_select 'dd', text: /#reference/
  end

  test 'people without the permission get no Bookmarks type' do
    RedmineLinkding::Client.any_instance.expects(:bookmarks).never
    log_user('rhill', 'foo')
    get '/search', params: { q: 'torque' }
    assert_response :success
    assert_select '#search-types input[name=linkding_bookmarks]', 0
  end

  test 'the top menu links the Bookmarks page, on project pages too' do
    log_user('dlopper', 'foo')
    get '/projects'
    assert_select '#top-menu a.linkding-bookmarks', text: 'Bookmarks'
    assert_select '#main-menu a.linkding-bookmarks', 0
    get '/projects/ecookbook'
    assert_select '#top-menu a.linkding-bookmarks', text: 'Bookmarks'
  end

  test 'no Bookmarks menu item without the permission' do
    log_user('rhill', 'foo')
    get '/projects'
    assert_select '#top-menu a.linkding-bookmarks', 0
  end
end
