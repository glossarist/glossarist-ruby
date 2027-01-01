# frozen_string_literal: true

require "plurimath"

module Glossarist
  # A dataset-level formula entity (ISO 10241-1 §6.5 — non-verbal representation).
  #
  # Formulas are authored at `datasets/{ds}/formulas/{formula-id}.yaml` and
  # shared across concepts. The mathematical expression is stored as a
  # localized map written in one notation of the Plurimath vocabulary
  # (Plurimath::Math::VALID_TYPES, plurimath/plurimath). Caption, description,
  # and alt are localized for accessibility.
  #
  # Plurimath is the authoritative parser/renderer: #to_plurimath parses the
  # expression in its declared notation into the shared semantic formula tree,
  # and the #to_* methods render it to another notation (MathML, LaTeX,
  # AsciiMath, ...). The "unitsml" notation carries a UnitsML unit expression
  # (unitsml(...), the AsciiUnits grammar) and parses through Plurimath too.
  class Formula < SharedNonConceptEntity
    # The accepted notation names — read from the authoritative Plurimath
    # model, never hand-listed: Plurimath::Math::VALID_TYPES.keys.
    NOTATIONS = Plurimath::Math::VALID_TYPES.keys.map(&:to_s).freeze

    # Renderable target notations (a subset of NOTATIONS — "unitsml" is an
    # input expression notation and "pma" is input-only; Plurimath renders
    # both to the notations below).
    RENDERERS = {
      "mathml" => :to_mathml,
      "latex" => :to_latex,
      "asciimath" => :to_asciimath,
      "omml" => :to_omml,
      "html" => :to_html,
      "unicode" => :to_unicodemath,
      "content_mathml" => :to_content_mathml,
      "openmath" => :to_openmath,
      "lean" => :to_lean,
      "metamath" => :to_metamath,
      "typst" => :to_typst,
    }.freeze

    DEFAULT_LANGUAGE = "eng"

    attribute :expression, :hash
    attribute :notation, :string

    key_value do
      map :expression, to: :expression
      map :notation, to: :notation
    end

    # True when +notation+ is unset or one of Plurimath::Math::VALID_TYPES.
    def valid_notation?
      notation.nil? || NOTATIONS.include?(notation.to_s)
    end

    # Raises Glossarist::Errors::FormulaNotationError when +notation+ is not
    # in the Plurimath vocabulary; returns true otherwise.
    def validate_notation!
      return true if valid_notation?

      raise Errors::FormulaNotationError.new(notation, NOTATIONS)
    end

    # The expression text for +lang+; when +lang+ is nil the default language
    # (eng) is tried first and the first available localization is the
    # fallback. nil when +lang+ was given but absent, or there is no
    # expression.
    def expression_text(lang = nil)
      return nil unless expression.is_a?(Hash) && !expression.empty?

      if lang
        expression[lang.to_s] || expression[lang.to_sym]
      else
        expression[DEFAULT_LANGUAGE] || expression[DEFAULT_LANGUAGE.to_sym] ||
          expression.values.first
      end
    end

    # Parse the expression in its declared notation with Plurimath
    # (Plurimath::Math.parse). nil when the expression or notation is unset.
    # Raises FormulaNotationError for an unknown notation and Plurimath's
    # parse error for a malformed expression.
    def to_plurimath(lang = nil)
      validate_notation!
      text = expression_text(lang)
      return nil if text.nil? || notation.nil?

      Plurimath::Math.parse(text, notation.to_sym)
    end

    # Render the expression to +target+ notation (one of RENDERERS.keys)
    # through Plurimath. nil when the expression or notation is unset.
    def convert_to(target, lang = nil)
      renderer = RENDERERS[target.to_s]
      unless renderer
        raise ArgumentError,
              "unsupported formula conversion target #{target.inspect} " \
              "(supported: #{RENDERERS.keys.join(', ')})"
      end

      formula = to_plurimath(lang)
      return nil if formula.nil?

      formula.public_send(renderer)
    end

    def to_mathml(lang = nil)
      convert_to("mathml", lang)
    end

    def to_latex(lang = nil)
      convert_to("latex", lang)
    end

    def to_asciimath(lang = nil)
      convert_to("asciimath", lang)
    end

    def to_omml(lang = nil)
      convert_to("omml", lang)
    end

    def to_html(lang = nil)
      convert_to("html", lang)
    end

    def to_unicode(lang = nil)
      convert_to("unicode", lang)
    end

    def to_content_mathml(lang = nil)
      convert_to("content_mathml", lang)
    end

    def to_openmath(lang = nil)
      convert_to("openmath", lang)
    end

    def to_lean(lang = nil)
      convert_to("lean", lang)
    end

    def to_metamath(lang = nil)
      convert_to("metamath", lang)
    end

    def to_typst(lang = nil)
      convert_to("typst", lang)
    end

    # The LaTeX form for downstream typesetting: the stored expression when
    # the notation is latex, otherwise the Plurimath conversion. nil when the
    # expression is missing or cannot be converted (never raises).
    def latex_form(lang = nil)
      text = expression_text(lang)
      return nil if text.nil? || notation.nil?
      return text if notation.to_s == "latex"

      to_latex(lang)
    rescue StandardError
      nil
    end
  end
end
