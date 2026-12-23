module Glossarist
  class ConceptData < Lutaml::Model::Serializable
    include Glossarist::Utilities::CommonFunctions

    attribute :dates, ConceptDate, collection: true
    attribute :definition, DetailedDefinition,
              collection: Collections::DetailedDefinitionCollection,
              initialize_empty: true
    attribute :examples, DetailedDefinition,
              collection: Collections::DetailedDefinitionCollection,
              initialize_empty: true
    attribute :id, :string
    attribute :lineage_source_similarity, :integer
    attribute :notes, DetailedDefinition,
              collection: Collections::DetailedDefinitionCollection,
              initialize_empty: true
    attribute :release, :string
    attribute :sources, ConceptSource,
              collection: Collections::ConceptSourceCollection,
              initialize_empty: true
    attribute :terms, Designation::Base, collection: true
    attribute :related, RelatedConcept, collection: true
    attribute :references, ConceptReference, collection: true
    attribute :domain, :string
    attribute :review_date, :date_time
    attribute :review_decision_date, :date_time
    attribute :review_decision_event, :string

    # Concept Methods
    # Language code should be exactly 3 char long.
    # TODO: use min_length, max_length once added in lutaml-model
    attribute :language_code, :string, pattern: /^.{3}$/
    attribute :script, :string
    attribute :system, :string
    attribute :entry_status, :string

    key_value do
      map :dates, to: :dates
      map :definition, to: :definition, value_map: { to: { empty: :empty } }
      map :examples, to: :examples, value_map: { to: { empty: :empty } }
      map :id, to: :id
      map %i[lineage_source_similarity lineageSourceSimilarity],
          to: :lineage_source_similarity
      map :notes, to: :notes, value_map: { to: { empty: :empty } }
      map :release, to: :release
      map :sources, to: :sources
      map :terms, to: :terms,
                  with: { from: :terms_from_yaml, to: :terms_to_yaml }
      map :related, to: :related
      map :references, to: :references
      map :domain, to: :domain
      map %i[language_code languageCode], to: :language_code
      map :script, to: :script
      map :system, to: :system
      map %i[entry_status entryStatus], to: :entry_status
      map %i[review_date reviewDate], to: :review_date
      map %i[review_decision_date reviewDecisionDate], to: :review_decision_date
      map %i[review_decision_event reviewDecisionEvent],
          to: :review_decision_event
    end

    def terms_from_yaml(model, value)
      model.terms = value.map { |v| Designation::Base.of_yaml(v) }
    end

    def terms_to_yaml(model, doc)
      doc["terms"] = model.terms&.map(&:to_yaml_hash)
    end

    def self.detailed_definition_fields
      %i[definition notes examples]
    end

    def date_accepted
      return nil unless dates

      dates.find(&:accepted?)
    end

    def authoritative_source
      return [] unless sources

      sources.select(&:authoritative?)
    end

    def all_sources
      list = sources.to_a
      self.class.detailed_definition_fields.each do |field|
        public_send(field).each { |d| list.concat(d.all_sources) }
      end
      Array(terms).each { |t| list.concat(Array(t.sources)) }
      list
    end

    def text_content
      texts = []
      self.class.detailed_definition_fields.each do |field|
        public_send(field).each { |d| texts.concat(d.text_content) }
      end
      texts
    end

    # V2 concept data carries no annotations (the V3 subclass declares the
    # attribute); the empty collection is built per call instead of being
    # memoized, so a shareable (frozen) instance stays readable from a
    # non-main Ractor.
    def annotations
      Collections::DetailedDefinitionCollection.new
    end
  end
end
