# frozen_string_literal: true

require "spec_helper"

RSpec.describe Glossarist::Units::UnitPrefix do
  subject(:prefix) do
    described_class.new(
      id: "p:kilo",
      short: "kilo",
      name: { "eng" => "kilo" },
      symbol: "k",
      notations: ["NISTp10_3", "p:kilo"],
      base: 10,
      power: 3,
      references: [],
    )
  end

  it "serializes to the canonical YAML shape" do
    expect(prefix.to_yaml).to eq(<<~YAML)
      ---
      id: p:kilo
      short: kilo
      name:
        eng: kilo
      symbol: k
      notations:
      - NISTp10_3
      - p:kilo
      base: 10
      power: 3
    YAML
  end

  describe "YAML round-trip" do
    it "restores every field from serialized YAML" do
      restored = described_class.from_yaml(prefix.to_yaml)

      expect(restored.id).to eq("p:kilo")
      expect(restored.short).to eq("kilo")
      expect(restored.name).to eq("eng" => "kilo")
      expect(restored.symbol).to eq("k")
      expect(restored.base).to eq(10)
      expect(restored.power).to eq(3)
    end

    it "round-trips a binary prefix" do
      kibi = described_class.new(base: 2, power: 10, symbol: "Ki")
      restored = described_class.from_yaml(kibi.to_yaml)

      expect(restored.base).to eq(2)
      expect(restored.power).to eq(10)
      expect(restored.symbol).to eq("Ki")
    end
  end
end
