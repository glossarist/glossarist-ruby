# frozen_string_literal: true

module Glossarist
  module Units
    # A kind of physical quantity (ISQ, ISO 80000) as dataset content.
    #
    # Aligned with concept-model models/units/QuantityKind.lutaml
    # (concept-model#104): +dimension+ carries the ISQ dimension reference
    # (as a unitsdb dimension reference id), +quantity_type+ is
    # "base"/"derived", +broader+ references superordinate quantity kinds
    # (skos:broader semantics; unitsdb states no quantity hierarchy, so
    # unitsdb ingest leaves it empty), +units+ references the units that
    # measure this quantity (the inverse of Unit#quantity_kinds).
    # +short+ and +alt_names+ are glossarist-side additions: the dataset
    # concept identifier convention and the remaining names per language
    # (tenant prefLabel/altLabel split; +name+ holds the first unitsdb
    # name per language). Localized names use the glossarist
    # LocalizedString hash convention ({ "eng" => "length" }).
    class QuantityKind < Lutaml::Model::Serializable
      include UnitsmlExpression

      attribute :id, :string
      attribute :short, :string
      attribute :name, :hash
      attribute :alt_names, :hash
      attribute :symbol, :string
      attribute :notations, :string, collection: true
      attribute :unitsml_expression, :string
      attribute :exact_matches, :string, collection: true
      attribute :quantity_type, :string
      attribute :dimension, :string
      attribute :units, Glossarist::ConceptRef, collection: true
      attribute :broader, Glossarist::ConceptRef, collection: true
      attribute :references, Glossarist::ConceptSource, collection: true

      key_value do
        map :id, to: :id
        map :short, to: :short
        map :name, to: :name
        map %i[alt_names altNames], to: :alt_names
        map :symbol, to: :symbol
        map :notations, to: :notations
        map %i[unitsml_expression unitsmlExpression], to: :unitsml_expression
        map %i[exact_matches exactMatches], to: :exact_matches
        map %i[quantity_type quantityType], to: :quantity_type
        map :dimension, to: :dimension
        map :units, to: :units
        map :broader, to: :broader
        map :references, to: :references
      end
    end
  end
end
