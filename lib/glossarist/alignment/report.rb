# frozen_string_literal: true

module Glossarist
  module Alignment
    # The candidate list for one pair of datasets, serializable to JSON and
    # YAML through the model mapping (same shape as ComparisonResult).
    class Report < Lutaml::Model::Serializable
      attribute :dataset_a, :string
      attribute :dataset_b, :string
      attribute :concept_count_a, :integer
      attribute :concept_count_b, :integer
      attribute :languages, :string, collection: true, initialize_empty: true
      attribute :candidates, Candidate, collection: true, initialize_empty: true

      key_value do
        map :dataset_a, to: :dataset_a
        map :dataset_b, to: :dataset_b
        map :concept_count_a, to: :concept_count_a
        map :concept_count_b, to: :concept_count_b
        map :languages, to: :languages
        map :candidates, to: :candidates, render_empty: :as_empty
      end

      def ambiguous_count
        candidates.count(&:ambiguous)
      end

      def summary
        "#{candidates.length} candidates " \
          "(#{ambiguous_count} ambiguous) across " \
          "#{languages.length} shared language(s)"
      end
    end
  end
end
