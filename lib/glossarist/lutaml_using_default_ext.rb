# frozen_string_literal: true

module Glossarist
  # lutaml 0.12 marks every attribute as "not using its default" when an
  # instance is initialized, where 0.8 left attributes the constructor was
  # not given on their default. So `RenderPolicy`'s `render_default: false`
  # — the rule default — never fires, and every default-valued attribute is
  # serialized: for glossarist that changes the dataset output itself
  # (every ConceptRef would gain `external: false` / `ellipsis: false`).
  #
  # Until lutaml/lutaml#1589 lands, restore the 0.8 contract at the one
  # place it is broken: right after initialization, an attribute that has a
  # default and that the constructor was not given is marked as using its
  # default again, through the framework's own public marker. A value the
  # constructor did receive — even one equal to the default — was assigned,
  # so it still serializes and parsed documents round-trip byte-for-byte; a
  # later setter call clears the mark exactly as before.
  #
  # The mark is restored for every `Lutaml::Model::Serializable` instance
  # in the process: the contract is the one all 0.8-era models were written
  # against, and a mapping that wants a default rendered says so with
  # `render_default: true`. Inactive on the 0.8 line.
  module LutamlUsingDefaultExt
    ACTIVE = Gem::Version.new(Lutaml::Model::VERSION.to_s) >= Gem::Version.new("0.12")

    # No block parameter: an implicit block travels with `super` on every
    # supported Ruby, and anonymous forwarding needs 3.1.
    def initialize(*args)
      given = args.first.is_a?(::Hash) ? args.first.each_key.map { |key| key.to_s.to_sym } : []
      super
      mark_unwritten_defaults(given)
    end

    private

    def mark_unwritten_defaults(given)
      return unless ACTIVE

      self.class.attributes(lutaml_register).each do |name, attr|
        next if attr.default_kind == :none || given.include?(name)

        using_default_for(name)
      end
    end
  end
end

Lutaml::Model::Serialize.prepend(Glossarist::LutamlUsingDefaultExt)
