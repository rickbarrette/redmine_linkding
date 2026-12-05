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

# The staff guide in doc/, for redmine_qbo's {{qbo_doc_index}} (through the :qbo_docs hook)
class LinkdingDocsTest < ActiveSupport::TestCase
  def listener
    RedmineLinkding::DocsHookListener.instance
  end

  def test_the_guide_has_pages_with_titles
    pages = Dir[File.expand_path('../../doc/*.md', __dir__)]
    assert pages.any?
    pages.each { |page| assert_match(/\A# \S/, File.read(page), "#{File.basename(page)} starts with its title") }
  end

  def test_the_guide_shows_the_linkding_settings
    with_settings plugin_redmine_linkding: { 'cache_minutes' => '10', 'macro_limit' => '25' } do
      assert_equal({ 'linkding.freshness' => 'within 10 minutes', 'linkding.macro_limit' => '25' }, listener.qbo_doc_values)
    end
    with_settings plugin_redmine_linkding: { 'cache_minutes' => '0' } do
      assert_equal 'right away', listener.qbo_doc_values['linkding.freshness']
    end
  end

  def test_redmine_qbo_lists_the_guide
    skip 'redmine_qbo is not installed' unless defined?(RedmineQbo::Docs)

    source = RedmineQbo::Docs.source('linkding')
    assert source
    assert_equal File.expand_path('../../doc', __dir__), File.expand_path(source.path)
  end
end
