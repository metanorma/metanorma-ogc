# frozen_string_literal: true

require "moxml"

module Metanorma
  module Ogc
    module Docx
      # CSS queries with the semantics Nokogiri gave the OGC Word converter:
      # type selectors match elements in any namespace, and a selector may
      # start with a child combinator. Moxml translates type selectors to
      # namespace-bound name tests and rejects a leading combinator.
      module Selectors
        module_function

        def css(node, *selectors)
          node.xpath(to_xpath(node, selectors))
        end

        def at_css(node, selector)
          node.at_xpath(to_xpath(node, selector))
        end

        def to_xpath(node, selectors)
          Array(selectors).flatten.flat_map do |selector|
            Moxml::Css.split_top_level(selector.to_s).map do |part|
              one(node, part.strip)
            end
          end.uniq.join(" | ")
        end

        def one(node, selector)
          return leading_child(selector) if selector.start_with?(">")

          absolute = node.document?
          Moxml::Css.to_xpath(selector, absolute: absolute, local_names: true)
        end

        def leading_child(selector)
          xpath = Moxml::Css.to_xpath(selector.sub(/\A>\s*/, ""),
                                      absolute: false, local_names: true)
          xpath.sub(%r{\A\.//}, "./")
        end
      end
    end
  end
end
