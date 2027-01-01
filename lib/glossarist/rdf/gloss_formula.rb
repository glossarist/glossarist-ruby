# frozen_string_literal: true

require "lutaml/model"

module Glossarist
  module Rdf
    # RDF view for a dataset-level Formula entity (concept-model v3.1.0 K1).
    #
    # Emits a `gloss:Formula` subject with:
    #   - gloss:expression — xsd:string (one language picked from the localized hash)
    #   - skos:notation — xsd:string (the FormulaNotation value — a Plurimath
    #     VALID_TYPES notation, e.g. latex, asciimath, unitsml)
    #   - gloss:latexForm — xsd:string (the LaTeX form: the stored latex
    #     expression, or the Plurimath conversion of another notation)
    #   - dcterms:description — xsd:string (one language picked)
    class GlossFormula < Lutaml::Model::Serializable
      attribute :id, :string
      attribute :identifier, :string
      attribute :expression, :string
      attribute :notation, :string
      attribute :latex_form, :string
      attribute :description, :string

      rdf do
        namespace Namespaces::GlossaristNamespace,
                  Namespaces::SkosNamespace,
                  Namespaces::DctermsNamespace

        subject { |f| "formula/#{f.id}" }

        types "gloss:Formula"

        predicate :expression, namespace: Namespaces::GlossaristNamespace,
                               to: :expression
        predicate :notation, namespace: Namespaces::SkosNamespace,
                             to: :notation
        predicate :latexForm, namespace: Namespaces::GlossaristNamespace,
                              to: :latex_form
        predicate :description, namespace: Namespaces::DctermsNamespace,
                                to: :description
      end
    end
  end
end
