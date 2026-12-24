require "spec_helper"
require_relative "docx_helper"

RSpec.describe IsoDoc::Ogc do
  include DocxHelper

  it "does not ship a loadable legacy Word subclass" do
    expect(described_class.const_defined?(:WordConvert, false)).to be(false)
    shipped = Gem.loaded_specs.fetch("metanorma-ogc").files
    expect(shipped.grep(/word_convert\.rb\z/)).to be_empty
    expect { require "isodoc/ogc/word_convert" }.to raise_error(LoadError)
  end

  it "can load the comparison support after core removes WordConvert" do
    hide_const("IsoDoc::WordConvert")
    load File.expand_path("../support/legacy_word_convert.rb", __dir__)
    expect(described_class.const_defined?(:WordConvert, false)).to be(false)
  end

  it "passes both terms introductions and their lists to core" do
    input = <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc">
        <sections><terms id="terms"><fmt-title>Terms</fmt-title>
          <p>For the purposes of this document,</p>
          <ul><li><p>First definition</p></li></ul>
          <p>For the purposes of this document,</p>
          <ul><li><p>Second definition</p></li></ul>
        </terms></sections>
      </metanorma>
    XML
    word = word_document(input)
    expect(paragraphs(word, "Heading1")).to eq(["Terms"])
    expect(word.at("//bookmarkStart[@name='terms']")).not_to be_nil
    expect(word_text(word)).to include("For the purposes of this document,",
                                       "First definition")
  end

  it "passes both citation forms to core and retains the linked references" do
    input = <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc">
        <sections><clause><p>See <eref id="ref" bibitemid="bib"><localityStack>
          <locality type="clause"><referenceFrom>1</referenceFrom></locality>
        </localityStack>OGC</eref><semx
          element="eref" source="ref"><fmt-xref target="bib">OGC</fmt-xref></semx>
          and <xref id="x" target="abc">ABC</xref><semx element="xref" source="x">
          <fmt-xref target="abc">ABC</fmt-xref></semx>.</p>
        </clause></sections>
      </metanorma>
    XML
    word = word_document(input)
    expect(word_text(word.at("//hyperlink[@anchor='bib']"))).to eq("OGC")
    expect(word_text(word.at("//hyperlink[@anchor='abc']"))).to eq("ABC")
  end

  it "passes lists and source code in provision descriptions to core" do
    xml = <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc">
        <sections><clause><requirement><fmt-provision>
          <table class="modspec" id="req"><tbody><tr><td>
            <semx element="description">Start <tt>code</tt>
              <ol><li><p>List item</p></li></ol>
              <sourcecode>example()</sourcecode>
            </semx>
          </td></tr></tbody></table>
        </fmt-provision></requirement></clause></sections>
      </metanorma>
    XML
    cell = word_document(xml).at("//tc")
    expect(word_text(cell)).to match(/Start code.*example\(\)/)
  end

  it "renders interleaved preface sections once in presentation order" do
    input = <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc">
        <preface>
          <clause type="toc" id="toc"><fmt-title>Contents</fmt-title></clause>
          <abstract id="a"><fmt-title>Abstract</fmt-title></abstract>
          <clause id="k"><fmt-title>Keywords</fmt-title></clause>
          <foreword id="f"><fmt-title>Preface</fmt-title></foreword>
          <clause id="s"><fmt-title>Submitters</fmt-title></clause>
          <introduction id="i"><fmt-title>Introduction</fmt-title></introduction>
        </preface>
      </metanorma>
    XML
    word = word_document(input)
    expect(paragraphs(word, "Heading1"))
      .to eq(%w[Abstract Keywords Preface Submitters Introduction])
  end

  def presentation(type)
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc">
        <bibdata>
          <title language="en">Sample title</title>
          <docidentifier type="ogc-internal">12-345</docidentifier>
          <copyright><from>2025</from></copyright>
          <ext><doctype>#{type}</doctype></ext>
        </bibdata>
        <preface>
          <clause type="keywords" id="kw"><fmt-title>Keywords</fmt-title>
            <p>Sample keywords</p>
            <clause id="sub"><fmt-title>Details</fmt-title></clause>
          </clause>
        </preface>
        <sections>
          <clause id="second" displayorder="2"><fmt-title>Second</fmt-title></clause>
          <clause id="first" displayorder="1"><fmt-title>First</fmt-title></clause>
        </sections>
        <annex id="annexA"><fmt-title>Annex A (normative) Details</fmt-title>
          <variant-title type="toc">Annex A Details</variant-title>
        </annex>
      </metanorma>
    XML
  end

  %w[standard white-paper].product(%i[doc docx]).each do |type, format|
    it "uses core's #{type} layout and styles for :#{format}" do
      word = word_document(presentation(type), format)
      expect(paragraphs(word, "Title")).to eq(["Sample title"])
      expect(paragraphs(word, "Heading1")).to eq(
        ["Keywords", "First", "Second", "Annex A (normative) Details"],
      )
      expect(paragraphs(word, "Heading2")).to eq(["Details"])
      expect(paragraphs(word, "TOC1").join).to include("Annex A (normative) Details")
      expect(word.at("//body/sectPr/pgSz")).not_to be_nil
      expect(word.at("//body/sectPr/pgMar")).not_to be_nil
    end
  end

  it "passes the white-paper publisher and Word logo to core unchanged" do
    xml = presentation("white-paper").sub("</bibdata>", <<~XML)
      <contributor><role type="publisher"/><organization>
        <abbreviation>OGC</abbreviation>
        <logo type="word"><image src="/old/build/logo.2021.png"/></logo>
      </organization></contributor></bibdata>
    XML
    word = word_document(xml)
    expect(paragraphs(word, "Title")).to eq(["Sample title"])
    expect(word_text(word)).to include("Sample keywords")
  end

  it "populates Word ToC" do
    input = <<~INPUT
              <iso-standard xmlns="http://riboseinc.com/isoxml">
                <metanorma-extension>
                  <toc type="figure"><title>List of Figures</title></toc>
                  <toc type="table"><title>List of Tables</title></toc>
                  <toc type="recommendation"><title>List of Recommendations</title></toc>
                </metanorma-extension>
              <sections>
                     <clause id="A" inline-header="false" obligation="normative"><title>Clause 4</title><clause id="N" inline-header="false" obligation="normative">
               <title>Introduction<bookmark id="Q"/> to this<fn reference="1">
        <p id="_ff27c067-2785-4551-96cf-0a73530ff1e6">Formerly denoted as 15 % (m/m).</p>
      </fn></title>
             </clause>
             <clause id="O" inline-header="false" obligation="normative">
               <title>Clause 4.2</title>
               <recommendation id="AC" type="abstracttest" model="ogc">
        <identifier>/ogc/recommendation/wfs/3</identifier>
        </recommendation>
               <recommendation id="AA" model="ogc">
        <identifier>/ogc/recommendation/wfs/2</identifier>
        </recommendation>
               <recommendation id="AB" type="abstracttest" model="ogc">
        <label>/ogc/recommendation/wfs/3</label>
        </recommendation>
        <figure id="BA"><name>First figure</name></figure>
        <table id="CA"><name>First table</name></table>
               <p>A<fn reference="1">
        <p id="_ff27c067-2785-4551-96cf-0a73530ff1e6">Formerly denoted as 15 % (m/m).</p>
      </fn></p>
      <clause id="P" inline-header="false" obligation="normative">
      <title>Clause 4.2.1</title>
      </clause>
             </clause></clause>
              </sections>
              </iso-standard>
    INPUT
    presxml = IsoDoc::Ogc::PresentationXMLConvert.new(presxml_options)
      .convert("test", input, true)
    word = word_document(presxml)
    links = word.xpath("//hyperlink[starts-with(@anchor,'_Toc') or .//instrText]")
    labels = links.map { |link| word_text(link).delete_suffix("1") }
    expect(labels).to eq(["1. Clause 4", "1.1. Introduction to this",
                          "1.2. Clause 4.2", "1.2.1. Clause 4.2.1"])
    expect(paragraphs(word, "Caption"))
      .to eq(["Figure 1 — First figure", "Table 1 — First table"])
    expect(word.xpath("//tbl/tr[1]/tc[1]").map { |cell| word_text(cell) })
      .to eq(["Abstract test 1", "Recommendation 1", "Abstract test 2"])
    targets = links.map { |link| link["anchor"] }
    expect(word.xpath("//bookmarkStart/@name").map(&:text)).to include(*targets)
    expect(word.xpath("//tbl").size).to eq(4)
  end

  it "processes boilerplate" do
    input = <<~INPUT
          <ogc-standard xmlns="https://standards.opengeospatial.org/document">
          <preface/>
          <boilerplate>
          <copyright-statement>
          <clause>
          <fmt-title id="_">Copyright notice</fmt-title>
          <p>A</p>
          </clause>
          <clause>
          <fmt-title id="_">Note</fmt-title>
          <p>B</p>
          </clause>
          </copyright-statement>
          <license-statement>
          <clause>
          <fmt-title id="_">License Agreement</fmt-title>
          <p>C</p>
          </clause>
          </license-statement>
          </boilerplate>
          <sections>
          <terms id="_terms_and_definitions" obligation="normative"><fmt-title id="_">Terms and definitions</fmt-title><p id="_bf202ad0-7300-4cca-80ae-87ef7008f0fd">For the purposes of this document,
          the following terms and definitions apply.</p>
      <term id="_bounding_volume">
      <preferred>Bounding Volume</preferred>
      <definition><p id="_5e741d88-63d0-45f2-966b-b6f9fb0a5cdb">A closed volume completely containing the union of a set of geometric objects.</p></definition>
      </term>
      </terms>
      </sections>
      </ogc-standard>
    INPUT
    word = word_document(input)
    expect(paragraphs(word, "BoilerplateHeading"))
      .to eq(["Copyright notice", "Note", "License Agreement"])
    expect(word_text(word)).to include("Copyright noticeANoteBLicense AgreementC")
    expect(word.xpath("//p[.//t='A' or .//t='B' or .//t='C']//t").map(&:text))
      .to eq(%w[A B C])
  end

  it "processes modspec permissions" do
    presxml = <<~OUTPUT
      <ogc-standard xmlns="https://standards.opengeospatial.org/document" type="presentation">
                <preface><foreword id="A" displayorder="1"><fmt-title id="_">Preface</fmt-title>
                <table id="A1" class="modspec" type="recommend">
            <thead><tr><th scope="colgroup" colspan="2"><p class="RecommendationTitle">Permission 1</p></th></tr></thead>
            <tbody>
              <tr><td scope='colgroup' colspan='2'><tt>/ogc/recommendation/wfs/2</tt></td></tr>
              <tr><td>Subject</td><td>user</td></tr><tr><td>Dependency</td><td>/ss/584/2015/level/1</td></tr><tr><td>Dependency</td><td>RFC 2616 (HTTP/1.1)</td></tr>
            <tr>
        <td>Control-class</td>
        <td>Technical</td>
      </tr>
      <tr>
        <td>Priority</td>
        <td>P0</td>
      </tr>
      <tr>
        <td>Family</td>
        <td>System and Communications Protection</td>
      </tr>
      <tr>
        <td>Family</td>
        <td>System and Communications Protocols</td>
      </tr>
      </table>
      </foreword></preface></ogc-standard>
    OUTPUT
    word = word_document(presxml)
    table = word.at("//tbl")
    rows = table.xpath("./tr")
    expect(rows.map { |row| row.xpath("tc").map { |cell| word_text(cell) } })
      .to eq([["Permission 1"], ["/ogc/recommendation/wfs/2"],
              %w[Subject user], ["Dependency", "/ss/584/2015/level/1"],
              ["Dependency", "RFC 2616 (HTTP/1.1)"], %w[Control-class Technical],
              %w[Priority P0], ["Family", "System and Communications Protection"],
              ["Family", "System and Communications Protocols"]])
    expect(table.xpath(".//gridSpan/@val").map(&:text)).to eq(%w[2 2])
    expect(paragraphs(table, "TableText").first).to eq("Permission 1")
  end
end
