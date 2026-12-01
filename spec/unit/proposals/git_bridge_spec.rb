# frozen_string_literal: true

require "spec_helper"
require "open3"
require "tmpdir"

RSpec.describe Glossarist::Proposals::GitBridge do
  let(:tmpdir) { Dir.mktmpdir }
  after { FileUtils.rm_rf(tmpdir) }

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

  let(:updated_concept_yaml) { concept_yaml.gsub("Test definition A", "Updated definition of quantity") }

  let(:repo) do
    dir = File.join(tmpdir, "scratch-register")
    FileUtils.mkdir_p(File.join(dir, "concepts"))
    File.write(File.join(dir, "concepts", "aaa-111.yaml"), concept_yaml, encoding: "utf-8")
    File.write(File.join(dir, "register.yaml"),
               "---\nshortname: scratch-register\nsubregisters:\n  eng:\n", encoding: "utf-8")
    File.write(File.join(dir, "metadata.yaml"),
               "---\nshortname: scratch-register\nversion: 1.0.0\nschema_version: '3'\nconcept_count: 1\n",
               encoding: "utf-8")
    git(dir, "init", "-q", "-b", "main")
    # Fixture identity is repo-local, never global config.
    git(dir, "config", "user.name", "proposal-spec")
    git(dir, "config", "user.email", "proposal-spec@example.org")
    git(dir, "add", "concepts/aaa-111.yaml", "register.yaml", "metadata.yaml")
    git(dir, "commit", "-q", "-m", "scratch dataset: initial concept aaa-111")
    dir
  end

  let(:payload) do
    Glossarist::Proposals::Payload.new(
      id: "prop-001",
      title: "Refine the definition of quantity",
      requester: "editor@example.org",
      register: "scratch-register",
      changes: [Glossarist::Proposals::Change.new(
        op: "update", uuid: "aaa-111", content: updated_concept_yaml,
      )],
    )
  end

  def git(dir, *args)
    out, err, status = Open3.capture3("git", *args, chdir: dir)
    raise "git #{args.first} failed: #{err}" unless status.success?

    out
  end

  def bridge
    described_class.new(repo)
  end

  describe "#open" do
    it "applies the change on a proposal branch and returns to main" do
      result = bridge.open(payload)

      expect(result[:branch]).to eq("proposal/prop-001")
      expect(result[:base]).to eq("main")
      expect(git(repo, "branch", "--show-current").strip).to eq("main")
      expect(git(repo, "log", "--oneline", "proposal/prop-001").lines.length).to eq(2)
    end

    it "writes the change content to the concept file" do
      bridge.open(payload)
      git(repo, "checkout", "-q", "proposal/prop-001")
      expect(File.read(File.join(repo, "concepts", "aaa-111.yaml")))
        .to include("Updated definition of quantity")
      git(repo, "checkout", "-q", "main")
    end

    it "commits with FERIN provenance trailers" do
      bridge.open(payload)
      message = git(repo, "log", "--format=%B", "-1", "proposal/prop-001")
      expect(message).to include("FERIN-Proposal: prop-001")
      expect(message).to include("FERIN-Register: scratch-register")
    end

    it "supports an explicit branch name" do
      result = bridge.open(payload, branch: "editor/quantity-fix")
      expect(result[:branch]).to eq("editor/quantity-fix")
    end

    it "adds a new concept file for an add op" do
      add_payload = Glossarist::Proposals::Payload.new(
        id: "prop-002",
        title: "Add symbol concept",
        requester: "editor@example.org",
        register: "scratch-register",
        changes: [Glossarist::Proposals::Change.new(
          op: "add", uuid: "sym-001", content: concept_yaml.gsub("aaa-111", "sym-001"),
        )],
      )

      bridge.open(add_payload)
      git(repo, "checkout", "-q", "proposal/prop-002")
      expect(File.exist?(File.join(repo, "concepts", "sym-001.yaml"))).to be true
      git(repo, "checkout", "-q", "main")
    end

    it "rejects an invalid payload before touching the repository" do
      bad = Glossarist::Proposals::Payload.new(
        id: "prop-bad",
        title: "bad op",
        requester: "editor@example.org",
        register: "scratch-register",
        changes: [Glossarist::Proposals::Change.new(op: "drop", uuid: "aaa-111", content: "x")],
      )
      expect { bridge.open(bad) }.to raise_error(Glossarist::Errors::InvalidProposalError)
      expect(git(repo, "branch", "--list", "proposal/*")).to be_empty
    end
  end

  describe "#merge (round-trip acceptance: open → merge → re-ingest)" do
    it "publishes the proposal onto main and the store picks up the new definition" do
      opened = bridge.open(payload)
      merged = bridge.merge(opened[:branch])

      expect(merged[:base]).to eq("main")
      expect(git(repo, "rev-parse", "HEAD").strip).to eq(merged[:commit])

      store = Glossarist::GlossaryStore.new
      store.load(repo)
      mc = store.concept("aaa-111")
      expect(mc).not_to be_nil
      expect(mc.localization("eng").definition.first.content)
        .to eq("Updated definition of quantity")
    end
  end

  describe "#default_branch" do
    it "finds main" do
      expect(bridge.default_branch).to eq("main")
    end
  end
end
