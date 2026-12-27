# frozen_string_literal: true

module Glossarist
  module Alignment
    # Proposes cross-register mapping candidates: two concepts from different
    # datasets whose designations in the same language normalize to the same
    # label. Pure and deterministic — no writes, no IO.
    #
    # The suggested mapping type follows the definitions: when the
    # normalized definitions overlap enough the candidate is an
    # `exact_match`, otherwise a `close_match`. A candidate is `ambiguous`
    # when the shared label maps to more than one concept on either side
    # (homonyms), so a reviewer knows to look at the definition first.
    class CandidateFinder
      EXACT_MATCH_THRESHOLD = 0.6
      FULL_MATCH_SCORE = 1.0
      FOLDED_MATCH_SCORE = 0.9

      Entry = Struct.new(:uuid, :identifier, :term, :level, :tokens,
                         keyword_init: true)

      # @param concepts_a [Array<Glossarist::ManagedConcept>]
      # @param concepts_b [Array<Glossarist::ManagedConcept>]
      # @param languages [Array<String>, nil] restrict to these language codes
      def initialize(concepts_a:, concepts_b:, languages: nil)
        @concepts_a = concepts_a
        @concepts_b = concepts_b
        @languages = languages&.map(&:to_s)
      end

      # @return [Array<Candidate>] sorted by language, term, then concept ids
      def find
        report(dataset_a: nil, dataset_b: nil).candidates
      end

      # @return [Report]
      def report(dataset_a:, dataset_b:)
        index_a = index(@concepts_a)
        index_b = index(@concepts_b)

        shared = index_a.keys & index_b.keys
        shared &= @languages if @languages
        shared = shared.sort

        candidates = shared.flat_map do |lang|
          candidates_in(lang, index_a[lang], index_b[lang])
        end

        Report.new(
          dataset_a: dataset_a,
          dataset_b: dataset_b,
          concept_count_a: @concepts_a.length,
          concept_count_b: @concepts_b.length,
          languages: shared,
          candidates: sort(candidates),
        )
      end

      private

      # { language => { normalized label => [Entry, ...] } }
      def index(concepts)
        concepts.each_with_object({}) do |concept, index|
          concept.localizations.each_key do |lang|
            next if @languages && !@languages.include?(lang)

            localized = concept.localization(lang)
            next unless localized

            labels = (index[lang] ||= {})
            tokens = definition_tokens(localized)
            designations_of(localized).each do |designation|
              LabelNormalizer.variants(designation).each_with_index do |key, level|
                entries = (labels[key] ||= [])
                next if entries.any? { |entry| entry.uuid == concept.id }

                entries << Entry.new(
                  uuid: concept.id,
                  identifier: concept.data&.id,
                  term: designation,
                  level: level,
                  tokens: tokens,
                )
              end
            end
          end
        end
      end

      def designations_of(localized)
        localized.designations.filter_map do |designation|
          text = designation.designation
          next if text.nil? || text.strip.empty?

          text
        end
      end

      def definition_tokens(localized)
        texts = localized.definition.filter_map(&:content)
        return [] if texts.empty?

        LabelNormalizer.normalize(texts.join(" ")).split.uniq
      end

      def candidates_in(lang, labels_a, labels_b)
        (labels_a.keys & labels_b.keys).flat_map do |key|
          entries_a = labels_a[key]
          entries_b = labels_b[key]

          entries_a.product(entries_b).filter_map do |entry_a, entry_b|
            next if entry_a.uuid == entry_b.uuid

            build_candidate(entry_a, entry_b, key, lang, entries_a.length, entries_b.length)
          end
        end
      end

      def build_candidate(entry_a, entry_b, key, lang, count_a, count_b)
        similarity = jaccard(entry_a.tokens, entry_b.tokens)

        Candidate.new(
          concept_a_uuid: entry_a.uuid,
          concept_a_id: entry_a.identifier,
          concept_b_uuid: entry_b.uuid,
          concept_b_id: entry_b.identifier,
          language: lang,
          term: key,
          term_a: entry_a.term,
          term_b: entry_b.term,
          score: score_for(entry_a.level, entry_b.level),
          definition_similarity: similarity.round(4),
          suggested_type: similarity >= EXACT_MATCH_THRESHOLD ? "exact_match" : "close_match",
          ambiguous: count_a > 1 || count_b > 1,
        )
      end

      def score_for(level_a, level_b)
        [level_a, level_b].max.zero? ? FULL_MATCH_SCORE : FOLDED_MATCH_SCORE
      end

      def jaccard(tokens_a, tokens_b)
        return 0.0 if tokens_a.empty? || tokens_b.empty?

        union = (tokens_a | tokens_b).length
        return 0.0 if union.zero?

        (tokens_a & tokens_b).length.fdiv(union)
      end

      def sort(candidates)
        candidates.sort_by do |candidate|
          [candidate.language, candidate.term,
           candidate.concept_a_uuid.to_s, candidate.concept_b_uuid.to_s]
        end
      end
    end
  end
end
