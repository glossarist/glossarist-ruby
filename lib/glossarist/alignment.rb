# frozen_string_literal: true

module Glossarist
  # Cross-register alignment: proposes skos mapping edges (exact_match /
  # close_match) between concepts of two datasets that share a designation.
  module Alignment
    autoload :Candidate, "glossarist/alignment/candidate"
    autoload :CandidateFinder, "glossarist/alignment/candidate_finder"
    autoload :LabelNormalizer, "glossarist/alignment/label_normalizer"
    autoload :Report, "glossarist/alignment/report"
  end
end
