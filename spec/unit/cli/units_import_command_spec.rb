# frozen_string_literal: true

require "spec_helper"
require "tmpdir"
require_relative "../../../lib/glossarist/cli/units_import_command"

RSpec.describe Glossarist::CLI::UnitsImportCommand do
  let(:fixture_dir) do
    File.expand_path("../../fixtures/unitsdb", __dir__)
  end

  before do
    @tmpdir = Dir.mktmpdir
  end

  after do
    FileUtils.rm_rf(@tmpdir)
  end

  describe "#run" do
    it "imports a unitsdb data directory into a dataset directory" do
      output_dir = File.join(@tmpdir, "si-units")
      command = described_class.new(fixture_dir, { output: output_dir })

      expect do
        command.run
      end.to output(
        /Imported 4 concepts \(1 units, 2 quantities, 1 prefixes\) to #{Regexp.escape(output_dir)}/,
      ).to_stdout

      store = Glossarist::GlossaryStore.new.load_directory(output_dir)
      concepts = store.each_concept.to_a

      expect(concepts.length).to eq(4)
      ampere = concepts.find { |concept| concept.data.id == "ampere" }
      expect(ampere.localization("eng").data.terms.map(&:designation))
        .to eq(%w[ampere A])
    end

    it "imports into a .gcr package with shortname and version" do
      gcr_path = File.join(@tmpdir, "si-units.gcr")
      command = described_class.new(
        fixture_dir,
        { output: gcr_path, shortname: "si-units", version: "1.0.0" },
      )

      expect { command.run }.to output(/Imported 4 concepts/).to_stdout

      store = Glossarist::GlossaryStore.new.load(gcr_path)
      expect(store.each_concept.to_a.length).to eq(4)
      # Lutaml::Store's zip reads leave unclosed input streams holding the
      # archive open; reclaim them so tmpdir cleanup works on Windows.
      GC.start
    end

    it "fails with a CliError when output is missing" do
      command = described_class.new(fixture_dir, {})

      expect { command.run }
        .to raise_error(Glossarist::Errors::CliError, /--output is required/)
    end

    it "fails with a CliError when a .gcr output lacks shortname" do
      command = described_class.new(
        fixture_dir,
        { output: File.join(@tmpdir, "broken.gcr"), version: "1.0.0" },
      )

      expect { command.run }
        .to raise_error(Glossarist::Errors::CliError,
                        /shortname and version are required/)
    end

    it "fails with a CliError for an unreadable source" do
      command = described_class.new(
        "/nonexistent/unitsdb",
        { output: File.join(@tmpdir, "out") },
      )

      expect { command.run }
        .to raise_error(Glossarist::Errors::CliError, /unitsdb source not found/)
    end
  end
end
