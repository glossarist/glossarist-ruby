# frozen_string_literal: true

module Glossarist
  module Validation
    module Rules
      module Registry
        @rules = []
        @mutex = Mutex.new

        def self.register(rule_class)
          @mutex.synchronize do
            @rules << rule_class unless @rules.include?(rule_class)
            @published_snapshot = nil
          end
        end

        def self.all
          rule_classes.map(&:new)
        end

        def self.for_category(category)
          all.select { |r| r.category == category }
        end

        def self.for_scope(scope)
          all.select { |r| r.scope == scope }
        end

        def self.find(code)
          all.find { |r| r.code == code }
        end

        def self.reset!
          @mutex.synchronize do
            @rules.clear
            @published_snapshot = nil
          end
        end

        def self.rule_classes
          snapshot = @published_snapshot
          return snapshot[:rule_classes] if snapshot

          @rules.dup
        end

        # Publish the registered rule classes as global read-only content
        # (Context architecture): a frozen shareable snapshot that workers
        # read instead of the main-owned registry. Main Ractor only;
        # idempotent.
        def self.publish_ractor_state!
          return unless defined?(::Ractor) &&
            ::Ractor.current == ::Ractor.main

          @published_snapshot = ::Ractor.make_shareable(
            { rule_classes: @rules.dup },
          )
          nil
        end
      end
    end
  end
end
