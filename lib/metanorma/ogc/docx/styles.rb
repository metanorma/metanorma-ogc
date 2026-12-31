# frozen_string_literal: true

module Metanorma
  module Ogc
    module Docx
      # Map ISO renderer roles onto the OGC Word styles. The base mapping
      # supplies the remaining Uniword styles, including literal list labels.
      class Styles < Metanorma::Docx::StyleMapping
        def initialize(white_paper)
          super()
          @white_paper = white_paper
          character_styles[:highlight] = "fmt-hi"
          paragraph_styles.merge!(
            license: "license",
            header_centered: "Header", footer_centered: "Footer",
            table_body: "Tablebody", table_header: "Tablehead",
            table_header_row: "Tablehead", table_title: "TableTitle",
            table_title_annex: "TableTitle", figure_title: "FigureTitle",
            figure_title_annex: "FigureTitle", annex: "ANNEX",
            annex_heading1: "ANNEX", terms: "Terms", biblio_entry: "Biblio"
          )
          define_styles
          define_headings
        end

        def apply(model)
          styles = model.styles_configuration
          style_definitions.each_key { |id| styles.remove_style(id) }
          Metanorma::Docx::StyleSheet.new(self).apply(model)
          set_default(styles.style_by_id("Normal"))
          contents_tabs(styles)
          shade_bands(styles) if @white_paper
          styles.style_by_id("fmt-hi").rPr = Uniword::Wordprocessingml::RunProperties.new(
            highlight: Uniword::Properties::Highlight.new(value: "yellow"),
          )
        end

        private

        def set_default(normal)
          normal.basedOn = nil
          normal.default = true
        end

        # A dotted line leads to the page number at the right margin.
        def contents_tabs(styles)
          stop = Uniword::Properties::TabStop.new(
            alignment: "right", leader: "dot",
            position: Layout.text_width(@white_paper)
          )
          (1..9).each do |level|
            format = styles.style_by_id("TOC#{level}").pPr
            format.tabs = Uniword::Properties::Tabs.new(tab_stops: [stop])
            format.indentation.right = 500 # Long titles wrap before the number.
          end
        end

        # Use paragraph backgrounds for the navy bands in header_wp.html
        # and the white-paper title frame.
        def shade_bands(styles)
          %w[Title Header Footer].each do |id|
            style = styles.style_by_id(id)
            style.pPr ||= Uniword::Wordprocessingml::ParagraphProperties.new
            style.pPr.shading = Uniword::Properties::Shading.new(
              pattern: "clear", fill: "003366",
            )
          end
        end

        def define_styles
          style_definitions.merge!(
            "fmt-hi" => { "type" => "character" },
            "license" => { "size" => 10 },
            "Normal" => { "font" => @white_paper ? "Roboto" : "EB Garamond",
                          "size" => @white_paper ? 11 : 10.5 },
            "CoverOrganization" => { "align" => "right", "bold" => true,
                                     "size" => 18 },
            "CoverMetadata" => { "align" => "right", "size" => 10 },
            "zzCover" => { "size" => 10, "spacing_after" => 120 },
            "Header" => { "size" => 10 },
            "Footer" => { "size" => @white_paper ? 11 : 10 },
            "Tablebody" => { "size" => 10, "spacing_before" => 60,
                             "spacing_after" => 60 },
            "Tablehead" => { "based_on" => "Tablebody", "bold" => true },
            "TableTitle" => { "based_on" => "Caption", "keep_next" => true },
            "FigureTitle" => { "name" => "Figure Caption",
                               "based_on" => "Caption" },
            "ANNEX" => { "based_on" => "Heading1", "size" => 12,
                         "align" => "center", "color" => "0E1A85" },
            "Terms" => style_definitions.fetch("Term"),
            "Biblio" => style_definitions.fetch("Bibliography"),
          )
          style_definitions["BoilerplateHeading"]["align"] = "center"
          define_contents
          define_sizes
        end

        # MsoToc1 and MsoToc2 of wordstyle.scss: bold, and only the first
        # level has space above it.
        def define_contents
          (1..9).each do |level|
            style_definitions["TOC#{level}"].merge!(
              "bold" => true, "indent_left" => 400, "indent_hanging" => 400,
              "spacing_before" => level == 1 ? 120 : 0, "spacing_after" => 0
            )
          end
        end

        def white_paper_colors
          style_definitions["Title"].merge!(
            "color" => "FFFFFF", "align" => "left", "bold" => false,
          )
          style_definitions["Footer"]["color"] = "E7E6E6"
          # Leaves room for the logo at the end of the title page.
          style_definitions["CoverMetadata"]["spacing_after"] = 60
        end

        def define_sizes
          style_definitions["Title"]["size"] = @white_paper ? 36 : 24
          white_paper_colors if @white_paper
          style_definitions["FootnoteText"]["size"] = @white_paper ? 11 : 10
          %w[SourceCode InlineCode].each do |id|
            style_definitions[id].merge!("font" => "Courier Prime",
                                         "size" => 10)
          end
        end

        def define_headings
          sizes = @white_paper ? [26, 18, 12, 11] : [13, 12, 11, 11]
          colors = %w[3B3838 152B4D 152B4D 1F4E79]
          6.times do |i|
            style_definitions["Heading#{i + 1}"] = {
              "name" => "heading #{i + 1}", "outline_level" => i,
              "keep_next" => true,
              "size" => sizes.fetch(i, 11), "bold" => !@white_paper || i == 2,
              "font" => @white_paper ? "Lato" : "EB Garamond",
              "color" => @white_paper ? colors.fetch(i, colors.last) : "0E1A85",
              "spacing_before" => i.zero? ? 270 : 60, "spacing_after" => 240
            }
          end
        end
      end
    end
  end
end
