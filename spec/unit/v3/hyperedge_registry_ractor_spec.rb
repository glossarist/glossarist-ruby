# frozen_string_literal: true

require "spec_helper"
require "open3"

# The hyperedge lookup tables are global read-only content (Context
# architecture): the main Ractor publishes a shareable snapshot and a
# non-main Ractor reads it. The worker runs in a child Ruby process so
# the suite process never spawns a Ractor.
RSpec.describe "Glossarist::V3::HyperedgeRegistry Ractor publication" do
  def child_script
    <<~RUBY
      require "glossarist"
      Glossarist.publish_ractor_state!
      ractor = Ractor.new do
        [
          Glossarist::V3::HyperedgeRegistry
            .for_type_tag("partitive_relation").name,
          Glossarist::V3::HyperedgeRegistry
            .for_wire_key("generic_relations").name,
          Glossarist::V3::HyperedgeRegistry.all_classes.size,
        ]
      end
      print(RUBY_VERSION.start_with?("3.") ? ractor.take : ractor.value)
    RUBY
  end

  it "publishes a shareable snapshot that a non-main Ractor reads" do
    out, err, status = Open3.capture3(RbConfig.ruby, "-Ilib", "-e",
                                      child_script)
    raise "#{err}#{out}" unless status.success?

    expect(out).to eq(
      '["Glossarist::V3::PartitiveHyperedge", ' \
      '"Glossarist::V3::GenericHyperedge", 3]',
    )
  end
end
