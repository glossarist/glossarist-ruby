# frozen_string_literal: true

require "spec_helper"
require "tmpdir"

RSpec.describe Glossarist::CLI::ProposalCommand do
  subject(:command) { described_class.new(action, args, options) }

  let(:action) { "open" }
  let(:args) { [] }
  let(:options) { {} }

  describe "unknown action" do
    let(:action) { "explode" }

    it "raises a CliError naming the valid actions" do
      expect { command.run }
        .to raise_error(Glossarist::Errors::CliError, /expected: open, status/)
    end
  end

  describe "#open" do
    let(:tmpdir) { Dir.mktmpdir }
    after { FileUtils.rm_rf(tmpdir) }

    let(:repo) do
      dir = File.join(tmpdir, "scratch-register")
      FileUtils.mkdir_p(File.join(dir, "concepts"))
      File.write(File.join(dir, "concepts", "aaa-111.yaml"), concept_yaml, encoding: "utf-8")
      File.write(File.join(dir, "metadata.yaml"),
                 "---\nshortname: scratch-register\nversion: 1.0.0\nschema_version: '3'\nconcept_count: 1\n",
                 encoding: "utf-8")
      Open3.capture3("git", "init", "-q", "-b", "main", chdir: dir)
      Open3.capture3("git", "config", "user.name", "proposal-spec", chdir: dir)
      Open3.capture3("git", "config", "user.email", "proposal-spec@example.org", chdir: dir)
      Open3.capture3("git", "add", "concepts/aaa-111.yaml", "metadata.yaml", chdir: dir)
      Open3.capture3("git", "commit", "-q", "-m", "initial", chdir: dir)
      dir
    end

    let(:concept_yaml) do
      <<~YAML
        ---
        data:
          identifier: "3.1.1"
          localized_concepts:
            eng: l10n-aaa-eng
        status: valid
        schema_version: '3'
        id: aaa-111
        ---
        data:
          definition:
          - content: Test definition A
          terms:
          - type: expression
            normative_status: preferred
            designation: term alpha
          language_code: eng
          entry_status: valid
        id: l10n-aaa-eng
      YAML
    end

    let(:payload_path) do
      path = File.join(tmpdir, "proposal.yaml")
      File.write(path, <<~YAML, encoding: "utf-8")
        id: prop-cli-1
        title: CLI round-trip
        requester: editor@example.org
        register: scratch-register
        changes:
          - op: update
            uuid: aaa-111
            content: |
              ---
              data:
                definition:
                - content: CLI-updated definition
              id: l10n-aaa-eng
      YAML
      path
    end

    let(:args) { [payload_path] }
    let(:options) { { repo: repo } }

    it "opens the proposal branch and reports it" do
      expect { command.run }.to output(/opened proposal\/prop-cli-1 on main/).to_stdout
      branch = Open3.capture3("git", "branch", "--list", "proposal/prop-cli-1", chdir: repo)[0]
      expect(branch).to include("proposal/prop-cli-1")
    end

    it "raises an honest error without --repo" do
      command = described_class.new("open", [payload_path], {})
      expect { command.run }
        .to raise_error(Glossarist::Errors::CliError, /--repo PATH/)
    end

    it "raises an honest error without a payload path" do
      command = described_class.new("open", [], { repo: repo })
      expect { command.run }
        .to raise_error(Glossarist::Errors::CliError, /PAYLOAD/)
    end
  end

  describe "#status" do
    let(:action) { "status" }

    it "raises an honest error when no server is configured" do
      with_env("GLOSSARIST_SERVER_URL", nil) do
        expect { command.run }
          .to raise_error(Glossarist::Errors::CliError, /--server URL/)
      end
    end

    it "lists proposals as a formatted table" do
      listing = [
        { "id" => "prop-1", "register" => "vim-2012", "state" => "submitted", "title" => "Fix quantity" },
        { "id" => "prop-2", "register" => "cie-eilv", "state" => "accepted", "title" => "Add luminance" },
      ].to_json

      expect(described_class.render_list(listing)).to include("prop-1")
      expect(described_class.render_list(listing)).to include("submitted")
      expect(described_class.render_list(listing, register: "cie-eilv")).not_to include("prop-1")
      expect(described_class.render_list("[]")).to eq("no proposals")
    end

    it "renders proposal detail with its event log" do
      detail = {
        "id" => "prop-1",
        "state" => "under-review",
        "title" => "Fix quantity",
        "events" => [
          { "at" => "2026-11-28T00:00:00Z", "state" => "draft", "note" => "created" },
          { "at" => "2026-11-28T01:00:00Z", "state" => "under-review", "note" => "window opened" },
        ],
      }.to_json

      rendered = described_class.render_detail(detail)
      expect(rendered).to include("under-review")
      expect(rendered).to include("window opened")
    end
  end

  def with_env(name, value)
    old = ENV.fetch(name, nil)
    ENV[name] = value
    yield
  ensure
    ENV[name] = old
  end
end
