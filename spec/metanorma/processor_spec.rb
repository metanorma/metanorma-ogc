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
      [[:doc, "docx"], [:docx, "docx"], [:html, "html"], [:pdf, "pdf"], [:presentation, "presentation.xml"], [:rxl, "rxl"], [:xml, "xml"]]
    OUTPUT

    expect(processor.output_formats.sort.to_s).to eq output.strip
  end

  it "registers version against metanorma" do
    expect(processor.version.to_s).to match(%r{^Metanorma::Ogc })
  end

  describe "Word output" do
    %i[doc docx].each do |format|
      it "preserves the OGC white-paper layout for :#{format} from a file" do
        Dir.mktmpdir do |dir|
          path = File.join(dir, "paper")
          input = "#{path}.presentation.xml"
          File.write(input, <<~XML)
            <metanorma xmlns="https://www.metanorma.org/ns/standoc">
              <bibdata>
                <title language="en">White paper</title>
                <ext><doctype>white-paper</doctype></ext>
              </bibdata>
              <sections><clause><p>Sample text</p></clause></sections>
            </metanorma>
          XML
          processor.output(nil, input, "#{path}.doc", format)
          expect(File.exist?("#{path}.doc")).to be false
          Zip::File.open("#{path}.docx") do |zip|
            doc = Nokogiri::XML(zip.read("word/document.xml"))
            expect(doc.xpath("//w:pgSz/@w:w").map(&:text))
              .to eq(%w[12240 12240 12240])
            expect(zip.read("word/styles.xml")).to include("Roboto")
          end
        end
      end

      it "writes an OGC DOCX for :#{format}" do
        Dir.mktmpdir do |dir|
          path = File.join(dir, "out")
          xml = <<~XML
            <metanorma xmlns="https://www.metanorma.org/ns/standoc">
              <bibdata><title language="en">Document title</title></bibdata>
              <sections><clause><p>Sample text</p></clause></sections>
            </metanorma>
          XML
          processor.output(xml, "in.xml", "#{path}.#{format}", format)
          expect(File.exist?("#{path}.doc")).to be false
          Zip::File.open("#{path}.docx") do |zip|
            expect(zip.read("word/document.xml")).to include("Sample text",
                                                             "Document title")
            expect(zip.read("word/styles.xml")).to include("EB Garamond")
          end
        end
      end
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
