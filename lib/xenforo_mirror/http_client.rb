# frozen_string_literal: true

module ::XenforoMirror
  # Thin, SSRF-safe HTTP GET wrapper for scraping the source forum. Adds an
  # identifying User-Agent, a configurable politeness delay between requests,
  # one retry on 5xx, and manual redirect following (XenForo canonicalises a
  # lot of URLs with 301s).
  class HttpClient
    USER_AGENT = "Discourse xenforo-mirror/0.1 (+https://www.discourse.org)"
    OPEN_TIMEOUT = 10
    READ_TIMEOUT = 30
    MAX_REDIRECTS = 5

    # Returns the response body as a String, or nil on any failure.
    def get(url)
      delay_ms = SiteSetting.xenforo_mirror_request_delay_ms
      sleep(delay_ms / 1000.0) if delay_ms > 0
      fetch(url)
    end

    private

    def fetch(url, retries_left: 1, redirects_left: MAX_REDIRECTS)
      uri = URI.parse(url)
      return nil if %w[http https].exclude?(uri.scheme)

      request = FinalDestination::HTTP::Get.new(uri)
      request["User-Agent"] = USER_AGENT
      request["Accept"] = "text/html,application/xhtml+xml,application/xml,*/*"

      response =
        FinalDestination::HTTP.start(
          uri.hostname,
          uri.port,
          use_ssl: uri.scheme == "https",
          open_timeout: OPEN_TIMEOUT,
          read_timeout: READ_TIMEOUT,
        ) { |http| http.request(request) }

      case response
      when Net::HTTPSuccess
        response.body
      when Net::HTTPRedirection
        location = response["location"]
        if location.present? && redirects_left > 0
          fetch(URI.join(url, location).to_s, retries_left:, redirects_left: redirects_left - 1)
        else
          Rails.logger.warn("XenforoMirror: too many redirects for #{url}")
          nil
        end
      when Net::HTTPNotFound
        nil
      when Net::HTTPServerError
        if retries_left > 0
          sleep 1
          fetch(url, retries_left: retries_left - 1, redirects_left:)
        else
          Rails.logger.warn("XenforoMirror: #{response.code} from #{url}")
          nil
        end
      else
        Rails.logger.warn("XenforoMirror: #{response.code} from #{url}")
        nil
      end
    rescue StandardError => e
      Rails.logger.warn("XenforoMirror: error fetching #{url}: #{e.message}")
      nil
    end
  end
end
