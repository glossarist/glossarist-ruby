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
  # This module intercepts the `data` reader: reading a still-default data
  # object marks it writer-set (lutaml-model's public `value_set_for`) before
  # handing it out, so every delegating accessor — and every direct
  # `concept.data` mutation by callers — serializes the mutated content.
  # Models built through the load path are unaffected: the deserializer
  # already clears the flag through its setter calls.
  #
  # Prepend this module AFTER the `attribute :data` declaration in every
  # class that (re)declares the attribute — the declaration (re)defines the
  # accessor on the declaring class, which would otherwise shadow the
  # hardening inherited from a parent class.
  module DefaultMaterialization
    def data(*args)
      value = super
      if !value.nil? && using_default?(:data)
        value_set_for(:data)
      end
      value
    end
  end
end
