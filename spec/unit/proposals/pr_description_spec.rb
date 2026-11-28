# frozen_string_literal: true

require "spec_helper"

RSpec.describe Glossarist::Proposals::PrDescription do
  let(:payload) do
    Glossarist::Proposals::Payload.from_yaml(
      <<~YAML,
        id: prop-001
        title: Refine the definition of quantity
        requester: editor@example.org
        register: vim-2012
        changes:
          - op: update
            uuid: aaa-111
            content: |
              ---
              data: {}
              id: l10n-aaa-eng
          - op: add
            uuid: bbb-222
            content: |
              ---
              data: {}
              id: l10n-bbb-eng
      YAML
    )
  end

  describe ".render" do
    it "summarizes the proposal and lists each change" do
      body = described_class.render(payload)
      expect(body).to include("Refine the definition of quantity")
      expect(body).to include("- update `concepts/aaa-111.yaml`")
      expect(body).to include("- add `concepts/bbb-222.yaml`")
    end

    it "carries the FERIN process metadata block" do
      body = described_class.render(payload)
      expect(body).to include("## FERIN process metadata")
      expect(body).to include("- Register: vim-2012")
      expect(body).to include("- Proposal ID: prop-001")
      expect(body).to include("- Requester: editor@example.org")
      expect(body).to include("- Stage at submission: proposal-input")
    end
  end

  describe ".commit_message" do
    it "mirrors the FERIN metadata as trailers" do
      message = described_class.commit_message(payload)
      expect(message).to start_with("proposal prop-001: Refine the definition of quantity")
      expect(message).to include("FERIN-Proposal: prop-001")
      expect(message).to include("FERIN-Register: vim-2012")
      expect(message).to include("FERIN-Requester: editor@example.org")
      expect(message).to include("FERIN-Stage: proposal-input")
    end
  end
end
