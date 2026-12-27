# frozen_string_literal: true

require "spec_helper"
require "glossarist/alignment"

RSpec.describe Glossarist::Alignment::CandidateFinder do
  def build_concept(uuid:, id:, terms:, definition: nil, lang: "eng")
    mc = Glossarist::ManagedConcept.new(data: { id: id })
    mc.uuid = uuid
    data = {
      "language_code" => lang,
      "terms" => Array(terms).map do |term|
        { "type" => "expression", "designation" => term }
      end,
    }
    data["definition"] = [{ "content" => definition }] if definition
    l10n = Glossarist::LocalizedConcept.of_yaml({ "data" => data })
    mc.add_localization(l10n)
    mc
  end

  def find(concepts_a, concepts_b, **opts)
    described_class.new(concepts_a: concepts_a, concepts_b: concepts_b, **opts)
      .find
  end

  it "matches designations across case, punctuation and whitespace" do
    a = [build_concept(uuid: "a1", id: "1", terms: "safety (of a device)",
                       definition: "state of being free from harm")]
    b = [build_concept(uuid: "b1", id: "10", terms: "Safety of a Device.",
                       definition: "state of being free from harm")]

    candidates = find(a, b)

    expect(candidates.length).to eq(1)
    candidate = candidates.first
    expect(candidate.term).to eq("safety of a device")
    expect(candidate.term_a).to eq("safety (of a device)")
    expect(candidate.term_b).to eq("Safety of a Device.")
    expect(candidate.concept_a_uuid).to eq("a1")
    expect(candidate.concept_a_id).to eq("1")
    expect(candidate.concept_b_uuid).to eq("b1")
    expect(candidate.concept_b_id).to eq("10")
    expect(candidate.language).to eq("eng")
    expect(candidate.score).to eq(1.0)
    expect(candidate.definition_similarity).to eq(1.0)
    expect(candidate.suggested_type).to eq("exact_match")
    expect(candidate.ambiguous).to be(false)
  end

  it "suggests close_match when the shared label has no definition overlap" do
    a = [build_concept(uuid: "a1", id: "1", terms: "calibration",
                       definition: "set of operations that establish a relation")]
    b = [build_concept(uuid: "b1", id: "2", terms: "calibration",
                       definition: "act of adjusting a measuring instrument")]

    candidate = find(a, b).first

    expect(candidate.suggested_type).to eq("close_match")
    expect(candidate.definition_similarity)
      .to be < described_class::EXACT_MATCH_THRESHOLD
  end

  it "matches through parenthetical qualifier folding at score 0.9" do
    a = [build_concept(uuid: "a1", id: "1", terms: "sensor (measurement)",
                       definition: "device that responds to a stimulus")]
    b = [build_concept(uuid: "b1", id: "2", terms: "sensor",
                       definition: "device that responds to a stimulus")]

    candidate = find(a, b).first

    expect(candidate.term).to eq("sensor")
    expect(candidate.term_a).to eq("sensor (measurement)")
    expect(candidate.score).to eq(0.9)
    expect(candidate.suggested_type).to eq("exact_match")
  end

  it "flags homonym matches as ambiguous on either side" do
    a = [build_concept(uuid: "a1", id: "1", terms: "datum",
                       definition: "reference surface"),
         build_concept(uuid: "a2", id: "2", terms: "datum",
                       definition: "piece of information")]
    b = [build_concept(uuid: "b1", id: "3", terms: "Datum",
                       definition: "reference surface")]

    candidates = find(a, b)

    expect(candidates.length).to eq(2)
    expect(candidates.map(&:ambiguous)).to all(be(true))
    expect(candidates.map(&:suggested_type)).to eq(%w[exact_match close_match])
  end

  it "returns no candidates when the datasets share no language" do
    a = [build_concept(uuid: "a1", id: "1", terms: "safety", lang: "eng")]
    b = [build_concept(uuid: "b1", id: "2", terms: "safety", lang: "fra")]

    expect(find(a, b)).to be_empty
  end

  it "restricts matching to the requested languages" do
    a = [build_concept(uuid: "a1", id: "1", terms: "safety", lang: "eng")]
    a.first.add_localization(
      Glossarist::LocalizedConcept.of_yaml({
                                             "data" => {
                                               "language_code" => "fra",
                                               "terms" => [
                                                 { "type" => "expression",
                                                   "designation" => "securite" },
                                               ],
                                             },
                                           }),
    )
    b = [build_concept(uuid: "b1", id: "2", terms: "safety", lang: "eng")]
    b.first.add_localization(
      Glossarist::LocalizedConcept.of_yaml({
                                             "data" => {
                                               "language_code" => "fra",
                                               "terms" => [
                                                 { "type" => "expression",
                                                   "designation" => "securite" },
                                               ],
                                             },
                                           }),
    )

    expect(find(a, b).map(&:language)).to eq(%w[eng fra])
    expect(find(a, b, languages: ["fra"]).map(&:language)).to eq(["fra"])
  end

  it "never pairs a concept with itself" do
    a = [build_concept(uuid: "a1", id: "1", terms: "safety")]

    expect(find(a, a)).to be_empty
  end

  it "orders candidates deterministically by language, term and uuids" do
    a = [build_concept(uuid: "a2", id: "2", terms: "zebra"),
         build_concept(uuid: "a1", id: "1", terms: "alpha")]
    b = [build_concept(uuid: "b2", id: "4", terms: "zebra"),
         build_concept(uuid: "b1", id: "3", terms: "alpha")]

    expect(find(a, b).map(&:term)).to eq(%w[alpha zebra])
  end

  it "reports the shared languages and counts" do
    a = [build_concept(uuid: "a1", id: "1", terms: "safety")]
    b = [build_concept(uuid: "b1", id: "2", terms: "safety")]

    report = described_class.new(concepts_a: a, concepts_b: b)
      .report(dataset_a: "A", dataset_b: "B")

    expect(report.dataset_a).to eq("A")
    expect(report.dataset_b).to eq("B")
    expect(report.concept_count_a).to eq(1)
    expect(report.concept_count_b).to eq(1)
    expect(report.languages).to eq(["eng"])
    expect(report.candidates.length).to eq(1)
  end
end
