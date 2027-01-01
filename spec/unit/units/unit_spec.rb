# frozen_string_literal: true

require "spec_helper"

RSpec.describe Glossarist::Units::Unit do
  subject(:unit) do
    described_class.new(
      id: "u:ampere",
      short: "ampere",
      name: { "eng" => "ampere", "fra" => "ampère" },
      alt_names: { "eng" => ["A"] },
      symbol: "A",
      notations: ["NISTu4", "u:ampere", "ucum:unit:si:code:A"],
      unitsml_expression: "unitsml(ampere)",
      exact_matches: [
        "http://si-digital-framework.org/SI/units/ampere",
        "http://qudt.org/vocab/unit/A",
      ],
      systems: ["si-base"],
      quantity_kinds: [Glossarist::ConceptRef.new(id: "electric_current")],
      prefixes: [],
      dimension: "d:electric_current",
      root: true,
      references: [
        Glossarist::ConceptSource.new(
          type: "authoritative",
          origin: Glossarist::Citation.new(
            ref: Glossarist::Citation::Ref.new(
              source: "si-digital-framework",
              id: "http://si-digital-framework.org/SI/units/ampere",
            ),
          ),
        ),
      ],
    )
  end

  describe "YAML round-trip" do
    it "restores every field from serialized YAML" do
      restored = described_class.from_yaml(unit.to_yaml)

      expect(restored.id).to eq("u:ampere")
      expect(restored.short).to eq("ampere")
      expect(restored.name).to eq("eng" => "ampere", "fra" => "ampère")
      expect(restored.alt_names).to eq("eng" => ["A"])
      expect(restored.symbol).to eq("A")
      expect(restored.notations)
        .to eq(["NISTu4", "u:ampere", "ucum:unit:si:code:A"])
      expect(restored.unitsml_expression).to eq("unitsml(ampere)")
      expect(restored.exact_matches).to contain_exactly(
        "http://si-digital-framework.org/SI/units/ampere",
        "http://qudt.org/vocab/unit/A",
      )
      expect(restored.systems).to eq(["si-base"])
      expect(restored.quantity_kinds.map(&:qualified_id))
        .to eq(["electric_current"])
      expect(restored.dimension).to eq("d:electric_current")
      expect(restored.root).to be(true)
      expect(restored.references.map { |s| s.origin.ref.source })
        .to eq(["si-digital-framework"])
    end

    it "round-trips a sparse instance" do
      sparse = described_class.new(short: "ampere", name: { "eng" => "ampere" })
      restored = described_class.from_yaml(sparse.to_yaml)

      expect(restored.short).to eq("ampere")
      expect(restored.name).to eq("eng" => "ampere")
      expect(restored.symbol).to be_nil
      expect(restored.quantity_kinds).to be_nil
    end
  end

  describe "UnitsML rendering" do
    it "renders the unitsml_expression to UnitsML XML, MathML and LaTeX" do
      expect(unit.to_unitsml).to include("<Unit")
      expect(unit.to_mathml).to include("<math")
      expect(unit.to_latex).to include("mathrm")
    end

    it "returns nil renderings when no unitsml_expression is set" do
      bare = described_class.new(short: "ampere")
      expect(bare.unitsml_formula).to be_nil
      expect(bare.to_unitsml).to be_nil
    end
  end
end
