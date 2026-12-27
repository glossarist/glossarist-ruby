# frozen_string_literal: true

module Glossarist
  module Alignment
    # Deterministic designation normalization for cross-register matching.
    #
    # Two variants are produced:
    # - `normalize` folds case, Unicode form, punctuation and whitespace;
    # - `fold` additionally drops parenthetical qualifiers, so "safety
    #   (of a device)" and "safety" share a key.
    module LabelNormalizer
      module_function

      def normalize(term)
        return "" if term.nil?

        term.to_s
          .unicode_normalize(:nfkc)
          .downcase
          .gsub(/[^\p{L}\p{N}]+/u, " ")
          .strip
          .gsub(/\s+/, " ")
      end

      def fold(term)
        return "" if term.nil?

        normalize(term.to_s.gsub(/\([^)]*\)/, " "))
      end

      # Variant keys for a designation, most specific first; empty strings
      # dropped so a punctuation-only term indexes nothing.
      def variants(term)
        [normalize(term), fold(term)].reject(&:empty?).uniq
      end
    end
  end
end
