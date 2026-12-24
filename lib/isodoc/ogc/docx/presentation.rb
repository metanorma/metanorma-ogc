# frozen_string_literal: true

module IsoDoc
  module Ogc
    module Docx
      # Keep the rendered provisions and OGC front matter that the ISO grammar
      # would otherwise discard. Read the caption lists before ISO prunes the
      # presentation metadata.
      class Presentation
        CAPTIONS = {
          "table" => "table:not([class='modspec'])",
          "figure" => "figure",
          "recommendation" => "table[class='modspec']",
        }.freeze
        PROVISIONS = "requirement > fmt-provision, recommendation > " \
                     "fmt-provision, permission > fmt-provision"
        ORDER = ["Requirements class", "Recommendations class",
                 "Permissions class", "Requirement", "Recommendation",
                 "Permission", "Conformance class", "Abstract test",
                 "Requirements test", "Recommendations test",
                 "Permissions test"].freeze

        # The Word template marks unordered lists with dashes.
        DASH = "—"

        attr_reader :lists, :tests, :cover

        def initialize(source, image_files)
          xml = source.to_s
          xml = File.read(xml, encoding: "UTF-8") if File.file?(xml)
          @cover = Cover.new(xml)
          @document = Nokogiri::XML(xml, &:huge)
          image_files.apply(@document)
          prepare
          prune_reference_twins
          @lists = caption_lists
        end

        def to_xml
          @document.to_xml(save_with: Nokogiri::XML::Node::SaveOptions::AS_XML)
        end

        # How many heading levels the contents of the Word file lists.
        def contents_levels
          level = %w[doc-toc-heading-levels toc-heading-levels]
            .filter_map { |name| @document.at_css(name)&.text }.first.to_i
          level.positive? ? level : 2
        end

        private

        def prepare
          prepare_front_matter
          prepare_provisions
          prepare_lists
          prepare_annex_titles
          prepare_terms
          ImageSizes.new(Layout.text_width(cover.white_paper?)).apply(@document)
        end

        def prepare_lists
          @document.css("ul > li > fmt-name").each do |label|
            (label.at_css("semx") || label).content = DASH
          end
        end

        # The contents list an annex as "Annex A (normative) Title". The title
        # made for the contents leaves out the obligation.
        def prepare_annex_titles
          @document.css("annex").each do |annex|
            obligation = annex.at_css("> fmt-title .fmt-obligation")
            label = annex.at_css(
              "> variant-title[type='toc'] .fmt-caption-label",
            )
            label.add_child(" #{obligation.text}") if obligation && label
          end
        end

        # A term's number and its first name share a line: "4.1. dataset".
        def prepare_terms
          @document.css("term").each do |term|
            number = term.at_css("> fmt-name")
            name = term.at_css("> fmt-preferred > p")
            next unless number && name

            # The model of fmt-name keeps inline formatting in semx only.
            number.add_child("\u00a0<semx element='preferred'/>")
            number.last_element_child.children = name.children
            name.remove
            drop_empty_names(term)
          end
        end

        # ISO would fall back to the names without formatting.
        def drop_empty_names(term)
          return if term.at_css("> fmt-preferred > *")

          term.css("> fmt-preferred").remove
          term.css("> preferred").remove
        end

        # A citation can carry both semantic text and a rendered hyperlink.
        # Keep the latter exactly once, including its inline formatting.
        def prune_reference_twins
          selector = %w[eref origin xref].map { |tag| "semx[element='#{tag}']" }
          @document.css(*selector).each do |wrapper|
            link = wrapper.at_css("fmt-xref")
            next unless link && !link.text.empty?

            prune_original(wrapper, link.text)
          end
        end

        def prune_original(wrapper, text)
          original = wrapper.previous_element
          return unless original && wrapper["source"]
          return unless original["id"] == wrapper["source"]
          return unless original.name == wrapper["element"]

          # Locality metadata is part of the semantic citation only.
          visible = original.dup
          visible.css("localityStack").remove
          original.remove if visible.text == text
        end

        def prepare_front_matter
          sections = "preface > acknowledgements, preface > executivesummary"
          @document.css(sections).each { |node| node.name = "clause" }
          @document.at_css("copyright-statement > clause:first-child")
            &.css("p:not([class])")&.each { |node| node["align"] = "center" }
          order_boilerplate
          style_license
        end

        # The title page has the legal notice above the license agreement.
        def order_boilerplate
          license = @document.at_css("boilerplate > license-statement")
          legal = @document.at_css("boilerplate > legal-statement")
          license.add_previous_sibling(legal) if license && legal
        end

        def style_license
          selectors = ["license-statement"]
          if cover.white_paper?
            selectors.push("copyright-statement", "legal-statement")
          end
          @document.css(selectors.join(", ")).each do |statement|
            statement.css("p:not([class])").each { |p| p["class"] = "license" }
          end
        end

        def prepare_provisions
          @document.css(PROVISIONS).each do |node|
            node.parent.replace(node.children)
          end
          prepare_tables
        end

        def prepare_tables
          @tests = Set.new
          @document.css(CAPTIONS["recommendation"]).each do |table|
            unwrap_descriptions(table)
            @tests << table["id"] if table["type"] == "recommendtest"
            table["width"] = "100%"
          end
        end

        # ISO treats semx as inline. A provision description can also contain
        # lists and source code, which must reach the cell's block renderers.
        def unwrap_descriptions(table)
          table.css("td > semx[element='description']").each do |node|
            next unless node.at_css("ul, ol, dl, sourcecode")

            node.replace(node.children)
          end
        end

        def caption_lists
          @document.css("metanorma-extension toc").filter_map do |toc|
            type = toc["type"]
            next unless CAPTIONS.key?(type)

            [toc.text.strip, captions(type)]
          end
        end

        def captions(type)
          nodes = @document.css("#{CAPTIONS.fetch(type)}[id]")
          if type == "recommendation"
            nodes = nodes.sort_by.with_index do |node, i|
              label = node.at_css(".fmt-element-name")&.text
              [ORDER.index(label) || ORDER.size, i]
            end
          end
          nodes.filter_map { |node| caption(node, type) }
        end

        def caption(node, type)
          name = if type == "recommendation"
                   node.at_css("thead p")
                 else
                   node.at_xpath("./*[local-name()='fmt-name']")
                 end
          return unless name

          copy = name.dup
          copy.css("fn").remove
          [node["anchor"] || node["id"], copy.text.split.join(" ")]
        end
      end
    end
  end
end
