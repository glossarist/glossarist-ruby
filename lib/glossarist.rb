# frozen_string_literal: true

# (c) Copyright 2021 Ribose Inc.
#

require "psych"
require "thor"
require "lutaml/model"
require "lutaml/store"

# glossarist datasets on disk are written in yeptris dump form (long plain
# scalars unwrapped), so a Psych fallback would reformat every stored
# concept on the next save. glossarist always rides the native lane —
# neither LUTAML_YAML nor FONTIST_YAML can flip it.
Lutaml::Model::Config.instance.set_adapter(:yaml, :yeptris)
# The yamls (multi-document stream) lane ships in lutaml-model 0.8.163+;
# older releases validate!-reject the adapter type with ArgumentError —
# stay on the default stream adapter there.
begin
  Lutaml::Model::Config.instance.set_adapter(:yamls, :yeptris)
rescue ArgumentError
  nil
end

module Glossarist
  autoload :Alignment,                "glossarist/alignment"
  autoload :Asset,                    "glossarist/asset"
  autoload :AssetReference,           "glossarist/asset_reference"
  autoload :BibliographicReference,   "glossarist/bibliographic_reference"
  autoload :BibliographyData,         "glossarist/bibliography_data"
  autoload :BibliographyEntry,        "glossarist/bibliography_entry"
  autoload :Citation,                 "glossarist/citation"
  autoload :CLI,                      "glossarist/cli"
  autoload :CollectionConfig,         "glossarist/collection_config"
  autoload :Collection,               "glossarist/collection"
  autoload :Collections,              "glossarist/collections"
  autoload :Concept,                  "glossarist/concept"
  autoload :ConceptData,              "glossarist/concept_data"
  autoload :ConceptRef,               "glossarist/concept_ref"
  autoload :ConceptReference,         "glossarist/concept_reference"
  autoload :Reference, "glossarist/reference"
  autoload :ReferenceExtractor,       "glossarist/reference_extractor"
  autoload :ReferenceResolver,        "glossarist/reference_resolver"
  autoload :ResolutionAdapter,        "glossarist/resolution_adapter"
  autoload :ConceptDate,              "glossarist/concept_date"
  autoload :ConceptSet,               "glossarist/concept_set"
  autoload :ConceptSource,            "glossarist/concept_source"
  autoload :ConceptStore,             "glossarist/concept_store"
  autoload :ConceptValidator,         "glossarist/concept_validator"
  autoload :Diagnostics,              "glossarist/diagnostics"
  autoload :ConceptComparator,        "glossarist/concept_comparator"
  autoload :ContextConfiguration,     "glossarist/context_configuration"
  autoload :ComparisonResult,         "glossarist/comparison_result"
  autoload :ConceptDiff,              "glossarist/concept_diff"
  autoload :ConceptDocument,          "glossarist/concept_document"
  autoload :ConceptEnricher, "glossarist/concept_enricher"
  autoload :Config,                   "glossarist/config"
  autoload :DefaultMaterialization,   "glossarist/default_materialization"
  autoload :LocalizedString,          "glossarist/localized_string"
  autoload :NonConceptEntity,         "glossarist/non_concept_entity"
  autoload :SharedNonConceptEntity,   "glossarist/shared_non_concept_entity"
  autoload :NonVerbalReference,       "glossarist/non_verbal_reference"
  autoload :Figure,                   "glossarist/figure"
  autoload :FigureImage,              "glossarist/figure_image"
  autoload :FigureReference,          "glossarist/figure_reference"
  autoload :Table,                    "glossarist/table"
  autoload :TableReference,           "glossarist/table_reference"
  autoload :Formula,                  "glossarist/formula"
  autoload :FormulaReference,         "glossarist/formula_reference"
  autoload :DatasetValidator,         "glossarist/dataset_validator"
  autoload :CustomLocality,           "glossarist/custom_locality"
  autoload :DetailedDefinition,       "glossarist/detailed_definition"
  autoload :Designation,              "glossarist/designation"
  autoload :Errors,                   "glossarist/errors"
  autoload :GcrPackage,               "glossarist/gcr_package"
  autoload :GcrPackageDefinition,     "glossarist/gcr_package_definition"
  autoload :GcrMetadata,              "glossarist/gcr_metadata"
  autoload :GcrStatistics,            "glossarist/gcr_statistics"
  autoload :GcrValidator,             "glossarist/gcr_validator"
  autoload :Locality,                 "glossarist/locality"
  autoload :LocalizedConcept,         "glossarist/localized_concept"
  autoload :ManagedConcept,           "glossarist/managed_concept"
  autoload :ManagedConceptCollection, "glossarist/managed_concept_collection"
  autoload :ManagedConceptData,       "glossarist/managed_concept_data"
  autoload :Mentions, "glossarist/mentions"
  autoload :NonVerbRep,               "glossarist/non_verb_rep"
  autoload :Pronunciation,            "glossarist/pronunciation"
  autoload :Proposals,                "glossarist/proposals"
  autoload :RelatedConcept,           "glossarist/related_concept"
  autoload :Rdf,                      "glossarist/rdf"
  autoload :Sts,                      "glossarist/sts"
  autoload :Transforms,               "glossarist/transforms"
  autoload :SchemaMigration,          "glossarist/schema_migration"
  autoload :UrnResolver,              "glossarist/urn_resolver"
  autoload :Units,                    "glossarist/units"
  autoload :Utilities,                "glossarist/utilities"
  autoload :Validation,               "glossarist/validation"
  autoload :RegisterData,             "glossarist/register_data"
  autoload :Section,                  "glossarist/section"
  autoload :DatasetRegister,          "glossarist/dataset_register"
  autoload :ValidationResult,         "glossarist/validation_result"
  autoload :V1,                       "glossarist/v1"
  autoload :V2,                       "glossarist/v2"
  autoload :V3,                       "glossarist/v3"
  autoload :VERSION,                  "glossarist/version"
  autoload :GlossaryDefinition,       "glossarist/glossary_definition"
  autoload :GlossaryStore,            "glossarist/glossary_store"
  autoload :Tasks,                    "glossarist/tasks"
  autoload :Validators,               "glossarist/validators"

  LANG_CODES = %w[eng ara deu fra spa ita jpn kor pol por srp swe zho rus fin
                  dan nld msa nob nno].freeze

  # @deprecated Use NonConceptEntity. Removed in next minor release.
  def self.const_missing(name)
    case name
    when :NonVerbalEntity
      Diagnostics.warn(
        code: "GLOSSARIST_DEPRECATED_CONSTANT",
        message: "[glossarist] Glossarist::NonVerbalEntity is deprecated; " \
                 "use Glossarist::NonConceptEntity instead.",
      )
      NonConceptEntity
    when :SharedNonVerbalEntity
      Diagnostics.warn(
        code: "GLOSSARIST_DEPRECATED_CONSTANT",
        message: "[glossarist] Glossarist::SharedNonVerbalEntity is deprecated; " \
                 "use Glossarist::SharedNonConceptEntity instead.",
      )
      SharedNonConceptEntity
    else
      super
    end
  end

  # Precono provider API: the frozen glossarist profile fragment and its
  # declared channels. A host aggregates them into a Precono::Registry.
  def self.precono_profile
    Diagnostics.profile
  end

  def self.precono_channels
    Diagnostics.channels
  end

  # Parse all {{kind:target}} mentions in text. Returns an array of
  # segments (text + mention objects) per concept-model inline-mentions spec.
  # @see Glossarist::Mentions::Parser.parse
  def self.parse_mentions(text)
    Mentions::Parser.parse(text)
  end

  SCHEMA_VERSION = "3"
  V3_SCHEMA_VERSION = "3"

  def self.configure
    config = Glossarist::Config.instance

    yield(config) if block_given?
  end

  # Publish global read-only state for worker Ractors (Context
  # architecture): global read-only content is shared as frozen
  # shareable snapshots; mutable context (Glossarist::Config,
  # Glossarist::UrnResolver) stays per-Ractor.
  #
  # Call from the main Ractor after loading the gem and before spawning
  # workers; idempotent. Publishes the hyperedge lookup tables, the
  # reference extractor and validation rule registries, and, on lutaml
  # releases that provide it, each model class's Ractor state.
  def self.publish_ractor_state!
    return unless defined?(::Ractor) &&
      ::Ractor.current == ::Ractor.main

    V3::HyperedgeRegistry.publish_ractor_state!
    ReferenceExtractor.publish_ractor_state!
    Validation::Rules::Registry.publish_ractor_state!
    if defined?(::Lutaml::Model::Serializable) &&
        ::Lutaml::Model::Serializable.respond_to?(:publish_ractor_state!)
      ObjectSpace.each_object(Class)
        .select { |klass| klass < ::Lutaml::Model::Serializable }
        .each(&:publish_ractor_state!)
    end
    nil
  end
end
