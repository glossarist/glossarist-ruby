# frozen_string_literal: true

module Glossarist
  module V2
    class LocalizedConcept < Glossarist::LocalizedConcept
      attribute :data, V2::ConceptData, default: -> { V2::ConceptData.new }

      # lutaml-model#1272 hardening — the `attribute :data` re-declaration
      # above regenerates the accessor, shadowing the parent's; re-apply.
      # See DefaultMaterialization.
      prepend DefaultMaterialization
    end
  end
end
