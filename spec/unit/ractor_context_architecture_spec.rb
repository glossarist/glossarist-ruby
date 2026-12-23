# frozen_string_literal: true

require "spec_helper"
require "open3"

# Context architecture: global read-only content (registries and static
# lookup tables) is published by the main Ractor as frozen shareable
# snapshots; a non-main Ractor reads them. The worker runs in a child
# Ruby process so the suite process never spawns a Ractor.
RSpec.describe "Context architecture Ractor publication" do
  it "publishes registries and static tables for non-main Ractors" do
    script = <<~RUBY
      require "glossarist"
      Glossarist.publish_ractor_state!
      main_counts = [
        Glossarist::ReferenceExtractor.patterns.size,
        Glossarist::Validation::Rules::Registry.rule_classes.size,
        Glossarist::GlossaryDefinition::COMPLETENESS_VALUES.size,
        Glossarist::V3::Multiplicity::NAME_BY_PAIR.size,
      ]
      ractor = Ractor.new do
        [
          Glossarist::ReferenceExtractor.patterns.size,
          Glossarist::Validation::Rules::Registry.rule_classes.size,
          Glossarist::GlossaryDefinition::COMPLETENESS_VALUES.size,
          Glossarist::V3::Multiplicity::NAME_BY_PAIR.size,
        ]
      end
      worker_counts = begin
        RUBY_VERSION.start_with?("3.") ? ractor.take : ractor.value
      end
      print(main_counts == worker_counts && main_counts.all?(&:positive?))
    RUBY

    out, err, status = Open3.capture3(RbConfig.ruby, "-Ilib", "-e", script)
    raise "#{err}#{out}" unless status.success?

    expect(out).to eq("true")
  end
end
