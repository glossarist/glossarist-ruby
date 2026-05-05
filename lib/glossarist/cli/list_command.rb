# frozen_string_literal: true

require "zip"

module Glossarist
  class Cli
    class ListCommand
      def initialize(path, options)
        @path = path
        @options = options
      end

      def run
        Zip::File.open(@path) do |zf|
          entries = zf.entries
                      .select { |e| e.name.start_with?("concepts/") && e.name.end_with?(".yaml") }
                      .map { |e| e.name.delete_prefix("concepts/").delete_suffix(".yaml") }
                      .sort_by { |id| id.scan(/\d+|\D+/).map { |s| s =~ /\A\d+\z/ ? s.to_i : s } }

          if @options[:prefix]
            entries = entries.select { |id| id.start_with?(@options[:prefix]) }
          end

          if entries.empty?
            warn "No concepts found#{' matching prefix ' + @options[:prefix] if @options[:prefix]}"
            exit 1
          end

          puts "#{entries.length} concepts in #{@path}:"
          entries.each { |id| puts "  #{id}" }
        end
      rescue StandardError => e
        warn "Error: #{e.message}"
        exit 1
      end
    end
  end
end
