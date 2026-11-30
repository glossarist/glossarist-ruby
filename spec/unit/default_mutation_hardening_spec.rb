# frozen_string_literal: true

# (c) Copyright 2021 Ribose Inc.
#

# Regression hardening for the silent-serialization-loss trap documented in
# lutaml/lutaml-model#1272 (found during the glossarist/glossarist-ruby#287
# audit): lutaml-model's render policy skips attributes that are still
# flagged as using their default value, and only a setter call clears that
# flag. A model built via bare `.new` therefore keeps its default `data`
# object flagged forever — in-place mutation of the materialized default
# (`data.definition << ...`, `data.domains = ...`) never clears the flag,
# and serialization silently drops the whole `data` key.
#
# Every mutation spec below builds a model with bare `.new` (never the load
# path), mutates it in place through the delegating accessors, and requires
# the mutated content to survive serialization. The round-trip specs at the
# bottom pin the load path: parsed concepts must keep serializing exactly as
# before (lutaml-model#1272 verified the load path was already safe).

RSpec.describe "default-object mutation hardening" do
  def yaml_of(model)
    YAML.unsafe_load(model.to_yaml)
  end

  describe Glossarist::Concept do
    it "serializes content mutated through the default data object" do
      concept = described_class.new
      concept.data.definition <<
        Glossarist::DetailedDefinition.new(content: "mutated definition")

      expect(yaml_of(concept).dig("data", "definition").first)
        .to include("content" => "mutated definition")
    end

    it "serializes content mutated through the delegating #definition reader" do
      concept = described_class.new
      concept.definition <<
        Glossarist::DetailedDefinition.new(content: "reader-mutated definition")

      expect(yaml_of(concept).dig("data", "definition").first)
        .to include("content" => "reader-mutated definition")
    end

    it "serializes content assigned through the delegating #definition= writer" do
      concept = described_class.new
      concept.definition =
        [Glossarist::DetailedDefinition.new(content: "writer-set definition")]

      expect(yaml_of(concept).dig("data", "definition").first)
        .to include("content" => "writer-set definition")
    end

    it "serializes content mutated through the delegating #sources reader" do
      concept = described_class.new
      concept.sources << Glossarist::ConceptSource.new(
        type: "authoritative",
        source: Glossarist::Citation.new(id: "ISO:10241"),
      )

      expect(yaml_of(concept).dig("data", "sources").first)
        .to include("type" => "authoritative")
    end

    it "serializes content assigned through the delegating #sources= writer" do
      concept = described_class.new
      concept.sources = [
        Glossarist::ConceptSource.new(type: "authoritative"),
      ]

      expect(yaml_of(concept).dig("data", "sources").first)
        .to include("type" => "authoritative")
    end

    it "serializes content mutated through the delegating #examples reader" do
      concept = described_class.new
      concept.examples <<
        Glossarist::DetailedDefinition.new(content: "mutated example")

      expect(yaml_of(concept).dig("data", "examples").first)
        .to include("content" => "mutated example")
    end

    it "serializes content mutated through the delegating #notes reader" do
      concept = described_class.new
      concept.notes <<
        Glossarist::DetailedDefinition.new(content: "mutated note")

      expect(yaml_of(concept).dig("data", "notes").first)
        .to include("content" => "mutated note")
    end

    it "serializes dates set through the default data object" do
      concept = described_class.new
      concept.data.dates = [
        Glossarist::ConceptDate.of_yaml(
          { "date" => "2013-01-01", "type" => "accepted" },
        ),
      ]

      expect(concept.date_accepted).not_to be_nil
      expect(yaml_of(concept).dig("data", "dates").first)
        .to include("type" => "accepted")
    end
  end

  describe Glossarist::LocalizedConcept do
    it "serializes the language_code assigned through delegation" do
      l10n = described_class.new
      l10n.language_code = "eng"

      expect(yaml_of(l10n).dig("data", "language_code")).to eq("eng")
    end

    it "serializes the entry_status assigned through delegation" do
      l10n = described_class.new
      l10n.entry_status = "valid"

      expect(yaml_of(l10n).dig("data", "entry_status")).to eq("valid")
    end

    it "serializes the status assigned through the legacy alias" do
      l10n = described_class.new
      l10n.status = "valid"

      expect(yaml_of(l10n).dig("data", "entry_status")).to eq("valid")
    end

    it "serializes content mutated through the default data object" do
      l10n = described_class.new
      l10n.data.definition <<
        Glossarist::DetailedDefinition.new(content: "localized definition")

      expect(yaml_of(l10n).dig("data", "definition").first)
        .to include("content" => "localized definition")
    end
  end

  describe Glossarist::ManagedConcept do
    it "serializes domains assigned through the default data object" do
      mc = described_class.new
      mc.data.domains = [
        Glossarist::ConceptReference.new(concept_id: "103-01", ref_type: "domain"),
      ]

      expect(yaml_of(mc).dig("data", "domains").first)
        .to include("concept_id" => "103-01")
    end

    it "serializes the localization index built by #add_localization" do
      mc = described_class.new
      l10n = Glossarist::LocalizedConcept.new
      l10n.language_code = "eng"
      l10n.data.definition <<
        Glossarist::DetailedDefinition.new(content: "localized definition")
      mc.add_localization(l10n)

      expect(yaml_of(mc).dig("data", "localized_concepts"))
        .to include("eng" => anything)
    end

    it "serializes content mutated through the #l10n localization reader" do
      mc = described_class.new
      l10n = Glossarist::LocalizedConcept.new
      l10n.language_code = "eng"
      mc.add_localization(l10n)
      mc.l10n("eng").definition <<
        Glossarist::DetailedDefinition.new(content: "late-mutated definition")

      # Localization content serializes on the localized concept itself;
      # ManagedConcept carries the localization index (uuid map) only.
      expect(yaml_of(mc.l10n("eng")).dig("data", "definition").first)
        .to include("content" => "late-mutated definition")
      expect(yaml_of(mc).dig("data", "localized_concepts"))
        .to include("eng" => anything)
    end

    it "serializes the localization index mutated in place" do
      mc = described_class.new
      mc.localized_concepts = { "eng" => "11223344-5566-7788-9900-aabbccddeeff" }
      mc.localized_concepts["fra"] = "0f0e0d0c-0b0a-0908-0700-665544332211"

      expect(yaml_of(mc).dig("data", "localized_concepts"))
        .to include("fra" => "0f0e0d0c-0b0a-0908-0700-665544332211")
    end
  end

  describe "V2/V3 schema variants" do
    # The variants re-declare `attribute :data` (lutaml-model regenerates the
    # accessors on the declaring class), so the hardening must hold there too.

    it "hardens Glossarist::V2::ManagedConcept" do
      mc = Glossarist::V2::ManagedConcept.new
      mc.data.domains = [
        Glossarist::ConceptReference.new(concept_id: "103-01", ref_type: "domain"),
      ]

      expect(yaml_of(mc).dig("data", "domains").first)
        .to include("concept_id" => "103-01")
    end

    it "hardens Glossarist::V3::ManagedConcept" do
      mc = Glossarist::V3::ManagedConcept.new
      mc.data.domains = [
        Glossarist::ConceptReference.new(concept_id: "103-01", ref_type: "domain"),
      ]

      expect(yaml_of(mc).dig("data", "domains").first)
        .to include("concept_id" => "103-01")
    end

    it "hardens Glossarist::V2::LocalizedConcept" do
      l10n = Glossarist::V2::LocalizedConcept.new
      l10n.language_code = "eng"

      expect(yaml_of(l10n).dig("data", "language_code")).to eq("eng")
    end

    it "hardens Glossarist::V3::LocalizedConcept" do
      l10n = Glossarist::V3::LocalizedConcept.new
      l10n.language_code = "eng"

      expect(yaml_of(l10n).dig("data", "language_code")).to eq("eng")
    end
  end

  describe "parsed concepts round-trip losslessly (no behavior change)" do
    # Goldens captured on the pre-hardening code: the load path clears the
    # default flags via setter calls, so parsed concepts serialize byte-for-
    # byte the same before and after the fix (lutaml/lutaml-model#1272
    # verified the load path was already safe — keep it that way).

    def parse_multi_doc(stream)
      stream.split(/^---\s*$/).map(&:strip).reject(&:empty?)
    end

    it "round-trips a multi-doc stream with and without a data key" do
      stream = <<~YAML
        ---
        data:
          language_code: eng
          definition:
            - content: first parsed definition
          terms:
            - designation: parsed term
              normative_status: preferred
              type: expression
        id: 11223344-5566-7788-9900-aabbccddeeff
        ---
        id: 99998888-7777-6666-5555-444433332211
        date_accepted: 2013-01-01
      YAML

      concept_with_data = Glossarist::Concept.from_yaml(parse_multi_doc(stream).first)
      concept_without_data = Glossarist::Concept.from_yaml(parse_multi_doc(stream).last)

      expect(concept_with_data.to_yaml).to eq(<<~YAML)
        ---
        data:
          definition:
          - content: first parsed definition
          examples: []
          notes: []
          sources: []
          terms:
          - type: expression
            normative_status: preferred
            designation: parsed term
          language_code: eng
        id: 11223344-5566-7788-9900-aabbccddeeff
      YAML

      expect(concept_without_data.to_yaml).to eq(<<~YAML)
        ---
        data:
          dates:
          - date: '2013-01-01T00:00:00+00:00'
            type: accepted
          definition: []
          examples: []
          notes: []
          sources: []
          terms:
        date_accepted: '2013-01-01T00:00:00+00:00'
        id: 99998888-7777-6666-5555-444433332211
      YAML

      # Re-parsing the output must be a fixed point.
      expect(
        Glossarist::Concept.from_yaml(concept_with_data.to_yaml).to_yaml,
      ).to eq(concept_with_data.to_yaml)
      expect(
        Glossarist::Concept.from_yaml(concept_without_data.to_yaml).to_yaml,
      ).to eq(concept_without_data.to_yaml)
    end

    it "round-trips a parsed LocalizedConcept byte-for-byte" do
      doc = <<~YAML
        ---
        data:
          language_code: fra
          definition:
            - content: définition française
        status: valid
      YAML
      l10n = Glossarist::LocalizedConcept.from_yaml(doc)

      expected = <<~YAML
        ---
        data:
          definition:
          - content: définition française
          examples: []
          notes: []
          sources: []
          terms:
          language_code: fra
          entry_status: valid
        id: 12dcc048-f7fe-5651-9d4e-dbfc8bc4d083
      YAML

      expect(l10n.to_yaml).to eq(expected)
      expect(Glossarist::LocalizedConcept.from_yaml(l10n.to_yaml).to_yaml)
        .to eq(expected)
    end

    it "round-trips a parsed ManagedConcept byte-for-byte" do
      doc = <<~YAML
        ---
        data:
          id: mc-1
          domains:
            - concept_id: 103-01
              ref_type: domain
        related:
          - type: broader
            content:
              eng: parent concept
      YAML
      mc = Glossarist::ManagedConcept.from_yaml(doc)

      expected = <<~YAML
        ---
        data:
          identifier: mc-1
          domains:
          - concept_id: 103-01
            ref_type: domain
        related:
        - content:
            eng: parent concept
          type: broader
        id: d47dcf51-bdb1-5e19-9c35-7afdaf304afc
      YAML

      expect(mc.to_yaml).to eq(expected)
      expect(Glossarist::ManagedConcept.from_yaml(mc.to_yaml).to_yaml)
        .to eq(expected)
    end
  end
end
