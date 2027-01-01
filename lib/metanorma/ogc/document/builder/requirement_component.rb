# frozen_string_literal: true

module Metanorma
  module Ogc
    module Document
      class Builder
        # The OGC requirement component: a requirement's `<component>` block.
        # OGC abstract tests nest step components inside a test-method
        # component; the shared requirement component model has no nested
        # component attribute, so the OGC model adds one.
        class RequirementComponent <
            ::Metanorma::Document::Components::Blocks::RequirementComponent
          attribute :component,
                    "Metanorma::Ogc::Document::Builder::RequirementComponent",
                    collection: true

          xml do
            element "component"
            ordered
            map_attribute "id", to: :id
            map_attribute "class", to: :class_attr
            map_attribute "exclude", to: :exclude, render_default: true
            map_element "p", to: :p
            map_element "ul", to: :ul
            map_element "ol", to: :ol
            map_element "sourcecode", to: :sourcecode
            map_element "table", to: :table
            map_element "example", to: :example
            map_element "note", to: :note
            map_element "figure", to: :figure
            map_element "component", to: :component
          end
        end
      end
    end
  end
end
