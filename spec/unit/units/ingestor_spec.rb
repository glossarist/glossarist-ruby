# frozen_string_literal: true

require "spec_helper"
require "tmpdir"
require "zip"

RSpec.describe Glossarist::Units::Ingestor do
  let(:fixture_dir) do
    File.expand_path("../../fixtures/unitsdb", __dir__)
  end

  subject(:ingestor) { described_class.new(fixture_dir).ingest }

  describe "#ingest" do
    it "loads every unitsdb entity into typed models" do
      expect(ingestor.units.map(&:short)).to eq(["ampere"])
      expect(ingestor.quantity_kinds.map(&:short))
        .to eq(%w[length electric_current])
      expect(ingestor.unit_prefixes.map(&:short)).to eq(["kilo"])
    end

    it "builds unit models with tenant conventions" do
      ampere = ingestor.units.first

      expect(ampere.id).to eq("u:ampere")
      expect(ampere.name).to eq("eng" => "ampere", "fra" => "ampère")
      expect(ampere.alt_names).to be_nil
      expect(ampere.symbol).to eq("A")
      expect(ampere.systems).to eq(["si-base"])
      expect(ampere.root).to be(true)
      expect(ampere.unitsml_expression).to eq("unitsml(ampere)")
    end

    it "resolves external scheme codes into notations and exact matches" do
      ampere = ingestor.units.first

      expect(ampere.notations)
        .to eq(["NISTu4", "u:ampere", "ucum:unit:si:code:A"])
      expect(ampere.exact_matches).to contain_exactly(
        "http://si-digital-framework.org/SI/units/ampere",
        "http://qudt.org/vocab/unit/A",
      )
    end

    it "resolves quantity references to quantity shorts" do
      ampere = ingestor.units.first

      expect(ampere.quantity_kinds.map(&:qualified_id))
        .to eq(["electric_current"])
    end

    it "resolves dimensions to their UnitsML identifiers" do
      expect(ingestor.quantity_kinds.find { |q| q.short == "length" }.dimension)
        .to eq("d:length")
    end

    it "keeps raw dimension reference ids when no dimension entity matches" do
      current = ingestor.quantity_kinds.find { |q| q.short == "electric_current" }

      expect(current.dimension).to eq("NISTd4")
    end

    it "maps normative references to authoritative concept sources" do
      ampere = ingestor.units.first

      expect(ampere.references.length).to eq(1)
      source = ampere.references.first
      expect(source.type).to eq("authoritative")
      expect(source.origin.ref.source).to eq("si-digital-framework")
      expect(source.origin.ref.id)
        .to eq("http://si-digital-framework.org/SI/units/ampere")
    end

    it "links quantities back to the units measuring them" do
      current = ingestor.quantity_kinds.find { |q| q.short == "electric_current" }

      expect(current.units.map(&:qualified_id)).to eq(["ampere"])
    end

    it "builds prefix models with base and power" do
      kilo = ingestor.unit_prefixes.first

      expect(kilo.id).to eq("p:kilo")
      expect(kilo.base).to eq(10)
      expect(kilo.power).to eq(3)
      expect(kilo.symbol).to eq("k")
    end

    it "produces one concept per unitsdb entity" do
      expect(ingestor.concepts.length).to eq(4)
      expect(ingestor.concepts).to all(be_a(Glossarist::ManagedConcept))
    end
  end

  describe "dataset concepts" do
    let(:ampere) do
      ingestor.concepts.find { |concept| concept.data.id == "ampere" }
    end

    it "marks concepts valid" do
      expect(ingestor.concepts.map(&:status)).to all(eq("valid"))
    end

    it "carries unit systems as domains" do
      expect(ampere.data.domains.map(&:concept_id)).to eq(["si-base"])
    end

    it "carries quantity types as domains" do
      length = ingestor.concepts.find { |concept| concept.data.id == "length" }

      expect(length.data.domains.map(&:concept_id)).to eq(["base"])
    end

    it "carries prefixes under a prefix domain" do
      kilo = ingestor.concepts.find { |concept| concept.data.id == "kilo" }

      expect(kilo.data.domains.map(&:concept_id)).to eq(["prefix"])
    end

    it "builds one localization per language with designations" do
      expect(ampere.data.localized_concepts.keys).to eq(%w[eng fra])

      eng = ampere.localization("eng")
      expect(eng.data.language_code).to eq("eng")
      expect(eng.data.entry_status).to eq("valid")
      expect(eng.data.terms.map do |term|
        [term.type, term.designation, term.normative_status]
      end).to eq([%w[expression ampere preferred], %w[symbol A preferred]])

      fra = ampere.localization("fra")
      expect(fra.data.terms.map(&:designation)).to eq(%w[ampère A])
    end

    it "mirrors concept sources into localizations" do
      eng = ampere.localization("eng")

      expect(eng.data.sources.map { |s| s.origin.ref.id })
        .to eq(["http://si-digital-framework.org/SI/units/ampere"])
    end

    it "relates units to their quantity kinds" do
      expect(ampere.related.map { |r| [r.type, r.ref.qualified_id] })
        .to include(%w[references electric_current])
    end

    it "relates external vocabularies as matches" do
      types = ampere.related.group_by(&:type).transform_values(&:length)

      expect(types).to eq("references" => 1, "exact_match" => 2,
                          "close_match" => 1)
      qudt = ampere.related.find do |relation|
        relation.ref.source == "qudt"
      end
      expect(qudt.type).to eq("exact_match")
      expect(qudt.ref.id).to eq("http://qudt.org/vocab/unit/A")
    end

    it "adds symbol designations for prefixes" do
      kilo = ingestor.concepts.find { |concept| concept.data.id == "kilo" }

      expect(kilo.localization("eng").data.terms.map do |term|
        [term.type, term.designation]
      end).to eq([%w[expression kilo], %w[symbol k]])
    end
  end

  describe "#write_to" do
    around do |example|
      Dir.mktmpdir do |dir|
        @dir = dir
        example.run
      end
    end

    it "writes a dataset directory that GlossaryStore reloads" do
      output = File.join(@dir, "units-dataset")
      ingestor.write_to(output)

      store = Glossarist::GlossaryStore.new.load_directory(output)
      reloaded = store.each_concept.to_a

      expect(reloaded.length).to eq(4)

      ampere = reloaded.find { |concept| concept.data.id == "ampere" }
      expect(ampere.status).to eq("valid")
      expect(ampere.data.domains.map(&:concept_id)).to eq(["si-base"])
      expect(ampere.data.localized_concepts.keys).to eq(%w[eng fra])
      expect(ampere.localization("eng").data.terms.map(&:designation))
        .to eq(%w[ampere A])
      expect(ampere.related.map(&:type))
        .to contain_exactly("references", "exact_match", "exact_match",
                            "close_match")
      expect(ampere.sources.map { |s| s.origin.ref.source })
        .to eq(["si-digital-framework"])
    end

    it "writes a .gcr package when given shortname and version" do
      gcr = File.join(@dir, "si-units.gcr")
      ingestor.write_to(gcr, shortname: "si-units", version: "1.0.0")

      store = Glossarist::GlossaryStore.new.load(gcr)
      expect(store.each_concept.to_a.length).to eq(4)
      # Lutaml::Store's zip reads leave unclosed input streams holding the
      # archive open; reclaim them so tmpdir cleanup works on Windows.
      GC.start
    end

    it "refuses .gcr output without shortname and version" do
      gcr = File.join(@dir, "broken.gcr")

      expect { ingestor.write_to(gcr) }
        .to raise_error(ArgumentError, /shortname and version are required/)
    end
  end

  describe "ZIP archive source" do
    it "ingests from a zipped unitsdb directory" do
      Dir.mktmpdir do |dir|
        zip_path = File.join(dir, "unitsdb.zip")
        Zip::File.open(zip_path, create: true) do |zipfile|
          Dir.glob(File.join(fixture_dir, "*.yaml")).each do |file|
            zipfile.add("unitsdb-slice/#{File.basename(file)}", file)
          end
        end

        zipped = described_class.new(zip_path).ingest

        expect(zipped.concepts.length).to eq(4)
      end
    end
  end

  describe "bundled unitsdb gem data" do
    it "ingests the data shipped in the unitsdb gem when source is nil" do
      bundled = described_class.new(nil).ingest

      expect(bundled.units).not_to be_empty
      expect(bundled.quantity_kinds).not_to be_empty
      expect(bundled.unit_prefixes).not_to be_empty
      expect(bundled.concepts.length)
        .to eq(bundled.units.length + bundled.quantity_kinds.length +
               bundled.unit_prefixes.length)
    end
  end

  describe "invalid source" do
    it "raises ArgumentError" do
      expect { described_class.new("/nonexistent/unitsdb").ingest }
        .to raise_error(ArgumentError, /unitsdb source not found/)
    end
  end
end
