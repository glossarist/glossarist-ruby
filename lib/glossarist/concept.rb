module Glossarist
  class Concept < Lutaml::Model::Serializable
    attribute :data, ConceptData, default: -> { ConceptData.new }
    attribute :id, :string
    attribute :uuid, :string
    attribute :subject, :string
    attribute :non_verb_rep, NonVerbRep, collection: true
    attribute :lineage_source, :string
    attribute :localizations, :hash
    attribute :extension_attributes, :hash
    attribute :termid, :string

    key_value do
      map :data, to: :data
      map :termid, to: :termid
      map :subject, to: :subject
      map %i[non_verb_rep nonVerbRep], to: :non_verb_rep
      map %i[lineage_source lineageSource], to: :lineage_source
      map :localizations, to: :localizations
      map %i[extension_attributes extensionAttributes],
          to: :extension_attributes

      map %i[date_accepted dateAccepted],
          with: { from: :date_accepted_from_yaml, to: :date_accepted_to_yaml }
      # The concept's UUID serializes to the YAML "id" key (uuid_to_yaml),
      # so reading must map "id" back to #uuid — not just #id — or a
      # round-tripped document lazily derives a different, content-based
      # UUID (#247). ManagedConcept already maps both keys this way.
      map %i[id uuid], to: :uuid, with: { to: :uuid_to_yaml, from: :uuid_from_yaml }
      map :identifier, to: :id, with: { to: :id_to_yaml, from: :id_from_yaml }
    end

    # lutaml-model#1272 hardening — see DefaultMaterialization. Prepended
    # (not included) so it wraps the accessor `attribute :data` generated.
    prepend DefaultMaterialization

    def self.of_yaml(hash, options = {})
      if hash.is_a?(Hash)
        extensions = hash.select do |key, _value|
          Config.extension_attributes.include?(key.to_s)
        end
        unless extensions.empty?
          existing = hash["extension_attributes"] || hash["extensionAttributes"] || {}
          hash = hash.merge("extension_attributes" => existing.merge(extensions))
        end
      end
      super
    end

    def designations
      data.terms
    end
    alias :terms :designations

    def definition
      data.definition
    end

    def definition=(value)
      data.definition = value
    end

    def sources
      data.sources
    end

    def sources=(value)
      data.sources = value
    end

    def examples
      data.examples
    end

    def notes
      data.notes
    end

    def preferred_designations
      data.terms.select(&:preferred?)
    end
    alias :preferred_terms :preferred_designations

    def date_accepted
      data.date_accepted
    end

    def authoritative_source
      data.authoritative_source
    end

    def uuid_to_yaml(model, doc)
      doc["id"] = model.uuid if model.uuid
    end

    def uuid_from_yaml(model, value)
      model.uuid = value
      model.id = value
    end

    def id_to_yaml(model, doc); end

    def id_from_yaml(model, value)
      model.id = value
    end

    def date_accepted_to_yaml(model, doc)
      return unless model.date_accepted

      doc["date_accepted"] = model.date_accepted.to_yaml_date
    end

    def date_accepted_from_yaml(model, value)
      return if model.date_accepted

      model.data.dates ||= []
      model.data.dates << ConceptDate.of_yaml(
        { "date" => value, "type" => "accepted" },
      )
    end

    def uuid
      @uuid ||= Glossarist::Utilities::UUID.uuid_v5(
        Glossarist::Utilities::UUID::OID_NAMESPACE,
        data.to_yaml,
      )
    end
  end
end
