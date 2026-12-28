# frozen_string_literal: true

module Glossarist
  module Alignment
    # One proposed cross-register mapping edge: concept_a and concept_b
    # share a normalized designation in one language.
    #
    # `related_entry_a` / `related_entry_b` are the paste-ready `related:`
    # entries for concept A's and concept B's YAML, filled by the CLI only
    # when the reviewer names both registers (`--source-a`, `--source-b`):
    # the ref's `source` is the other register's URN prefix and `id` its
    # concept identifier.
    class Candidate < Lutaml::Model::Serializable
      attribute :concept_a_uuid, :string
      attribute :concept_a_id, :string
      attribute :concept_b_uuid, :string
      attribute :concept_b_id, :string
      attribute :language, :string
      attribute :term, :string
      attribute :term_a, :string
      attribute :term_b, :string
      attribute :score, :float
      attribute :definition_similarity, :float
      attribute :suggested_type, :string
      attribute :ambiguous, :boolean, default: false
      attribute :related_entry_a, :hash
      attribute :related_entry_b, :hash

      key_value do
        map :concept_a_uuid, to: :concept_a_uuid
        map :concept_a_id, to: :concept_a_id
        map :concept_b_uuid, to: :concept_b_uuid
        map :concept_b_id, to: :concept_b_id
        map :language, to: :language
        map :term, to: :term
        map :term_a, to: :term_a
        map :term_b, to: :term_b
        map :score, to: :score
        map :definition_similarity, to: :definition_similarity
        map :suggested_type, to: :suggested_type
        map :ambiguous, to: :ambiguous
        map :related_entry_a, to: :related_entry_a
        map :related_entry_b, to: :related_entry_b
      end
    end
  end
end
