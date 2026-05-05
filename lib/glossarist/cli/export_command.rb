# frozen_string_literal: true

require "fileutils"
require_relative "../transforms/concept_to_tbx_transform"

module Glossarist
  class Cli
    class ExportCommand
      SUPPORTED_FORMATS = %w[json tbx jsonld turtle].freeze

      def initialize(path, options)
        @path = path
        @format = options[:format]
        @output_dir = options[:output]
        @site_url = options[:site_url]
        @shortname = options[:shortname]
        @uri_prefix = options[:uri_prefix]
      end

      def run
        validate!
        FileUtils.mkdir_p(@output_dir)

        concepts = load_concepts

        case @format
        when "tbx"
          write_tbx_document(concepts)
        else
          write_per_concept(concepts)
        end

        puts "Exported #{concepts.length} concepts in #{@format} format to #{@output_dir}"
      end

      private

      def validate!
        raise "Output directory is required" unless @output_dir
        raise "Format is required" unless @format
        raise "Unsupported format: #{@format}" unless SUPPORTED_FORMATS.include?(@format)
        raise "Path must be a .gcr file or a concept directory" unless valid_path?

        validate_format_adapter
      end

      def validate_format_adapter
        return unless %w[jsonld turtle].include?(@format)
        return if format_adapter_available?

        raise "Format #{@format} requires lutaml-model-next with format adapter support"
      end

      def valid_path?
        File.extname(@path) == ".gcr" || File.directory?(@path)
      end

      def format_adapter_available?
        Lutaml::Model::FormatRegistry.registered?(@format.to_sym)
      end

      def load_concepts
        if File.extname(@path) == ".gcr"
          pkg = GcrPackage.load(@path)
          resolve_metadata_from_package(pkg)
          return pkg.concepts
        end

        collection = ManagedConceptCollection.new
        collection.load_from_files(@path)
        collection.to_a
      end

      def resolve_metadata_from_package(pkg)
        meta = pkg.metadata
        return unless meta

        @shortname = meta.shortname if @shortname.nil? && meta.shortname
        @uri_prefix = meta.uri_prefix if @uri_prefix.nil? && meta.uri_prefix
        @site_url = meta.homepage if @site_url.nil? && meta.homepage
      end

      # TBX: single document with all concepts
      def write_tbx_document(concepts)
        doc = Transforms::ConceptToTbxTransform.transform_document(concepts, tbx_options)
        filename = "#{@shortname || 'glossary'}.tbx.xml"
        File.write(File.join(@output_dir, filename), doc.to_xml)
      end

      # JSON/JSON-LD/Turtle: per-concept files
      def write_per_concept(concepts)
        concepts.each do |concept|
          id = concept.data&.id
          next unless id

          write_concept(concept, id)
        end
      end

      def write_concept(concept, id)
        case @format
        when "json"
          File.write(File.join(@output_dir, "#{id}.json"), concept.to_json)
        when "jsonld"
          File.write(File.join(@output_dir, "#{id}.jsonld"), concept.to_jsonld)
        when "turtle"
          File.write(File.join(@output_dir, "#{id}.ttl"), concept.to_turtle)
        end
      end

      def tbx_options
        opts = {}
        opts[:shortname] = @shortname if @shortname
        opts[:site_url] = @site_url if @site_url
        opts[:uri_prefix] = @uri_prefix if @uri_prefix
        opts[:title] = @title if @title
        opts
      end
    end
  end
end
