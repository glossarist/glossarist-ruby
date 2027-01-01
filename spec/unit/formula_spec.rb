# frozen_string_literal: true

require "spec_helper"

RSpec.describe Glossarist::Formula do
  let(:formula) do
    described_class.new(
      id: "wave-equation",
      identifier: "Equation 1",
      caption: { "eng" => "Electromagnetic wave equation" },
      alt: { "eng" => "Second-order partial differential equation for E-field" },
      description: { "eng" => "Describes wave propagation in free space" },
      expression: { "eng" => "\\nabla^2 \\mathbf{E} = \\mu_0 \\epsilon_0 \\frac{\\partial^2 \\mathbf{E}}{\\partial t^2}" },
      notation: "latex",
    )
  end

  describe "YAML round-trip" do
    it "preserves all fields" do
      restored = described_class.from_yaml(formula.to_yaml)
      expect(restored.id).to eq("wave-equation")
      expect(restored.identifier).to eq("Equation 1")
      expect(restored.caption["eng"]).to eq("Electromagnetic wave equation")
      expect(restored.notation).to eq("latex")
    end
  end

  describe "accessibility" do
    it "supports localized alt text" do
      expect(formula.alt["eng"]).to include("Second-order partial differential")
    end

    it "supports localized description for screen readers" do
      expect(formula.description["eng"]).to include("wave propagation")
    end
  end

  it "inherits from NonVerbalEntity" do
    expect(formula).to be_a(Glossarist::NonVerbalEntity)
  end

  describe "Plurimath-driven notation vocabulary" do
    it "reads the accepted notations from Plurimath::Math::VALID_TYPES" do
      expect(described_class::NOTATIONS).to eq(
        Plurimath::Math::VALID_TYPES.keys.map(&:to_s),
      )
      expect(described_class::NOTATIONS).to include("unitsml", "latex", "mathml")
    end

    it "accepts every Plurimath notation and refuses an unknown one" do
      described_class::NOTATIONS.each do |notation|
        formula.notation = notation
        expect(formula).to be_valid_notation
        expect(formula.validate_notation!).to be(true)
      end

      formula.notation = "klingon"
      expect(formula).not_to be_valid_notation
      expect { formula.validate_notation! }
        .to raise_error(Glossarist::Errors::FormulaNotationError, /Plurimath::Math::VALID_TYPES/)
    end

    it "leaves an unset notation valid" do
      expect(described_class.new(expression: { "eng" => "x" })).to be_valid_notation
    end

    it "renders the latex expression to MathML through Plurimath" do
      expect(formula.to_mathml).to include("<math")
      expect(formula.to_latex).to include("\\nabla")
      expect(formula.to_asciimath).to be_a(String)
    end

    it "converts an AsciiMath expression to LaTeX" do
      asciimath = described_class.new(
        expression: { "eng" => "x^2 + sqrt(y)" },
        notation: "asciimath",
      )
      expect(asciimath.to_latex).to include("x^{2}")
      expect(asciimath.latex_form).to include("x^{2}")
    end

    it "parses and renders a UnitsML unit expression" do
      unitsml = described_class.new(
        expression: { "eng" => "unitsml(kg*m*s^-2)" },
        notation: "unitsml",
      )
      expect(unitsml.to_plurimath).to be_a(Plurimath::Math::Formula)
      expect(unitsml.to_mathml).to include("<math")
      expect(unitsml.to_mathml).to include("kg")
      expect(unitsml.latex_form).to include("kg")
    end

    it "returns the stored expression as latex_form when notation is latex" do
      expect(formula.latex_form).to eq(formula.expression["eng"])
    end

    it "returns nil latex_form instead of raising for an unconvertible expression" do
      broken = described_class.new(
        expression: { "eng" => "\\frac{" },
        notation: "latex",
      )
      broken.notation = "mathml"
      expect(broken.latex_form).to be_nil
    end

    it "picks the expression by language" do
      formula.expression = { "eng" => "x", "fra" => "y" }
      expect(formula.expression_text("fra")).to eq("y")
      expect(formula.expression_text("deu")).to be_nil
      expect(formula.expression_text).to eq("x")
    end

    it "rejects an unsupported conversion target" do
      expect { formula.convert_to("klingon") }.to raise_error(ArgumentError, /unsupported formula conversion target/)
    end
  end
end
