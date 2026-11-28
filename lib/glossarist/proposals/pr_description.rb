# frozen_string_literal: true

module Glossarist
  module Proposals
    # Renders the pull-request body for a proposal: a human summary plus
    # the FERIN register-process metadata block. Accepting the PR is the
    # deliberation→published transition of the register procedure.
    module PrDescription
      SUBMISSION_STAGE = "proposal-input"

      module_function

      def render(payload)
        <<~BODY
          ## Proposal

          #{payload.title}

          Submitted by #{payload.requester} under the FERIN register
          procedure (#{SUBMISSION_STAGE} stage). Merging this pull request
          moves the proposal to the published stage of the register.

          ## Changes

          #{payload.changes.map { |c| "- #{c.op} `#{c.resolve_path}`" }.join("\n")}

          ## FERIN process metadata

          - Register: #{payload.register}
          - Proposal ID: #{payload.id}
          - Requester: #{payload.requester}
          - Stage at submission: #{SUBMISSION_STAGE}
        BODY
      end

      # Commit-message trailers mirroring the metadata above, so the
      # proposal provenance travels with the change even when the PR body
      # is rewritten by a merge.
      def commit_message(payload)
        <<~MSG
          proposal #{payload.id}: #{payload.title}

          FERIN-Proposal: #{payload.id}
          FERIN-Register: #{payload.register}
          FERIN-Requester: #{payload.requester}
          FERIN-Stage: #{SUBMISSION_STAGE}
        MSG
      end
    end
  end
end
