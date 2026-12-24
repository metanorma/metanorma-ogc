require "spec_helper"
require "fileutils"

RSpec.describe Metanorma::Ogc do
  it "processes a blank document" do
    input = <<~"INPUT"
      #{ASCIIDOC_BLANK_HDR}
    INPUT

    output = <<~"OUTPUT"
          #{blank_hdr_gen}
          <preface>#{SECURITY}</preface>
      <sections/>
      </metanorma>
    OUTPUT

    expect(strip_guid(Asciidoctor.convert(input, *OPTIONS)))
      .to be_xml_equivalent_to output
  end

  it "converts a blank document" do
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :novalid:

      == Clause
    INPUT

    output = <<~"OUTPUT"
          #{blank_hdr_gen}
          <preface>#{SECURITY}</preface>
      <sections>
      <clause id='_' obligation='normative'>
             <title id="_">Clause</title>
             </clause>
             </sections>
      </metanorma>
    OUTPUT

    FileUtils.rm_f "test.html"
    FileUtils.rm_f "test.doc"
    FileUtils.rm_f "test.docx"
    FileUtils.rm_f "test.pdf"
    expect(strip_guid(Asciidoctor.convert(input, *OPTIONS)))
      .to be_xml_equivalent_to output
    expect(File.exist?("test.html")).to be true
    expect(File.exist?("test.docx")).to be true
    expect(File.exist?("test.doc")).to be false
    expect(File.exist?("test.pdf")).to be true
  end
end
