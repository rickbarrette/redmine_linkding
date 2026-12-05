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

class LinkdingClientTest < ActiveSupport::TestCase
  def client = RedmineLinkding::Client.new(url: 'https://links.example.test/', token: 'secret')

  def response(code, body)
    klass = Net::HTTPResponse::CODE_TO_OBJ[code.to_s] || Net::HTTPResponse
    res = klass.new('1.1', code.to_s, '')
    res.stubs(:body).returns(body)
    res
  end

  test 'sends the token and the search, and reads the answer' do
    Net::HTTP.expects(:start).with('links.example.test', 443, has_entries(use_ssl: true)).returns(response(200, '{"count":3,"results":[]}'))
    assert_equal 3, client.bookmarks(q: '#paint', limit: 500)['count']
  end

  test 'builds the request with the token, query and JSON body' do
    http = mock
    http.expects(:request).with do |req|
      req['Authorization'] == 'Token secret' && req.path == '/api/bookmarks/' &&
        JSON.parse(req.body) == { 'url' => 'https://a.example', 'tag_names' => ['x'] }
    end.returns(response(201, '{"id":5}'))
    Net::HTTP.stubs(:start).yields(http).returns(response(201, '{"id":5}'))
    assert_equal 5, client.create(url: 'https://a.example', tag_names: ['x'])['id']

    http.expects(:request).with { |req| req.path == '/api/bookmarks/?q=%23paint&limit=100&offset=0' }
        .returns(response(200, '{}'))
    client.bookmarks(q: '#paint', limit: 500)
  end

  test 'turns failures into errors staff can read' do
    Net::HTTP.stubs(:start).returns(response(401, '{"detail":"Invalid token."}'))
    assert_raises_message(RedmineLinkding::Client::Error, 'refused') { client.tags }

    Net::HTTP.stubs(:start).returns(response(400, '{"url":["Enter a valid URL."]}'))
    assert_raises_message(RedmineLinkding::Client::Error, 'url: Enter a valid URL.') { client.create(url: 'x') }

    Net::HTTP.stubs(:start).returns(response(502, 'Bad gateway'))
    assert_raises_message(RedmineLinkding::Client::Error, "didn't answer") { client.tags }

    Net::HTTP.stubs(:start).raises(Net::OpenTimeout)
    assert_raises_message(RedmineLinkding::Client::Error, "didn't answer") { client.tags }
  end

  test 'archived lists, filters, edits and the rest go to the right places' do
    http = mock
    Net::HTTP.stubs(:start).yields(http).returns(response(200, '{}'))
    seen = []
    http.stubs(:request).with { |req| seen << "#{req.method} #{req.path} #{req.body}".strip }.returns(response(200, '{"results":[]}'))
    c = client
    c.bookmarks(q: 'x', limit: 10, archived: true, sort: 'title_asc', unread: 'yes', shared: nil, bundle: 2)
    c.update(5, unread: false)
    c.archive(5)
    c.unarchive(5)
    c.delete(5)
    c.bundles
    c.profile
    c.assets(5)
    assert_equal ['GET /api/bookmarks/archived/?q=x&limit=10&offset=0&sort=title_asc&unread=yes&bundle=2',
                  'PATCH /api/bookmarks/5/ {"unread":false}', 'POST /api/bookmarks/5/archive/',
                  'POST /api/bookmarks/5/unarchive/', 'DELETE /api/bookmarks/5/', 'GET /api/bundles/?limit=1000',
                  'GET /api/user/profile/', 'GET /api/bookmarks/5/assets/'], seen
  end

  test 'downloads a file with its name' do
    res = response(200, 'zipped')
    res['Content-Type'] = 'application/gzip'
    res['Content-Disposition'] = 'attachment; filename="page.html.gz"'
    Net::HTTP.stubs(:start).returns(res)
    assert_equal ['zipped', 'application/gzip', 'page.html.gz'], client.download_asset(5, 3)
  end

  test 'a bookmark linkding no longer has' do
    Net::HTTP.stubs(:start).returns(response(404, '{"detail":"Not found."}'))
    assert_raises(RedmineLinkding::Client::NotFound) { client.bookmark(9) }
  end

  test 'needs an address and a token' do
    error = assert_raises(RedmineLinkding::Client::Error) { RedmineLinkding::Client.new(url: '', token: 'x').tags }
    assert_match "isn't set up", error.message
    error = assert_raises(RedmineLinkding::Client::Error) { RedmineLinkding::Client.new(url: 'ftp://x', token: 'x').tags }
    assert_match "isn't a web address", error.message
  end

  private

  def assert_raises_message(klass, text, &)
    error = assert_raises(klass, &)
    assert_includes error.message, text
  end
end
