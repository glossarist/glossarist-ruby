# frozen_string_literal: true

require "set"

module Glossarist
  class ReferenceExtractor
    @identifier_resolvers = []
    @patterns = []

    IdentifierResolver = Struct.new(:prefix, :resolver, keyword_init: true)
    Pattern = Struct.new(:name, :regex, :resolver, keyword_init: true)

    class << self
      def register_identifier_resolver(prefix, &resolver)
        @identifier_resolvers << IdentifierResolver.new(prefix: prefix,
                                                        resolver: resolver)
        @published_snapshot = nil
      end

      def register_pattern(name:, regex:, &resolver)
        @patterns << Pattern.new(name: name, regex: regex, resolver: resolver)
        @published_snapshot = nil
      end

      def patterns
        snapshot = @published_snapshot
        return snapshot[:patterns] if snapshot

        @patterns.dup
      end

      def identifier_resolvers
        snapshot = @published_snapshot
        return snapshot[:identifier_resolvers] if snapshot

        @identifier_resolvers.dup
      end

      # Publish the registered patterns and resolvers as global read-only
      # content (Context architecture): a frozen shareable snapshot that
      # workers read instead of the main-owned registry arrays. Main
      # Ractor only; idempotent.
      def publish_ractor_state!
        return unless defined?(::Ractor) &&
          ::Ractor.current == ::Ractor.main

        @published_snapshot = ::Ractor.make_shareable(
          {
            patterns: @patterns.dup,
            identifier_resolvers: @identifier_resolvers.dup,
          },
        )
        nil
      end
    end

    def extract_from_text(text)
      return [] unless text.is_a?(String)

      refs = []
      self.class.patterns.each do |pattern|
        text.scan(pattern.regex).each do |captures|
          captures = [captures] unless captures.is_a?(Array)
          ref = pattern.resolver.call(self, *captures)
          refs << ref if ref
        end
      end
      deduplicate(refs)
    end

    def extract_from_localized(lc_hash)
      gather_texts(lc_hash).flat_map { |t| extract_from_text(t) }
    end

    def extract_from_concept_hash(concept_hash)
      LANG_CODES.flat_map do |lang|
        next [] unless concept_hash[lang].is_a?(Hash)

        extract_from_localized(concept_hash[lang])
      end
    end

    def extract_from_managed_concept(concept)
      concept.localizations.flat_map do |l10n|
        extract_from_localized_concept(l10n)
      end
    end

    def extract_from_localized_concept(l10n)
      l10n.text_content.flat_map { |t| extract_from_text(t) }
    end

    # Unified concept mention dispatcher.
    # Content is the text inside {{...}}.
    def resolve_mention(content)
      content = content.strip

      if content.include?(",")
        parts = content.split(",", 2)
        identifier = parts[0].strip
        display = parts[1].strip
        resolve_by_identifier(identifier, display)
      else
        resolve_by_identifier(content, nil)
      end
    end

    def resolve_by_identifier(identifier, display)
      # Check registered identifier resolvers (built-in + custom)
      self.class.identifier_resolvers.each do |ir|
        next unless identifier.start_with?(ir.prefix)

        return ir.resolver.call(self, identifier, display)
      end

      case identifier
      when /\A\d[\d.-]*\z/
        resolve_local(display || identifier, identifier)
      else
        resolve_designation(identifier, display)
      end
    end

    def resolve_local(term, concept_id)
      ConceptReference.new(
        term: term.strip,
        concept_id: concept_id.strip,
        source: nil,
        ref_type: "local",
      )
    end

    def resolve_designation(text, display)
      ConceptReference.new(
        term: display || text,
        concept_id: nil,
        source: nil,
        ref_type: "designation",
      )
    end

    def resolve_cite_key(identifier, display)
      cleaned = identifier.delete_prefix("cite:").strip
      return nil if cleaned.empty?

      if cleaned.start_with?('"') && cleaned.end_with?('"') && cleaned.length >= 2
        cleaned = cleaned[1..-2].gsub('""', '"')
      end

      ConceptReference.new(
        concept_id: cleaned,
        source: nil,
        term: display || cleaned,
        ref_type: "cite",
      )
    end

    def resolve_iec_urn(urn, display)
      concept_id = extract_iec_concept_id(urn)

      ConceptReference.new(
        term: display || "",
        concept_id: concept_id,
        source: "urn:iec:std:iec:60050",
        ref_type: "urn",
      )
    end

    def resolve_iso_urn(urn, display)
      if (m = urn.match(/\Aurn:iso:std:iso:(\d+)(?::(.*))?\z/))
        term_id = extract_term_id_from_urn_tail(m[2])
        ConceptReference.new(
          term: display || "",
          concept_id: term_id,
          source: "urn:iso:std:iso:#{m[1]}",
          ref_type: "urn",
        )
      end
    end

    def resolve_generic_urn(urn, display)
      ConceptReference.new(
        term: display || "",
        concept_id: nil,
        source: urn,
        ref_type: "urn",
      )
    end

    LANG_CODES = Glossarist::LANG_CODES

    # Extract asset references from model attributes (NonVerbRep, GraphicalSymbol).
    def extract_asset_refs_from_concept(concept)
      refs = []

      concept.localizations.each do |l10n|
        Array(l10n.non_verb_rep).each do |nvr|
          next unless nvr.is_a?(NonVerbRep)

          Array(nvr.images).each do |image|
            next unless image.is_a?(FigureImage)
            next if image.src.nil? || image.src.strip.empty?

            refs << AssetReference.new(path: image.src.strip)
          end
        end

        (l10n.data&.terms || []).each do |term|
          if term.is_a?(Designation::GraphicalSymbol) && term.image && !term.image.strip.empty?
            refs << AssetReference.new(path: term.image.strip)
          end
        end
      end

      refs
    end

    # Extract bibliographic xrefs from model-level source citations.
    def extract_bib_refs_from_concept(concept)
      refs = []
      concept.localizations.each do |l10n|
        l10n.all_sources.each do |source|
          origin = source.origin
          next unless origin

          ref = origin.ref
          next unless ref

          source_text = ref.source
          if source_text && !source_text.strip.empty?
            refs << BibliographicReference.new(anchor: source_text)
          end

          next unless ref.source && ref.id

          key = "#{ref.source} #{ref.id}"
          refs << BibliographicReference.new(anchor: key)
          refs << BibliographicReference.new(anchor: ref.id.to_s)
        end
      end
      refs
    end

    # Extract all reference types from a managed concept.
    def extract_all_from_managed_concept(concept)
      concept_refs = extract_from_managed_concept(concept)
      asset_refs = extract_asset_refs_from_concept(concept)
      concept_refs + asset_refs
    end

    # AsciiDoc cross-reference: <<target>> or <<target, caption>>
    #
    # PROMPT-NOW P2: the `<<...,...>>` syntax has been overloaded for
    # three different uses, only one of which is legitimate (non-concept
    # entity xrefs). The other two (bibliography lookup, concept
    # citation) bypass the unified resolution cascade.
    #
    # Behavior on encounter:
    #   1. Emit a deprecation warning via Ruby's Warning module.
    #   2. Re-parse to a typed reference based on the target's shape:
    #      - explicit fig:/table:/formula: prefix → typed entity xref
    #      - numeric id → local ConceptReference (legacy cite)
    #      - anything else → ConceptReference (let the resolver handle it)
    #   3. Do NOT treat as a bibliography lookup. Bibliography is reached
    #      only via the new {{bib:id}} mention kind.
    def resolve_asciidoc_xref(target, caption = nil)
      target = target.to_s.strip
      caption = caption.to_s.strip unless caption.nil?
      warn_deprecated_xref(target, caption)

      case target
      when /\Afig(?:ure)?:/i   then resolve_non_verbal_mention("fig:", target, caption, FigureReference)
      when /\Atable:/i          then resolve_non_verbal_mention("table:", target, caption, TableReference)
      when /\Atbl:/i            then resolve_non_verbal_mention("tbl:", target, caption, TableReference)
      when /\Aformula:/i        then resolve_non_verbal_mention("formula:", target, caption, FormulaReference)
      when /\Aeq:/i             then resolve_non_verbal_mention("eq:", target, caption, FormulaReference)
      when /\A\d[\d.-]*\z/      then resolve_local(caption || target, target)
      else resolve_designation(target, caption)
      end
    end

    def warn_deprecated_xref(target, caption)
      suffix = ", #{caption}" if caption && !caption.empty?
      Diagnostics.warn(
        code: "GLOSSARIST_DEPRECATED_XREF",
        message: "[glossarist] <<#{target}#{suffix}>> is deprecated. " \
                 "Use {{fig/table/formula:#{target}#{suffix}}} for non-concept entities, " \
                 "or {{cite:#{target}#{suffix}}} for concept citations.",
      )
    end

    # {{bib:id}} → BibliographicReference. This is the explicit
    # bibliography-lookup path (PROMPT-NOW P2). Replaces the old
    # <<anchor>> bibliography shortcut which is now deprecated.
    def resolve_bib_key(identifier, display)
      cleaned = identifier.delete_prefix("bib:").strip
      return nil if cleaned.empty?

      BibliographicReference.new(anchor: cleaned)
    end

    def resolve_image_ref(path)
      AssetReference.new(path: path.strip)
    end

    # Unified non-verbal entity mention resolver for fig:/table:/formula:.
    # Strips the prefix and produces the appropriate reference type.
    def resolve_non_verbal_mention(prefix, identifier, display, ref_class)
      cleaned = identifier.delete_prefix(prefix).strip
      return nil if cleaned.empty?

      ref_class.new(entity_id: cleaned, display: display)
    end

    private

    def gather_texts(lc_hash)
      texts = extract_text_fields(lc_hash["definition"])
      texts << lc_hash["definition"].to_s if lc_hash["definition"].is_a?(String)
      texts.concat(extract_text_fields(lc_hash["notes"]))
      texts.concat(extract_text_fields(lc_hash["examples"]))
      texts
    end

    def extract_text_fields(items)
      Array(items).filter_map do |item|
        item.is_a?(Hash) ? item["content"]&.to_s : item.to_s
      end
    end

    def deduplicate(refs)
      seen = Set.new
      refs.select { |ref| seen.add?(ref.dedup_key) }
    end

    def extract_term_id_from_urn_tail(tail)
      return "" unless tail

      if (m = tail.match(/term:([\d.,]+)/))
        m[1].split(",").first
      elsif (m = tail.match(/sec:([\d.]+)/))
        m[1]
      else
        tail
      end
    end

    def extract_iec_concept_id(urn)
      if (m = urn.match(/::#con-([\d-]+)/))
        m[1]
      else
        segments = urn.split(":")
        code_part = segments.find { |s| s.start_with?("60050-") }
        return "" unless code_part

        code_part.delete_prefix("60050-").sub(/-\d{4}-\d{2}\z/, "")
      end
    end

    # Unified concept mention pattern: {{...}}
    register_pattern(
      name: :concept_mention,
      regex: /\{\{([^}]+)\}\}/,
    ) { |ext, content| ext.resolve_mention(content) }

    # AsciiDoc cross-references: <<anchor>> or <<anchor,display text>>
    # Captures both target and caption so resolve_asciidoc_xref can
    # re-dispatch (PROMPT-NOW P2 — <<>> is deprecated, re-parse to
    # the right kind based on target).
    register_pattern(
      name: :asciidoc_xref,
      regex: /<<([^,>\n]+?)(?:,([^>\n]*))?>>/,
    ) { |ext, target, caption| ext.resolve_asciidoc_xref(target, caption) }

    # Image references: image::path[] or image:path[]
    register_pattern(
      name: :asciidoc_image,
      regex: /image::?([^\[\]]+)\[/,
    ) { |ext, path| ext.resolve_image_ref(path) }

    register_identifier_resolver("cite:") do |ext, identifier, display|
      ext.resolve_cite_key(identifier, display)
    end

    register_identifier_resolver("bib:") do |ext, identifier, display|
      ext.resolve_bib_key(identifier, display)
    end

    register_identifier_resolver("fig:") do |ext, identifier, display|
      ext.resolve_non_verbal_mention("fig:", identifier, display, FigureReference)
    end

    register_identifier_resolver("table:") do |ext, identifier, display|
      ext.resolve_non_verbal_mention("table:", identifier, display, TableReference)
    end

    register_identifier_resolver("formula:") do |ext, identifier, display|
      ext.resolve_non_verbal_mention("formula:", identifier, display, FormulaReference)
    end

    register_identifier_resolver("urn:iec:std:iec:60050") do |ext, identifier, display|
      ext.resolve_iec_urn(identifier, display)
    end

    register_identifier_resolver("urn:iso:std:iso:") do |ext, identifier, display|
      ext.resolve_iso_urn(identifier, display)
    end

    register_identifier_resolver("urn:") do |ext, identifier, display|
      ext.resolve_generic_urn(identifier, display)
    end
  end
end
