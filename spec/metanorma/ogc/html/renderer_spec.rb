# frozen_string_literal: true

require "spec_helper"
require "metanorma/ogc/html"

RSpec.describe Metanorma::Ogc::Html::Renderer do
  def cover_rows(subtype = nil)
    xml = <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="ogc">
        <bibdata>
          <title language="en">Example</title>
          <ext><doctype>test-suite</doctype>#{subtype}</ext>
        </bibdata>
      </metanorma>
    XML
    document = Metanorma::Ogc::Document::Root.from_xml(xml)
    html = described_class.new.generate_full_document(document)
    Nokogiri::HTML(html).css(".docstage-box tr").map do |row|
      row.css("td").map { |cell| cell.text.strip }
    end
  end

  it "omits the document subtype row when the subtype is absent" do
    expect(cover_rows.map(&:first)).to eq(
      ["Document number", "Document type",
       "Document stage", "Document language"],
    )
  end

  it "omits the document subtype row for a blank subtype" do
    rows = cover_rows("<subdoctype>  </subdoctype>")
    expect(rows.map(&:first)).not_to include("Document subtype")
  end

  it "shows the document subtype between type and stage" do
    rows = cover_rows("<subdoctype>implementation</subdoctype>")
    expect(rows[2]).to eq(["Document subtype", "Implementation"])
  end
end
