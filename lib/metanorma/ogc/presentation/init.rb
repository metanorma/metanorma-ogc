require "metanorma/presentation"
require_relative "base_convert"
require_relative "metadata"
require_relative "xref"
require_relative "../i18n"

module Metanorma
  module Ogc
    module Presentation
    module Init
      def metadata_init(lang, script, locale, labels)
        @meta = Metadata.new(lang, script, locale, labels)
      end

      def xref_init(lang, script, _klass, labels, options)
        html = XrefHost.new(language: lang, script: script)
        @xrefs = Xref.new(lang, script, html, labels, options)
      end

      def i18n_init(lang, script, locale, i18nyaml = nil)
        @i18n = I18n.new(lang, script, locale: locale,
                                       i18nyaml: i18nyaml || @i18nyaml)
      end

      def bibrenderer(options = {})
        require_relative "../citation_style"

        Metanorma::Ogc::CitationStyle.new(options
          .merge(language: @lang, script: @script, i18nhash: @i18n.get))
      end

      def fileloc(loc)
        File.join(File.dirname(__FILE__), loc)
      end

      def submittingorgs_path
        "//xmlns:bibdata/xmlns:contributor[xmlns:role/@type = 'author']/" \
          "xmlns:organization[xmlns:name != 'Open Geospatial Consortium' and " \
          "(not(xmlns:abbreviation) or xmlns:abbreviation != 'OGC')]/xmlns:name"
      end
    end

    class XrefHost < Metanorma::Presentation::Convert
      include BaseConvert
      include Init
    end
  end
end
end
