# frozen_string_literal: true

require "thor"

module Glossarist
  class CLI < Thor
    autoload :UpgradeCommand, "#{__dir__}/cli/upgrade_command"
    autoload :PackageCommand,  "#{__dir__}/cli/package_command"
    autoload :ValidateCommand, "#{__dir__}/cli/validate_command"
    autoload :ImportCommand,   "#{__dir__}/cli/import_command"
    autoload :ExportCommand,   "#{__dir__}/cli/export_command"
    autoload :CompareCommand,  "#{__dir__}/cli/compare_command"
    autoload :AlignCommand,    "#{__dir__}/cli/align_command"
    autoload :UnitsImportCommand, "#{__dir__}/cli/units_import_command"
    autoload :ProposalCommand, "#{__dir__}/cli/proposal_command"
    desc "generate_latex", "Convert Concepts to Latex format"

    option :concepts_path, aliases: :p, required: true,
                           desc: "Path to yaml concepts directory"
    option :latex_concepts, aliases: :l,
                            desc: "File path having list of concepts that should be converted to LATEX format. If not provided all the concepts will be converted to the latex format"
    option :output_file, aliases: :o,
                         desc: "Output file path. By default the output will pe printed to the console"
    option :extra_attributes, aliases: :e, type: :array,
                              desc: "List of extra attributes that are not in standard Glossarist Concept model"
    def generate_latex
      assets = []

      if options[:extra_attributes]
        Glossarist.configure do |config|
          config.register_extension_attributes(options[:extra_attributes])
        end
      end

      concept_set = Glossarist::ConceptSet.new(options[:concepts_path], assets)
      latex_str = concept_set.to_latex(options[:latex_concepts])
      output_latex(latex_str)
    end

    desc "upgrade SOURCE_DIR", "Upgrade dataset to current schema version"
    option :output, aliases: :o, required: true,
                    desc: "Output directory or .gcr file path"
    option :target_version, type: :string, default: Glossarist::SchemaMigration::CURRENT_SCHEMA_VERSION,
                            desc: "Target schema version (default: current)"
    option :cross_references, type: :string,
                              desc: "Path to datasets.yml for cross-reference maps"
    option :dry_run, type: :boolean, default: false,
                     desc: "Show what would change without writing"
    def upgrade(source_dir)
      CLI::UpgradeCommand.new(source_dir, options).run
    end

    desc "package DIR", "Create a .gcr ZIP archive from a schema v1 dataset"
    option :output, aliases: :o, required: true,
                    desc: "Output .gcr file path"
    option :shortname, type: :string, required: true,
                       desc: "Machine-readable dataset ID"
    option :version, type: :string, required: true,
                     desc: "Semantic version (e.g. 1.0.0)"
    option :uri_prefix, type: :string,
                        desc: "URI namespace prefix (e.g. urn:iec:std:iec:60050)"
    option :title, type: :string, desc: "Dataset title"
    option :description, type: :string, desc: "Dataset description"
    option :owner, type: :string, desc: "Dataset owner"
    option :register_yaml, type: :string,
                           desc: "Path to register.yaml to include in package"
    option :tags, type: :array, desc: "Tags for the dataset"
    option :compiled_formats, type: :string,
                              desc: "Comma-separated compiled formats to bundle (tbx,jsonld,turtle,jsonl)"
    option :concept_uri_template, type: :string,
                                  desc: "URI template for concept URIs"
    def package(dir)
      CLI::PackageCommand.new(dir, options).run
    end

    desc "validate PATH",
         "Validate dataset directory or .gcr for schema compliance"
    option :strict, type: :boolean, default: false,
                    desc: "Treat warnings as errors"
    option :format, type: :string, default: "text",
                    enum: %w[text json yaml],
                    desc: "Output format for validation results"
    option :reference_path, type: :string,
                            desc: "Path to directory of .gcr files for cross-dataset reference validation"
    def validate(path)
      CLI::ValidateCommand.new(path, options).run
    end

    desc "import FILES...", "Import terms from STS XML files"
    option :output, aliases: :o, type: :string,
                    desc: "Output directory or .gcr file path (new dataset)"
    option :into, type: :string,
                  desc: "Path to existing dataset directory or .gcr file to merge into"
    option :shortname, type: :string,
                       desc: "Dataset shortname (required for GCR output)"
    option :version, type: :string,
                     desc: "Dataset version (required for GCR output)"
    option :title, type: :string, desc: "Dataset title"
    option :description, type: :string, desc: "Dataset description"
    option :owner, type: :string, desc: "Dataset owner"
    option :uri_prefix, type: :string, desc: "URI prefix for the dataset"
    option :on_duplicate, type: :string, default: "skip",
                          enum: %w[skip replace merge],
                          desc: "How to handle duplicate concepts (designation + domain)"
    def import(*files)
      CLI::ImportCommand.new(files, options).run
    end

    desc "import-unitsdb SOURCE", "Import units, quantities and prefixes from a unitsdb data directory"
    long_desc <<-DESC
      Ingest unitsdb data (https://github.com/unitsml/unitsdb) as first-class
      dataset concepts. SOURCE is a unitsdb data directory (holding units.yaml,
      quantities.yaml, prefixes.yaml, dimensions.yaml, unit_systems.yaml) or a
      ZIP archive of one; when omitted, the data bundled in the unitsdb gem is
      used.
    DESC
    option :output, aliases: :o, required: true,
                    desc: "Output directory or .gcr file path"
    option :shortname, type: :string,
                       desc: "Dataset shortname (required for GCR output)"
    option :version, type: :string,
                     desc: "Dataset version (required for GCR output)"
    def import_unitsdb(source = nil)
      CLI::UnitsImportCommand.new(source, options).run
    end

    desc "export PATH", "Export concepts in machine-readable formats"
    option :format, type: :string, required: true,
                    desc: "Output format(s), comma-separated (json, jsonld, turtle, tbx, jsonl, yaml)"
    option :output, aliases: :o, type: :string, required: true,
                    desc: "Output directory"
    option :shortname, type: :string,
                       desc: "Dataset shortname for concept ID prefixing"
    option :uri_prefix, type: :string,
                        desc: "URI/URN prefix for the dataset"
    option :site_url, type: :string,
                      desc: "Base URL of the glossarist site"
    option :title, type: :string,
                   desc: "Dataset title for document header"
    option :per_concept, type: :boolean, default: false,
                         desc: "Emit one file per concept (in concepts/ subdirectory)"
    option :aggregate, type: :boolean, default: nil,
                       desc: "Emit aggregate files (default: true unless --per-concept only)"
    option :validate, type: :boolean, default: false,
                      desc: "Run SHACL validation on every emitted .ttl; fail on violation"
    option :shapes, type: :string,
                    desc: "Path to SHACL shapes .ttl (default: bundled concept-model shapes)"
    option :context, type: :string,
                     desc: "Path to custom JSON-LD context (default: concept-model context)"
    def export(path)
      CLI::ExportCommand.new(path, options).run
    end

    desc "compare NEW_PATH OLD_PATH", "Compare two concept datasets"
    option :format, type: :string, default: "text",
                    enum: %w[text json yaml],
                    desc: "Output format"
    option :report, type: :string,
                    desc: "Write report to file"
    option :no_diffs, type: :boolean, default: false,
                      desc: "Skip per-concept diff computation"
    def compare(new_path, old_path)
      CLI::CompareCommand.new(new_path, old_path, options).run
    end

    desc "align-candidates DATASET_A DATASET_B",
         "Propose cross-register mapping candidates (exact_match / close_match) " \
         "between two datasets that share a designation"
    option :lang, type: :array,
                  desc: "Restrict to these language codes (default: all shared languages)"
    option :format, type: :string, default: "text",
                    enum: %w[text json yaml],
                    desc: "Output format"
    option :report, type: :string,
                    desc: "Write report to file"
    option :min_score, type: :numeric, default: 0.0,
                       desc: "Drop candidates below this score (1.0 exact label, 0.9 qualifier-folded)"
    option :exclude_ambiguous, type: :boolean, default: false,
                               desc: "Drop candidates whose label is a homonym on either side"
    option :source_a, type: :string,
                      desc: "URN prefix of DATASET_A's register; adds related_entry_b, a paste-ready related: entry for B pointing at A"
    option :source_b, type: :string,
                      desc: "URN prefix of DATASET_B's register; adds related_entry_a, a paste-ready related: entry for A pointing at B"
    def align_candidates(dataset_a, dataset_b)
      CLI::AlignCommand.new(dataset_a, dataset_b, options).run
    end

    desc "proposal ACTION [ARGS]",
         "Open or track editorial proposals as PRs (FERIN register procedure)"
    option :repo, type: :string,
                  desc: "Path to the dataset repository (local git checkout)"
    option :branch, type: :string,
                    desc: "Proposal branch name (default: proposal/<id>)"
    option :push, type: :boolean, default: false,
                  desc: "Push the proposal branch to origin"
    option :pr, type: :boolean, default: false,
                desc: "Open a GitHub pull request for the proposal branch (needs GITHUB_TOKEN)"
    option :github, type: :string,
                    desc: "GitHub repository as owner/name (default: derived from origin remote)"
    option :server, type: :string,
                    desc: "Glossarist server URL for status (default: $GLOSSARIST_SERVER_URL)"
    option :register, type: :string,
                      desc: "Filter status listing by register"
    def proposal(action, *args)
      CLI::ProposalCommand.new(action, args, options).run
    end

    desc "version", "Show Glossarist version"
    def version
      puts Glossarist::VERSION
    end

    def method_missing(*args)
      warn "No method found named: #{args[0]}"
      warn "Run with `--help` or `-h` to see available options"
      exit 1
    end

    def respond_to_missing?
      true
    end

    def self.exit_on_failure?
      true
    end

    private

    def output_latex(latex_str)
      output_file_path = options[:output_file]

      if output_file_path
        File.open(output_file_path, "w") { |file| file.puts latex_str }
      else
        puts latex_str
      end
    end
  end
end
