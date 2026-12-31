require "metanorma/presentation"
require_relative "sections"
require "fileutils"

module Metanorma
  module Ogc
    module Presentation
    module BaseConvert
      def example_parse(node, out)
        name = node.at(ns("./fmt-name"))
        example_name_parse(node, out, name) # if name
        super
      end

      def example_label(node, div, name); end

      def example_name_parse(_node, div, name)
        div.p class: "SourceTitle", style: "text-align:center;" do |p|
          name&.children&.each { |n| parse(n, p) }
        end
      end

      def middle_clause(_docxml)
        "//clause[parent::sections][not(@type = 'scope' or " \
          "@type = 'conformance')][not(descendant::terms)]" \
          "[not(descendant::references)]"
      end

      def table_attrs(node)
        ret = super
        style = node["style"] || "border-collapse:collapse;border-spacing:0;"
        %w(recommendation requirement permission).include?(node["class"]) and
          ret = ret.merge(class: node["type"], style: style)
        ret
      end

      def make_tr_attr(cell, row, totalrows, header, bordered)
        ret = super
        if cell.at("./ancestor::xmlns:table[@class = 'recommendation'] | " \
                   "./ancestor::xmlns:table[@class = 'requirement'] | " \
                   "./ancestor::xmlns:table[@class = 'permission']")
          ret[:style] = "vertical-align:top;#{ret['style']}"
          ret[:class] = "recommend"
        end
        ret
      end

      def para_class(node)
        if node["class"] == "RecommendationLabel"
          node["class"] = nil
          ret = super
          node["class"] = "RecommendationLabel"
          ret
        else super
        end
      end
    end
  end
end
end
