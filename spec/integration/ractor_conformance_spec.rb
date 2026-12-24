# frozen_string_literal: true

require "spec_helper"
require "open3"

# Ractor contract (glossarist-ruby#304): metanorma compiles documents in
# non-main Ractors, so the public API has to run there.
#
# Every example runs in a child Ruby process: once a process has spawned a
# Ractor, the remaining examples of this suite fail in the main Ractor
# (lutaml's lazy class-level state), so the suite process never creates one.
#
# Unblocked by lutaml 0.12.44 (Collection @collection_ivar_name/@indexes
# fix in lutaml/lutaml#1855, the Choice/Context work in #1860/#1890).
RSpec.describe "Ractor conformance" do
  let(:dataset_path) do
    File.expand_path("../fixtures/isotc211", __dir__)
  end

  # Runs the block inside Ractor.new in a fresh process and returns its
  # printed result. Ractor#take became Ractor#value in Ruby 4.0.
  def in_child_ractor(args, body)
    script = +"require \"glossarist\"\n"
    script << "ractor = Ractor.new(#{args.inspect}) { |*a| #{body} }\n"
    script << "print(RUBY_VERSION.start_with?('3.') ? ractor.take : ractor.value)\n"

    out, err, status = Open3.capture3(RbConfig.ruby, "-Ilib", "-e", script)
    raise "#{err}#{out}" unless status.success?

    out
  end

  it "loads a concept dataset in a non-main Ractor" do
    result = in_child_ractor(
      dataset_path,
      "store = Glossarist::GlossaryStore.new; store.load(a[0]); " \
      "[store.concepts.size, Glossarist::Config.default_language].inspect",
    )

    expect(result).to eq('[1, "eng"]')
  end

  it "reads concept data and related accessors in a non-main Ractor" do
    result = in_child_ractor(
      dataset_path,
      "store = Glossarist::GlossaryStore.new; store.load(a[0]); " \
      "concept = store.concepts.first; " \
      "[concept.broader_concepts, concept.data.to_yaml.class.name].inspect",
    )

    expect(result).to eq('[[], "String"]')
  end

  it "reads base ConceptData annotations in a non-main Ractor" do
    result = in_child_ractor(
      "---\nid: annex-a\nterms: []\n",
      "Glossarist::ConceptData.from_yaml(a[0]).annotations.size",
    )

    expect(result).to eq("0")
  end

  it "computes UUID v5 and v3 in a non-main Ractor" do
    result = in_child_ractor(
      "x",
      "ns = Glossarist::Utilities::UUID::URL_NAMESPACE; " \
      "[Glossarist::Utilities::UUID.uuid_v5(ns, a[0]), " \
      "Glossarist::Utilities::UUID.uuid_v3(ns, a[0])].join(',')",
    )

    expect(result).to eq("4cd605e7-afa2-5360-b5b9-c5e9fb5c76f4," \
                         "60a7f89c-e446-309c-8b4f-460bfdfd0dee")
  end
end
