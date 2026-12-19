# frozen_string_literal: true

require "spec_helper"
require "json"

# Cross-repo fixture parity (glossarist-js#170): the same canonical dataset
# concept YAML parsed by glossarist-js and glossarist-ruby must project to the
# same wire snapshot. The fixture + expected.json are mirrored verbatim in
# glossarist-js/test/fixtures/parity/.
RSpec.describe "Cross-repo fixture parity" do
  let(:parity_dir) { fixtures_path("parity") }
  let(:collection) do
    c = Glossarist::ManagedConceptCollection.new
    c.load_from_files(File.join(parity_dir, "concepts"))
    c
  end
  let(:concept) { collection.first }

  def snapshot_source(source)
    origin = source["origin"] || {}
    ref = origin["ref"] || {}
    out = {
      "type" => source["type"],
      "ref" => %w[source id version].each_with_object({}) do |key, picked|
        picked[key] = ref[key] if ref.key?(key)
      end,
    }
    if origin["locality"]
      out["locality"] = %w[type reference_from reference_to].each_with_object({}) do |key, picked|
        picked[key] = origin["locality"][key] if origin["locality"].key?(key)
      end
    end
    out
  end

  def project(managed)
    concept_hash = managed.to_hash
    data = concept_hash["data"] || {}
    localizations = %w[eng fra].each_with_object({}) do |lang, out|
      localization = managed.localization(lang)&.to_hash&.dig("data")
      next out[lang] = nil unless localization

      out[lang] = {
        "entry_status" => localization["entry_status"],
        "terms" => (localization["terms"] || []).map do |term|
          projected = {
            "type" => term["type"],
            "designation" => term["designation"],
            "normative_status" => term["normative_status"],
          }
          if term["related"] && !term["related"].empty?
            projected["related"] = term["related"].map do |rel|
              { "type" => rel["type"], "target" => rel["target"] }
            end
          end
          projected
        end,
        "definition" => (localization["definition"] || []).map { |d| d["content"] },
        "notes" => (localization["notes"] || []).map { |n| n["content"] },
        "dates" => (localization["dates"] || []).map { |d| { "date" => d["date"], "type" => d["type"] } },
      }
    end
    {
      "id" => data["identifier"],
      "status" => concept_hash["status"],
      "schema_version" => concept_hash["schema_version"],
      "localizations" => localizations,
      "related" => (concept_hash["related"] || []).map do |rel|
        { "type" => rel["type"], "ref" => { "source" => rel.dig("ref", "source"), "id" => rel.dig("ref", "id") } }
      end,
      "domains" => (data["domains"] || []).map do |domain|
        { "concept_id" => domain["concept_id"], "source" => domain["source"], "ref_type" => domain["ref_type"] }
      end,
      "sources" => (data["sources"] || []).map { |source| snapshot_source(source) },
    }
  end

  it "projects the canonical dataset concept to the shared expected snapshot" do
    expected = JSON.parse(File.read(File.join(parity_dir, "expected.json")))
    expect(project(concept)).to eq(expected)
  end
end
