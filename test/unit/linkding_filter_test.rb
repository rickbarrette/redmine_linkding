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

class LinkdingFilterTest < ActiveSupport::TestCase
  def filter(params = {}) = RedmineLinkding::Filter.new(params)

  test 'defaults' do
    f = filter
    assert_equal 'active', f.view
    assert_equal '', f.search
    assert_equal({}, f.api_options)
    assert_not f.narrowed?
    assert_not f.options_changed?
    assert_equal({}, f.to_params)
  end

  test 'reads the page parameters and ignores unknown values' do
    f = filter(q: ' paint ', tags: 'a #b', tag: 'c', sort: 'title_asc', unread: 'yes', shared: 'bogus', bundle: '3', view: 'nope')
    assert_equal '#a #b #c paint', f.search
    assert_equal({ sort: 'title_asc', unread: 'yes', bundle: 3 }, f.api_options)
    assert f.narrowed?
    assert f.options_changed?
    assert_equal({ q: 'paint', tags: 'a b c', bundle: 3, sort: 'title_asc', unread: 'yes' }, f.to_params)
  end

  test 'views as in linkding' do
    assert_equal({ archived: true }, filter(view: 'archived').api_options)
    assert_equal({ unread: 'yes' }, filter(view: 'unread').api_options)
    assert_equal '!untagged', filter(view: 'untagged').search
    assert filter(view: 'archived').narrowed?
  end

  test 'changed parameters for links' do
    f = filter(q: 'x', tags: 'a', view: 'archived')
    assert_equal({ q: 'x', tags: 'a b' }, f.to_params(tags: %w[a b], view: 'active'))
    assert_equal({ view: 'archived', q: 'x' }, f.to_params(tags: []))
  end
end
