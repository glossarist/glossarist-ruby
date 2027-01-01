# frozen_string_literal: true

module Glossarist
  module Units
    # A unit of measurement as dataset content.
    #
    # Aligned with concept-model models/units/Unit.lutaml (concept-model#104):
    # +id+ is the UnitsML code (unitsdb identifiers[type=unitsml], e.g.
    # "u:ampere"), +notations+ carry the remaining external scheme codes
    # (NIST id, UCUM), +exact_matches+ hold the IRI counterparts (QUDT, SI
    # Digital Framework), +quantity_kinds+ reference the quantity kinds this
    # unit measures.
    #
    # Two pragmatic glossarist-side additions beyond the concept-model
    # field set: +short+ (the unitsdb short name — the dataset concept
    # identifier convention), +systems+ (unitsdb unit_system_reference
    # ids, deferred by concept-model as an orthogonal classification
    # dimension but required here because the dataset entry convention
    # maps unit systems to concept domains/groups), and +alt_names+
    # (remaining names per language — the tenant prefLabel/altLabel
    # split; +name+ holds the first unitsdb name per language).
    # Localized names use the glossarist LocalizedString hash convention
    # ({ "eng" => "ampere" }). +prefixes+ carries the
    # UnitsML codes of prefixes applicable to this unit; unitsdb ingest
    # leaves it empty (unitsdb states applicability only implicitly).
    # +unitsml_expression+ is the UnitsML unitsml(...) expression for the
    # unit (unitsdb ingest derives unitsml(<short>) when it parses);
    # #to_unitsml / #to_mathml / #to_latex render it through the unitsml gem.
    class Unit < Lutaml::Model::Serializable
      include UnitsmlExpression

      attribute :id, :string
      attribute :short, :string
      attribute :name, :hash
      attribute :alt_names, :hash
      attribute :symbol, :string
      attribute :notations, :string, collection: true
      attribute :unitsml_expression, :string
      attribute :exact_matches, :string, collection: true
      attribute :systems, :string, collection: true
      attribute :quantity_kinds, Glossarist::ConceptRef, collection: true
      attribute :prefixes, :string, collection: true
      attribute :dimension, :string
      attribute :root, :boolean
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
        map :systems, to: :systems
        map %i[quantity_kinds quantityKinds], to: :quantity_kinds
        map :prefixes, to: :prefixes
        map :dimension, to: :dimension
        map :root, to: :root
        map :references, to: :references
      end
    end
  end
end
