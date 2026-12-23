# frozen_string_literal: true

module Glossarist
  module V3
    # HyperedgeRegistry — single SSOT for hyperedge-class lookup by
    # every external identifier (wire key, type tag, RDF type).
    #
    # Auto-populates on class inheritance via AbstractHyperedge.inherited.
    # Concrete leaves declare WIRE_KEY / TYPE_TAG / RDF_TYPE constants
    # in a per-class metadata block; the registry reads them once at
    # registration time.
    #
    # Adding a new hyperedge type means declaring one leaf class with
    # the metadata block. No edit to any other file (parser, serializer,
    # validator, RDF emitter, RelationLoader) — they all iterate or
    # resolve through this registry.
    #
    # Ractor contract (Context architecture): the lookup tables are
    # global read-only content. The main Ractor registers at load time
    # and publishes a shareable snapshot (publish_ractor_state!); workers
    # read the snapshot — the live tables stay owned by the main context.
    module HyperedgeRegistry
      # rubocop:disable Style/MutableConstant -- these MUST stay
      # mutable; register() adds entries at load time.
      BY_WIRE_KEY = {}
      BY_TYPE_TAG = {}
      BY_RDF_TYPE = {}
      # rubocop:enable Style/MutableConstant

      Mutex = ::Mutex.new

      class << self
        # Register a concrete hyperedge class. Idempotent.
        def register(cls)
          return if cls.nil? || cls.const_defined?(:WIRE_KEY) == false

          Mutex.synchronize do
            wire = cls::WIRE_KEY
            tag  = cls::TYPE_TAG
            rdf  = cls::RDF_TYPE

            BY_WIRE_KEY[wire] = cls unless wire.nil? || wire.empty?
            BY_TYPE_TAG[tag]  = cls unless tag.nil? || tag.empty?
            BY_RDF_TYPE[rdf]  = cls unless rdf.nil? || rdf.empty?
            @published_tables = nil
          end
        end

        # Publish the lookup tables as global read-only content: every
        # hyperedge class loaded (so no worker autoload triggers a
        # registration there), then a deeply frozen, Ractor-shareable
        # snapshot every Ractor may read. Main Ractor only; idempotent.
        def publish_ractor_state!
          return unless defined?(::Ractor) &&
            ::Ractor.current == ::Ractor.main

          Glossarist::V3.constants.each { |name| Glossarist::V3.const_get(name) }
          @published_tables = ::Ractor.make_shareable(
            {
              wire: BY_WIRE_KEY.dup,
              tag: BY_TYPE_TAG.dup,
              rdf: BY_RDF_TYPE.dup,
            },
          )
          nil
        end

        # Iterate every concrete leaf (use this in parser / serializer
        # / loader to stay type-blind).
        def all_classes
          tables[:tag].values.uniq
        end

        def for_wire_key(key)
          tables[:wire][key]
        end

        def for_type_tag(tag)
          tables[:tag][tag]
        end

        def for_rdf_type(rdf_type)
          tables[:rdf][rdf_type]
        end

        # Reset (spec helper — never call from production code).
        def reset!
          Mutex.synchronize do
            BY_WIRE_KEY.clear
            BY_TYPE_TAG.clear
            BY_RDF_TYPE.clear
            @published_tables = nil
          end
        end

        private

        # The published snapshot once the main Ractor published it; the
        # live (main-owned) tables before that — in which case a worker
        # reading them raises, telling the caller to publish first.
        def tables
          @published_tables ||
            { wire: BY_WIRE_KEY, tag: BY_TYPE_TAG, rdf: BY_RDF_TYPE }
        end
      end
    end
  end
end
