# frozen_string_literal: true

require "spec_helper"
require "glossarist/cli/export_command"
require "fileutils"

RSpec.describe Glossarist::Cli::ExportCommand do
  let(:fixtures_dir) { fixtures_path("concept_collection_v2") }
  let(:output_dir) { File.join(Dir.tmpdir, "glossarist_export_test_#{Process.pid}") }

  after do
    FileUtils.rm_rf(output_dir)
  end

  describe "JSON export" do
    let(:options) { { format: "json", output: output_dir } }
    let(:cmd) { described_class.new(fixtures_dir, options) }

    it "creates output directory if it does not exist" do
      FileUtils.rm_rf(output_dir)
      expect { cmd.run }.not_to raise_error
      expect(Dir.exist?(output_dir)).to be true
    end

    it "writes .json files for each concept" do
      cmd.run
      json_files = Dir.glob(File.join(output_dir, "*.json"))
      expect(json_files.length).to eq(4)
    end

    it "writes valid JSON content" do
      cmd.run
      json_files = Dir.glob(File.join(output_dir, "*.json"))
      json_files.each do |f|
        expect { JSON.parse(File.read(f)) }.not_to raise_error
      end
    end

    it "includes concept data in JSON output" do
      cmd.run
      concept_file = File.join(output_dir, "2119.json")
      expect(File.exist?(concept_file)).to be true
      data = JSON.parse(File.read(concept_file))
      expect(data).to include("data")
    end
  end

  describe "TBX export" do
    let(:options) { { format: "tbx", output: output_dir } }
    let(:cmd) { described_class.new(fixtures_dir, options) }

    it "writes a single .tbx.xml file" do
      cmd.run
      tbx_files = Dir.glob(File.join(output_dir, "*.tbx.xml"))
      expect(tbx_files.length).to eq(1)
    end

    it "writes valid XML content" do
      cmd.run
      tbx_file = Dir.glob(File.join(output_dir, "*.tbx.xml")).first
      doc = Nokogiri::XML(File.read(tbx_file))
      expect(doc.errors).to be_empty
    end

    it "contains all concepts in a single document" do
      cmd.run
      tbx_file = Dir.glob(File.join(output_dir, "*.tbx.xml")).first
      doc = Nokogiri::XML(File.read(tbx_file))
      entries = doc.xpath("//tbx:conceptEntry", "tbx" => "urn:iso:std:iso:30042:ed-2")
      expect(entries.length).to eq(4)
    end

    it "uses default filename when no shortname" do
      cmd.run
      expect(File.exist?(File.join(output_dir, "glossary.tbx.xml"))).to be true
    end

    describe "with shortname option" do
      let(:options) { { format: "tbx", output: output_dir, shortname: "iso1087" } }

      it "uses shortname in filename" do
        cmd.run
        expect(File.exist?(File.join(output_dir, "iso1087.tbx.xml"))).to be true
      end
    end
  end

  describe "error handling" do
    it "raises when path does not exist" do
      cmd = described_class.new("/nonexistent/path", format: "json", output: output_dir)
      expect { cmd.run }.to raise_error(RuntimeError, /must be a .gcr file or a concept directory/)
    end

    it "raises when format is unsupported" do
      cmd = described_class.new(fixtures_dir, format: "xml", output: output_dir)
      expect { cmd.run }.to raise_error(RuntimeError, /Unsupported format/)
    end

    it "exports jsonld format when adapter is available" do
      cmd = described_class.new(fixtures_dir, format: "jsonld", output: output_dir)
      cmd.run
      jsonld_files = Dir.glob(File.join(output_dir, "*.jsonld"))
      expect(jsonld_files.length).to eq(4)
    end

    it "exports turtle format when adapter is available" do
      cmd = described_class.new(fixtures_dir, format: "turtle", output: output_dir)
      cmd.run
      ttl_files = Dir.glob(File.join(output_dir, "*.ttl"))
      expect(ttl_files.length).to eq(4)
    end
  end

  describe ".gcr file export" do
    let(:gcr_path) { File.join(output_dir, "test.gcr") }
    let(:export_output) { File.join(output_dir, "out") }
    let(:options) { { format: "json", output: export_output } }

    before do
      collection = Glossarist::ManagedConceptCollection.new
      collection.load_from_files(fixtures_dir)
      metadata = Glossarist::GcrMetadata.new(
        shortname: "test",
        version: "1.0.0",
      )
      Glossarist::GcrPackage.create(
        concepts: collection,
        metadata: metadata,
        output_path: gcr_path,
      )
    end

    it "exports concepts from a .gcr file" do
      cmd = described_class.new(gcr_path, options)
      expect { cmd.run }.not_to raise_error
      json_files = Dir.glob(File.join(export_output, "*.json"))
      expect(json_files.length).to be >= 1
    end

    it "resolves shortname from GCR metadata" do
      tbx_output = File.join(output_dir, "tbx_out")
      cmd = described_class.new(gcr_path, format: "tbx", output: tbx_output)
      cmd.run
      expect(File.exist?(File.join(tbx_output, "test.tbx.xml"))).to be true
    end
  end
end
