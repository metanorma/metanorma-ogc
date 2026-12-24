# frozen_string_literal: true

require_relative "../init"

module IsoDoc
  module Ogc
    module Docx
      class Cover
        attr_reader :meta

        def initialize(xml)
          document = Nokogiri::XML(xml, &:huge)
          document.root.default_namespace = ""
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

        def render(doc)
          render_logo(doc) if white_paper?
          title_page.css("p").each do |node|
            text = node.text.gsub(/[[:space:]]+/, " ").strip
            next if text.empty?

            para = Uniword::Builder::ParagraphBuilder.new
            para.style = style(node)
            para << text
            doc << para
          end
        end

        private

        def render_logo(doc)
          path = meta[:logo_word].to_s
          unless File.file?(path)
            path = File.expand_path("../html/logo.2018.png", __dir__)
          end
          # The white-paper title page specifies 163.05 × 70.5 pt in EMUs.
          doc.image(path, width: 2_070_735, height: 895_350,
                          alt_text: "Open Geospatial Consortium")
        end

        def title_page
          filename = "word_ogc_titlepage#{'_wp' if white_paper?}.html"
          template = File.read(File.join(__dir__, "../html", filename))
          Nokogiri::HTML.fragment(@host.populate_template(template))
        end

        def style(node)
          return "zzCover" if node["class"] == "zzCover"
          if node["align"] == "right"
            return node.at_css("b") ? "CoverOrganization" : "CoverMetadata"
          end

          "Title"
        end
      end
    end
  end
end
