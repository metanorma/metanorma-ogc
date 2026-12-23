require "metanorma/processor"
require "metanorma/docx"

module Metanorma
  module Ogc
    class Processor < Metanorma::Processor

      def initialize # rubocop:disable Lint/MissingSuper
        @short = :ogc
        @input_format = :asciidoc
        @asciidoctor_backend = :ogc
      end

      def output_formats
        super.merge(
          html: "html",
          doc: "doc",
          docx: "docx",
          pdf: "pdf",
        )
      end


      def fonts_manifest
        {
          # Lato Light and Lato Black are the weights 300 and 900 the
          # stylesheets ask of the one family; the formula declares no
          # weight for them, so the install leg asks their families
          "Lato" => [300, 400, 700, 900],
          "Arial" => nil,
          "STIX Two Math" => nil,
          "Source Han Sans" => nil,
          "Source Han Sans Normal" => nil,
          "Fira Code" => nil,
          "Courier New" => nil,
          "Times New Roman" => nil,
          "Overpass" => nil,
          "Space Mono" => nil,
        }
      end

      def version
        "Metanorma::Ogc #{Metanorma::Ogc::VERSION}"
      end

      def output(isodoc_node, inname, outname, format, options={})
        options_preprocess(options)
        case format
        when :html
          fonts = { body: options[:bodyfont], header: options[:headerfont],
                    monospace: options[:monospacefont] }.compact
          Metanorma::Core::Isodoc.create(
            :ogc, presxml: false, html_engine: :document,
                  lang: options[:language] || "en",
                  script: options[:script] || "Latn",
                  fonts: fonts.empty? ? nil : fonts
          ).convert(inname, isodoc_node, nil, outname)
        when :doc then IsoDoc::Ogc::WordConvert.new(options)
          .convert(inname, isodoc_node, nil, outname)
        when :docx
          Metanorma::Docx.convert(isodoc_node || inname, outname)
        when :pdf then IsoDoc::Ogc::PdfConvert.new(options)
          .convert(inname, isodoc_node, nil, outname)
        when :presentation then IsoDoc::Ogc::PresentationXMLConvert.new(options)
          .convert(inname, isodoc_node, nil, outname)
        else
          super
        end
      end
    end
  end
end
