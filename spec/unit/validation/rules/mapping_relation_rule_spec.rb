# frozen_string_literal: true

require "spec_helper"
require "tmpdir"

RSpec.describe Glossarist::Validation::Rules::MappingRelationRule do
  subject(:rule) { described_class.new }

  let(:tmpdir) { Dir.mktmpdir }
  after { FileUtils.rm_rf(tmpdir) }

  def make_context(concept)
    ds = make_dataset_context(tmpdir)
    make_concept_context(concept, collection_context: ds)
  end

  def make_concept_with_related(type:, ref:)
    mc = make_managed_concept(id: "703",
                              langs: { eng: { designation: "coordinate" } })
    mc.related = [Glossarist::RelatedConcept.new(content: { "eng" => "x" },
                                                 type: type, ref: ref)]
    mc
  end

  describe "#code" do
    it { expect(rule.code).to eq("GLS-114") }
  end

  it "passes for an external mapping ref (source + id)" do
    concept = make_concept_with_related(
      type: "exact_match",
      ref: Glossarist::ConceptRef.new(source: "urn:iso:std:iso", id: "iso-19136-1"),
    )

    expect(rule.check(make_context(concept))).to be_empty
  end

  it "passes for a urn: id without a source" do
    concept = make_concept_with_related(
      type: "close_match",
      ref: Glossarist::ConceptRef.new(id: "urn:iec:std:iec:60050:103:01"),
    )

    expect(rule.check(make_context(concept))).to be_empty
  end

  it "warns when a mapping relation has no external target" do
    concept = make_concept_with_related(
      type: "exact_match",
      ref: Glossarist::ConceptRef.new(id: "other-local-id"),
    )

    issues = rule.check(make_context(concept))

    expect(issues.length).to eq(1)
    expect(issues.first.severity).to eq("warning")
    expect(issues.first.message).to include("has no external target")
  end

  it "warns when the ref is missing entirely" do
    concept = make_concept_with_related(type: "broad_match", ref: nil)

    issues = rule.check(make_context(concept))

    expect(issues.length).to eq(1)
    expect(issues.first.message).to include("has no external target")
  end

  it "errors when a local mapping ref points back at the concept itself" do
    concept = make_concept_with_related(
      type: "exact_match",
      ref: Glossarist::ConceptRef.new(id: "703"),
    )

    issues = rule.check(make_context(concept))

    expect(issues.length).to eq(1)
    expect(issues.first.severity).to eq("error")
    expect(issues.first.message).to include("points back at the concept itself")
  end

  it "errors when a local mapping ref equals the concept's own uuid" do
    concept = make_concept_with_related(
      type: "close_match",
      ref: Glossarist::ConceptRef.new(id: nil),
    )
    concept.related.first.ref = Glossarist::ConceptRef.new(id: concept.id)

    issues = rule.check(make_context(concept))

    expect(issues.length).to eq(1)
    expect(issues.first.severity).to eq("error")
  end

  it "is not applicable to non-mapping relations" do
    concept = make_concept_with_related(
      type: "broader",
      ref: Glossarist::ConceptRef.new(id: "699"),
    )

    expect(rule.applicable?(make_context(concept))).to be(false)
    expect(rule.check(make_context(concept))).to be_empty
  end
end
