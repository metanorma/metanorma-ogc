require "spec_helper"
require "fileutils"
require "metanorma/compile/compile"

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
    let(:sample_xml) do
      <<~XML
        <metanorma xmlns="https://www.metanorma.org/ns/standoc">
          <bibdata><title language="en">Standalone</title></bibdata>
          <sections><clause id="A"><title>Scope</title>
            <p>Standalone content</p>
          </clause></sections>
        </metanorma>
      XML
    end

    it "writes :doc with the supported formats from extract_options" do
      Dir.mktmpdir do |dir|
        path = File.join(dir, "standalone")
        options = processor.extract_options("= Standalone\n")
        expect(options[:output_formats]).to include(:doc, :docx)
        processor.output(sample_xml, "in.xml", "#{path}.doc", :doc, options)
        expect(File.exist?("#{path}.doc")).to be false
        Zip::File.open("#{path}.docx") do |zip|
          expect(zip.read("word/document.xml")).to include("Standalone content")
        end
      end
    end

    it "writes :doc when reusing options from presentation conversion" do
      Dir.mktmpdir do |dir|
        path = File.join(dir, "standalone")
        input = "#{path}.presentation.xml"
        options = {}
        processor.output(sample_xml, "#{path}.xml", input, :presentation,
                         options)
        expect(options[:output_formats]).to include(:doc, :docx)
        processor.output(nil, input, "#{path}.docx", :doc, options)
        Zip::File.open("#{path}.docx") do |zip|
          expect(zip.read("word/document.xml")).to include("Standalone content")
        end
      end
    end

    it "preserves the exact path of an explicit DOCX destination" do
      Dir.mktmpdir do |dir|
        path = File.join(dir, "Report.DOCX")
        processor.output(sample_xml, "in.xml", path, :docx)
        expect(Dir.children(dir)).to contain_exactly("Report.DOCX")
        Zip::File.open(path) do |zip|
          expect(zip.read("word/document.xml")).to include("Standalone content")
        end
      end
    end

    it "requires ISO's generated header parts and pixel-based figure sizes" do
      gem = Gem.loaded_specs.fetch("metanorma-ogc")
      iso = gem.runtime_dependencies.find { |dep| dep.name == "metanorma-iso" }
      expect(iso.requirement).to be_satisfied_by(Gem::Version.new("3.5.75"))
      expect(iso.requirement).to be_satisfied_by(Gem::Version.new("3.5.76"))
      expect(iso.requirement).not_to be_satisfied_by(Gem::Version.new("3.5.74"))
      expect(iso.requirement).not_to be_satisfied_by(Gem::Version.new("3.5.73"))
      expect(iso.requirement).not_to be_satisfied_by(Gem::Version.new("3.5.72"))
      expect(iso.requirement).not_to be_satisfied_by(Gem::Version.new("3.4.2"))
    end

    def spy_on_docx_adapter
      require "metanorma/ogc/docx/adapter"

      adapter = instance_spy(Metanorma::Ogc::Docx::Adapter)
      allow(Metanorma::Ogc::Docx::Adapter).to receive(:new).and_return(adapter)
      adapter
    end

    it "uses the ISO-based OGC adapter for standalone conversion" do
      adapter = spy_on_docx_adapter
      expect(Metanorma::Ogc::Docx::Adapter).to be < Metanorma::Iso::Docx::Adapter
      converter = Metanorma::Ogc::Converter.new(:ogc, {}).doc_converter(nil)
      converter.convert("in.presentation.xml", nil, false, "out.docx")
      expect(adapter).to have_received(:convert)
        .with("in.presentation.xml", "out.docx").once
    end

    def compile_word(*formats)
      Dir.mktmpdir do |dir|
        path = File.join(dir, "sample")
        File.write("#{path}.xml", <<~XML)
          <metanorma xmlns="https://www.metanorma.org/ns/standoc">
            <bibdata><title language="en">OGC sample</title></bibdata>
            <sections><clause id="A"><title>Requirements</title>
              <recommendation id="B" model="ogc">
                <identifier>/ogc/recommendation/wfs/2</identifier>
              </recommendation>
            </clause></sections>
          </metanorma>
        XML
        compiler = Metanorma::Compile.new
        compiler.compile("#{path}.xml", type: :ogc, extension_keys: formats,
                                        install_fonts: false)
        expect(compiler.errors).to be_empty
        yield path
      end
    end

    it "uses one writer when a compile requests both Word formats" do
      converter = Metanorma::Ogc::Docx::Converter
      allow(converter).to receive(:new).and_call_original
      compile_word(:doc, :docx) do |path|
        expect(converter).to have_received(:new).once
        expect(File.exist?("#{path}.doc")).to be false
        Zip::File.open("#{path}.docx") do |zip|
          expect(zip.read("word/document.xml")).to include("Requirements")
        end
      end
    end

    it "writes one DOCX at a time when both formats run in parallel" do
      running = 0
      most = 0
      adapter = spy_on_docx_adapter
      allow(adapter).to receive(:convert) do
        running += 1
        most = [most, running].max
        sleep 0.05
        running -= 1
      end
      %i[doc docx doc docx].map do |format|
        Thread.new do
          processor.output(sample_xml, "in.xml", "out.docx", format)
        end
      end.each(&:join)
      expect(adapter).to have_received(:convert).exactly(4).times
      expect(most).to eq(1)
    end

    %i[doc docx].each do |format|
      it "delegates :#{format} to the OGC DOCX adapter" do
        adapter = spy_on_docx_adapter
        processor.output(sample_xml, "in.presentation.xml", "out.docx", format)
        expect(adapter).to have_received(:convert)
          .with(sample_xml, "out.docx").once
      end

      it "derives the :#{format} output path from the presentation file" do
        Dir.mktmpdir do |dir|
          path = File.join(dir, "in")
          File.write("#{path}.presentation.xml", sample_xml)
          processor.output(nil, "#{path}.presentation.xml", nil, format)
          expect(File.exist?("#{path}.doc")).to be false
          Zip::File.open("#{path}.docx") do |zip|
            expect(zip.read("word/document.xml"))
              .to include("Standalone content")
          end
        end
      end

      it "compiles :#{format} alone from numbered presentation XML" do
        compile_word(format) do |path|
          expect(File.exist?("#{path}.presentation.xml")).to be true
          Zip::File.open("#{path}.docx") do |zip|
            word = Nokogiri::XML(zip.read("word/document.xml"))
            heading = word.xpath("//w:p[w:pPr/w:pStyle/@w:val='Heading1']//w:t")
            expect(heading.text).to match(/1\.\s*Requirements/)
            expect(word.xpath("//w:tbl//w:t").text)
              .to include("Recommendation 1")
          end
        end
      end

      it "uses the OGC white-paper layout for :#{format} from a file" do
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
            expect(zip.read("word/document.xml")).to include("White paper",
                                                             "Sample text")
            doc = Nokogiri::XML(zip.read("word/document.xml"))
            expect(doc.xpath("//w:pgSz/@w:w").map(&:text))
              .to eq(%w[12240 12240 12240])
            expect(zip.read("word/styles.xml")).to include("Roboto")
            expect(zip.read("word/footer1.xml")).to include("ogc.org", "PAGE")
          end
        end
      end

      it "uses the OGC standard layout for :#{format} from memory" do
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
            expect(zip.read("word/header1.xml"))
              .to include("Open Geospatial Consortium")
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
