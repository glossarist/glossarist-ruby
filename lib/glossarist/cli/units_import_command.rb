# frozen_string_literal: true

module Glossarist
  class CLI
    # `glossarist import-unitsdb SOURCE --output DIR` — ingest unitsdb
    # units, quantities and prefixes into a glossarist dataset.
    class UnitsImportCommand
      def initialize(source, options)
        @source = source
        @options = options
      end

      def run
        unless @options[:output]
          raise Errors::CliError, "--output is required"
        end

        ingestor = Units::Ingestor.new(@source).ingest
        ingestor.write_to(
          @options[:output],
          shortname: @options[:shortname],
          version: @options[:version],
        )
        print_summary(ingestor, @options[:output])
      rescue ArgumentError => e
        raise Errors::CliError, e.message
      end

      private

      def print_summary(ingestor, output)
        puts "Imported #{ingestor.concepts.length} concepts " \
             "(#{ingestor.units.length} units, " \
             "#{ingestor.quantity_kinds.length} quantities, " \
             "#{ingestor.unit_prefixes.length} prefixes) " \
             "to #{output}"
      end
    end
  end
end
