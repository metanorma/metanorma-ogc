require "metanorma/processor"
require "metanorma/ogc/docx/converter"

module Metanorma
  module Ogc
    class Processor < Metanorma::Processor
      # :doc and :docx name the same file, and the compile runs output
      # formats in parallel: one DOCX write at a time.
      DOCX_LOCK = Thread::Mutex.new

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
          return if format == :doc && compiling_docx?(isodoc_node, options)

          converter = Metanorma::Ogc::Docx::Converter.new
          return DOCX_LOCK.synchronize do
            converter.convert(inname, isodoc_node, nil, outname)
          end
        end

        options_preprocess(options)
        case format
        when :html
          html_converter(options).convert(inname, isodoc_node, nil, outname)
        when :pdf then Metanorma::Ogc::PdfConvert.new(options)
          .convert(inname, isodoc_node, nil, outname)
        when :presentation then Metanorma::Ogc::Presentation::XMLConvert.new(options)
          .convert(inname, isodoc_node, nil, outname)
        else
          super
        end
      end

      private

      # Compile supplies the presentation file, source filename and shared
      # work directory, and filters output_formats to the selected writers.
      # Standalone callers can have the full list of supported formats.
      def compiling_docx?(node, options)
        node.nil? && options[:sourcefilename] && options[:workdir] &&
          options.dig(:output_formats, :docx)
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
