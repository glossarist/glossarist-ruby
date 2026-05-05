# frozen_string_literal: true

require "zip"
require "yaml"

module Glossarist
  class Cli
    class ConceptCommand
      def initialize(path, options)
        @path = path
        @options = options
      end

      def run
        concept_id = @options[:id]
        unless concept_id
          warn "Error: concept ID is required (--id or positional argument)"
          exit 1
        end

        Zip::File.open(@path) do |zf|
          entry = zf.find_entry("concepts/#{concept_id}.yaml")
          unless entry
            warn "Concept '#{concept_id}' not found in #{@path}"
            list_similar(zf, concept_id)
            exit 1
          end

          raw = entry.get_input_stream.read
          case @options[:format]
          when "json"
            require "json"
            docs = YAML.load_stream(raw)
            if docs.length == 1
              puts JSON.pretty_generate(docs.first)
            else
              puts JSON.pretty_generate(docs)
            end
          when "canonical"
            puts to_canonical(raw)
          else
            puts raw
          end
        end
      rescue StandardError => e
        warn "Error: #{e.message}"
        exit 1
      end

      private

      def list_similar(zf, concept_id)
        entries = zf.entries
                    .select { |e| e.name.start_with?("concepts/") && e.name.end_with?(".yaml") }
                    .map { |e| e.name.delete_prefix("concepts/").delete_suffix(".yaml") }
        similar = entries.select { |e| e.start_with?(concept_id) || e.include?(concept_id) }
        if similar.any?
          puts "Similar concept IDs:"
          similar.first(10).each { |id| puts "  #{id}" }
        else
          total = entries.length
          puts "Package contains #{total} concepts."
          puts "Use --list to see all concept IDs, or --list-prefix <prefix> to filter."
        end
      end

      def to_canonical(raw)
        docs = YAML.load_stream(raw)
        return raw if docs.length == 1 && docs.first.key?("termid")

        mc = docs.first
        return raw unless mc&.dig("data", "identifier")

        termid = mc["data"]["identifier"].to_s
        result = { "termid" => termid }

        docs[1..].each do |doc|
          next unless doc&.dig("data", "language_code")
          lang = doc["data"]["language_code"]
          lc = doc["data"].dup
          lc.delete("language_code")
          result[lang] = lc
        end

        YAML.dump(result)
      end
    end
  end
end
