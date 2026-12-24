# frozen_string_literal: true

require "zip"
require "tmpdir"

module DocxHelper
  def word_parts(xml)
    Dir.mktmpdir do |dir|
      path = File.join(dir, "test.docx")
      IsoDoc::Ogc::Docx::Converter.new.convert("test", xml, false, path)
      Zip::File.open(path) { |zip| read_parts(zip) }
    end
  end

  def read_parts(zip)
    zip.glob("word/*.xml").to_h do |entry|
      document = Nokogiri::XML(zip.read(entry.name), &:strict)
      [File.basename(entry.name, ".xml"), document.remove_namespaces!]
    end
  end

  def word_text(node)
    node.xpath(".//t").text.gsub(/[[:space:]]+/, " ").strip
  end

  def paragraphs(xml, style)
    xml.xpath("//p[pPr/pStyle/@val='#{style}']").map { |p| word_text(p) }
  end
end
