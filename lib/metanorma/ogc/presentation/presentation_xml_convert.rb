require_relative "init"
require_relative "assets"
require_relative "presentation_sections"

module Metanorma
  module Ogc
    module Presentation
    class XMLConvert < Metanorma::Presentation::XMLConvert

      def presentation_xml_converter
        self.class.new(language: @lang, script: @script)
      end
      def initialize(options)
        @libdir = File.dirname(__FILE__)
        super
        @source_theme ||= "ogc"
      end

      # Core's svg_load resolves against @libdir/html; the flavor reads its
      # presentation assets from ASSET_DIR.
      def svg_load(directory, filename)
        path = File.join(ASSET_DIR, *directory, filename)
        File.exist?(path) or return
        File.read(path).sub('<?xml version="1.0" encoding="UTF-8"?>', "")
      end

      def convert1(docxml, filename, dir)
        info docxml, nil
        unnumber_biblio(docxml)
        super
      end


      def bibdata(docxml)
        docxml.xpath(ns("//bibdata/contributor[@type = 'author']")).each do |a|
          a.at(ns("./description"))&.text == "contributor" and
            a["type"] = "contributor"
        end
        super
      end

      UPDATE_RELATIONS = <<~XPATH.freeze
        //bibdata/relation[@type = 'updatedBy' or @type = 'merges' or @type = 'splits' or @type = 'hasDraft']/bibitem
      XPATH

      def bibdata_i18n(bib)
        doctype = bib&.at(ns("./ext/doctype"))
        rename_stage(bib&.at(ns("./status/stage")), doctype, bib)
        rename_doctype(doctype, bib&.at(ns("./date[@type = 'published']")) ||
                       bib&.at(ns("./date[@type = 'issued']")))
        super
        bibdata_logos(bib)
      end

      def bibdata_logos(bibdata)
        ogc = bibdata.at(ns("./contributor[role/@type = 'publisher']/" \
                            "organization[abbreviation = 'OGC']")) or return
        date = bibdata.document.at(ns("//presentation-metadata/document-scheme"))
        ogc << logo_select(date&.text)
      end

      def logo_select(date)
        case date
        when "2018"
          <<~XML
            <logo type="html-blue"><image src="#{File.join(ASSET_DIR, 'logo.2018.png')}" mimetype="image/png"/></logo>
            <logo type="html-white"><image src="#{File.join(ASSET_DIR, 'logo.2018-white.png')}" mimetype="image/png"/></logo>
            <logo type="word"><image src="#{File.join(ASSET_DIR, 'logo.2018.png')}" mimetype="image/png"/></logo>
          XML
        when "2022"
          <<~XML
            <logo type="html-blue"><image src="" mimetype="image/svg+xml">#{svg_load('', 'logo.2021.svg')}</image></logo>
            <logo type="html-white"><image src="" mimetype="image/svg+xml">#{svg_load('', 'logo.2021-white.svg')}</image></logo>
            <logo type="word"><image src="#{File.join(ASSET_DIR, 'logo.2021.png')}" mimetype="image/png"/></logo>
          XML
        else # "2026"
          <<~XML
            <logo type="html-blue"><image src="" mimetype="image/svg+xml">#{svg_load(%w(Logos_2026 1_Blue_Logos), 'OGC-new-logo.svg')}</image></logo>
            <logo type="html-white"><image src="" mimetype="image/svg+xml">#{svg_load(%w(Logos_2026 3_Reverse_Logos), 'OGC-new-logo-white.svg')}</image></logo>
            <logo type="word"><image src="#{File.join(ASSET_DIR, 'Logos_2026', '1_Blue_Logos', 'OGC-new-logo.png')}" mimetype="image/png"/></logo>
          XML
        end
      end

      def rename_stage(stage, doctype, _bib)
        stage&.text == "approved" &&
          !%w(standard abstract-specification-topic draft-standard
              community-standard).include?(doctype&.text) and
          stage.children = "published"
      end

      def rename_doctype(doctype, date)
        (doctype&.text == "white-paper" && date) or return
        Date.iso8601(date.text) >= Date.iso8601("2021-12-16") and
          doctype.children = "technical-paper"
      end

      def ol_depth(node)
        node["class"] == "steps" ||
          node.at(".//ancestor::xmlns:ol[@class = 'steps']") or return super
        idx = node.xpath("./ancestor-or-self::xmlns:ol[@class = 'steps']").size
        %i(arabic alphabet roman alphabet_upper roman_upper)[(idx - 1) % 5]
      end

      def termsource_label(elem, sources)
        elem.replace(l10n("[<strong>#{@i18n.source}:</strong> " \
                          "#{sources}]"))
      end

      def bibliography_bibitem_number_skip(bibitem)
        implicit_reference(bibitem) ||
          bibitem.at(ns(".//docidentifier[@type = 'metanorma-ordinal']")) ||
          bibitem["hidden"] == "true" || bibitem.parent["hidden"] == "true"
      end

      def bibrender_formattedref(formattedref, xml); end

      def norm_ref_entry_code(_ordinal, _idents, _standard, _datefn, _bib)
        ""
      end

      # if ids is just a number, only use that ([1] Non-Standard)
      # else, use both ordinal, as prefix, and ids
      def biblio_ref_entry_code(ordinal, ids, standard, datefn, _bib)
        standard and return "[#{ordinal}]<tab/>"
        ret = ids[:ordinal] || ids[:content] || ids[:metanorma] || "[#{ordinal}]"
        prefix_bracketed_ref("#{ret}#{datefn}")
      end

      def deprecates(elem)
        elem.xpath(ns(".//semx[@element = 'deprecates']")).each do |s|
          s.next = "&#xa0;<span class='DeprecatedLabel'>#{@i18n.deprecated}</span>"
        end
      end

      def admits(elem)
        elem.xpath(ns(".//semx[@element = 'admitted']")).each do |s|
          s.next = "&#xa0;<span class='AdmittedLabel'>#{@i18n.admitted}</span>"
        end
      end

      def source_label(elem)
        labelled_ancestor(elem) and return
        n = @xrefs.get[elem["id"]]
        lbl = labelled_autonum(lower2cap(@i18n.sourcecode), elem["id"],
                               n&.dig(:label))
        prefix_name(elem, { caption: block_delim }, lbl, "name")
      end

      def references(docxml)
        unnumber_biblio(docxml)
        super
      end

      # prevent Eng Rept Biblio, which appears before Annexes, being numbered
      # needs to happen before xrefs first invoked
      def unnumber_biblio(docxml)
        @doctype == "engineering-report" or return
        b = docxml.at(ns(@xrefs.klass.bibliography_xpath)) or return
        b["unnumbered"] = true
      end

      def note_delim(_elem)
        ":<tab/>"
      end

      def reference_name(ref)
        super
        ogc_draft_ref?(ref) or return
        @xrefs.get[ref["id"]] =
          { xref: "#{@xrefs.get[ref['id']][:xref]} (draft)" }
      end

      def ogc_draft_ref?(ref)
        ref.at(ns("./docidentifier[@type = 'OGC']")) or return false
        status = ref.at(ns("./status/stage"))&.text or return false
        !%w(approved published deprecated retired).include?(status)
      end

      def ul_label_list(_elem)
        if @doctype == "white-paper" then %w(&#x2014;)
        else %w(&#x2022;)
        end
      end

      def ol_label_template(_elem)
        super
          .merge({
                   alphabet_upper: %{%<span class="fmt-label-delim">)</span>},
                   arabic: %{%<span class="fmt-label-delim">.</span>},
                 })
      end

      include Init
    end
  end
end
end
