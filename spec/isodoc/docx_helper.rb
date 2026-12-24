# frozen_string_literal: true

require "zip"
require "tmpdir"

module DocxHelper
  # Core owns layout and content rendering. Check both the XML handed to
  # core and every Word part, including styles, relationships and media.
  def word_document(xml, format = :docx)
    Dir.mktmpdir do |dir|
      reference = File.join(dir, "core.docx")
      output = File.join(dir, "ogc.docx")
      Metanorma::Docx.convert(xml.dup, reference)
      render_word(xml, output, format)
      parts = word_parts(output)
      expect(parts).to eq(word_parts(reference))
      Nokogiri::XML(parts.fetch("word/document.xml"), &:strict)
        .remove_namespaces!
    end
  end

  def render_word(xml, output, format)
    allow(Metanorma::Docx).to receive(:convert).and_call_original
    Metanorma::Ogc::Processor.new.output(xml.dup, "ogc.xml", output, format)
    expect(Metanorma::Docx).to have_received(:convert).with(xml, output).once
  end

  def word_parts(path)
    Zip::File.open(path) do |zip|
      zip.glob("word/**/*").to_h do |entry|
        content = zip.read(entry.name)
        # Uniword generates new paragraph and revision IDs on each run.
        if entry.name.end_with?(".xml")
          content = content.gsub(/ (?:w14:paraId|w:rsidR)="[a-f0-9]{8}"/i, "")
        end
        [entry.name, content]
      end
    end
  end

  def word_text(node)
    node.xpath(".//t").text.gsub(/[[:space:]]+/, " ").strip
  end

  def paragraphs(xml, style)
    xml.xpath("//p[pPr/pStyle/@val='#{style}']").map { |p| word_text(p) }
  end
end
