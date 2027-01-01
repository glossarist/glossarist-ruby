# frozen_string_literal: true

module Glossarist
  module Errors
    autoload :Base, "glossarist/errors/base"
    autoload :ParseError, "glossarist/errors/parse_error"
    autoload :LoadError, "glossarist/errors/load_error"
    autoload :InvalidTypeError, "glossarist/errors/invalid_type_error"
    autoload :InvalidLanguageCodeError,
             "glossarist/errors/invalid_language_code_error"
    autoload :CacheVersionMismatchError,
             "glossarist/errors/cache_version_mismatch_error"
    autoload :CliError, "glossarist/errors/cli_error"
    autoload :InvalidProposalError, "glossarist/errors/invalid_proposal_error"
    autoload :FormulaNotationError, "glossarist/errors/formula_notation_error"
  end
end
