# frozen_string_literal: true

require "spec_helper"
require "glossarist/alignment"

RSpec.describe Glossarist::Alignment::LabelNormalizer do
  describe ".normalize" do
    it "folds case, punctuation and whitespace" do
      expect(described_class.normalize("  Safety  (of a Device). ")).to eq("safety of a device")
    end

    it "folds hyphens and slashes into single spaces" do
      expect(described_class.normalize("e-ILV / terminology")).to eq("e ilv terminology")
    end

    it "applies Unicode NFKC before folding" do
      expect(described_class.normalize("ﬁbre")).to eq("fibre")
    end

    it "returns an empty string for nil or punctuation-only input" do
      expect(described_class.normalize(nil)).to eq("")
      expect(described_class.normalize("—")).to eq("")
    end
  end

  describe ".fold" do
    it "drops parenthetical qualifiers" do
      expect(described_class.fold("safety (of a device)")).to eq("safety")
    end

    it "equals normalize when there is no qualifier" do
      expect(described_class.fold("Application Schema")).to eq("application schema")
    end

    it "drops nested parentheticals and everything after an unmatched opener" do
      expect(described_class.fold("sensor (measurement (primary)) unit")).to eq("sensor unit")
      expect(described_class.fold("((((((")).to eq("")
    end
  end

  describe ".variants" do
    it "returns the full key first, then the folded key" do
      expect(described_class.variants("safety (of a device)"))
        .to eq(["safety of a device", "safety"])
    end

    it "returns one key when the fold adds nothing" do
      expect(described_class.variants("safety")).to eq(["safety"])
    end

    it "drops empty keys" do
      expect(described_class.variants("()")).to eq([])
    end
  end
end
