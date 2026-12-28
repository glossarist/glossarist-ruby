# frozen_string_literal: true

module Glossarist
  module Validation
    module Rules
      # SKOS mapping properties (ISO 25964 / SKOS) relate a concept to a
      # concept in ANOTHER vocabulary — the edges the cross-register
      # alignment flow proposes (`glossarist align-candidates`). A mapping
      # edge must name an external target (the other register's URN prefix
      # plus the concept id, or a `urn:` id) and must not point back at the
      # concept itself.
      class MappingRelationRule < Base
        MAPPING_TYPES = %w[
          exact_match
          close_match
          broad_match
          narrow_match
          related_match
        ].freeze

        def code = "GLS-114"
        def category = :references
        def severity = "warning"
        def scope = :concept

        def applicable?(context)
          Array(context.concept.related).any? do |rel|
            MAPPING_TYPES.include?(rel.type.to_s)
          end
        end

        def check(context)
          concept = context.concept
          fname = context.file_name

          Array(concept.related).each_with_index.flat_map do |rel, idx|
            next [] unless MAPPING_TYPES.include?(rel.type.to_s)

            mapping_issues(concept, rel, idx, fname)
          end
        end

        private

        def mapping_issues(concept, rel, idx, fname)
          ref = rel.ref
          id = ref&.id.to_s.strip
          source = ref&.source.to_s.strip

          if source.empty? && own_identifiers(concept).include?(id)
            return [issue(
              "mapping relation #{idx + 1} (#{rel.type}) points back at the concept itself",
              location: fname,
              severity: "error",
              suggestion: "Point the mapping at the equivalent concept in the other register",
            )]
          end

          if id.empty? || (source.empty? && !id.start_with?("urn:"))
            return [issue(
              "mapping relation #{idx + 1} (#{rel.type}) has no external target",
              location: fname,
              suggestion: "Set ref.source to the other register's URN prefix and ref.id to its concept id (or a urn: id)",
            )]
          end

          []
        end

        def own_identifiers(concept)
          [concept.id.to_s, concept.data&.id.to_s].reject(&:empty?)
        end
      end
    end
  end
end
