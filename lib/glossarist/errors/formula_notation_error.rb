# frozen_string_literal: true

module Glossarist
  module Errors
    # Raised when a formula's notation is not one of the Plurimath
    # accepted notations (Plurimath::Math::VALID_TYPES).
    class FormulaNotationError < Base
      attr_reader :notation, :accepted

      def initialize(notation, accepted)
        @notation = notation
        @accepted = accepted
        super("Unknown formula notation #{notation.inspect} — accepted notations " \
              "(Plurimath::Math::VALID_TYPES): #{accepted.join(', ')}")
      end
    end
  end
end
