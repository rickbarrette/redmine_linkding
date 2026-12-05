#The MIT License (MIT)
#
#Copyright (c) 2026 rick barrette
#
#Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
#
#The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
#
#THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

require 'net/http'
require 'json'

module RedmineLinkding
  # The parts of linkding's REST API the plugin uses (https://linkding.link/api/)
  class Client
    class Error < StandardError; end
    class NotFound < Error; end

    # linkding answers at most this many bookmarks per request
    MAX_LIMIT = 100
    TIMEOUT = 5
    # Downloads (page snapshots) can take longer
    DOWNLOAD_TIMEOUT = 30

    def initialize(url:, token:)
      @url = url.to_s.chomp('/')
      @token = token.to_s
    end

    # Filters linkding's bookmark lists take besides the search: sort order, unread and shared (yes/no), and bundle id
    FILTERS = %i[sort unread shared bundle].freeze

    # {"count" => 12, "results" => [bookmark, ...]}. The query uses linkding's search: words, and #tags.
    # archived: true lists the archived bookmarks instead.
    def bookmarks(q: nil, limit: MAX_LIMIT, offset: 0, archived: false, **filters)
      params = { q: q.presence, limit: limit.to_i.clamp(1, MAX_LIMIT), offset: offset.to_i }
      params.merge!(filters.slice(*FILTERS).compact_blank)
      get(archived ? '/api/bookmarks/archived/' : '/api/bookmarks/', params.compact)
    end

    def bookmark(id)
      get("/api/bookmarks/#{Integer(id)}/")
    end

    # {"bookmark" => existing bookmark or nil, "metadata" => {"title" => ..., "description" => ...}}
    def check(url)
      get('/api/bookmarks/check/', url: url)
    end

    # Blank title and description are filled in by linkding from the web page
    def create(attributes)
      request(Net::HTTP::Post, '/api/bookmarks/', body: attributes)
    end

    # Changes only the attributes given
    def update(id, attributes)
      request(Net::HTTP::Patch, "/api/bookmarks/#{Integer(id)}/", body: attributes)
    end

    def archive(id)
      request(Net::HTTP::Post, "/api/bookmarks/#{Integer(id)}/archive/")
    end

    def unarchive(id)
      request(Net::HTTP::Post, "/api/bookmarks/#{Integer(id)}/unarchive/")
    end

    def delete(id)
      request(Net::HTTP::Delete, "/api/bookmarks/#{Integer(id)}/")
    end

    def tags
      Array(get('/api/tags/', limit: 1000)['results'])
    end

    # Saved searches, in linkding's order
    def bundles
      Array(get('/api/bundles/', limit: 1000)['results'])
    end

    # The token's user's display choices: date style, link target, favicons, sharing, notes...
    def profile
      get('/api/user/profile/')
    end

    # Files linkding keeps for a bookmark: page snapshots and uploads
    def assets(id)
      Array(get("/api/bookmarks/#{Integer(id)}/assets/")['results'])
    end

    # [body, content type, file name]
    def download_asset(id, asset_id)
      response = request(Net::HTTP::Get, "/api/bookmarks/#{Integer(id)}/assets/#{Integer(asset_id)}/download/",
                         raw: true)
      name = response['Content-Disposition'].to_s[/filename="?([^";]+)"?/, 1]
      [response.body.to_s, response['Content-Type'].presence || 'application/octet-stream', name.presence || 'download']
    end

    private

    def get(path, params = {})
      request(Net::HTTP::Get, path, params: params)
    end

    def request(klass, path, params: {}, body: nil, raw: false)
      raise Error, I18n.t(:error_linkding_not_configured) if @url.blank? || @token.blank?

      uri = URI.parse("#{@url}#{path}")
      uri.query = URI.encode_www_form(params) if params.present?
      raise Error, I18n.t(:error_linkding_bad_url) unless uri.is_a?(URI::HTTP) && uri.host.present?

      req = klass.new(uri)
      req['Authorization'] = "Token #{@token}"
      req['Accept'] = 'application/json'
      if body
        req['Content-Type'] = 'application/json'
        req.body = body.to_json
      end
      response = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == 'https',
                                                     open_timeout: TIMEOUT,
                                                     read_timeout: raw ? DOWNLOAD_TIMEOUT : TIMEOUT) do |http|
        http.request(req)
      end
      raw ? check_raw(response) : parse(response)
    rescue Error
      raise
    rescue StandardError => e
      Rails.logger.warn "[redmine_linkding] #{klass.name.demodulize.upcase} #{path}: #{e.class}: #{e.message}"
      raise Error, I18n.t(:error_linkding_unreachable)
    end

    def check_raw(response)
      return response if response.code.to_i.between?(200, 299)

      parse(response)
      raise Error, I18n.t(:error_linkding_unreachable)
    end

    def parse(response)
      case response.code.to_i
      when 200..299
        response.body.present? ? JSON.parse(response.body) : {}
      when 404
        raise NotFound, I18n.t(:error_linkding_not_found)
      when 401, 403
        raise Error, I18n.t(:error_linkding_unauthorized)
      when 400
        raise Error, I18n.t(:error_linkding_rejected, details: field_errors(response.body))
      else
        Rails.logger.warn "[redmine_linkding] linkding answered #{response.code}: #{response.body.to_s.truncate(300)}"
        raise Error, I18n.t(:error_linkding_unreachable)
      end
    end

    # linkding's validation errors, {"url" => ["Enter a valid URL."]}, as one line
    def field_errors(body)
      errors = JSON.parse(body.to_s)
      return body.to_s.truncate(200) unless errors.is_a?(Hash)

      errors.map { |field, messages| "#{field}: #{Array(messages).join(' ')}" }.join('; ')
    rescue JSON::ParserError
      body.to_s.truncate(200)
    end
  end
end
