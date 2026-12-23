require "spec_helper"
require "fileutils"

RSpec.describe Metanorma::Ogc::Processor do
  registry = Metanorma::Registry.instance
  registry.register(Metanorma::Ogc::Processor)

  let(:processor) do
    registry.find_processor(:ogc)
  end

  it "registers against metanorma" do
    expect(processor).not_to be nil
  end

  it "registers output formats against metanorma" do
    output = <<~OUTPUT
      [[:doc, "doc"], [:docx, "docx"], [:html, "html"], [:pdf, "pdf"], [:presentation, "presentation.xml"], [:rxl, "rxl"], [:xml, "xml"]]
    OUTPUT

    expect(processor.output_formats.sort.to_s).to eq output.strip
  end

  it "registers version against metanorma" do
    expect(processor.version.to_s).to match(%r{^Metanorma::Ogc })
  end

  describe "Word output" do
    let(:isodoc_node) { "<metanorma/>" }
    let(:converter) { instance_spy(IsoDoc::Ogc::WordConvert) }

    before do
      stub_const("Metanorma::Docx", Module.new) unless defined?(Metanorma::Docx)
      allow(Metanorma::Docx).to receive(:convert)
      allow(IsoDoc::Ogc::WordConvert).to receive(:new).and_return(converter)
    end

    it "routes :docx to Metanorma::Docx" do
      processor.output(isodoc_node, "in.xml", "out.docx", :docx)
      expect(Metanorma::Docx).to have_received(:convert)
        .with(isodoc_node, "out.docx")
    end

    it "does not instantiate the legacy converter for :docx" do
      processor.output(isodoc_node, "in.xml", "out.docx", :docx)
      expect(IsoDoc::Ogc::WordConvert).not_to have_received(:new)
    end

    it "keeps :doc on the legacy converter" do
      processor.output(isodoc_node, "in.xml", "out.doc", :doc)
      expect(converter).to have_received(:convert)
        .with("in.xml", isodoc_node, nil, "out.doc")
    end

    it "does not route :doc to Metanorma::Docx" do
      processor.output(isodoc_node, "in.xml", "out.doc", :doc)
      expect(Metanorma::Docx).not_to have_received(:convert)
    end
  end

  it "generates IsoDoc XML from a blank document" do
    input = <<~"INPUT"
      #{ASCIIDOC_BLANK_HDR}
    INPUT

    output = <<~"OUTPUT"
          #{blank_hdr_gen}
          <preface>#{SECURITY}</preface>
      <sections/>
      </metanorma>
    OUTPUT

    expect(strip_guid(processor
      .input_to_isodoc(input, nil))).to be_xml_equivalent_to (output)
  end

end
