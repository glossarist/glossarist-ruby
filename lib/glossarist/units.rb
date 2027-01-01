# frozen_string_literal: true

module Glossarist
  # Units/quantities ingest helpers (roadmap 2.5 P3, glossarist/glossarist-server#32).
  #
  # Gives unitsdb-sourced unit/quantity/prefix data first-class glossarist
  # dataset content: {Units::Ingestor} converts a unitsdb data directory
  # (https://github.com/unitsml/unitsdb, parsed via the unitsdb gem) into
  # {Glossarist::ManagedConcept} entries a {Glossarist::GlossaryStore} can
  # ingest like any other dataset.
  #
  # The models mirror the concept-model units module
  # (concept-model#104, models/units/*.lutaml) scoped to the fields the
  # ingest needs; field-level alignment notes live on each model class.
  module Units
    autoload :Unit,         "glossarist/units/unit"
    autoload :QuantityKind, "glossarist/units/quantity_kind"
    autoload :UnitPrefix,   "glossarist/units/unit_prefix"
    autoload :Ingestor,     "glossarist/units/ingestor"
    autoload :UnitsmlExpression, "glossarist/units/unitsml_expression"
  end
end
