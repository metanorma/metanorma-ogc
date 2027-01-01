# frozen_string_literal: true

require_relative "../presentation/init"
require_relative "../presentation/assets"
require "moxml"

module Metanorma
  module Ogc
    module Docx
      class Cover
        attr_reader :meta

        def initialize(xml)
          document = Moxml.new.parse(xml, strict: false)
          @host = XrefHost.new({})
          @host.docxml_var_init(document)
          @host.convert_i18n_init(document)
          labels = @host.i18n
          @host.metadata_init(labels.lang, labels.script, labels.locale, labels)
          @meta = @host.info(document, nil)
        end

        def white_paper?
          meta[:doctype] == "White Paper"
        end

        # [label, value] of each line in the frame of the title page, for
        # example ["Document type:", "OGC® Standard"].
        def details
          title_page.css("p.zzCover").map do |node|
            label, value = text(node).split(":", 2)
            ["#{label}:", value.to_s.strip]
          end
        end

        def render(doc)
          render_title(doc)
          yield if block_given? # Boilerplate precedes the white-paper logo.
          render_logo(doc) if white_paper?
        end

        private

        def render_title(doc)
          title_page.css("p:not(.zzCover)").each do |node|
            next if text(node).empty?

            para = Uniword::Builder::ParagraphBuilder.new
            para.style = style(node)
            para << text(node)
            doc << para
          end
        end

        def text(node)
          node.text.gsub(/[[:space:]]+/, " ").strip
        end

        def render_logo(doc)
          para = Uniword::Builder::ParagraphBuilder.new
          para.align = :center
          para.spacing(before: 567) # 1 cm
          para << logo_run(doc)
          doc << para
        end

        def logo_run(doc)
          # The white-paper title page specifies 163.05 × 70.5 pt in EMUs.
          run = Uniword::Builder::ImageBuilder.create_run(
            doc, logo_path, width: 2_070_735, height: 895_350,
                            alt_text: "Open Geospatial Consortium"
          )
          # VML cropbottom="10070f" uses 65536ths, DrawingML uses 100000ths.
          picture = run.drawings.first.inline.graphic.graphic_data.picture
          picture.blip_fill.src_rect =
            Uniword::Picture::PictureSourceRect.new(b: 15_366)
          run
        end

        # Published presentation XML can point to another installation's
        # absolute path. Resolve the same Word asset in this gem.
        def logo_path
          path = meta[:logo_word].to_s
          return path if File.file?(path)

          asset = case File.basename(path)
                  when "OGC-new-logo.png"
                    "Logos_2026/1_Blue_Logos/OGC-new-logo.png"
                  when "logo.2021.png" then "logo.2021.png"
                  else "logo.2018.png"
                  end
          File.join(Metanorma::Ogc::Presentation::ASSET_DIR, asset)
        end

        def title_page
          filename = "word_ogc_titlepage#{'_wp' if white_paper?}.html"
          template = File.read(File.join(Metanorma::Ogc::Presentation::ASSET_DIR, filename))
          Moxml.new.parse_html(@host.populate_template(template))
        end

        def style(node)
          if node["align"] == "right"
            return node.at_css("b") ? "CoverOrganization" : "CoverMetadata"
          end

          "Title"
        end
      end
    end
  end
end
