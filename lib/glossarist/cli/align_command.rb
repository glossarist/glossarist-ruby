# frozen_string_literal: true

require "paint"

module Glossarist
  class CLI
    # `glossarist align-candidates DATASET_A DATASET_B` — prints the
    # cross-register mapping candidates proposed by
    # Alignment::CandidateFinder for two datasets.
    class AlignCommand
      def initialize(dataset_a, dataset_b, options)
        @path_a = dataset_a
        @path_b = dataset_b
        @options = options
      end

      def run
        report = build_report

        case @options[:format]
        when "json"
          output report.to_json
        when "yaml"
          output report.to_yaml
        else
          output text_report(report)
        end
      end

      private

      def build_report
        finder = Alignment::CandidateFinder.new(
          concepts_a: load_concepts(@path_a),
          concepts_b: load_concepts(@path_b),
          languages: @options[:lang],
        )
        report = finder.report(dataset_a: @path_a, dataset_b: @path_b)

        Alignment::Report.new(
          dataset_a: report.dataset_a,
          dataset_b: report.dataset_b,
          concept_count_a: report.concept_count_a,
          concept_count_b: report.concept_count_b,
          languages: report.languages,
          candidates: select_candidates(report.candidates),
        )
      end

      def load_concepts(path)
        GlossaryStore.new.tap { |store| store.load(path) }.concepts
      end

      def select_candidates(candidates)
        min_score = @options[:min_score].to_f
        selected = candidates.select { |candidate| candidate.score >= min_score }
        selected = selected.reject(&:ambiguous) if @options[:exclude_ambiguous]
        selected
      end

      def text_report(report)
        lines = []
        lines << ""
        lines << Paint["Alignment candidates", :bold]
        lines << ""
        lines << "  #{Paint['A:', :bold]} #{report.dataset_a} " \
                 "(#{report.concept_count_a} concepts)"
        lines << "  #{Paint['B:', :bold]} #{report.dataset_b} " \
                 "(#{report.concept_count_b} concepts)"
        lines << "  #{Paint['Shared languages:', :bold]} " \
                 "#{report.languages.join(', ')}"
        lines << "  #{Paint['Candidates:', :bold]} " \
                 "#{report.candidates.length} " \
                 "(#{report.ambiguous_count} ambiguous)"

        report.candidates.group_by(&:language).each do |lang, candidates|
          lines << ""
          lines << "  #{Paint[lang, :bold]}"
          candidates.each { |candidate| lines << candidate_line(candidate) }
        end

        lines << ""
        lines.join("\n")
      end

      def candidate_line(candidate)
        flag = candidate.ambiguous ? Paint["  (ambiguous)", :yellow] : ""
        "    #{candidate.term}  " \
          "#{concept_label('A', candidate.concept_a_id, candidate.concept_a_uuid)} " \
          "<=> " \
          "#{concept_label('B', candidate.concept_b_id, candidate.concept_b_uuid)}  " \
          "#{Paint[candidate.suggested_type, :cyan]}  " \
          "defs=#{candidate.definition_similarity}#{flag}"
      end

      def concept_label(side, identifier, uuid)
        identifier ? "#{side}##{identifier} (#{uuid})" : "#{side}##{uuid}"
      end

      def output(content)
        if @options[:report]
          File.write(@options[:report], content)
        else
          puts content
        end
      end
    end
  end
end
