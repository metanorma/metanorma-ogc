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
          doc: "docx",
          docx: "docx",
          pdf: "pdf",
        )
      end

      def use_presentation_xml(ext)
        ext == :docx || super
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
        if %i[doc docx].include?(format)
          # Compile passes only the formats selected for this build. Both
          # aliases target the same file, so let :docx own it when selected.
          return if format == :doc && options.dig(:output_formats, :docx)

          return Metanorma::Docx.convert(isodoc_node || inname,
                                         docx_path(inname, outname))
        end

        options_preprocess(options)
        case format
        when :html
          html_converter(options).convert(inname, isodoc_node, nil, outname)
        when :pdf then IsoDoc::Ogc::PdfConvert.new(options)
          .convert(inname, isodoc_node, nil, outname)
        when :presentation then IsoDoc::Ogc::PresentationXMLConvert.new(options)
          .convert(inname, isodoc_node, nil, outname)
        else
          super
        end
      end

      private

      def docx_path(input, output)
        output ||= input.to_s.sub(/(?:\.presentation)?\.xml\z/i, "")
        output.to_s.sub(/(?:\.docx?)?\z/i, ".docx")
      end

      def html_converter(options)
        fonts = { body: options[:bodyfont], header: options[:headerfont],
                  monospace: options[:monospacefont] }.compact
        Metanorma::Core::Isodoc.create(
          :ogc, presxml: false, html_engine: :document,
                lang: options[:language] || "en",
                script: options[:script] || "Latn",
                fonts: fonts.empty? ? nil : fonts
        )
      end
    end
  end
end
