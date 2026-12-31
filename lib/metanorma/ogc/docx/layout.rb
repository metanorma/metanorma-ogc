# frozen_string_literal: true

module Metanorma
  module Ogc
    module Docx
      class StandardHeaderFooter < Metanorma::Iso::Docx::HeaderFooterRenderer
        def render_header(part, text, parity: :odd)
          para = styled_paragraph("Header")
          align(para, parity == :odd ? "right" : "left")
          para.runs << Uniword::Wordprocessingml::Run.new(text: text)
          part.paragraphs.replace([para])
        end

        # The document's number, type, stage and language stand at the
        # bottom of the cover, where the Word template has a frame.
        def render_cover_details(part, details)
          part.paragraphs.replace(details.map do |label, value|
            para = styled_paragraph("zzCover")
            para.properties.tabs = Uniword::Properties::Tabs.new(
              tab_stops: [Uniword::Properties::TabStop.new(alignment: "left",
                                                           position: 1980)],
            )
            para.runs.push(
              Uniword::Wordprocessingml::Run.new(text: label),
              Uniword::Wordprocessingml::Run.new(
                tab: Uniword::Wordprocessingml::Tab.new,
              ),
              Uniword::Wordprocessingml::Run.new(text: value),
            )
            para
          end)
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

      class WhitePaperHeaderFooter < Metanorma::Iso::Docx::HeaderFooterRenderer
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
      class Layout < Metanorma::Iso::Docx::SectionManager
        STANDARD = { top: 794, right: 1077, bottom: 567, left: 1077,
                     header: 709, footer: 284, gutter: 0 }.freeze
        WHITE_PAPER = { top: 1440, right: 1440, bottom: 1440, left: 1440,
                        header: 144, footer: 432, gutter: 0 }.freeze
        PAGES = { false => [11_906, 16_838], true => [12_240, 15_840] }.freeze

        def self.text_width(white_paper)
          margins = white_paper ? WHITE_PAPER : STANDARD
          PAGES.fetch(white_paper).first - margins[:left] - margins[:right]
        end

        def initialize(resolver, cover)
          @cover = cover
          @white_paper = cover.white_paper?
          lines = @white_paper ? WhitePaperHeaderFooter : StandardHeaderFooter
          super(resolver, lines.new(resolver))
          @margins = @white_paper ? WHITE_PAPER : STANDARD
          @width, @height = PAGES.fetch(@white_paper)
          @lines = {
            header_text: "Open Geospatial Consortium #{cover.meta[:docnumber]}",
            copyright_text: "© Open Geospatial Consortium " \
                            "#{cover.meta[:docyear]} – All rights reserved",
          }
        end

        def text_width(_section)
          self.class.text_width(@white_paper)
        end

        def insert_cover_section(doc)
          facing_pages(doc.model) unless @white_paper
          section = build_section
          unless @white_paper
            section.title_pg = Uniword::Wordprocessingml::TitlePg.new
          end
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

        # h1 and eh1 both start at the left margin. The first page of a
        # standard ends with the cover details, its even pages with ef1.
        # White papers use f1 on every page.
        def write_cover_parts(doc, refs)
          refs.each do |key, id|
            if key.to_s.start_with?("header")
              write_header_part(doc, id, @lines[:header_text], :cover)
            elsif key == :footer_first
              @hf_renderer.render_cover_details(find_part(doc, id)[:content],
                                                @cover.details)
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
          part_types(cover).to_h do |kind, type|
            index = doc.model.header_footer_parts.of_kind(kind).size
            [:"#{kind}_#{type}", generated_part(doc, kind, index).r_id]
          end
        end

        def part_types(cover)
          return %i[header footer].product(%i[default]) if @white_paper

          types = cover ? %i[default even first] : %i[default even]
          parts = %i[header footer].product(types)
          cover ? parts - [%i[footer default]] : parts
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
