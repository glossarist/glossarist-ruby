# frozen_string_literal: true

require "spec_helper"
require "glossarist/transforms/concept_to_tbx_transform"

RSpec.describe Glossarist::Transforms::ConceptToTbxTransform do
  let(:collection) do
    c = Glossarist::ManagedConceptCollection.new
    c.load_from_files(fixtures_path("concept_collection_v2"))
    c
  end

  let(:concept) do
    collection.find { |c| c.data.id == "2119" }
  end

  let(:ns) { "urn:iso:std:iso:30042:ed-2" }

  describe ".transform" do
    subject(:entry) { described_class.transform(concept) }

    it "returns a Tbx::ConceptEntry" do
      expect(entry).to be_a(Tbx::ConceptEntry)
    end

    it "sets the concept entry id to the concept identifier" do
      expect(entry.id).to eq("2119")
    end

    describe "with shortname option" do
      subject(:entry) { described_class.transform(concept, shortname: "iso1087") }

      it "prefixes concept entry id with shortname" do
        expect(entry.id).to eq("iso1087_2119")
      end

      it "prefixes term sec ids with the scoped concept id" do
        first_term_sec = entry.lang_sec.first.term_sec.first
        expect(first_term_sec.id).to eq("iso1087_2119@eng")
      end
    end

    describe "with site_url option" do
      subject(:entry) do
        described_class.transform(concept, site_url: "https://example.geolexica.org")
      end

      it "includes an xref pointing to the glossarist site" do
        xml = entry.to_xml
        doc = Nokogiri::XML(xml)
        xrefs = doc.xpath("//tbx:xref[contains(., 'Glossarist:')]", "tbx" => ns)
        expect(xrefs.length).to be >= 1
        expect(xrefs.first["target"]).to include("example.geolexica.org/concepts/2119/")
      end
    end

    describe "with uri_prefix option" do
      subject(:entry) do
        described_class.transform(concept, uri_prefix: "urn:gcr:iso1087")
      end

      it "includes an xref with the dataset URN" do
        xml = entry.to_xml
        doc = Nokogiri::XML(xml)
        urn_xrefs = doc.xpath("//tbx:xref[contains(., 'URN:')]", "tbx" => ns)
        expect(urn_xrefs.length).to be >= 1
        expect(urn_xrefs.first.text).to include("urn:gcr:iso1087:2119")
      end
    end

    describe "with all options combined" do
      subject(:entry) do
        described_class.transform(concept,
                                  shortname: "iso1087",
                                  site_url: "https://example.geolexica.org/",
                                  uri_prefix: "urn:gcr:iso1087")
      end

      it "uses scoped id and includes both site and URN xrefs" do
        expect(entry.id).to eq("iso1087_2119")
        xml = entry.to_xml
        doc = Nokogiri::XML(xml)
        expect(doc.xpath("//tbx:xref", "tbx" => ns).length).to be >= 2
      end
    end

    describe "lang sections" do
      let(:lang_sec) { entry.lang_sec.first }

      it "creates a lang sec for each localization" do
        expect(entry.lang_sec.length).to be >= 1
      end

      it "sets the language code" do
        expect(lang_sec.lang).to eq("eng")
      end

      it "includes definition descrips" do
        defn = lang_sec.descrip.select { |d| d.type == "definition" }
        expect(defn.length).to eq(1)
        expect(defn.first.content.join).to include("constituent part of a postal address")
      end

      it "includes example descrips" do
        examples = lang_sec.descrip.select { |d| d.type == "example" }
        expect(examples.length).to eq(1)
        expect(examples.first.content.join).to include("Locality")
      end

      it "includes notes" do
        expect(lang_sec.note.length).to eq(3)
      end

      it "includes source refs" do
        expect(lang_sec.ref.length).to eq(1)
        expect(lang_sec.ref.first.content.join).to include("ISO 19160-4:2017")
      end

      describe "term sections" do
        it "creates a term sec for each term" do
          expect(lang_sec.term_sec.length).to eq(2)
        end

        it "sets term sec id" do
          first_term_sec = lang_sec.term_sec.first
          expect(first_term_sec.id).to eq("2119@eng")
        end

        it "sets term designation" do
          first_term_sec = lang_sec.term_sec.first
          expect(first_term_sec.term.content).to eq(["component"])
        end

        it "sets usage status term note for admitted term" do
          first_term_sec = lang_sec.term_sec.first
          status_notes = first_term_sec.term_note.select { |n| n.type == "usageStatus" }
          expect(status_notes.first.content).to eq(["admittedTerm"])
        end

        it "sets term type for expression" do
          first_term_sec = lang_sec.term_sec.first
          type_notes = first_term_sec.term_note.select { |n| n.type == "termType" }
          expect(type_notes.first.content).to eq(["fullForm"])
        end
      end
    end

    it "produces valid XML with conceptEntry root" do
      xml = entry.to_xml
      doc = Nokogiri::XML(xml)
      expect(doc.errors).to be_empty
      expect(doc.at_xpath("//tbx:conceptEntry", "tbx" => ns)).not_to be_nil
    end
  end

  describe ".transform_document" do
    let(:concepts) { collection.to_a }
    subject(:doc) { described_class.transform_document(concepts) }

    it "returns a Tbx::Document" do
      expect(doc).to be_a(Tbx::Document)
    end

    it "sets document type to TBX-Basic" do
      expect(doc.type).to eq("TBX-Basic")
    end

    it "sets document style to dca" do
      expect(doc.style).to eq("dca")
    end

    it "includes a tbx header with title" do
      expect(doc.tbx_header).not_to be_nil
      title = doc.tbx_header.file_desc.title_stmt.title
      expect(title.content).to include("Glossary")
    end

    it "includes all concepts as concept entries" do
      expect(doc.text.body.concept_entry.length).to eq(concepts.length)
    end

    it "produces valid XML" do
      xml = doc.to_xml
      result = Nokogiri::XML(xml)
      expect(result.errors).to be_empty
      expect(result.at_xpath("//tbx:tbx", "tbx" => ns)).not_to be_nil
    end

    describe "with options" do
      subject(:doc) do
        described_class.transform_document(concepts,
                                           shortname: "iso1087",
                                           title: "ISO 1087 Glossary",
                                           site_url: "https://example.org")
      end

      it "uses custom title in header" do
        title = doc.tbx_header.file_desc.title_stmt.title
        expect(title.content).to include("ISO 1087 Glossary")
      end
    end
  end

  describe "TERM_TYPE_MAP" do
    it "maps expression to fullForm" do
      expect(described_class::TERM_TYPE_MAP["expression"]).to eq("fullForm")
    end

    it "maps symbol to symbol" do
      expect(described_class::TERM_TYPE_MAP["symbol"]).to eq("symbol")
    end

    it "maps acronym to acronym" do
      expect(described_class::TERM_TYPE_MAP["acronym"]).to eq("acronym")
    end

    it "maps abbreviation to abbreviation" do
      expect(described_class::TERM_TYPE_MAP["abbreviation"]).to eq("abbreviation")
    end
  end

  describe "GENDER_MAP" do
    it "maps m to masculine" do
      expect(described_class::GENDER_MAP["m"]).to eq("masculine")
    end

    it "maps f to feminine" do
      expect(described_class::GENDER_MAP["f"]).to eq("feminine")
    end

    it "maps n to neuter" do
      expect(described_class::GENDER_MAP["n"]).to eq("neuter")
    end
  end

  describe "edge cases" do
    let(:empty_concept) do
      concept = Glossarist::ManagedConcept.new
      concept.identifier = "test-1"
      concept
    end

    it "handles concept with no localizations" do
      result = described_class.transform(empty_concept)
      expect(result.lang_sec).to be_empty
    end

    it "handles concept with no data" do
      result = described_class.transform(empty_concept)
      expect(result.descrip).to be_empty
    end

    it "handles localization with no definition" do
      concept = Glossarist::ManagedConcept.new
      concept.identifier = "no-def"
      l10n = Glossarist::LocalizedConcept.new(language_code: "eng")
      concept.add_l10n(l10n)
      result = described_class.transform(concept)
      defn = result.lang_sec.first.descrip.select { |d| d.type == "definition" }
      expect(defn).to be_empty
    end

    it "handles localization with no terms" do
      concept = Glossarist::ManagedConcept.new
      concept.identifier = "no-terms"
      l10n = Glossarist::LocalizedConcept.new(language_code: "eng")
      concept.add_l10n(l10n)
      result = described_class.transform(concept)
      expect(result.lang_sec.first.term_sec).to be_empty
    end

    it "handles localization with no sources" do
      concept = Glossarist::ManagedConcept.new
      concept.identifier = "no-src"
      l10n = Glossarist::LocalizedConcept.new(language_code: "eng")
      concept.add_l10n(l10n)
      result = described_class.transform(concept)
      expect(result.lang_sec.first.ref).to be_empty
    end

    it "excludes non-authoritative sources" do
      concept = Glossarist::ManagedConcept.new
      concept.identifier = "mixed-src"
      l10n = Glossarist::LocalizedConcept.new(language_code: "eng")
      sources = Glossarist::Collections::ConceptSourceCollection.new
      sources << Glossarist::ConceptSource.new(
        origin: Glossarist::Citation.new(ref: "ISO 9999:2024"),
        type: "authoritative",
      )
      sources << Glossarist::ConceptSource.new(
        origin: Glossarist::Citation.new(ref: "IEC 60050:2000"),
        type: "lineage",
      )
      l10n.data.sources = sources
      concept.add_l10n(l10n)
      result = described_class.transform(concept)
      refs = result.lang_sec.first.ref
      expect(refs.length).to eq(1)
      expect(refs.first.content.join).to include("ISO 9999:2024")
    end

    it "handles source with no link" do
      concept = Glossarist::ManagedConcept.new
      concept.identifier = "no-link"
      l10n = Glossarist::LocalizedConcept.new(language_code: "eng")
      sources = Glossarist::Collections::ConceptSourceCollection.new
      sources << Glossarist::ConceptSource.new(
        origin: Glossarist::Citation.new(ref: "ISO 9999:2024"),
        type: "authoritative",
      )
      l10n.data.sources = sources
      concept.add_l10n(l10n)
      xml = described_class.transform(concept).to_xml
      doc = Nokogiri::XML(xml)
      ref_el = doc.at_xpath("//tbx:ref", "tbx" => ns)
      expect(ref_el).not_to be_nil
      expect(ref_el["target"]).to be_nil
    end

    it "handles source with modification" do
      concept = Glossarist::ManagedConcept.new
      concept.identifier = "mod-src"
      l10n = Glossarist::LocalizedConcept.new(language_code: "eng")
      src = Glossarist::ConceptSource.new(
        origin: Glossarist::Citation.new(ref: "ISO 9999:2024"),
        type: "authoritative",
      )
      src.modification = "Revised definition"
      sources = Glossarist::Collections::ConceptSourceCollection.new
      sources << src
      l10n.data.sources = sources
      concept.add_l10n(l10n)
      result = described_class.transform(concept)
      ref_text = result.lang_sec.first.ref.first.content.join
      expect(ref_text).to eq("ISO 9999:2024, modified — Revised definition")
    end

    it "handles source with empty modification" do
      concept = Glossarist::ManagedConcept.new
      concept.identifier = "mod-empty"
      l10n = Glossarist::LocalizedConcept.new(language_code: "eng")
      src = Glossarist::ConceptSource.new(
        origin: Glossarist::Citation.new(ref: "ISO 9999:2024"),
        type: "authoritative",
      )
      src.modification = ""
      sources = Glossarist::Collections::ConceptSourceCollection.new
      sources << src
      l10n.data.sources = sources
      concept.add_l10n(l10n)
      result = described_class.transform(concept)
      ref_text = result.lang_sec.first.ref.first.content.join
      expect(ref_text).to eq("ISO 9999:2024, modified")
    end
  end

  describe "term types" do
    it "maps abbreviation type correctly" do
      concept = Glossarist::ManagedConcept.new
      concept.identifier = "abbrev"
      l10n = Glossarist::LocalizedConcept.new(language_code: "eng")
      term = Glossarist::Designation::Base.of_yaml(
        { "type" => "abbreviation", "designation" => "UML" },
      )
      l10n.data.terms = [term]
      concept.add_l10n(l10n)
      result = described_class.transform(concept)
      type_notes = result.lang_sec.first.term_sec.first.term_note.select { |n| n.type == "termType" }
      expect(type_notes.first.content).to eq(["abbreviation"])
    end

    it "maps symbol type correctly" do
      concept = Glossarist::ManagedConcept.new
      concept.identifier = "sym"
      l10n = Glossarist::LocalizedConcept.new(language_code: "eng")
      term = Glossarist::Designation::Base.of_yaml(
        { "type" => "symbol", "designation" => "λ" },
      )
      l10n.data.terms = [term]
      concept.add_l10n(l10n)
      result = described_class.transform(concept)
      type_notes = result.lang_sec.first.term_sec.first.term_note.select { |n| n.type == "termType" }
      expect(type_notes.first.content).to eq(["symbol"])
    end
  end

  describe "grammatical term notes" do
    it "maps gender and plurality together" do
      concept = Glossarist::ManagedConcept.new
      concept.identifier = "grammar"
      l10n = Glossarist::LocalizedConcept.new(language_code: "eng")
      term = Glossarist::Designation::Expression.new(
        designation: "concept", type: "expression", normative_status: "preferred",
      )
      term.gender = "m"
      term.plurality = "singular"
      l10n.data.terms = [term]
      concept.add_l10n(l10n)
      result = described_class.transform(concept)
      notes = result.lang_sec.first.term_sec.first.term_note
      gender_note = notes.find { |n| n.type == "grammaticalGender" }
      number_note = notes.find { |n| n.type == "grammaticalNumber" }
      expect(gender_note.content).to eq(["masculine"])
      expect(number_note.content).to eq(["singular"])
    end
  end

  describe "site_url trailing slash handling" do
    it "strips trailing slash in generated URL" do
      concept = Glossarist::ManagedConcept.new
      concept.identifier = "slash"
      l10n = Glossarist::LocalizedConcept.new(language_code: "eng")
      concept.add_l10n(l10n)
      result = described_class.transform(concept, site_url: "https://example.org/")
      xref = result.lang_sec.first.xref.find { |x| x.content.any? { |c| c.include?("Glossarist:") } }
      expect(xref.target).to eq("https://example.org/concepts/slash/")
    end
  end

  describe "uri_prefix formatting" do
    let(:bare_concept) do
      concept = Glossarist::ManagedConcept.new
      concept.identifier = "urn-test"
      l10n = Glossarist::LocalizedConcept.new(language_code: "eng")
      concept.add_l10n(l10n)
      concept
    end

    it "adds colon separator when prefix does not end with colon or slash" do
      result = described_class.transform(bare_concept, uri_prefix: "urn:gcr:test")
      xref = result.lang_sec.first.xref.find { |x| x.content.any? { |c| c.include?("URN:") } }
      expect(xref.content.join).to include("urn:gcr:test:urn-test")
    end

    it "does not add extra colon when prefix ends with colon" do
      result = described_class.transform(bare_concept, uri_prefix: "urn:gcr:test:")
      xref = result.lang_sec.first.xref.find { |x| x.content.any? { |c| c.include?("URN:") } }
      expect(xref.content.join).to include("urn:gcr:test:urn-test")
    end

    it "does not add colon when prefix ends with slash" do
      result = described_class.transform(bare_concept, uri_prefix: "urn:gcr:test/")
      xref = result.lang_sec.first.xref.find { |x| x.content.any? { |c| c.include?("URN:") } }
      expect(xref.content.join).to include("urn:gcr:test/urn-test")
    end
  end

  describe "entry-level descrips from concept sources" do
    it "creates subjectField descrip from concept-level source" do
      concept = Glossarist::ManagedConcept.new
      concept.identifier = "subj"
      concept.data.sources = [
        Glossarist::ConceptSource.new(
          origin: Glossarist::Citation.new(ref: "Postal Address"),
          type: "authoritative",
        ),
      ]
      l10n = Glossarist::LocalizedConcept.new(language_code: "eng")
      concept.add_l10n(l10n)
      result = described_class.transform(concept)
      subject_descrips = result.descrip.select { |d| d.type == "subjectField" }
      expect(subject_descrips.length).to eq(1)
      expect(subject_descrips.first.content.join).to eq("Postal Address")
    end

    it "produces no entry descrips when concept has no sources" do
      concept = Glossarist::ManagedConcept.new
      concept.identifier = "no-sources"
      result = described_class.transform(concept)
      expect(result.descrip).to be_empty
    end
  end

  describe "multi-language concept" do
    let(:multi_lang_concept) do
      collection.find { |c| c.data.id == "1659" }
    end

    subject(:entry) { described_class.transform(multi_lang_concept) }

    it "creates lang secs for each localization" do
      lang_codes = entry.lang_sec.map(&:lang)
      expect(lang_codes).to contain_exactly("eng", "spa")
    end

    it "produces valid XML with multiple lang secs" do
      xml = entry.to_xml
      doc = Nokogiri::XML(xml)
      expect(doc.errors).to be_empty
      lang_secs = doc.xpath("//tbx:langSec", "tbx" => ns)
      expect(lang_secs.length).to eq(2)
    end
  end

  describe "source with link" do
    subject(:entry) { described_class.transform(concept) }

    it "includes ref with target when source has a link" do
      xml = entry.to_xml
      doc = Nokogiri::XML(xml)
      ref_with_target = doc.xpath("//tbx:ref[@target]", "tbx" => ns)
      expect(ref_with_target.length).to be >= 1
      expect(ref_with_target.first["target"]).to include("iso.org")
    end
  end

  describe "second term without normative_status" do
    subject(:entry) { described_class.transform(concept) }

    it "has no usage status term note when term has no normative_status" do
      lang_sec = entry.lang_sec.first
      second_term_sec = lang_sec.term_sec[1]
      expect(second_term_sec.term.content).to eq(["postal address component"])
      status_notes = second_term_sec.term_note.select { |n| n.type == "usageStatus" }
      expect(status_notes).to be_empty
    end
  end

  describe "entailedTerm cross-references" do
    let(:related_concept) do
      concept = Glossarist::ManagedConcept.new
      concept.identifier = "entailed-test"
      l10n = Glossarist::LocalizedConcept.new(language_code: "eng")
      term = Glossarist::Designation::Expression.new(
        designation: "test term", type: "expression", normative_status: "preferred",
      )
      l10n.data.terms = [term]
      concept.add_l10n(l10n)

      rel = Glossarist::RelatedConcept.new(
        content: "related concept text",
        type: "equivalent",
        ref: Glossarist::Citation.new(id: "3.1.1.4"),
      )
      concept.related = [rel]
      concept
    end

    it "creates entailedTerm term notes from related concepts" do
      result = described_class.transform(related_concept)
      entailed = result.lang_sec.first.term_sec.first.term_note.select { |n| n.type == "entailedTerm" }
      expect(entailed.length).to eq(1)
      expect(entailed.first.target).to eq("3.1.1.4")
      expect(entailed.first.content).to eq(["related concept text"])
    end

    it "serializes entailedTerm to valid XML" do
      result = described_class.transform(related_concept)
      xml = result.to_xml
      doc = Nokogiri::XML(xml)
      el = doc.at_xpath("//tbx:termNote[@type='entailedTerm']", "tbx" => ns)
      expect(el).not_to be_nil
      expect(el["target"]).to eq("3.1.1.4")
      expect(el.text).to eq("related concept text")
    end

    it "prefixes target with shortname when provided" do
      result = described_class.transform(related_concept, shortname: "iso1087")
      entailed = result.lang_sec.first.term_sec.first.term_note.select { |n| n.type == "entailedTerm" }
      expect(entailed.first.target).to eq("iso1087_3.1.1.4")
    end

    it "extracts target from ref text when id is not set" do
      concept = Glossarist::ManagedConcept.new
      concept.identifier = "text-ref"
      l10n = Glossarist::LocalizedConcept.new(language_code: "eng")
      term = Glossarist::Designation::Expression.new(
        designation: "test", type: "expression", normative_status: "preferred",
      )
      l10n.data.terms = [term]
      concept.add_l10n(l10n)

      rel = Glossarist::RelatedConcept.new(
        content: "see also",
        type: "see",
        ref: Glossarist::Citation.new(ref: "Concept 2119"),
      )
      concept.related = [rel]
      result = described_class.transform(concept)
      entailed = result.lang_sec.first.term_sec.first.term_note.select { |n| n.type == "entailedTerm" }
      expect(entailed.length).to eq(1)
      expect(entailed.first.target).to eq("2119")
    end

    it "skips related concepts with no extractable target" do
      concept = Glossarist::ManagedConcept.new
      concept.identifier = "no-target"
      l10n = Glossarist::LocalizedConcept.new(language_code: "eng")
      term = Glossarist::Designation::Expression.new(
        designation: "test", type: "expression", normative_status: "preferred",
      )
      l10n.data.terms = [term]
      concept.add_l10n(l10n)

      rel = Glossarist::RelatedConcept.new(
        content: "something",
        type: "see",
      )
      concept.related = [rel]
      result = described_class.transform(concept)
      entailed = result.lang_sec.first.term_sec.first.term_note.select { |n| n.type == "entailedTerm" }
      expect(entailed).to be_empty
    end

    it "creates entailedTerm without content when related has no content" do
      concept = Glossarist::ManagedConcept.new
      concept.identifier = "no-content"
      l10n = Glossarist::LocalizedConcept.new(language_code: "eng")
      term = Glossarist::Designation::Expression.new(
        designation: "test", type: "expression", normative_status: "preferred",
      )
      l10n.data.terms = [term]
      concept.add_l10n(l10n)

      rel = Glossarist::RelatedConcept.new(
        type: "equivalent",
        ref: Glossarist::Citation.new(id: "42"),
      )
      concept.related = [rel]
      result = described_class.transform(concept)
      entailed = result.lang_sec.first.term_sec.first.term_note.select { |n| n.type == "entailedTerm" }
      expect(entailed.length).to eq(1)
      expect(entailed.first.target).to eq("42")
      expect(entailed.first.content).to be_nil
    end

    it "handles concept with no related concepts" do
      concept = Glossarist::ManagedConcept.new
      concept.identifier = "no-related"
      l10n = Glossarist::LocalizedConcept.new(language_code: "eng")
      term = Glossarist::Designation::Expression.new(
        designation: "test", type: "expression", normative_status: "preferred",
      )
      l10n.data.terms = [term]
      concept.add_l10n(l10n)
      result = described_class.transform(concept)
      entailed = result.lang_sec.first.term_sec.first.term_note.select { |n| n.type == "entailedTerm" }
      expect(entailed).to be_empty
    end

    it "creates multiple entailedTerm notes for multiple related concepts" do
      concept = Glossarist::ManagedConcept.new
      concept.identifier = "multi-rel"
      l10n = Glossarist::LocalizedConcept.new(language_code: "eng")
      term = Glossarist::Designation::Expression.new(
        designation: "test", type: "expression", normative_status: "preferred",
      )
      l10n.data.terms = [term]
      concept.add_l10n(l10n)

      rel1 = Glossarist::RelatedConcept.new(
        content: "first", type: "broader", ref: Glossarist::Citation.new(id: "100"),
      )
      rel2 = Glossarist::RelatedConcept.new(
        content: "second", type: "narrower", ref: Glossarist::Citation.new(id: "200"),
      )
      concept.related = [rel1, rel2]
      result = described_class.transform(concept)
      entailed = result.lang_sec.first.term_sec.first.term_note.select { |n| n.type == "entailedTerm" }
      expect(entailed.length).to eq(2)
      expect(entailed.map(&:target)).to contain_exactly("100", "200")
    end
  end
end
