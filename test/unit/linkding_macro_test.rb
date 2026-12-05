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

class LinkdingMacroTest < Redmine::HelperTest
  include LinkdingTestHelper
  include ERB::Util
  fixtures(*LINKDING_FIXTURES)

  setup { setup_linkding }
  teardown { teardown_linkding }

  test 'lists the bookmarks with a tag, with Add bookmark for people who can add' do
    User.current = jsmith
    RedmineLinkding::Client.any_instance.expects(:bookmarks).with(q: '#suppliers', limit: 10, offset: 0)
                           .returns(page_json(bookmark_json(1, 'Paint supplier', tags: ['suppliers']), count: 12))
    html = textilizable('{{linkding(tag=suppliers, limit=10)}}')
    assert_includes html, 'Paint supplier'
    assert_includes html, 'href="https://example.com/1"'
    assert_includes html, 'See all 12'
    assert_match %r{/bookmarks/new\?[^"]*tags=suppliers}, html
  end

  test 'search words, positional queries, and add=no' do
    User.current = jsmith
    RedmineLinkding::Client.any_instance.expects(:bookmarks).with(q: '#a #b wiring #paint', limit: 50, offset: 0)
                           .returns(page_json)
    html = textilizable('{{linkding(#paint, tag=a b, search=wiring, add=no)}}')
    assert_not_includes html, 'Add bookmark'
  end

  test 'people who can only view get no Add bookmark' do
    User.current = dlopper
    RedmineLinkding::Client.any_instance.stubs(:bookmarks).returns(page_json(bookmark_json(1, 'Torque chart')))
    html = textilizable('{{linkding(tag=reference)}}')
    assert_includes html, 'Torque chart'
    assert_not_includes html, 'Add bookmark'
  end

  test 'shows nothing to people without permission' do
    User.current = rhill
    RedmineLinkding::Client.any_instance.expects(:bookmarks).never
    assert_not_includes textilizable('{{linkding(tag=reference)}}'), 'linkding'
  end

  test 'says when linkding is down, without breaking the page' do
    User.current = dlopper
    RedmineLinkding::Client.any_instance.stubs(:bookmarks).raises(RedmineLinkding::Client::Error, 'linkding didn’t answer')
    assert_includes textilizable('{{linkding(tag=reference)}}'), 'linkding-error'
  end

  test 'bookmark text is escaped' do
    User.current = dlopper
    RedmineLinkding::Client.any_instance.stubs(:bookmarks)
                           .returns(page_json(bookmark_json(1, '<script>x</script>', url: 'javascript:alert(1)')))
    html = textilizable('{{linkding}}')
    assert_not_includes html, '<script>x'
    assert_not_includes html, 'javascript:'
  end
end
