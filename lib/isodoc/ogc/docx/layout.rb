# frozen_string_literal: true

module IsoDoc
  module Ogc
    module Docx
      class StandardHeaderFooter < IsoDoc::Iso::Docx::HeaderFooterRenderer
        def render_header(part, text, parity: :odd)
          para = styled_paragraph("Header")
          align(para, parity == :odd ? "right" : "left")
          para.runs << Uniword::Wordprocessingml::Run.new(text: text)
          part.paragraphs.replace([para])
        end

        private

        # In header.html only the decimal page fields are bold. All fields
        # take the same 10 pt size as the rest of the Footer paragraph.
        def page_number_properties(scheme)
          return unless scheme.arabic?

          Uniword::Wordprocessingml::RunProperties.new(
            bold: Uniword::Properties::Bold.new,
          )
        end
      end

      class WhitePaperHeaderFooter < IsoDoc::Iso::Docx::HeaderFooterRenderer
        def render_header(part, _text, **)
          part.paragraphs.replace([styled_paragraph("Header")])
        end

        def render_footer(part, _text, scheme:, **)
          para = styled_paragraph("Footer")
          para.runs.push(Uniword::Wordprocessingml::Run.new(text: "ogc.org"),
                         right_margin_tab,
                         Uniword::Wordprocessingml::Run.new(text: "Page | "),
                         *page_number_runs(scheme))
          part.paragraphs.replace([para])
        end

        private

        # Page numbers inherit the white-paper footer's color and weight.
        def page_number_properties(_scheme); end
      end

      # Named WordSection pages in ogc.scss and ogc_wp.scss override the
      # default page in wordstyle.scss. All measurements here are in twips.
      class Layout < IsoDoc::Iso::Docx::SectionManager
        STANDARD = { top: 794, right: 1077, bottom: 567, left: 1077,
                     header: 709, footer: 284, gutter: 0 }.freeze
        WHITE_PAPER = { top: 1440, right: 1440, bottom: 1440, left: 1440,
                        header: 144, footer: 432, gutter: 0 }.freeze

        def initialize(resolver, cover)
          @white_paper = cover.white_paper?
          lines = @white_paper ? WhitePaperHeaderFooter : StandardHeaderFooter
          super(resolver, lines.new(resolver))
          @margins = @white_paper ? WHITE_PAPER : STANDARD
          @width, @height = @white_paper ? [12_240, 15_840] : [11_906, 16_838]
          @lines = {
            header_text: "Open Geospatial Consortium #{cover.meta[:docnumber]}",
            copyright_text: "© Open Geospatial Consortium " \
                            "#{cover.meta[:docyear]} – All rights reserved",
          }
        end

        def text_width(_section)
          @width - @margins[:left] - @margins[:right]
        end

        def insert_cover_section(doc)
          facing_pages(doc.model) unless @white_paper
          section = build_section
          refs = references(doc, cover: true)
          write_cover_parts(doc, refs)
          add_header_footer_refs(section, refs)
          append_section_paragraph(doc, section)
        end

        def front_matter_scheme
          @white_paper ? body_scheme : super
        end

        def finish_front(doc)
          @template_references[:front] = references(doc)
          insert_front_matter_section(doc, **@lines)
        end

        def finish_body(doc)
          @template_references[:body] = references(doc)
          apply_body_section(doc, **@lines)
        end

        private

        # h1 and eh1 both start at the left margin. The standard cover
        # defines only ef1, while white papers use f1 on every page.
        def write_cover_parts(doc, refs)
          refs.each do |key, id|
            if key.to_s.start_with?("header")
              write_header_part(doc, id, @lines[:header_text], :cover)
            else
              parity = key == :footer_even ? :even : :odd
              write_footer_part(doc, id, @lines[:copyright_text], body_scheme,
                                parity)
            end
          end
        end

        def facing_pages(model)
          model.settings ||= Uniword::Wordprocessingml::Settings.new
          model.settings.even_and_odd_headers =
            Uniword::Wordprocessingml::EvenAndOddHeaders.new
        end

        def references(doc, cover: false)
          types = @white_paper ? %i[default] : %i[default even]
          parts = %i[header footer].product(types)
          parts.delete(%i[footer default]) if cover && !@white_paper
          parts.to_h do |kind, type|
            index = doc.model.header_footer_parts.of_kind(kind).size
            [:"#{kind}_#{type}", blank_cover_part(doc, kind, index).r_id]
          end
        end

        def build_section(**options)
          if @white_paper
            options[:page_numbering] = { format: "decimal", start: 1 }
          end
          section = super(**options, margins: @margins)
          section.page_size.width = @width
          section.page_size.height = @height
          section
        end
      end
    end
  end
end
