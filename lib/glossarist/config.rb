# frozen_string_literal: true

module Glossarist
  # Dataset-level settings (registered classes, extension attributes,
  # default language). One instance per Ractor: the main Ractor keeps
  # it on the class, workers get their own copy — class and module
  # instance variables are not writable from non-main Ractors.
  class Config
    INSTANCE_SLOT = :__glossarist_config_instance__

    DEFAULT_CLASSES = {
      localized_concept: Glossarist::LocalizedConcept,
      managed_concept: Glossarist::ManagedConcept,
    }.freeze

    attr_reader :registered_classes

    def initialize
      if File.exist?("glossarist.yaml")
        @config = YAML.load_file("glossarist.yaml")
      end

      @config ||= {}

      @registered_classes = DEFAULT_CLASSES.dup
      @extension_attributes = @config["extension_attributes"] || []
      @default_language = @config["default_language"] || "eng"
    end

    # ISO 639 code of the dataset's primary language. Used by
    # ManagedConcept#default_lang and the default-language validation
    # rule; customizable via glossarist.yaml (`default_language:`).
    attr_accessor :default_language

    def class_for(name)
      @registered_classes[name.to_sym]
    end

    def register_class(class_name, klass)
      @registered_classes[class_name.to_sym] = klass
    end

    def extension_attributes
      @extension_attributes
    end

    def register_extension_attributes(attributes)
      @extension_attributes = attributes
    end

    class << self
      def instance
        if Ractor.current == Ractor.main
          @instance ||= new
        else
          Ractor.current[INSTANCE_SLOT] ||= new
        end
      end

      def class_for(name)
        instance.class_for(name)
      end

      def default_language
        instance.default_language
      end

      def default_language=(lang)
        instance.default_language = lang
      end

      def extension_attributes
        instance.extension_attributes
      end

      def register_class(class_name, klass)
        instance.register_class(class_name, klass)
      end

      def register_extension_attributes(attributes)
        instance.register_extension_attributes(attributes)
      end
    end
  end
end
