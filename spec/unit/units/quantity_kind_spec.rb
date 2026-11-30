# frozen_string_literal: true

require "spec_helper"

RSpec.describe Glossarist::Units::QuantityKind do
  subject(:quantity_kind) do
    described_class.new(
      id: "q:electric_current",
      short: "electric_current",
      name: { "eng" => "electric current", "fra" => "courant électrique" },
      symbol: "I",
      notations: ["NISTq4", "q:electric_current"],
      exact_matches: ["http://qudt.org/vocab/quantitykind/ElectricCurrent"],
      quantity_type: "base",
      dimension: "d:electric_current",
      units: [Glossarist::ConceptRef.new(id: "ampere")],
      broader: [Glossarist::ConceptRef.new(id: "physical_constant")],
      references: [],
    )
  end

  describe "YAML round-trip" do
    it "restores every field from serialized YAML" do
      restored = described_class.from_yaml(quantity_kind.to_yaml)

      expect(restored.id).to eq("q:electric_current")
      expect(restored.short).to eq("electric_current")
      expect(restored.name)
        .to eq("eng" => "electric current", "fra" => "courant électrique")
      expect(restored.symbol).to eq("I")
      expect(restored.quantity_type).to eq("base")
      expect(restored.dimension).to eq("d:electric_current")
      expect(restored.units.map(&:qualified_id)).to eq(["ampere"])
      expect(restored.broader.map(&:qualified_id))
        .to eq(["physical_constant"])
      expect(restored.exact_matches)
        .to eq(["http://qudt.org/vocab/quantitykind/ElectricCurrent"])
    end

    it "round-trips a quantity without hierarchy" do
      plain = described_class.new(
        id: "q:length",
        short: "length",
        name: { "eng" => "length" },
        quantity_type: "base",
        dimension: "d:length",
      )
      restored = described_class.from_yaml(plain.to_yaml)

      expect(restored.broader).to be_nil
      expect(restored.units).to be_nil
      expect(restored.dimension).to eq("d:length")
    end
  end
end
