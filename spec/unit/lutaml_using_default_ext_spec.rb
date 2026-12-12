# frozen_string_literal: true

require "spec_helper"

RSpec.describe Glossarist::LutamlUsingDefaultExt do
  let(:model_class) do
    Class.new(Lutaml::Model::Serializable) do
      attribute :source, :string
      attribute :external, :boolean, default: -> { false }

      key_value do
        map :source, to: :source
        map :external, to: :external
      end
    end
  end

  it "reports an attribute left at its declared default as using the default" do
    expect(model_class.new(source: "VIM").using_default?(:external)).to be(true)
  end

  it "keeps a default-valued attribute out of the serialized output" do
    expect(model_class.new(source: "VIM").to_yaml).to eq("---\nsource: VIM\n")
  end

  it "still serializes an attribute set away from its default" do
    expect(model_class.new(external: true).to_yaml).to include("external: true")
  end

  it "still serializes a value explicitly assigned equal to the default" do
    expect(model_class.new(external: false).to_yaml).to include("external: false")
  end

  it "round-trips a parsed document byte-for-byte" do
    yaml = "---\nsource: VIM\nexternal: false\n"

    expect(model_class.from_yaml(yaml).to_yaml).to eq(yaml)
  end

  it "never evaluates a model-valued default to answer the question" do
    inner = Class.new(Lutaml::Model::Serializable) do
      attribute :name, :string
    end
    outer = Class.new(Lutaml::Model::Serializable) do
      attribute :inner, inner, default: -> { inner.new }

      key_value do
        map :inner, to: :inner
      end
    end

    expect { outer.new.using_default?(:inner) }.not_to raise_error
  end

  it "never drops a mutated container default" do
    metadata = Glossarist::GcrMetadata.new
    metadata.translations["eng"] = "English"

    expect(metadata.to_yaml).to include("eng")
  end
end
