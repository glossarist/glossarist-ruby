# frozen_string_literal: true

require "spec_helper"
require "precono"
require "tmpdir"

RSpec.describe "Glossarist Precono integration" do
  # A real handler recording every message handed to it (no doubles).
  let(:recorder_class) do
    Class.new do
      attr_reader :diagnostics, :events

      def initialize
        @diagnostics = []
        @events = []
      end

      def emit_diagnostic(diagnostic)
        @diagnostics << diagnostic
      end

      def emit_log_event(event)
        @events << event
      end
    end
  end

  let(:sink) { recorder_class.new }
  let(:simple_fixture) do
    File.expand_path("../fixtures/sts/simple_term.xml", __dir__)
  end
  let(:niso_fixture) do
    File.expand_path("../fixtures/sts/niso_front.xml", __dir__)
  end

  describe Glossarist::Diagnostics do
    it "declares a valid glossarist profile" do
      profile = Glossarist.precono_profile
      expect(Precono.validate_profile(profile)).to be_empty
      expect(profile["source"]).to eq("glossarist")
      expect(profile["channels"].map { |channel| channel["name"] })
        .to include("glossarist.import")
    end

    it "exposes a frozen, shareable profile" do
      expect(Glossarist.precono_profile).to be_frozen
      if defined?(Ractor)
        expect(Ractor.shareable?(Glossarist.precono_profile)).to be(true)
      end
    end

    it "exposes the declared channels through the provider API" do
      expect(Glossarist.precono_channels).to eq(Glossarist.precono_profile["channels"])
      expect(described_class.channels.map { |channel| channel["name"] })
        .to include("glossarist.import")
    end

    it "builds a valid diagnostic for a declared code" do
      diagnostic = described_class.diagnostic(
        code: "GLOSSARIST_FILE_UNPARSEABLE",
        message: "unparseable",
        metadata: { "glossarist.file" => "concept/1-1.yaml" },
      )
      expect(diagnostic).to be_a(Precono::Diagnostic)
      expect(diagnostic.source).to eq("glossarist")
      expect(diagnostic.severity).to eq("warning")
      expect(Precono.validate("diagnostic", diagnostic.to_h)).to be_empty
      expect(
        Precono.validate_with_registry(
          "diagnostic", diagnostic.to_h, [Glossarist.precono_profile]
        ),
      ).to be_empty
    end

    it "rejects an undeclared diagnostic code" do
      expect do
        described_class.diagnostic(code: "GLOSSARIST_NOPE", message: "x")
      end.to raise_error(ArgumentError, /undeclared/)
    end

    it "delivers emitted diagnostics to the configured handler" do
      described_class.with_handler(sink) do
        returned = described_class.emit(
          code: "GLOSSARIST_DEPRECATED_CLASS",
          message: "deprecated class",
        )
        expect(sink.diagnostics).to eq([returned])
      end
    end

    it "keeps stderr warning output through the default handler" do
      expect do
        described_class.warn(
          code: "GLOSSARIST_DEPRECATED_CLASS",
          message: "[glossarist] keep stderr",
        )
      end.to output("[glossarist] keep stderr\n").to_stderr
    end
  end

  describe "STS import diagnostics" do
    it "records a diagnostic for a term extractor warning" do
      extractor = Glossarist::Sts::TermExtractor.new(niso_fixture)
      extractor.extract

      diagnostic = extractor.diagnostics.first
      expect(diagnostic).to be_a(Precono::Diagnostic)
      expect(diagnostic.code).to eq("GLOSSARIST_STS_NO_ISO_META")
      expect(
        Precono.validate_with_registry(
          "diagnostic", diagnostic.to_h, [Glossarist.precono_profile]
        ),
      ).to be_empty
    end

    it "returns diagnostics on the import result and logs glossarist.import" do
      Dir.mktmpdir do |dir|
        result = nil
        Glossarist::Diagnostics.with_channel_handler(sink) do
          result = Glossarist::Sts::Importer.new.import_new(
            [simple_fixture], output: File.join(dir, "dataset")
          )
        end
        expect(result.diagnostics).to eq([])
      end

      event = sink.events.last
      expect(event).to be_a(Precono::LogEvent)
      expect(event.channel).to eq("glossarist.import")
      expect(Precono.validate("log_event", event.to_h)).to be_empty
    end
  end

  describe "channel logging" do
    it "discards telemetry with the default NullHandler" do
      expect(
        Glossarist::Diagnostics.log("glossarist.import", level: "info", message: "x"),
      ).to be_nil
    end

    it "rejects undeclared channels" do
      expect do
        Glossarist::Diagnostics.log("glossarist.nope", level: "info")
      end.to raise_error(ArgumentError, /undeclared channel/)
    end

    it "filters events below the channel's declared level" do
      Glossarist::Diagnostics.with_channel_handler(sink) do
        expect(
          Glossarist::Diagnostics.log("glossarist.import", level: "debug"),
        ).to be_nil
      end
      expect(sink.events).to be_empty
    end
  end
end
