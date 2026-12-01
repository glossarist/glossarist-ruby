# frozen_string_literal: true

module Glossarist
  module Errors
    # Raised when a proposal payload fails structural validation
    # (unknown op, unsafe path, missing identity fields).
    class InvalidProposalError < Base
    end
  end
end
