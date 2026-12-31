require_relative "presentation/base_convert"
require "metanorma/output"

module Metanorma
  module Ogc
    # A {Converter} implementation that generates PDF HTML output, and a
    # document schema encapsulation of the document for validation
    class PdfConvert < ::Metanorma::Output::XslfoConvert
      def presentation_xml_converter
        Presentation::XMLConvert.new(language: @lang, script: @script)
      end

      def initialize(options)
        @libdir = File.expand_path("../../isodoc/ogc", __dir__)
        super
      end

      def pdf_stylesheet(_docxml)
        %w(white-paper).include? @doctype or @doctype = "standard"
        "ogc.#{@doctype}.xsl"
      end
    end
  end
end
