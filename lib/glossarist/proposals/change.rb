# frozen_string_literal: true

module Glossarist
  module Proposals
    # One atomic concept change inside a {Payload}: the new on-disk content
    # of one concept file in the dataset repository. `op` records intent
    # (add / update / deprecate); the bridge writes `content` to
    # `path` (default: concepts/<uuid>.yaml).
    class Change < Lutaml::Model::Serializable
      attribute :op, :string
      attribute :uuid, :string
      attribute :path, :string
      attribute :content, :string

      OPS = %w[add update deprecate].freeze
      private_constant :OPS

      def validate!
        raise Errors::InvalidProposalError, "change op must be one of #{OPS.join(', ')}" unless OPS.include?(op)
        raise Errors::InvalidProposalError, "change uuid is required" if uuid.nil? || uuid.empty?
        raise Errors::InvalidProposalError, "change content is required" if content.nil?

        validate_path!
      end

      def resolve_path
        path || "concepts/#{uuid}.yaml"
      end

      private

      # The path lands under the dataset repository root; a proposal
      # payload is untrusted input at the CLI boundary.
      def validate_path!
        return if path.nil?

        candidate = Pathname.new(path)
        if candidate.absolute? || candidate.each_filename.include?("..")
          raise Errors::InvalidProposalError, "change path must be relative to the dataset root and cannot traverse up: #{path}"
        end
      end
    end
  end
end
