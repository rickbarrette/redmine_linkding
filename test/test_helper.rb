#The MIT License (MIT)
#
#Copyright (c) 2026 rick barrette
#
#Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
#
#The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
#
#THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

# Load the Redmine helper
require File.expand_path('../../../test/test_helper', __dir__)

ALL_LINKDING_PERMISSIONS = %i[view_linkding_bookmarks add_linkding_bookmarks edit_linkding_bookmarks
                              delete_linkding_bookmarks].freeze

# jsmith (Manager in the fixtures) can do everything with bookmarks, dlopper (Developer) can only view them, rhill
# has no role. linkding itself is never called: tests stub RedmineLinkding::Client.
module LinkdingTestHelper
  def setup_linkding
    @previous_settings = Setting.plugin_redmine_linkding
    Setting.plugin_redmine_linkding = { 'url' => 'https://links.example.test', 'token' => 'test-token',
                                        'cache_minutes' => '0', 'macro_limit' => '50' }
    Role.find(1).add_permission!(*ALL_LINKDING_PERMISSIONS)
    Role.find(2).add_permission!(:view_linkding_bookmarks)
    (ALL_LINKDING_PERMISSIONS - [:view_linkding_bookmarks]).each { |permission| Role.find(2).remove_permission!(permission) }
    [Role.non_member, Role.anonymous].each do |role|
      ALL_LINKDING_PERMISSIONS.each { |permission| role.remove_permission!(permission) }
    end
    User.current = nil
  end

  def teardown_linkding
    Setting.plugin_redmine_linkding = @previous_settings
  end

  def jsmith = User.find(2)
  def dlopper = User.find(3)
  def rhill = User.find(4)

  def bookmark_json(id, title, url: "https://example.com/#{id}", tags: [], description: '', added: '2026-12-01T10:00:00Z')
    { 'id' => id, 'url' => url, 'title' => title, 'description' => description, 'notes' => '',
      'favicon_url' => nil, 'tag_names' => tags, 'date_added' => added, 'date_modified' => added,
      'website_title' => nil, 'website_description' => nil }
  end

  def page_json(*bookmarks, count: nil)
    { 'count' => count || bookmarks.size, 'next' => nil, 'previous' => nil, 'results' => bookmarks }
  end
end

LINKDING_FIXTURES = %i[projects users email_addresses user_preferences members member_roles roles enabled_modules
                       trackers projects_trackers issue_statuses issues enumerations wikis wiki_pages wiki_contents].freeze
