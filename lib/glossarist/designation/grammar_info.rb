module Glossarist
  module Designation
    class GrammarInfo < Lutaml::Model::Serializable
      attribute :gender, :string,
                values: Glossarist::GlossaryDefinition::GRAMMAR_INFO_GENDERS, collection: true
      attribute :number, :string,
                values: Glossarist::GlossaryDefinition::GRAMMAR_INFO_NUMBERS, collection: true
      attribute :part_of_speech, :string,
                values: Glossarist::GlossaryDefinition::GRAMMAR_INFO_BOOLEAN_ATTRIBUTES

      key_value do
        map :gender, to: :gender
        map :number, to: :number

        map %i[part_of_speech partOfSpeech],
            with: { to: :part_of_speech_to_yaml,
                    from: :part_of_speech_from_yaml }
        Glossarist::GlossaryDefinition::GRAMMAR_INFO_BOOLEAN_ATTRIBUTES.each do |bool_attr|
          map bool_attr,
              with: { to: :"part_of_speech_#{bool_attr}_to_yaml",
                      from: :"part_of_speech_#{bool_attr}_from_yaml" }
        end
      end

      def part_of_speech_from_yaml(model, value)
        model.part_of_speech = value
      end

      def part_of_speech_to_yaml(model, doc); end

      Glossarist::GlossaryDefinition::GRAMMAR_INFO_BOOLEAN_ATTRIBUTES.each do |bool_attr|
        # The bodies are made shareable: a define_method block is an
        # un-shareable Proc, so calling the generated mapping method from
        # a non-main Ractor raises. The captured name must be frozen to
        # be shareable.
        attribute_name = bool_attr.freeze
        define_method(:"part_of_speech_#{attribute_name}_from_yaml",
                      Ractor.make_shareable(->(model, value) {
                        model.public_send("#{attribute_name}=", value)
                      }))

        define_method(:"part_of_speech_#{attribute_name}_to_yaml",
                      Ractor.make_shareable(->(model, doc) {
                        doc[attribute_name] = model.public_send("#{attribute_name}?")
                      }))
      end
    end
  end
end
