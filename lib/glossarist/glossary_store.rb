# frozen_string_literal: true

module Glossarist
  class GlossaryStore
    attr_reader :package, :localized_concepts_dir_name

    def initialize
      @package = nil
      @concept_document_class = V3::ConceptDocument
      @v1_concepts = nil
      @localized_concepts_dir_name = nil
      @dataset_path = nil
      @figures = nil
      @tables = nil
      @formulas = nil
    end

    # ── Load ──

    def load_directory(path, format: nil)
      @dataset_path = File.expand_path(path)
      if v1_dataset?(path)
        load_v1_fallback(path)
        return self
      end

      if legacy_managed_layout?(path)
        load_legacy_managed(path)
        return self
      end

      if grouped_at_root?(path)
        load_grouped_at_root(path)
        return self
      end

      metadata = load_metadata_from_directory(path)
      @concept_document_class = resolve_concept_document_class(metadata)

      definition = GcrPackageDefinition.definition(
        concept_document_class: @concept_document_class,
      )
      @package = Lutaml::Store::PackageStore.load(
        definition, path, transport: :directory, format: format
      )

      apply_metadata(metadata)
      self
    end

    def load_zip(path, format: nil)
      @dataset_path = File.expand_path(path)
      metadata = load_metadata_from_zip(path)
      @concept_document_class = resolve_concept_document_class(metadata)

      definition = GcrPackageDefinition.definition(
        concept_document_class: @concept_document_class,
      )
      @package = Lutaml::Store::PackageStore.load(
        definition, path, transport: :zip, format: format
      )

      apply_metadata(metadata)
      self
    end

    def load(path, format: nil)
      ext = File.extname(path).downcase
      if [".gcr", ".zip"].include?(ext)
        load_zip(path, format: format)
      else
        load_directory(path, format: format)
      end
    end

    # ── Save ──

    def save_directory(path, format: nil, formats: {})
      @package.save(path, transport: :directory, format: format,
                          formats: formats)
      # Persist per-file hyperedges alongside concepts. The relations/
      # subdirectory mirrors the load path (relations/<comp-id>/<slug>.yaml).
      save_relations(File.join(path, "relations")) if @relations && !@relations.empty?
    end

    def save_zip(path, format: nil, formats: {})
      @package.save(path, transport: :zip, format: format, formats: formats)
      # ZIP transport doesn't expose a writable filesystem path here —
      # callers persisting to ZIP must use #save_relations separately
      # against a staging dir before zipping. Documented limitation.
    end

    # Persist all loaded relations to the per-file store under `dir`.
    # Each hyperedge becomes relations/<comp-id>/<slug>.yaml (one file
    # per hyperedge, per concept-model per-file format).
    def save_relations(dir)
      return if @relations.nil? || @relations.empty?

      V3::HyperedgeWriter.write_all(@relations, dir)
    end

    # Add a hyperedge to the in-memory list AND persist it immediately
    # to its per-file location under <dataset_path>/relations/.
    # Returns the written file path (or nil if dataset has no path).
    def add_relation(hyperedge)
      (@relations ||= []) << hyperedge
      return nil unless @dataset_path

      relations_dir = File.join(@dataset_path, "relations")
      V3::HyperedgeWriter.write(hyperedge, relations_dir)
    end

    # Remove a hyperedge. Caller-supplied predicate selects which to
    # remove. The per-file storage is NOT modified by this method —
    # use #delete_relation_file to remove a single file.
    def remove_relations_if(&)
      @relations&.reject!(&)
    end

    # ── Concepts ──

    def concepts
      return @v1_concepts if @v1_concepts

      @package.models_for(@concept_document_class).map(&:to_managed_concept)
    end

    def each_concept(&block)
      return enum_for(:each_concept) unless block

      if @v1_concepts
        @v1_concepts.each(&block)
      else
        @package.models_for(@concept_document_class).each do |doc|
          yield doc.to_managed_concept
        end
      end
    end

    def concept(uuid)
      doc = @package.fetch_model(@concept_document_class, uuid)
      doc&.to_managed_concept
    end

    def add_concept(managed_concept)
      ensure_package
      doc = @concept_document_class.from_managed_concept(managed_concept)
      doc.id = managed_concept.uuid
      @package.add_model(doc)
    end

    def remove_concept(uuid)
      @package.remove_model(@concept_document_class, uuid)
    end

    def concept_count
      @package.model_count(@concept_document_class)
    end

    def concept_exists?(uuid)
      @package.model_exists?(@concept_document_class, uuid)
    end

    # ── Metadata ──

    def metadata
      @package&.metadata
    end

    def metadata=(value)
      ensure_package
      @package.metadata = value
    end

    # ── Register Data ──

    def register_data
      @package.models_for(RegisterData).first
    end

    def register_data=(value)
      ensure_package
      existing = register_data
      @package.remove_model(RegisterData, existing.key) if existing
      @package.add_model(value)
    end

    # ── Bibliography ──

    def bibliography
      @package.models_for(BibliographyData).first
    end

    def bibliography=(value)
      ensure_package
      existing = bibliography
      @package.remove_model(BibliographyData, existing.shortname) if existing
      @package.add_model(value)
    end

    # ── Images ──

    def image(path)
      @package.asset(path)
    end

    def add_image(path, content)
      ensure_package
      @package.add_asset(path, content)
    end

    def image_paths
      @package.asset_paths.select { |p| p.start_with?("images/") }
    end

    # ── Dataset-level non-verbal entities ──
    #
    # Loaded lazily from the dataset's figures/, tables/, formulas/
    # subdirectories. Each YAML file is parsed as the corresponding model
    # (Figure, Table, Formula). The entities are referenced from
    # ManagedConceptData via FigureReference/TableReference/FormulaReference
    # but live as standalone shared entities at the dataset level.
    # Wired into ConceptToGlossTransform via the figures:/tables:/formulas:
    # kwargs on transform_document.

    def figures
      @figures ||= load_dataset_entities("figures", Figure)
    end

    def tables
      @tables ||= load_dataset_entities("tables", Table)
    end

    def formulas
      @formulas ||= load_dataset_entities("formulas", Formula)
    end

    # Per-file n-ary relations (PartitiveHyperedge, GenericHyperedge)
    # discovered under `relations/<comprehensive-id>/<criterion-slug>.yaml`.
    # Returns a flat Array<AbstractHyperedge>; use #relations_for to
    # filter by comprehensive id. Empty when the dataset has no
    # relations/ directory (V1/V2 datasets, or V3 datasets that only
    # carry concepts).
    def relations
      @relations ||= load_relations
    end

    # Relations whose comprehensive concept matches `qualified_id`
    # (e.g. "VIM:112-02-09"). Accepts either a qualified-id string or
    # a ConceptRef — the lookup goes through ConceptRef.qualified_id.
    def relations_for(qualified_id_or_ref)
      target = if qualified_id_or_ref.is_a?(Glossarist::ConceptRef)
                 Glossarist::ConceptRef.qualified_id(qualified_id_or_ref)
               else
                 qualified_id_or_ref.to_s
               end
      relations.select do |rel|
        Glossarist::ConceptRef.qualified_id(rel.comprehensive) == target
      end
    end

    # ── Stats ──

    def stats
      @package&.stats
    end

    # ── Convenience ──

    def build_metadata(shortname:, version:, **opts)
      GcrMetadata.from_concepts(concepts, register_data: register_data, options: {
                                  shortname: shortname,
                                  version: version,
                                  **opts,
                                })
    end

    private

    def ensure_package
      return if @package

      definition = GcrPackageDefinition.definition(
        concept_document_class: @concept_document_class,
      )
      @package = Lutaml::Store::PackageStore.new(definition)
    end

    # Scans `{dataset_path}/{subdir}/*.{yaml,yml}` and parses each file as
    # the given model class. Returns [] when the directory doesn't exist
    # (e.g., datasets that don't carry this entity kind) — absent directory
    # is not an error, just an empty collection.
    def load_dataset_entities(subdir, klass)
      return [] unless @dataset_path

      dir = File.join(@dataset_path, subdir)
      return [] unless File.directory?(dir)

      Dir.glob(File.join(dir, "*.{yaml,yml}")).filter_map do |path|
        klass.from_file(path)
      end
    end

    # Loads per-file n-ary relations via V3::RelationLoader. Returns a
    # flat Array<AbstractHyperedge>. Empty when no relations/
    # directory exists. The loader handles V1/V2 datasets gracefully
    # (no relations directory → empty).
    def load_relations
      return [] unless @dataset_path

      relations_dir = File.join(@dataset_path, "relations")
      return [] unless File.directory?(relations_dir)

      V3::RelationLoader.load_all(relations_dir).values.flatten
    end

    def resolve_concept_document_class(metadata)
      version = metadata&.schema_version.to_s
      ConceptDocument.for_version(version)
    end

    def load_metadata_from_directory(path)
      file_path = File.join(path, "metadata.yaml")
      return nil unless File.exist?(file_path)

      GcrMetadata.from_yaml(File.read(file_path, encoding: "utf-8"))
    end

    def load_metadata_from_zip(path)
      Zip::File.open(path) do |zf|
        entry = zf.find_entry("metadata.yaml")
        return nil unless entry

        GcrMetadata.from_yaml(entry.get_input_stream.read)
      end
    end

    def apply_metadata(metadata)
      @package.metadata = metadata if metadata && @package
    end

    def load_v1_fallback(path)
      concepts_dir = File.join(path, "concepts")
      files = Dir.glob(File.join(concepts_dir, "*.yaml"))
      @v1_concepts = files.filter_map do |file|
        v1 = V1::Concept.from_file(file)
        v1&.to_managed_concept
      end
    end

    # Directory holding the split concept/ + localized_concept/ layout:
    # the dataset root, or its concepts/ directory (the layout
    # glossarist-data-iev uses). nil when the dataset is not split.
    def split_layout_root(path)
      concepts = File.join(path, "concepts")
      if File.directory?(concepts)
        return split_concept_files?(concepts) ? concepts : nil
      end

      path if split_concept_files?(path)
    end

    def split_concept_files?(dir)
      Dir.glob(File.join(dir, "concept", "*.yaml")).any?
    end

    def legacy_managed_layout?(path)
      !split_layout_root(path).nil?
    end

    def load_legacy_managed(path)
      root = split_layout_root(path)
      concept_dir = File.join(root, "concept")
      lc_dir = find_localized_concepts_dir(root)
      lc_index = build_lc_index(lc_dir) if lc_dir

      @v1_concepts = []
      Dir.glob(File.join(concept_dir, "*.yaml")).each do |f|
        raw = File.read(f, encoding: "utf-8")
        version = detect_version(raw)
        doc_class = ConceptDocument.for_version(version)
        doc = doc_class.from_yamls(raw)
        mc = doc.concept
        next unless mc&.data&.id

        load_legacy_localizations(mc, lc_index, version) if lc_index
        @v1_concepts << mc
      rescue Psych::SyntaxError => e
        raise Errors::ParseError.new(filename: f, line: e.line)
      rescue Lutaml::Model::InvalidFormatError => e
        # A file whose stream parses to nothing is skipped, not fatal:
        # lutaml-model raises for fully-invalid streams so the collection
        # can keep loading the rest of the dataset.
        Diagnostics.warn(
          code: "GLOSSARIST_FILE_UNPARSEABLE",
          message: "Skipping unparseable concept file #{f}: #{e.message[0, 80]}",
          metadata: { "glossarist.file" => f.to_s },
        )
        next
      rescue Encoding::InvalidByteSequenceError => e
        raise Errors::LoadError.new(path: f, reason: e.message)
      end
      load_grouped_beside_split(root) if File.basename(root) == "concepts"
    end

    # Grouped concepts/*.yaml files next to the split directories. A
    # grouped file for an id the split layout already provides is a
    # duplicate: the split files win and the file is reported, not
    # loaded. Any other grouped file is loaded as usual.
    def load_grouped_beside_split(root)
      known = @v1_concepts.to_set { |mc| mc.data.id.to_s }
      duplicates = []
      Dir.glob(File.join(root, "*.yaml")).each do |f|
        mc = read_grouped_concept(f)
        next unless mc

        if known.include?(mc.data.id.to_s)
          duplicates << File.basename(f)
        else
          known << mc.data.id.to_s
          @v1_concepts << mc
        end
      end
      return if duplicates.empty?

      Diagnostics.warn(
        code: "GLOSSARIST_DUPLICATE_GROUPED_FILE",
        message: "glossarist: ignored #{duplicates.length} grouped file(s) " \
                 "duplicating concept/ + localized_concept/ entries: " \
                 "#{duplicates.join(', ')}",
        metadata: { "glossarist.file" => duplicates.join(", ") },
      )
    end

    def load_legacy_localizations(managed_concept, lc_index, version = "3")
      l10n_class = case version.to_s
                   when "2" then V2::LocalizedConcept
                   when "3" then V3::LocalizedConcept
                   else LocalizedConcept
                   end
      lc_map = managed_concept.data.localized_concepts || {}
      lc_map.each_value do |uuid|
        lc_file = lc_index[uuid]
        unless lc_file
          raise Errors::LoadError.new(path: lc_file,
                                      reason: "Referenced localization #{uuid} not found")
        end

        l10n = l10n_class.from_yaml(File.read(lc_file, encoding: "utf-8"))
        l10n.uuid = uuid
        managed_concept.add_localization(l10n)
      rescue Errors::LoadError
        raise
      rescue Psych::SyntaxError => e
        raise Errors::ParseError.new(filename: lc_file, line: e.line)
      rescue Errno::ENOENT
        raise Errors::LoadError.new(path: lc_file, reason: "File not found")
      rescue Errno::EACCES
        raise Errors::LoadError.new(path: lc_file, reason: "Permission denied")
      end
    end

    def find_localized_concepts_dir(path)
      %w[localized_concept localized-concept].each do |name|
        d = File.join(path, name)
        if File.directory?(d)
          @localized_concepts_dir_name = name
          return d
        end
      end
      nil
    end

    def build_lc_index(lc_dir)
      Dir.glob(File.join(lc_dir, "*.{yaml,yml}"))
        .to_h { |f| [File.basename(f, ".*"), f] }
    end

    def grouped_at_root?(path)
      return false if File.directory?(File.join(path, "concepts"))
      return false if File.directory?(File.join(path, "concept"))

      Dir.glob(File.join(path, "*.yaml")).any? do |f|
        raw = File.read(f, encoding: "utf-8")
        hash = YAML.safe_load(raw, permitted_classes: [Date, Time])
        hash.is_a?(Hash) && hash.key?("data") && hash["data"].is_a?(Hash) &&
          hash["data"].key?("identifier")
      rescue Psych::SyntaxError, Encoding::InvalidByteSequenceError
        false
      end
    end

    def load_grouped_at_root(path)
      @v1_concepts = Dir.glob(File.join(path, "*.yaml")).filter_map do |f|
        read_grouped_concept(f)
      end
    end

    # Parses one grouped (multi-document) concept file into a
    # ManagedConcept with its localizations; nil when it has no id.
    def read_grouped_concept(file)
      raw = File.read(file, encoding: "utf-8")
      doc_class = ConceptDocument.for_version(detect_version(raw))
      doc = doc_class.from_yamls(raw)
      mc = doc.concept
      return unless mc&.data&.id

      Array(doc.localizations).each { |l10n| mc.add_localization(l10n) }
      mc
    rescue Psych::SyntaxError => e
      raise Errors::ParseError.new(filename: file, line: e.line)
    rescue Lutaml::Model::InvalidFormatError => e
      raise Errors::ParseError.new(filename: file, message: e.message)
    rescue Encoding::InvalidByteSequenceError => e
      raise Errors::LoadError.new(path: file, reason: e.message)
    end

    def detect_version(raw)
      if (m = raw.match(/^schema_version:\s*['"]?v?(\d)/))
        m[1]
      else
        "2"
      end
    end

    def v1_dataset?(path)
      concepts_dir = File.join(path, "concepts")
      return false unless File.directory?(concepts_dir)

      metadata_file = File.join(path, "metadata.yaml")
      concept_subdir = File.join(concepts_dir, "concept")
      return false if File.exist?(metadata_file) || File.directory?(concept_subdir)

      sample = Dir.glob(File.join(concepts_dir, "*.yaml")).first
      return false unless sample

      raw = File.read(sample, encoding: "utf-8")
      hash = YAML.safe_load(raw, permitted_classes: [Date, Time])
      hash.is_a?(Hash) && hash.key?("termid")
    rescue Psych::SyntaxError, Encoding::InvalidByteSequenceError
      false
    end
  end
end
