# frozen_string_literal: true

module Glossarist
  module Units
    # A unit prefix — a multiplier prepended to a unit to form multiples
    # and submultiples (SI Brochure chapter 3; binary prefixes per
    # IEC 80000-13).
    #
    # Aligned with concept-model models/units/UnitPrefix.lutaml
    # (concept-model#104): +base+ (10 decimal, 2 binary) and +power+ give
    # the multiplier base**power, which is derived, never stored. The
    # class is named UnitPrefix (not Prefix) after the concept-model
    # rename — gloss:Prefix is the designation-type class.
    # +short+ and +alt_names+ are glossarist-side additions: the dataset
    # concept identifier convention and the remaining names per language.
    # Localized names use the glossarist LocalizedString hash convention
    # ({ "eng" => "kilo" }).
    class UnitPrefix < Lutaml::Model::Serializable
      attribute :id, :string
      attribute :short, :string
      attribute :name, :hash
      attribute :alt_names, :hash
      attribute :symbol, :string
      attribute :notations, :string, collection: true
      attribute :base, :integer
      attribute :power, :integer
      attribute :references, Glossarist::ConceptSource, collection: true

      key_value do
        map :id, to: :id
        map :short, to: :short
        map :name, to: :name
        map %i[alt_names altNames], to: :alt_names
        map :symbol, to: :symbol
        map :notations, to: :notations
        map :base, to: :base
        map :power, to: :power
        map :references, to: :references
      end
    end
  end
end
