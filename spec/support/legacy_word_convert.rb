# frozen_string_literal: true

# Reference renderer for the legacy-to-DOCX sample comparison only.
# The gem excludes spec/ and does not depend on the legacy Word stack.
require "metanorma/ogc/presentation"

return unless defined?(IsoDoc::WordConvert)

module IsoDoc
  module Ogc
    class WordConvert < IsoDoc::WordConvert
      def initialize(options)
        @libdir = File.expand_path("../../lib/isodoc/ogc", __dir__)
        super
      end

      def default_fonts(_options)
        {
          bodyfont: '"EB Garamond",serif',
          headerfont: '"EB Garamond",serif',
          monospacefont: '"Courier Prime",monospace',
          normalfontsize: "10.5pt",
          monospacefontsize: "10.0pt",
          footnotefontsize: "10.0pt",
          smallerfontsize: "10.0pt",
        }
      end

      def default_file_locations(_options)
        {
          wordstylesheet: html_doc_path("wordstyle.scss"),
          standardstylesheet: html_doc_path("ogc.scss"),
          header: html_doc_path("header.html"),
          wordcoverpage: html_doc_path("word_ogc_titlepage.html"),
          wordintropage: html_doc_path("word_ogc_intro.html"),
          ulstyle: "l3",
          olstyle: "l2",
        }
      end

      def convert1(docxml, filename, dir)
        if @doctype == "white-paper"
          white_paper_config(options)
        end
        super
      end

      def white_paper_config(options)
        @wordstylesheet_name = html_doc_path("wordstyle_wp.scss")
        @standardstylesheet_name = html_doc_path("ogc_wp.scss")
        @wordcoverpage = html_doc_path("word_ogc_titlepage_wp.html")
        @wordintropage = html_doc_path("word_ogc_intro_wp.html")
        @header = html_doc_path("header_wp.html")
        options[:bodyfont] = '"Roboto",sans-serif'
        options[:headerfont] = '"Lato",sans-serif'
        options[:normalfontsize] = "11.0pt"
        options[:footnotefontsize] = "11.0pt"
      end

      def make_body(xml, docxml)
        body_attr = { lang: "EN-US", link: "blue", vlink: "#954F72" }
        xml.body **body_attr do |body|
          make_body1(body, docxml)
          make_body2(body, docxml)
          make_body3(body, docxml)
        end
      end

      def header_strip(hdr)
        hdr = hdr.to_s.gsub(/<\/?p[^<>]*>/, "")
        super
      end

      SORT_KEYS = {
        "requirements class" => "01", "recommendations class" => "02",
        "permissions class" => "03", "requirement" => "04",
        "recommendation" => "05", "permission" => "06",
        "conformance class" => "07", "abstract test" => "08",
        "requirements test" => "09", "recommendations test" => "10",
        "permissions test" => "11"
      }.freeze

      def recommmendation_sort_key1(type)
        SORT_KEYS.fetch(type.downcase, "z")
      end

      def make_body2(body, docxml)
        @prefacenum = 0
        super
      end

      def word_cleanup(docxml)
        super
        word_recommend_cleanup(docxml)
        word_copyright_cleanup(docxml)
        word_license_cleanup(docxml)
        word_term_cleanup(docxml)
        docxml
      end

      def word_license_cleanup(docxml)
        x = "//div[@class = 'boilerplate-license']//p[not(@class)]"
        docxml.xpath(x).each do |p|
          p["class"] = "license"
        end
      end

      # center only the Copyright notice
      def word_copyright_cleanup(docxml)
        x = "//div[@class = 'boilerplate-copyright']/div[1]/p[not(@class)]"
        docxml.xpath(x).each { |p| p["align"] = "center" }
        return unless @doctype == "white-paper"

        docxml.xpath("//div[@class = 'boilerplate-copyright']//p[not(@class)]")
          .each { |p| p["class"] = "license" }
        docxml.xpath("//div[@class = 'boilerplate-legal']//p[not(@class)]")
          .each { |p| p["class"] = "license" }
      end

      def word_term_cleanup(docxml)
        docxml.xpath("//p[@class = 'TermNum']//p[@class = 'Terms']").each do |p|
          p.replace(p.children)
        end
      end

      def word_recommend_cleanup(docxml)
        docxml.xpath("//table[@class = 'recommendtest']/thead/tr").each do |tr|
          style_update(tr, "background:#C9C9C9;")
        end
        docxml.xpath("//table[@class = 'recommend']/thead/tr").each do |tr|
          style_update(tr, "background:#A5A5A5;")
        end
        docxml.xpath("//table[@class = 'recommend']/tbody").each do |tr|
          tr.xpath("./tr").each_slice(2) do |_tr1, tr2|
            tr2 && style_update(tr2, "background:#C9C9C9;")
          end
        end
      end

      # Match the legacy IsoDoc::WordFunction::Postprocess callback.
      def toWord(result, filename, dir, header) # rubocop:disable Naming/MethodName
        Html2Doc.new(
          filename: filename, imagedir: @localdir,
          stylesheet: @wordstylesheet&.path,
          header_file: header&.path, dir: dir,
          asciimathdelims: [@openmathdelim, @closemathdelim],
          liststyles: { ul: @ulstyle, ol: @olstyle, steps: "l4" }
        ).process(result)
        header&.unlink
        @wordstylesheet.unlink if @wordstylesheet.is_a?(Tempfile)
      end

      def table_attrs(node)
        node["class"] == "modspec" and node["width"] = "100%"
        super
      end

      include BaseConvert
      include Init
    end
  end
end
