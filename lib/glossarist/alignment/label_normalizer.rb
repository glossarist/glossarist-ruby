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

        normalize(strip_parentheticals(term.to_s))
      end

      # Variant keys for a designation, most specific first; empty strings
      # dropped so a punctuation-only term indexes nothing.
      def variants(term)
        [normalize(term), fold(term)].reject(&:empty?).uniq
      end

      # Linear scan (not a regex: `\([^)]*\)` is quadratic on "(((((…"),
      # code-scanning rb/polynomial-redos). Drops everything inside
      # parentheses, nested or not; an unmatched "(" drops the rest.
      def strip_parentheticals(text)
        depth = 0
        text.each_char.with_object(+"") do |char, out|
          case char
          when "("
            depth += 1
          when ")"
            depth -= 1 if depth.positive?
          else
            out << char if depth.zero?
          end
        end
      end
    end
  end
end
