# frozen_string_literal: true

require "unitsml"

module Glossarist
  module Units
    # UnitsML expression rendering shared by Unit and QuantityKind.
    #
    # A units/quantity entity may carry a +unitsml_expression+ — a
    # unitsml(...) AsciiUnits expression (unitsml/unitsml, the same
    # notation Plurimath exposes as FormulaNotation "unitsml"). The unitsml
    # gem parses the expression into its UnitsML model; #to_unitsml renders
    # the UnitsML XML, #to_mathml and #to_latex the presentation forms.
    # Every renderer returns nil when the entity carries no expression.
    module UnitsmlExpression
      # The parsed Unitsml::Formula, or nil when no expression is set.
      # Raises Unitsml::Errors::ParseError for a malformed expression.
      def unitsml_formula
        return nil if unitsml_expression.nil? || unitsml_expression.to_s.empty?

        Unitsml.parse(unitsml_expression)
      end

      # UnitsML XML for the expression (UnitsML schema 1.0).
      def to_unitsml
        unitsml_formula&.to_xml
      end

      # MathML presentation of the expression.
      def to_mathml
        unitsml_formula&.to_mathml
      end

      # LaTeX presentation of the expression.
      def to_latex
        unitsml_formula&.to_latex
      end
    end
  end
end
