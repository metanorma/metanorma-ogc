# frozen_string_literal: true

require "zip"
require "tmpdir"

module DocxHelper
  def word_parts(xml, format = :docx)
    word_package(xml, format) { |zip| read_parts(zip) }
  end

  def word_package(xml, format = :docx, &block)
    Dir.mktmpdir do |dir|
      path = File.join(dir, "test.docx")
      Metanorma::Ogc::Processor.new.output(xml, "test", path, format)
      Zip::File.open(path, &block)
    end
  end

  def document_targets(zip)
    rels = Nokogiri::XML(zip.read("word/_rels/document.xml.rels"), &:strict)
    rels.root.element_children.to_h { |r| [r["Id"], "word/#{r['Target']}"] }
  end

  def running_parts(zip, word)
    targets = document_targets(zip)
    word.xpath("//sectPr").map do |section|
      section.xpath("headerReference|footerReference").to_h do |ref|
        name = ref.name.delete_suffix("Reference")
        xml = zip.read(targets.fetch(ref["id"]))
        [:"#{name}_#{ref['type']}",
         Nokogiri::XML(xml, &:strict).remove_namespaces!]
      end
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
