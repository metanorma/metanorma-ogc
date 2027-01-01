# frozen_string_literal: true

module Metanorma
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
          @document = Moxml.new.parse(xml, strict: false)
          image_files.apply(@document)
          prepare
          prune_reference_twins
          @lists = caption_lists
        end

        def to_xml
          @document.to_xml
        end

        # How many heading levels the contents of the Word file lists.
        def contents_levels
          level = %w[doc-toc-heading-levels toc-heading-levels]
            .filter_map { |name| Selectors.at_css(@document, name)&.text }
            .first.to_i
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
          Selectors.css(@document, "ul > li > fmt-name").each do |label|
            (Selectors.at_css(label, "semx") || label).content = DASH
          end
        end

        # The contents list an annex as "Annex A (normative) Title". The title
        # made for the contents leaves out the obligation.
        def prepare_annex_titles
          Selectors.css(@document, "annex").each do |annex|
            obligation = Selectors.at_css(annex, "> fmt-title .fmt-obligation")
            label = Selectors.at_css(
              annex, "> variant-title[type='toc'] .fmt-caption-label"
            )
            label.add_child(" #{obligation.text}") if obligation && label
          end
        end

        # A term's number and its first name share a line: "4.1. dataset".
        def prepare_terms
          Selectors.css(@document, "term").each do |term|
            number = Selectors.at_css(term, "> fmt-name")
            name = Selectors.at_css(term, "> fmt-preferred > p")
            next unless number && name

            # The model of fmt-name keeps inline formatting in semx only.
            number.add_child("\u00a0<semx element='preferred'/>")
            number.elements.last.children = name.children
            name.remove
            drop_empty_names(term)
          end
        end

        # ISO would fall back to the names without formatting.
        def drop_empty_names(term)
          return if Selectors.at_css(term, "> fmt-preferred > *")

          Selectors.css(term, "> fmt-preferred").remove
          Selectors.css(term, "> preferred").remove
        end

        # A citation can carry both semantic text and a rendered hyperlink.
        # Keep the latter exactly once, including its inline formatting.
        def prune_reference_twins
          selector = %w[eref origin xref].map { |tag| "semx[element='#{tag}']" }
          Selectors.css(@document, *selector).each do |wrapper|
            link = Selectors.at_css(wrapper, "fmt-xref")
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
          Selectors.css(visible, "localityStack").remove
          original.remove if visible.text == text
        end

        def prepare_front_matter
          sections = "preface > acknowledgements, preface > executivesummary"
          Selectors.css(@document, sections).each do |node|
            node.name = "clause"
          end
          clause = Selectors.at_css(
            @document, "copyright-statement > clause:first-child"
          )
          if clause
            Selectors.css(clause, "p:not([class])").each do |node|
              node["align"] = "center"
            end
          end
          order_boilerplate
          style_license
        end

        # The title page has the legal notice above the license agreement.
        def order_boilerplate
          license = Selectors.at_css(
            @document, "boilerplate > license-statement"
          )
          legal = Selectors.at_css(@document, "boilerplate > legal-statement")
          license.add_previous_sibling(legal) if license && legal
        end

        def style_license
          selectors = ["license-statement"]
          if cover.white_paper?
            selectors.push("copyright-statement", "legal-statement")
          end
          Selectors.css(@document, selectors.join(", ")).each do |statement|
            Selectors.css(statement, "p:not([class])").each do |p|
              p["class"] = "license"
            end
          end
        end

        def prepare_provisions
          Selectors.css(@document, PROVISIONS).each do |node|
            node.parent.replace(node.children)
          end
          prepare_tables
        end

        def prepare_tables
          @tests = Set.new
          Selectors.css(@document, CAPTIONS["recommendation"]).each do |table|
            unwrap_descriptions(table)
            @tests << table["id"] if table["type"] == "recommendtest"
            table["width"] = "100%"
          end
        end

        # ISO treats semx as inline. A provision description can also contain
        # lists and source code, which must reach the cell's block renderers.
        def unwrap_descriptions(table)
          Selectors.css(table, "td > semx[element='description']")
            .each do |node|
            next unless Selectors.at_css(node, "ul, ol, dl, sourcecode")

            node.replace(node.children)
          end
        end

        def caption_lists
          Selectors.css(@document, "metanorma-extension toc")
            .filter_map do |toc|
            type = toc["type"]
            next unless CAPTIONS.key?(type)

            [toc.text.strip, captions(type)]
          end
        end

        def captions(type)
          nodes = Selectors.css(@document, "#{CAPTIONS.fetch(type)}[id]")
          if type == "recommendation"
            nodes = nodes.sort_by.with_index do |node, i|
              label = Selectors.at_css(node, ".fmt-element-name")&.text
              [ORDER.index(label) || ORDER.size, i]
            end
          end
          nodes.filter_map { |node| caption(node, type) }
        end

        def caption(node, type)
          name = if type == "recommendation"
                   Selectors.at_css(node, "thead p")
                 else
                   node.at_xpath("./*[local-name()='fmt-name']")
                 end
          return unless name

          copy = name.dup
          Selectors.css(copy, "fn").remove
          [node["anchor"] || node["id"], copy.text.split.join(" ")]
        end
      end
    end
  end
end
