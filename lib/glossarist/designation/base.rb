module Glossarist
  module Designation
    class Base < Lutaml::Model::Serializable
      attribute :designation, :string
      attribute :geographical_area, :string
      attribute :normative_status, :string,
                values: Glossarist::GlossaryDefinition::DESIGNATION_BASE_NORMATIVE_STATUSES
      attribute :type, :string

      key_value do
        map :type, to: :type
        map %i[normative_status normativeStatus], to: :normative_status
        map %i[geographical_area geographicalArea], to: :geographical_area
        map :designation, to: :designation
      end

      if respond_to?(:jsonld)
        jsonld do
          context do
            prefix Lutaml::Rdf::Namespaces::SkosNamespace
            vocab "http://glossarist.org/ns/"
          end

          map "type", to: :type
          map "normative_status", to: :normative_status
          map "geographical_area", to: :geographical_area
          map "designation", to: :designation
        end
      end

      if respond_to?(:turtle)
        turtle do
          namespace Lutaml::Rdf::Namespaces::SkosNamespace

          predicate :prefLabel,
                    namespace: Lutaml::Rdf::Namespaces::SkosNamespace,
                    to: :designation,
                    lang_tagged: true
        end
      end

      def self.of_yaml(hash, options = {})
        type = hash["type"]

        if type.nil? || /\w/ !~ type
          type = infer_designation_type(hash)
          hash["type"] = type
        end

        if self == Base
          SERIALIZED_TYPES[type].of_yaml(hash)
        else
          unless SERIALIZED_TYPES[self] == type
            raise ArgumentError, "unexpected designation type: #{type}"
          end

          super
        end
      end

      def self.infer_designation_type(hash)
        if hash["international"] || hash["abbreviation_type"]
          "symbol"
        else
          "expression"
        end
      end
    end
  end
end
