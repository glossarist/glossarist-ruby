# frozen_string_literal: true

require "yaml"

module Glossarist
  class Cli
    class InspectCommand
      def initialize(path, options)
        @path = path
        @options = options
      end

      def run
        require "zip"

        Zip::File.open(@path) do |zf|
          meta_entry = zf.find_entry("metadata.yaml")
          unless meta_entry
            warn "Error: metadata.yaml not found in #{@path}"
            exit 1
          end

          m = GcrMetadata.from_yaml(meta_entry.get_input_stream.read)

          case @options[:format]
          when "json"
            require "json"
            puts JSON.pretty_generate(build_report(m))
          when "yaml"
            puts YAML.dump(build_report(m))
          else
            report_text(m)
          end
        end
      rescue StandardError => e
        warn "Error: #{e.message}"
        exit 1
      end

      private

      def build_report(m)
        {
          path: File.expand_path(@path),
          shortname: m.shortname,
          version: m.version,
          title: m.title,
          description: m.description,
          owner: m.owner,
          tags: m.tags,
          concept_count: m.concept_count,
          languages: m.languages,
          schema_version: m.schema_version,
          glossarist_version: m.glossarist_version,
          created_at: m.created_at,
          statistics: m.statistics&.to_yaml_hash,
        }.compact
      end

      def report_text(m)
        puts "GCR Package: #{File.basename(@path)}"
        puts "  Shortname:  #{m.shortname}"
        puts "  Version:    #{m.version}"
        puts "  Title:      #{m.title}" if m.title
        puts "  Owner:      #{m.owner}" if m.owner
        puts "  Tags:       #{Array(m.tags).join(', ')}" unless Array(m.tags).empty?
        puts
        puts "  Concepts:   #{m.concept_count}"
        puts "  Languages:  #{Array(m.languages).join(', ')}"
        puts "  Schema:     v#{m.schema_version}"
        puts "  Built with: glossarist #{m.glossarist_version}"
        puts "  Created:    #{m.created_at}"

        if m.statistics
          puts
          puts "  Statistics:"
          puts "    Total concepts:          #{m.statistics.total_concepts}"
          puts "    Concepts with defs:      #{m.statistics.concepts_with_definitions}"
          puts "    Concepts with sources:   #{m.statistics.concepts_with_sources}"
          if m.statistics.concepts_by_status && !m.statistics.concepts_by_status.empty?
            puts "    By status:"
            m.statistics.concepts_by_status.each do |status, count|
              puts "      #{status}: #{count}"
            end
          end
        end
      end
    end
  end
end
