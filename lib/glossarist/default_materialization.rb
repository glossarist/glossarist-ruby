# frozen_string_literal: true

module Glossarist
  # Hardening against the silent-serialization-loss trap documented in
  # lutaml/lutaml-model#1272.
  #
  # lutaml-model's render policy skips attributes that are still flagged as
  # using their default value, and only a setter call clears that flag. A
  # model built via bare `.new` therefore keeps its default `data` object
  # flagged forever: in-place mutation of the materialized default
  # (`data.definition << ...`, `data.domains = ...`) never clears the flag,
  # and serialization silently drops the whole `data` key.
  #
  # The same trap hits plain-Hash defaults (`RegisterData#subregisters`,
  # `GcrMetadata#translations`): their readers hand out the materialized
  # default Hash for in-place mutation (`rd.subregisters["01"] = ...`),
  # which never clears the flag, so the mutated entries silently vanish.
  #
  # This module intercepts the readers: reading a still-default object
  # marks it writer-set (lutaml-model's public `value_set_for`) before
  # handing it out, so every delegating accessor — and every direct
  # mutation by callers — serializes the mutated content. Models built
  # through the load path are unaffected: the deserializer already clears
  # the flag through its setter calls.
  #
  # `DefaultMaterialization` itself hardens the `data` reader. Each
  # plain-Hash default gets its own submodule below, prepended only by the
  # class that declares the attribute (a shared module would advertise
  # readers its host does not declare).
  #
  # Prepend AFTER the `attribute` declarations in every class that
  # (re)declares the attribute — the declaration (re)defines the accessor
  # on the declaring class, which would otherwise shadow the hardening
  # inherited from a parent class.
  module DefaultMaterialization
    def data(*args)
      value = super
      if !value.nil? && using_default?(:data)
        value_set_for(:data)
      end
      value
    end

    # RegisterData's `subregisters` (plain-Hash default) — see above.
    module SubregistersDefault
      def subregisters(*args)
        value = super
        value_set_for(:subregisters) if !value.nil? && using_default?(:subregisters)
        value
      end
    end

    # GcrMetadata's `translations` (plain-Hash default) — see above.
    module TranslationsDefault
      def translations(*args)
        value = super
        value_set_for(:translations) if !value.nil? && using_default?(:translations)
        value
      end
    end
  end
end
