# frozen_string_literal: true

require "json"
require "net/http"

module Glossarist
  class CLI
    # `glossarist proposal ACTION` — editorial proposal bridge
    # (glossarist-ruby#285, pairs with glossarist-server#45).
    #
    # Actions:
    #   open PAYLOAD    apply a proposal payload to a dataset repository
    #                   as a proposal branch; --push / --pr hand it to GitHub
    #   status [ID]     list (or detail) proposals from a Glossarist server
    class ProposalCommand
      def initialize(action, args, options)
        @action = action
        @args = args
        @options = options
      end

      def run
        case @action
        when "open" then open
        when "status" then status
        else
          raise Errors::CliError,
                "unknown proposal action #{@action.inspect} (expected: open, status)"
        end
      end

      # -- open ----------------------------------------------------------------

      def open
        payload = read_payload
        repo = require_option(:repo, "--repo PATH to the dataset repository")
        branch = @options[:branch] || "proposal/#{payload.id}"

        bridge = Proposals::GitBridge.new(repo)
        result = bridge.open(payload, branch: branch)
        puts "opened #{result[:branch]} on #{result[:base]} (#{result[:commit][0, 10]})"

        if @options[:push]
          bridge.push(result[:branch])
          puts "pushed #{result[:branch]} to origin"
        end

        open_pull_request(payload, bridge, result) if @options[:pr]
      end

      def open_pull_request(payload, bridge, result)
        title = "proposal #{payload.id}: #{payload.title}"
        body = Proposals::PrDescription.render(payload)
        remote_url = bridge.remote_url
        repo_full = @options[:github] || Proposals::GithubBridge.repo_from_remote(remote_url)

        pr = Proposals::GithubBridge.new(repo_full).open_pr(
          branch: result[:branch], base: result[:base], title: title, body: body,
        )
        puts "pull request ##{pr[:number]}: #{pr[:url]}"
      end

      # -- status --------------------------------------------------------------

      def status
        server = @options[:server] || ENV.fetch("GLOSSARIST_SERVER_URL", nil)
        unless server
          raise Errors::CliError,
                "no server given; pass --server URL or set $GLOSSARIST_SERVER_URL"
        end

        text = fetch_status(server)
        if @args[0]
          puts self.class.render_detail(text)
        else
          puts self.class.render_list(text, register: @options[:register])
        end
      end

      # Pure renderers (tested without network).

      def self.render_list(text, register: nil)
        rows = JSON.parse(text)
        rows = rows.select { |p| p["register"] == register } if register
        return "no proposals" if rows.empty?

        rows.map do |p|
          format("%<id>-38s %<register>-16s %<state>-14s %<title>s",
                 id: p["id"], register: p["register"], state: p["state"], title: p["title"])
        end.join("\n")
      end

      def self.render_detail(text)
        p = JSON.parse(text)
        lines = [format("%<id>s  [%<state>s]  %<title>s", id: p["id"], state: p["state"], title: p["title"])]
        (p["events"] || []).each do |e|
          lines << format("  %<at>s  %<state>s  %<note>s",
                          at: e["at"], state: e["state"], note: e["note"])
        end
        lines.join("\n")
      end

      private

      def read_payload
        path = @args[0] || raise(Errors::CliError, "usage: glossarist proposal open PAYLOAD --repo PATH")
        payload = Proposals::Payload.from_yaml(File.read(path))
        payload.validate!
        payload
      end

      def require_option(key, hint)
        @options[key] || raise(Errors::CliError, "missing option #{hint}")
      end

      def fetch_status(server)
        id = @args[0]
        path = id ? "/v1/proposals/#{id}" : "/v1/proposals"
        uri = URI.join(server, path)
        uri.query = URI.encode_www_form("register" => @options[:register]) if !id && @options[:register]

        response = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https") do |http|
          http.get(uri, "Accept" => "application/json")
        end
        raise Errors::CliError, "server returned #{response.code} for #{path}" unless response.is_a?(Net::HTTPSuccess)

        response.body
      end
    end
  end
end
