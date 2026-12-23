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
# Pending until lutaml#1854 ships: Collection @collection_ivar_name and
# @indexes are fixed in lutaml/lutaml#1855, and the remaining
# @choice_attributes gap needs lutaml's descriptor-snapshot treatment.
RSpec.describe "Ractor conformance",
               pending: "blocked on lutaml#1854 (Collection/Choice state in workers)" do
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
end
