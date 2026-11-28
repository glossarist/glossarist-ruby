# frozen_string_literal: true

module Glossarist
  module Proposals
    # An editorial proposal: metadata (id, title, requester, register) plus
    # the concept changes to apply to the dataset repository. Serializes
    # from YAML or JSON through lutaml-model.
    class Payload < Lutaml::Model::Serializable
      attribute :id, :string
      attribute :title, :string
      attribute :requester, :string
      attribute :register, :string
      attribute :changes, Change, collection: true

      def validate!
        raise Errors::InvalidProposalError, "proposal id is required" if id.nil? || id.empty?
        raise Errors::InvalidProposalError, "proposal title is required" if title.nil? || title.empty?
        raise Errors::InvalidProposalError, "proposal requester is required" if requester.nil? || requester.empty?
        raise Errors::InvalidProposalError, "proposal needs at least one change" if changes.nil? || changes.empty?

        changes.each(&:validate!)
      end
    end
  end
end
