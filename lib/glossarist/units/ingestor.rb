# frozen_string_literal: true

require "tmpdir"
require "unitsdb"
require "unitsml"

module Glossarist
  module Units
    # Converts unitsdb data (https://github.com/unitsml/unitsdb, parsed
    # via the unitsdb gem) into glossarist dataset content.
    #
    # The source may be a unitsdb data directory (containing units.yaml,
    # quantities.yaml, prefixes.yaml, dimensions.yaml, unit_systems.yaml),
    # a ZIP archive of such a directory, or nil — meaning the data bundled
    # inside the unitsdb gem.
    #
    # #ingest produces {Unit}, {QuantityKind} and {UnitPrefix} model
    # instances (+#units+, +#quantity_kinds+, +#unit_prefixes+) and
    # {Glossarist::ManagedConcept} dataset entries (+#concepts+);
    # #write_to persists the entries as a {Glossarist::GlossaryStore}
    # dataset directory or .gcr package.
    #
    # Dataset entry conventions follow the deployed units tenant
    # (glossarist-units-tenant):
    #
    #   * concept identifier (data.id) = unitsdb short ("ampere");
    #   * the first unitsdb name per language is the preferred expression,
    #     remaining names become admitted expressions, and the canonical
    #     symbol becomes a symbol designation;
    #   * normative unitsdb references become authoritative concept
    #     sources, mirrored into every localization;
    #   * QUDT / SI Digital Framework references become exact_match
    #     relations and UCUM references close_match relations;
    #   * unit -> quantity kind links become "references" relations on
    #     the unit (the one direction the dataset carries; the inverse
    #     stays on QuantityKind#units);
    #   * units carry their unit systems as domains, quantities their
    #     quantity type ("base"/"derived"), prefixes a "prefix" domain;
    #   * concept status and entry status are "valid".
    class Ingestor
      DEFAULT_LANG_MAP = { "en" => "eng", "fr" => "fra" }.freeze

      EXACT_MATCH_AUTHORITIES = %w[qudt si-digital-framework].freeze
      NOTATION_AUTHORITIES = %w[ucum].freeze

      PREFIX_DOMAIN = "prefix"

      attr_reader :units, :quantity_kinds, :unit_prefixes

      # @param source [String, nil] unitsdb data directory, ZIP archive
      #   path, or nil for the data bundled in the unitsdb gem
      # @param lang_map [Hash] unitsdb 2-letter language codes mapped to
      #   ISO 639-3 codes; unmapped codes pass through unchanged
      def initialize(source = nil, lang_map: DEFAULT_LANG_MAP)
        @source = source
        @lang_map = lang_map
      end

      def ingest
        @database = load_database
        build_models
        build_concepts
        self
      end

      def concepts
        @concepts ||= []
      end

      def each_concept(&)
        concepts.each(&)
      end

      # @param path [String] output dataset directory or .gcr path
      # @param shortname [String, nil] required for .gcr output
      # @param version [String, nil] required for .gcr output
      def write_to(path, shortname: nil, version: nil)
        if path.end_with?(".gcr")
          write_gcr(path, shortname, version)
        else
          write_dataset(path)
        end
      end

      private

      def load_database
        if @source.nil?
          Unitsdb::Database.from_db(bundled_data_dir)
        elsif File.directory?(@source)
          Unitsdb::Database.from_db(@source)
        elsif File.file?(@source) && @source.end_with?(".zip")
          database_from_zip
        else
          raise ArgumentError,
                "unitsdb source not found " \
                "(expected a data directory or .zip archive): #{@source}"
        end
      end

      def bundled_data_dir
        File.join(Gem::Specification.find_by_name("unitsdb").gem_dir, "data")
      rescue Gem::LoadError
        raise ArgumentError, "the unitsdb gem is not available"
      end

      def database_from_zip
        Dir.mktmpdir("glossarist-unitsdb") do |dir|
          extract_zip(dir)
          Unitsdb::Database.from_db(database_dir_within(dir))
        end
      end

      # rubyzip 3 does its own zip-slip guard: entries whose archive path
      # escapes the destination directory are skipped with a warning.
      def extract_zip(dir)
        require "zip"
        Zip::File.open(@source) do |zip|
          zip.each do |entry|
            next unless entry.file?

            entry.extract(destination_directory: dir,
                          create_parent_directories: true)
          end
        end
      end

      def database_dir_within(dir)
        files = Unitsdb::Database::Loader::REQUIRED_DATABASE_FILES.values
        return dir if files.all? { |name| File.exist?(File.join(dir, name)) }

        child = Dir.children(dir).find do |name|
          path = File.join(dir, name)
          File.directory?(path) &&
            files.all? { |file| File.exist?(File.join(path, file)) }
        end
        return File.join(dir, child) if child

        raise ArgumentError,
              "no unitsdb database (#{files.join(', ')}) in #{@source}"
      end

      # ── model building ──

      def build_models
        @quantity_short_by_nist = index_shorts_by_nist(@database.quantities)
        @dimension_id_by_nist = index_unitsml_by_nist(@database.dimensions)
        @raw_units_by_short = {}
        @units = @database.units.map do |raw|
          @raw_units_by_short[raw.short] = raw
          build_unit(raw)
        end
        @quantity_kinds = @database.quantities.map { |raw| build_quantity_kind(raw) }
        @unit_prefixes = @database.prefixes.map { |raw| build_unit_prefix(raw) }
        link_quantities_to_units
      end

      def index_shorts_by_nist(entities)
        entities.each_with_object({}) do |entity, hash|
          nist = identifier_of(entity, "nist")
          hash[nist] = entity.short if nist && entity.short
        end
      end

      def index_unitsml_by_nist(entities)
        entities.each_with_object({}) do |entity, hash|
          nist = identifier_of(entity, "nist")
          unitsml = identifier_of(entity, "unitsml")
          hash[nist] = unitsml if nist && unitsml
        end
      end

      def identifier_of(entity, type)
        Array(entity.identifiers).find { |id| id.type == type }&.id
      end

      def build_unit(raw)
        Unit.new(
          id: identifier_of(raw, "unitsml") || raw.short,
          short: raw.short,
          name: primary_names(raw.names),
          alt_names: alternate_names(raw.names),
          symbol: Array(raw.symbols).first&.unicode,
          notations: notations_of(raw),
          exact_matches: matches_of(raw),
          systems: Array(raw.unit_system_reference).map(&:id),
          quantity_kinds: Array(raw.quantity_references).map do |ref|
            ConceptRef.new(id: @quantity_short_by_nist.fetch(ref.id, ref.id))
          end,
          dimension: dimension_of(raw),
          root: raw.root,
          unitsml_expression: unitsml_expression_for(raw),
          references: authoritative_sources(raw),
        )
      end

      # unitsdb carries no UnitsML expression, so derive unitsml(<short>)
      # (the unitsdb short name is a valid Unitsml expression for every
      # current unit) and leave it absent when the grammar rejects it.
      def unitsml_expression_for(raw)
        expression = "unitsml(#{raw.short})"
        Unitsml.parse(expression)
        expression
      rescue StandardError
        nil
      end

      def build_quantity_kind(raw)
        QuantityKind.new(
          id: identifier_of(raw, "unitsml") || raw.short,
          short: raw.short,
          name: primary_names(raw.names),
          alt_names: alternate_names(raw.names),
          notations: notations_of(raw),
          exact_matches: matches_of(raw),
          quantity_type: raw.quantity_type,
          dimension: dimension_of(raw),
          references: authoritative_sources(raw),
        )
      end

      def build_unit_prefix(raw)
        UnitPrefix.new(
          id: identifier_of(raw, "unitsml") || raw.short,
          short: raw.short,
          name: primary_names(raw.names),
          alt_names: alternate_names(raw.names),
          symbol: Array(raw.symbols).first&.unicode,
          notations: notations_of(raw),
          base: raw.base,
          power: raw.power,
          references: authoritative_sources(raw),
        )
      end

      # Inverse of Unit#quantity_kinds: every quantity kind gets the
      # units that measure it (concept-model QuantityKind#units).
      def link_quantities_to_units
        kinds_by_short = @quantity_kinds.each_with_object({}) do |kind, hash|
          hash[kind.short] = kind if kind.short
        end

        @units.each do |unit|
          Array(unit.quantity_kinds).each do |ref|
            kind = kinds_by_short[ref.id]
            kind&.units = Array(kind&.units) + [ConceptRef.new(id: unit.short)]
          end
        end
      end

      # ── shared field builders ──

      # Ordered { lang => [names] } — the first name per language is the
      # primary designation, the rest are alternates.
      def names_by_lang(names)
        Array(names).each_with_object({}) do |name, hash|
          lang = @lang_map.fetch(name.lang, name.lang)
          (hash[lang] ||= []) << name.value
        end
      end

      def primary_names(names)
        names_by_lang(names).transform_values(&:first)
      end

      def alternate_names(names)
        alts = names_by_lang(names)
          .transform_values { |list| list.drop(1) }
          .delete_if { |_lang, list| list.empty? }
        alts.empty? ? nil : alts
      end

      def notations_of(raw)
        Array(raw.identifiers).map(&:id) +
          external_refs(raw, *NOTATION_AUTHORITIES).map(&:uri)
      end

      def matches_of(raw)
        external_refs(raw, *EXACT_MATCH_AUTHORITIES).map(&:uri)
      end

      def external_refs(raw, *authorities)
        Array(raw.references)
          .select { |ref| authorities.include?(ref.authority) }
      end

      def dimension_of(raw)
        ref = raw.dimension_reference
        ref && @dimension_id_by_nist.fetch(ref.id, ref.id)
      end

      # Normative unitsdb references become authoritative glossarist
      # concept sources; informative ones surface as exact/close matches
      # and notations instead (the glossarist source-type enum has no
      # "informative").
      def authoritative_sources(raw)
        Array(raw.references)
          .select { |ref| ref.type == "normative" }
          .map { |ref| source_of(ref) }
      end

      def source_of(ref)
        ConceptSource.new(
          type: "authoritative",
          origin: Citation.new(
            ref: Citation::Ref.new(source: ref.authority, id: ref.uri),
          ),
        )
      end

      # ── concept building ──

      def build_concepts
        @concepts = []
        @units.each { |unit| @concepts << unit_concept(unit) }
        @quantity_kinds.each { |kind| @concepts << quantity_concept(kind) }
        @unit_prefixes.each { |prefix| @concepts << prefix_concept(prefix) }
      end

      def unit_concept(unit)
        concept = base_concept(unit)
        concept.data.domains = Array(unit.systems).map do |system|
          ConceptReference.domain(system)
        end
        concept.related = unit_related(unit, @raw_units_by_short[unit.short])
        concept
      end

      def quantity_concept(kind)
        concept = base_concept(kind)
        concept.data.domains = [kind.quantity_type].compact.map do |type|
          ConceptReference.domain(type)
        end
        concept
      end

      def prefix_concept(prefix)
        concept = base_concept(prefix)
        concept.data.domains = [ConceptReference.domain(PREFIX_DOMAIN)]
        concept
      end

      def base_concept(model)
        concept = ManagedConcept.new(data: { id: model.short })
        concept.status = "valid"
        concept.sources = model.references
        add_localizations(concept, model)
        concept
      end

      def add_localizations(concept, model)
        langs = (model.name || {}).keys + (model.alt_names || {}).keys
        langs.uniq.each { |lang| concept.add_l10n(localized_concept(model, lang)) }
      end

      # Built via of_yaml (the TermMapper pattern): attribute-assignment
      # on a default-initialized ConceptData is skipped by lutaml's
      # defaults-tracking serialization.
      def localized_concept(model, lang)
        LocalizedConcept.of_yaml(
          "data" => {
            "language_code" => lang,
            "entry_status" => "valid",
            "terms" => designation_hashes(model, lang),
            "sources" => Array(model.references).map(&:to_hash),
          },
        )
      end

      def designation_hashes(model, lang)
        terms = []
        if (preferred = (model.name || {})[lang])
          terms << designation_hash("expression", preferred, "preferred")
        end
        Array((model.alt_names || {})[lang]).each do |value|
          terms << designation_hash("expression", value, "admitted")
        end
        terms << designation_hash("symbol", model.symbol, "preferred") if model.symbol
        terms
      end

      def designation_hash(type, designation, normative_status)
        { "type" => type, "designation" => designation,
          "normative_status" => normative_status }
      end

      def unit_related(unit, raw)
        quantity_edges(unit) +
          match_edges(raw, "exact_match", EXACT_MATCH_AUTHORITIES) +
          match_edges(raw, "close_match", NOTATION_AUTHORITIES)
      end

      def quantity_edges(unit)
        Array(unit.quantity_kinds).map do |ref|
          RelatedConcept.new(
            type: "references", ref: ConceptRef.new(id: ref.id),
          )
        end
      end

      def match_edges(raw, type, authorities)
        external_refs(raw, *authorities).map do |ref|
          RelatedConcept.new(
            type: type,
            ref: ConceptRef.new(source: ref.authority, id: ref.uri),
          )
        end
      end

      # ── output ──

      def write_dataset(path)
        FileUtils.mkdir_p(path)
        store = GlossaryStore.new
        concepts.each { |concept| store.add_concept(concept) }
        store.save_directory(path)
      end

      def write_gcr(path, shortname, version)
        unless shortname && version
          raise ArgumentError, "shortname and version are required for GCR output"
        end

        Dir.mktmpdir("glossarist-units-import") do |dir|
          write_dataset(dir)
          GC.start
          tmp_gcr = "#{path}.tmp.#{Process.pid}"
          begin
            GcrPackage.create_from_directory(
              dir, output: tmp_gcr, shortname: shortname, version: version
            )
            FileUtils.rm_f(path)
            FileUtils.mv(tmp_gcr, path)
          ensure
            FileUtils.rm_f(tmp_gcr)
          end
        end
      end
    end
  end
end
