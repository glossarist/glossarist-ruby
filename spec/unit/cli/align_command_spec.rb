# frozen_string_literal: true

require "spec_helper"
require "tmpdir"
require "json"
require "glossarist/cli/align_command"

RSpec.describe Glossarist::CLI::AlignCommand do
  before do
    @dir_a = Dir.mktmpdir
    @dir_b = Dir.mktmpdir
  end

  after do
    FileUtils.rm_rf(@dir_a)
    FileUtils.rm_rf(@dir_b)
  end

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
    mc.add_localization(Glossarist::LocalizedConcept.of_yaml({ "data" => data }))
    mc
  end

  def write_dataset(dir, concepts)
    store = Glossarist::GlossaryStore.new
    concepts.each { |concept| store.add_concept(concept) }
    store.save_directory(dir)
  end

  def options(overrides = {})
    {
      format: "text",
      report: nil,
      lang: nil,
      min_score: 0.0,
      exclude_ambiguous: false,
      source_a: nil,
      source_b: nil,
    }.merge(overrides)
  end

  let(:safety) do
    build_concept(uuid: "a1", id: "1", terms: "safety (of a device)",
                  definition: "state of being free from harm")
  end

  it "prints a text report of the proposed candidates" do
    write_dataset(@dir_a, [safety])
    write_dataset(@dir_b, [build_concept(uuid: "b1", id: "2", terms: "Safety",
                                         definition: "state of being free from harm")])

    expect do
      described_class.new(@dir_a, @dir_b, options).run
    end.to output(/Alignment candidates/).to_stdout
  end

  it "writes a JSON report with the candidates" do
    report_path = File.join(@dir_a, "alignment.json")
    write_dataset(@dir_a, [safety])
    write_dataset(@dir_b, [build_concept(uuid: "b1", id: "2", terms: "Safety",
                                         definition: "state of being free from harm")])

    described_class.new(@dir_a, @dir_b, options(format: "json", report: report_path)).run

    report = JSON.parse(File.read(report_path))
    expect(report["concept_count_a"]).to eq(1)
    expect(report["languages"]).to eq(["eng"])
    expect(report["candidates"].length).to eq(1)
    candidate = report["candidates"].first
    expect(candidate["term"]).to eq("safety")
    expect(candidate["term_a"]).to eq("safety (of a device)")
    expect(candidate["term_b"]).to eq("Safety")
    expect(candidate["concept_b_uuid"]).to eq("b1")
    expect(candidate["suggested_type"]).to eq("exact_match")
    expect(candidate["score"]).to eq(0.9)
  end

  it "drops ambiguous candidates when exclude_ambiguous is set" do
    report_path = File.join(@dir_a, "alignment.json")
    write_dataset(@dir_a, [safety])
    write_dataset(@dir_b, [
                    build_concept(uuid: "b1", id: "2", terms: "safety",
                                  definition: "state of being free from harm"),
                    build_concept(uuid: "b2", id: "3", terms: "Safety",
                                  definition: "freedom from danger"),
                  ])

    described_class.new(@dir_a, @dir_b,
                        options(format: "json", report: report_path)).run
    expect(JSON.parse(File.read(report_path))["candidates"].length).to eq(2)

    described_class.new(@dir_a, @dir_b,
                        options(format: "json", report: report_path,
                                exclude_ambiguous: true)).run
    expect(JSON.parse(File.read(report_path))["candidates"]).to be_empty
  end

  it "drops candidates below min_score" do
    report_path = File.join(@dir_a, "alignment.json")
    write_dataset(@dir_a, [safety])
    write_dataset(@dir_b, [build_concept(uuid: "b1", id: "2", terms: "Safety",
                                         definition: "state of being free from harm")])

    described_class.new(@dir_a, @dir_b,
                        options(format: "json", report: report_path, min_score: 0.95)).run

    expect(JSON.parse(File.read(report_path))["candidates"]).to be_empty
  end

  it "adds paste-ready related entries when the register sources are given" do
    report_path = File.join(@dir_a, "alignment.json")
    write_dataset(@dir_a, [safety])
    write_dataset(@dir_b, [build_concept(uuid: "b1", id: "2", terms: "Safety",
                                         definition: "state of being free from harm")])

    described_class.new(
      @dir_a, @dir_b,
      options(format: "json", report: report_path,
              source_a: "urn:glossarist:alpha", source_b: "urn:glossarist:beta")
    ).run

    candidate = JSON.parse(File.read(report_path))["candidates"].first
    # The entry for concept A points at B (B's source + B's id), and back.
    expect(candidate["related_entry_a"]).to eq(
      "type" => "exact_match",
      "content" => { "eng" => "Safety" },
      "ref" => { "source" => "urn:glossarist:beta", "id" => "2" },
    )
    expect(candidate["related_entry_b"]).to eq(
      "type" => "exact_match",
      "content" => { "eng" => "safety (of a device)" },
      "ref" => { "source" => "urn:glossarist:alpha", "id" => "1" },
    )
  end

  it "leaves the related entries out when no register sources are given" do
    report_path = File.join(@dir_a, "alignment.json")
    write_dataset(@dir_a, [safety])
    write_dataset(@dir_b, [build_concept(uuid: "b1", id: "2", terms: "Safety",
                                         definition: "state of being free from harm")])

    described_class.new(@dir_a, @dir_b,
                        options(format: "json", report: report_path)).run

    candidate = JSON.parse(File.read(report_path))["candidates"].first
    expect(candidate["related_entry_a"]).to be_nil
    expect(candidate["related_entry_b"]).to be_nil
  end
end
