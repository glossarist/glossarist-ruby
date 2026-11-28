# frozen_string_literal: true

require "json"
require "net/http"

module Glossarist
  module Proposals
    # Opens a proposal branch as a GitHub pull request against the dataset
    # repository (the production deliberation step of the register
    # procedure). Credentials come from the environment only — never code.
    class GithubBridge
      DEFAULT_API = "https://api.github.com"

      attr_reader :repo, :api

      def initialize(repo, token: ENV.fetch("GITHUB_TOKEN", nil), api: DEFAULT_API)
        @repo = repo
        @token = token
        @api = api
      end

      def open_pr(branch:, base:, title:, body:)
        unless @token
          raise Errors::CliError,
                "GITHUB_TOKEN is not set; export it (or use a keychain-fed env) to open pull requests"
        end

        _method, path, payload = self.class.pr_request(
          repo: @repo, branch: branch, base: base, title: title, body: body,
        )
        response = http_request("POST", path, payload)
        { number: response["number"], url: response["html_url"] }
      end

      # Pure request builder (tested without network): the exact call the
      # bridge makes against the GitHub REST API.
      def self.pr_request(repo:, branch:, base:, title:, body:)
        ["POST", "/repos/#{repo}/pulls",
         { "title" => title, "head" => branch, "base" => base, "body" => body }]
      end

      # Derives "owner/name" from a git remote URL (SSH or HTTPS form).
      # Bounded character classes only — the URL is uncontrolled input.
      def self.repo_from_remote(url)
        match = %r{\A(?:git@github\.com:|https://github\.com/)([A-Za-z0-9_.-]+)/([A-Za-z0-9_.-]+?)(?:\.git)?/?\z}.match(url)
        raise Errors::CliError, "cannot derive a GitHub repository from remote: #{url}" unless match

        "#{match[1]}/#{match[2]}"
      end

      private

      def http_request(method, path, payload)
        uri = URI.join(@api, path)
        request = Net::HTTP.const_get(method.capitalize).new(uri)
        request["Authorization"] = "Bearer #{@token}"
        request["Accept"] = "application/vnd.github+json"
        request["Content-Type"] = "application/json"
        request.body = JSON.generate(payload)

        response = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https") do |http|
          http.request(request)
        end
        handle_response(response)
      end

      def handle_response(response)
        body = JSON.parse(response.body)
        return body if response.is_a?(Net::HTTPSuccess)

        message = body["message"] || response.class.name
        raise Errors::CliError, "GitHub API #{response.code}: #{message}"
      end
    end
  end
end
