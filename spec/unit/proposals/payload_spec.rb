# frozen_string_literal: true

require "spec_helper"

RSpec.describe Glossarist::Proposals::Payload do
  let(:payload_yaml) do
    <<~YAML
      id: prop-001
      title: Refine the definition of quantity
      requester: editor@example.org
      register: scratch-register
      changes:
        - op: update
          uuid: aaa-111
          content: |
            ---
            data:
              definition:
              - content: Updated definition
            id: l10n-aaa-eng
    YAML
  end

  def payload_with(change)
    Glossarist::Proposals::Payload.new(
      id: "prop-001",
      title: "Refine the definition of quantity",
      requester: "editor@example.org",
      register: "scratch-register",
      changes: [change],
    )
  end

  describe "parsing" do
    it "round-trips a YAML proposal through lutaml-model" do
      payload = described_class.from_yaml(payload_yaml)

      expect(payload.id).to eq("prop-001")
      expect(payload.title).to eq("Refine the definition of quantity")
      expect(payload.requester).to eq("editor@example.org")
      expect(payload.register).to eq("scratch-register")
      expect(payload.changes.length).to eq(1)
      expect(payload.changes.first.op).to eq("update")
      expect(payload.changes.first.uuid).to eq("aaa-111")
      expect(payload.changes.first.content).to include("Updated definition")
    end

    it "parses from JSON with the same shape" do
      json = {
        id: "prop-002",
        title: "Add a symbol",
        requester: "editor@example.org",
        register: "r",
        changes: [{ op: "add", uuid: "sym-1", content: "---\ndata: {}\nid: l10n-sym-1\n" }],
      }.to_json

      payload = described_class.from_json(json)
      expect(payload.changes.first.resolve_path).to eq("concepts/sym-1.yaml")
    end
  end

  describe "#validate!" do
    it "accepts a well-formed payload" do
      described_class.from_yaml(payload_yaml).validate!
    end

    it "rejects an unknown op" do
      change = Glossarist::Proposals::Change.new(op: "delete", uuid: "aaa-111", content: "x")
      expect { payload_with(change).validate! }
        .to raise_error(Glossarist::Errors::InvalidProposalError, /op must be one of/)
    end

    it "rejects a payload without changes" do
      payload = Glossarist::Proposals::Payload.new(id: "p", title: "t", requester: "r", changes: [])
      expect { payload.validate! }
        .to raise_error(Glossarist::Errors::InvalidProposalError, /at least one change/)
    end

    it "rejects a proposal missing its title" do
      change = Glossarist::Proposals::Change.new(op: "add", uuid: "x", content: "x")
      payload = Glossarist::Proposals::Payload.new(id: "p", requester: "r", changes: [change])
      expect { payload.validate! }
        .to raise_error(Glossarist::Errors::InvalidProposalError, /title is required/)
    end

    it "rejects an absolute change path" do
      change = Glossarist::Proposals::Change.new(op: "update", uuid: "aaa-111", content: "x", path: "/etc/passwd")
      expect { payload_with(change).validate! }
        .to raise_error(Glossarist::Errors::InvalidProposalError, /cannot traverse up/)
    end

    it "rejects a change path escaping the dataset root" do
      change = Glossarist::Proposals::Change.new(op: "update", uuid: "aaa-111", content: "x", path: "../../secrets.yaml")
      expect { payload_with(change).validate! }
        .to raise_error(Glossarist::Errors::InvalidProposalError, /cannot traverse up/)
    end
  end

  describe "Change#resolve_path" do
    it "defaults to concepts/<uuid>.yaml" do
      change = Glossarist::Proposals::Change.new(op: "update", uuid: "aaa-111", content: "x")
      expect(change.resolve_path).to eq("concepts/aaa-111.yaml")
    end

    it "honors an explicit relative path" do
      change = Glossarist::Proposals::Change.new(op: "update", uuid: "aaa-111", content: "x", path: "concepts/custom.yaml")
      expect(change.resolve_path).to eq("concepts/custom.yaml")
    end
  end
end
