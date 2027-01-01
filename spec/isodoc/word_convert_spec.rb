require "spec_helper"
require_relative "docx_helper"

RSpec.describe Metanorma::Ogc do
  include DocxHelper

  it "does not ship a loadable legacy Word subclass" do
    expect(described_class.const_defined?(:WordConvert, false)).to be(false)
    shipped = Gem.loaded_specs.fetch("metanorma-ogc").files
    expect(shipped.grep(/word_convert\.rb\z/)).to be_empty
    expect { require "metanorma/ogc/presentation/word_convert" }.to raise_error(LoadError)
  end

  it "can load the comparison support after core removes WordConvert" do
    hide_const("IsoDoc::WordConvert") if defined?(IsoDoc::WordConvert)
    load File.expand_path("../support/legacy_word_convert.rb", __dir__)
    expect(described_class.const_defined?(:WordConvert, false)).to be(false)
  end

  it "preserves repeated terms introductions and their lists" do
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
    word = word_parts(input).fetch("document")
    expect(paragraphs(word, "Heading1")).to eq(["Terms"])
    expect(word.at("//bookmarkStart[@name='terms']")).not_to be_nil
    expect(paragraphs(word, "BodyText"))
      .to eq(["For the purposes of this document,"] * 2)
    expect(paragraphs(word, "ListContinue1"))
      .to eq(["First definition", "Second definition"])
  end

  it "keeps tables in terms sections" do
    input = <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc">
        <sections><terms id="terms"><fmt-title>Terms</fmt-title>
          <table id="symbols"><tbody><tr><td><p>Symbol key</p></td></tr></tbody></table>
        </terms></sections>
      </metanorma>
    XML
    word = word_parts(input).fetch("document")
    expect(word.xpath("//tbl//tc//t").map(&:text)).to eq(["Symbol key"])
  end

  it "keeps one linked citation when both forms contain the reference" do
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
    word = word_parts(input).fetch("document")
    link = word.at("//hyperlink[@anchor='bib']")
    expect(word_text(link)).to eq("OGC")
    expect(word_text(link.parent)).to eq("See OGC and ABC.")
    expect(word_text(word.at("//hyperlink[@anchor='abc']"))).to eq("ABC")
  end

  it "keeps lists and source code inside provision descriptions" do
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
    cell = word_parts(xml).fetch("document").at("//tc")
    expect(word_text(cell)).to match(/Start code.*List item.*example\(\)/)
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
    word = word_parts(input).fetch("document")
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
    it "uses OGC's #{type} layout and styles for :#{format}" do
      word = word_parts(presentation(type), format).fetch("document")
      expect(paragraphs(word, "Title")).to eq(["Sample title"])
      expect(paragraphs(word, "Heading1")).to eq(%w[Keywords First Second])
      expect(paragraphs(word, "Heading2")).to eq(["Details"])
      expect(paragraphs(word, "TOC1").join).to include("Annex A Details")
      expect(word_text(word)).to include("Annex A (normative) Details")
      expect(word.xpath("//sectPr/pgSz").size).to eq(3)
      expect(word.xpath("//sectPr/pgMar").size).to eq(3)
    end
  end

  def footer_runs(footer)
    footer.xpath("//t|//ptab|//instrText").map do |node|
      node.name == "ptab" ? :tab : node.text.strip
    end
  end

  def check_footer(footer, expected, bold: false)
    expect(footer_runs(footer)).to eq(expected)
    expect(footer.xpath("//fldChar/@fldCharType").map(&:text))
      .to eq(%w[begin separate end])
    check_page_format(footer, bold)
  end

  def check_page_format(footer, bold)
    expect(footer.xpath("//r[instrText]/rPr/b").any?).to eq(bold)
    expect(footer.xpath("//r[instrText]/rPr/sz")).to be_empty
  end

  it "links each standard section to its facing headers and PAGE footers" do
    copyright = "© Open Geospatial Consortium 2025 – All rights reserved"
    word_package(presentation("standard")) do |zip|
      parts = read_parts(zip)
      word = parts.fetch("document")
      styles = parts.fetch("styles")
      expect(styles.at("//style[@styleId='Footer']//sz/@val").text).to eq("20")
      expect(paragraphs(word, "CoverOrganization"))
        .to eq(["Open Geospatial Consortium"])
      cover, front, body = running_parts(zip, word)
      expect(cover).not_to have_key(:footer_default)
      expect(cover[:header_default].at("//jc/@val").text).to eq("left")
      headers = %i[header_default header_even]
      [cover, front, body].each do |section|
        headers.each do |key|
          header = section.fetch(key)
          expect(word_text(header)).to eq("Open Geospatial Consortium 12-345")
          expect(header.xpath("//rPr/b")).to be_empty
        end
        expect(section[:header_even].at("//jc/@val").text).to eq("left")
        check_footer(section.fetch(:footer_even), ["PAGE", :tab, copyright],
                     bold: section != front)
      end
      [front, body].each do |section|
        expect(section[:header_default].at("//jc/@val").text).to eq("right")
        check_footer(section.fetch(:footer_default), [copyright, :tab, "PAGE"],
                     bold: section == body)
      end
    end
  end

  it "links all white-paper sections to the navy band and numbered footer" do
    word_package(presentation("white-paper")) do |zip|
      word = read_parts(zip).fetch("document")
      expect(word.xpath("//sectPr/pgNumType/@start").map(&:text))
        .to eq(%w[1 1 1])
      expect(word.xpath("//sectPr/pgNumType/@fmt").map(&:text))
        .to eq(%w[decimal decimal decimal])
      running_parts(zip, word).each do |section|
        expect(section.keys).to contain_exactly(:header_default, :footer_default)
        expect(section[:header_default].at("//pStyle/@val").text).to eq("Header")
        footer = section.fetch(:footer_default)
        expect(footer.at("//pStyle/@val").text).to eq("Footer")
        check_footer(footer, ["ogc.org", :tab, "Page |", "PAGE"])
      end
    end
  end

  it "embeds the selected Word logo centered on the white-paper title page" do
    xml = presentation("white-paper").sub("</bibdata>", <<~XML)
      <contributor><role type="publisher"/><organization>
        <abbreviation>OGC</abbreviation>
        <logo type="word"><image src="/old/build/logo.2021.png"/></logo>
      </organization></contributor></bibdata>
    XML
    word_package(xml) do |zip|
      word = read_parts(zip).fetch("document")
      logo = word.at("//body/p[not(preceding-sibling::p/pPr/sectPr)]//drawing")
      expect(paragraphs(word, "Title")).to eq(["Sample title"])
      expect(word_text(word)).to include("Sample keywords")
      target = document_targets(zip).fetch(logo.at(".//blip")["embed"])
      asset = File.expand_path("../../lib/metanorma/ogc/assets/logo.2021.png", __dir__)
      expect(zip.read(target) == File.binread(asset)).to be(true)
      expect(logo.at_xpath("preceding::p[pPr/pStyle/@val='CoverMetadata']"))
        .not_to be_nil
      expect(logo.at_xpath("ancestor::p/pPr/jc/@val").text).to eq("center")
      expect(logo.at_xpath("ancestor::p/pPr/spacing/@before").text).to eq("567")
      expect(logo.at(".//blipFill/srcRect/@b").text).to eq("15366")
      expect(logo.at(".//extent")["cx"]).to eq("2070735")
      expect(logo.at(".//extent")["cy"]).to eq("895350")
    end
  end

  it "uses the OGC cover, running lines and facing A4 pages" do
    parts = word_parts(presentation("standard"))
    word = parts.fetch("document")
    expect(paragraphs(word, "Title")).to eq(["Sample title"])
    expect(paragraphs(word, "CoverMetadata").join).to include("12-345")
    expect(paragraphs(word, "Heading1")).to eq(%w[Keywords First Second])
    expect(paragraphs(word, "Heading2")).to eq(["Details"])
    anchor = word.at("//p[pPr/pStyle/@val='TOC2']/hyperlink/@anchor").text
    expect(word.at("//p[.//t='Details']/bookmarkStart[@name='#{anchor}']"))
      .not_to be_nil
    expect(paragraphs(word, "TOC1").join).to include("Annex A Details")
    expect(word.xpath("//pgSz/@w").map(&:text)).to eq(%w[11906 11906 11906])
    expect(word.xpath("//pgMar/@top").map(&:text)).to eq(%w[794 794 794])
    expect(parts.fetch("settings").at("//evenAndOddHeaders")).not_to be_nil
    expect(word.xpath("//pgMar/@left").map(&:text)).to eq(%w[1077 1077 1077])
    expect(word.xpath("//pgNumType/@fmt").first.text).to eq("lowerRoman")
    expect(word.at("//body/sectPr/pgNumType/@start").text).to eq("1")
    expect(parts.values.map { |part| part.xpath("//hdr//t").text }.join)
      .to include("Open Geospatial Consortium 12-345")
    expect(parts.values.map { |part| part.xpath("//ftr//instrText").text }.join)
      .to include("PAGE")
    expect(parts.fetch("styles").at("//style[@styleId='Normal']//sz/@val").text)
      .to eq("21")
  end

  it "uses the white-paper cover, margins and typography" do
    parts = word_parts(presentation("white-paper"))
    word = parts.fetch("document")
    styles = parts.fetch("styles")
    expect(word.at("//drawing")).not_to be_nil
    expect(word.xpath("//pgSz/@w").map(&:text)).to eq(%w[12240 12240 12240])
    expect(paragraphs(word, "Title")).to eq(["Sample title"])
    expect(word.xpath("//pgMar/@left").map(&:text)).to eq(%w[1440 1440 1440])
    expect(styles.at("//style[@styleId='Normal']//rFonts/@ascii").text)
      .to eq("Roboto")
    expect(styles.at("//style[@styleId='Heading1']//rFonts/@ascii").text)
      .to eq("Lato")
    expect(styles.at("//style[@styleId='SourceCode']//rFonts/@ascii").text)
      .to eq("Courier Prime")
    expect(styles.at("//style[@styleId='Footer']//sz/@val").text).to eq("22")
    %w[Header Footer Title].each do |id|
      expect(styles.at("//style[@styleId='#{id}']//shd/@fill").text)
        .to eq("003366")
    end
    footer = parts.values.filter_map { |part| part.at("//ftr") }.first
    expect(word_text(footer)).to eq("ogc.orgPage |")
    expect(footer.at(".//instrText").text.strip).to eq("PAGE")
  end

  def ogc_document(body, metadata = "")
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc">
        <metanorma-extension><presentation-metadata>#{metadata}</presentation-metadata></metanorma-extension>
        #{body}
      </metanorma>
    XML
  end

  def contents_entries(word)
    word.xpath("//p[starts-with(pPr/pStyle/@val,'TOC') and hyperlink]")
      .map { |p| [p.at("./pPr/pStyle/@val").text, word_text(p).delete_suffix("1")] }
  end

  it "leads contents entries to page numbers at the right margin" do
    { "standard" => "9752", "white-paper" => "9360" }.each do |type, margin|
      styles = word_parts(presentation(type)).fetch("styles")
      tabs = styles.xpath("//style[starts-with(@styleId,'TOC')]/pPr/tabs/tab")
      expect(tabs.size).to eq(9)
      expect(tabs.map { |tab| [tab["val"], tab["leader"], tab["pos"]] }.uniq)
        .to eq([["right", "dot", margin]])
    end
  end

  it "lists the abstract, preface order and annex clauses in the contents" do
    word = word_parts(ogc_document(<<~XML)).fetch("document")
      <preface>
        <clause type="toc" id="toc"><fmt-title>Contents</fmt-title></clause>
        <abstract id="a"><fmt-title>Abstract</fmt-title></abstract>
        <clause id="k"><fmt-title>Keywords</fmt-title></clause>
        <foreword id="f"><fmt-title>Preface</fmt-title></foreword>
      </preface>
      <sections><clause id="s"><fmt-title>Scope</fmt-title></clause></sections>
      <annex id="x"><title>Tests</title>
        <fmt-title>Annex A <span class="fmt-obligation">(normative)</span> Tests</fmt-title>
        <variant-title type="toc"><span class="fmt-caption-label">Annex A</span><span class="fmt-caption-delim"><tab/></span>Tests</variant-title>
        <clause id="x1"><fmt-title>A.1. Basic</fmt-title></clause>
      </annex>
    XML
    expect(contents_entries(word))
      .to eq([%w[TOC1 Abstract], %w[TOC1 Keywords], %w[TOC1 Preface],
              %w[TOC1 Scope], ["TOC1", "Annex A (normative) Tests"],
              ["TOC2", "A.1. Basic"]])
    anchors = word.xpath("//hyperlink/@anchor").map(&:text)
    expect(word.xpath("//bookmarkStart/@name").map(&:text))
      .to include(*anchors)
  end

  it "lists as many contents levels as the document asks for" do
    body = <<~XML
      <sections><clause id="a"><fmt-title>One</fmt-title>
        <clause id="b"><fmt-title>Two</fmt-title>
          <clause id="c"><fmt-title>Three</fmt-title></clause>
        </clause></clause></sections>
    XML
    three = "<doc-toc-heading-levels>3</doc-toc-heading-levels>"
    { "" => %w[One Two], three => %w[One Two Three] }
      .each do |metadata, titles|
      word = word_parts(ogc_document(body, metadata)).fetch("document")
      expect(contents_entries(word).map(&:last))
        .to eq(titles)
      expect(word.xpath("//instrText").first.text)
        .to include(%(TOC \\o "1-#{titles.size}"))
    end
  end

  it "starts the abstract and the preface on a new page" do
    word = word_parts(ogc_document(<<~XML)).fetch("document")
      <preface>
        <abstract id="a"><fmt-title>Abstract</fmt-title></abstract>
        <clause id="k"><fmt-title>Keywords</fmt-title></clause>
        <foreword id="f"><fmt-title>Preface</fmt-title></foreword>
      </preface>
    XML
    headings = word.xpath("//p[pPr/pStyle/@val='Heading1']")
    breaks = headings.to_h do |p|
      [word_text(p), !p.at_xpath("preceding-sibling::*[1]//br[@type='page']").nil?]
    end
    expect(breaks).to eq("Abstract" => true, "Keywords" => false,
                         "Preface" => true)
  end

  it "keeps the words of a narrow column whole and the table's width" do
    long = "Keywords that characterize a process, its inputs, and outputs. " * 3
    word = word_parts(ogc_document(<<~XML)).fetch("document")
      <sections><clause id="a"><table id="t"><tbody>
        <tr><td>Identifier</td><td>#{long}</td><td>#{long}</td></tr>
      </tbody></table></clause></sections>
    XML
    widths = word.xpath("//tblGrid/gridCol/@w").map { |w| w.text.to_i }
    expect(widths.first).to be >= 230 + ("Identifier".size * 125)
    expect(widths.sum).to eq(9752)
    expect(word.xpath("//tc/tcPr/tcW/@w").map { |w| w.text.to_i }).to eq(widths)
  end

  it "shares the page by longest word when the words only just fit" do
    cells = (["Transportation"] +
             (["Identification of trends in normalization data"] * 4))
      .map { |text| "<td>#{text}</td>" }
    word = word_parts(ogc_document(<<~XML)).fetch("document")
      <sections><clause id="a"><table id="t"><tbody>
        <tr>#{cells.join}</tr>
      </tbody></table></clause></sections>
    XML
    widths = word.xpath("//tblGrid/gridCol/@w").map { |w| w.text.to_i }
    expect(widths.sum).to eq(9752)
    expect(widths.max - widths.min).to be < 10
  end

  it "keeps linked words of a narrow column whole" do
    long = "Heterogeneous 3D models, for example textured terrain. " * 3
    word = word_parts(ogc_document(<<~XML)).fetch("document")
      <sections><clause id="a"><table id="t"><tbody><tr>
        <td><fmt-link target="http://example.com">Composite</fmt-link></td><td>#{long}</td>
      </tr></tbody></table></clause></sections>
    XML
    expect(word.at("//tbl//hyperlink//t").text).to eq("Composite")
    expect(word.at("//tblGrid/gridCol/@w").text.to_i)
      .to be >= 230 + ("Composite".size * 125)
  end

  it "centers the titles of annexes and of requirement tables" do
    parts = word_parts(ogc_document(<<~XML))
      <sections><clause id="a"><table id="t" class="modspec">
        <thead><tr><th colspan="2"><p>Requirement 1</p></th></tr></thead>
        <tbody><tr><td>Statement</td><td>Text</td></tr></tbody>
      </table></clause></sections>
    XML
    expect(parts.fetch("styles").at("//style[@styleId='ANNEX']/pPr/jc/@val").text)
      .to eq("center")
    centered = parts.fetch("document").xpath("//tbl//p[pPr/jc/@val='center']")
    expect(centered.map { |para| word_text(para) }).to eq(["Requirement 1"])
  end

  it "keeps a table's title with the table" do
    styles = word_parts(presentation("standard")).fetch("styles")
    expect(styles.at("//style[@styleId='TableTitle']/pPr/keepNext"))
      .not_to be_nil
  end

  it "gives abbreviated terms a narrow first column" do
    word = word_parts(ogc_document(<<~XML)).fetch("document")
      <sections><definitions id="a"><fmt-title>Abbreviated terms</fmt-title>
        <dl id="d"><dt>GML</dt><dd><p>Geography Markup Language</p></dd>
          <dt>HTTP</dt><dd><p>Hypertext Transfer Protocol</p></dd></dl>
      </definitions></sections>
    XML
    first, second = word.xpath("//tblGrid/gridCol/@w").map { |w| w.text.to_i }
    expect(first).to eq(975)
    expect(first + second).to eq(9752)
    expect(word.xpath("//tc[1]/tcPr/tcW/@w").map { |w| w.text.to_i }.uniq)
      .to eq([975])
    expect(word.xpath("//tc").map { |cell| word_text(cell) })
      .to eq(["GML", "Geography Markup Language",
              "HTTP", "Hypertext Transfer Protocol"])
  end

  it "keeps every picture when Ruby frees memory during the conversion" do
    require "metanorma/ogc/docx/adapter"
    allow(Uniword::Builder::ImageBuilder)
      .to receive(:create_run).and_wrap_original do |create, *args, **sizes|
        GC.start
        create.call(*args, **sizes)
      end
    logo = File.expand_path("../../lib/metanorma/ogc/assets/logo.2021.png", __dir__)
    src = "data:image/png;base64,#{Base64.strict_encode64(File.binread(logo))}"
    figures = Array.new(8) do |i|
      "<figure id='f#{i}'><image src='#{src}' width='90' height='40'/></figure>"
    end
    word = word_parts(ogc_document(<<~XML)).fetch("document")
      <sections><clause id="a">#{figures.join}</clause></sections>
    XML
    expect(word_text(word)).not_to include("[Image")
    expect(word.xpath("//drawing").size).to eq(8)
  end

  it "writes the definition lists of any clause in two columns" do
    word = word_parts(ogc_document(<<~XML)).fetch("document")
      <sections><clause id="a"><fmt-title>Acronyms</fmt-title>
        <dl id="d"><dt>ESA</dt><dd><p>European Space Agency</p></dd></dl>
        <ul id="u"><li id="l"><p>Item</p>
          <dl id="n"><dt>URI</dt><dd><p>Identifier</p></dd></dl></li></ul>
      </clause></sections>
    XML
    expect(word.xpath("//tc").map { |cell| word_text(cell) })
      .to eq(["ESA", "European Space Agency", "URI", "Identifier"])
  end

  it "puts a term's number and first name on one line" do
    word = word_parts(ogc_document(<<~XML)).fetch("document")
      <sections><terms id="t"><fmt-title>Terms</fmt-title>
        <term id="t1"><fmt-name>4.1.</fmt-name>
          <preferred><expression><name>data set</name></expression></preferred>
          <preferred><expression><name>dataset</name></expression></preferred>
          <fmt-preferred><p><strong>data set</strong></p><p>dataset</p></fmt-preferred>
        </term>
        <term id="t2"><fmt-name>4.2.</fmt-name>
          <preferred><expression><name>feature</name></expression></preferred>
          <fmt-preferred><p><strong>feature</strong></p></fmt-preferred>
        </term></terms></sections>
    XML
    expect(paragraphs(word, "TermNum")).to eq(["4.1. data set", "4.2. feature"])
    expect(paragraphs(word, "Terms")).to eq(["dataset"])
  end

  def image_points(attributes, wrapper = "figure")
    logo = File.expand_path("../../lib/metanorma/ogc/assets/logo.2021.png", __dir__)
    word = word_parts(ogc_document(<<~XML)).fetch("document")
      <sections><clause id="a"><#{wrapper} id="b">
        <image src="#{logo}" mimetype="image/png" #{attributes}/>
      </#{wrapper}></clause></sections>
    XML
    extent = word.at("//drawing//extent")
    [extent["cx"], extent["cy"]].map { |emu| emu.to_i / 12_700 }
  end

  it "reads image sizes as pixels and fits them on the page" do
    %w[figure p].each do |wrapper|
      expect(image_points("width='300' height='100'", wrapper)).to eq([225, 75])
      expect(image_points("width='72pt' height='1in'", wrapper)).to eq([72, 72])
      expect(image_points("width='1400' height='140'", wrapper))
        .to eq([487, 48])
    end
  end

  it "keeps the shape of a picture when a side is auto" do
    expect(image_points("width='300' height='auto'")).to eq([225, 75])
    expect(image_points("width='auto' height='100'")).to eq([223, 75])
    width, height = image_points("width='auto' height='auto'")
    expect(width.fdiv(height)).to be_within(0.05).of(1511 / 506.0)
  end

  it "caps a tall picture's height to the page" do
    expect(image_points("width='100' height='2000'")).to eq([27, 550])
  end

  it "goes on without a picture file that is missing" do
    word = word_parts(ogc_document(<<~XML)).fetch("document")
      <sections><clause id="a"><figure id="b">
        <image src="missing.png" alt="A map" width="auto" height="auto"/>
      </figure></clause></sections>
    XML
    expect(word_text(word)).to include("A map")
  end

  it "reads the size of a JPEG picture" do
    jpeg = ["ffd8ffc0000b08002000400101", "1100ffd9"].join
    src = "data:image/jpeg;base64,#{Base64.strict_encode64([jpeg].pack('H*'))}"
    word = word_parts(ogc_document(<<~XML)).fetch("document")
      <sections><clause id="a"><figure id="b">
        <image src="#{src}" width="auto" height="auto"/>
      </figure></clause></sections>
    XML
    extent = word.at("//drawing//extent")
    expect([extent["cx"], extent["cy"]].map { |side| side.to_i / 9525 })
      .to eq([64, 32])
  end

  it "leaves an empty line under a table" do
    word = word_parts(ogc_document(<<~XML)).fetch("document")
      <sections><clause id="a"><table id="t"><tbody><tr><td>A</td></tr></tbody></table>
        <table id="u"><tbody><tr><td>B</td></tr></tbody></table></clause></sections>
    XML
    after = word.xpath("//body/tbl/following-sibling::*[1]")
    expect(after.map { |node| [node.name, word_text(node)] })
      .to eq([["p", ""], ["p", ""]])
  end

  it "marks unordered lists with dashes at every level" do
    word = word_parts(ogc_document(<<~XML)).fetch("document")
      <sections><clause id="a"><ul id="l">
        <li id="l1"><fmt-name><semx element="autonum" source="l1">•</semx></fmt-name><p>One</p>
          <ul id="m"><li id="m1"><fmt-name>o</fmt-name><p>Two</p></li></ul></li></ul>
        <ol id="n"><li id="n1"><fmt-name>1.</fmt-name><p>Three</p></li></ol>
      </clause></sections>
    XML
    items = word.xpath("//p[starts-with(pPr/pStyle/@val,'List')]")
    expect(items.map { |p| word_text(p) }).to eq(["—One", "—Two", "1.Three"])
  end

  it "ends the cover with the document's details" do
    word_package(presentation("standard")) do |zip|
      word = read_parts(zip).fetch("document")
      cover, front, body = running_parts(zip, word)
      lines = cover.fetch(:footer_first).xpath("//p").map do |p|
        p.xpath("./r/*[self::t or self::tab]")
          .map { |node| node.name == "tab" ? "|" : node.text }.join
      end
      expect(lines.first).to eq("Document number:|12-345")
      expect(lines.map { |line| line[/\A[^|]+/] })
        .to eq(["Document number:", "Document type:", "Document subtype:",
                "Document stage:", "Document language:"])
      expect(word_text(cover.fetch(:header_first)))
        .to eq("Open Geospatial Consortium 12-345")
      expect(word.xpath("//sectPr").map { |s| s.xpath("./titlePg").size })
        .to eq([1, 0, 0])
      expect([front, body].flat_map(&:keys)).not_to include(:footer_first)
      expect(paragraphs(word, "zzCover")).to be_empty
    end
  end

  it "boxes the legal notice above the license, on standards only" do
    statements = %w[license legal].map do |name|
      "<#{name}-statement><clause id='#{name}'><fmt-title>#{name}</fmt-title>" \
        "<p>#{name} text</p></clause></#{name}-statement>"
    end
    xml = "</bibdata><boilerplate>#{statements.join}</boilerplate>"
    { "standard" => ["legal", "legal text"], "white-paper" => [] }
      .each do |type, boxed|
      word = word_parts(presentation(type).sub("</bibdata>", xml))
        .fetch("document")
      expect(word.xpath("//p[pPr/pBdr]").map { |p| word_text(p) }).to eq(boxed)
      expect(word_text(word)).to include("legallegal textlicenselicense text")
    end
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
    presxml = Metanorma::Ogc::Presentation::XMLConvert.new(presxml_options)
      .convert("test", input, true)
    word = word_parts(presxml).fetch("document")
    links = word.xpath("//hyperlink[starts-with(@anchor,'_Toc') or .//instrText]")
    labels = links.map { |link| word_text(link).delete_suffix("1") }
    expect(labels).to eq(["1. Clause 4", "1.1. Introduction to this",
                          "1.2. Clause 4.2",
                          "Figure 1 — First figure", "Table 1 — First table",
                          "Recommendation 1", "Abstract test 1", "Abstract test 2"])
    expect(paragraphs(word, "FigureTitle")).to eq(["Figure 1 — First figure"])
    expect(paragraphs(word, "TableTitle")).to eq(["Table 1 — First table"])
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
    word = word_parts(input).fetch("document")
    expect(paragraphs(word, "BoilerplateHeading"))
      .to eq(["Copyright notice", "Note", "License Agreement"])
    expect(word_text(word)).to include("Copyright noticeANoteBLicense AgreementC")
    expect(word.xpath("//p[.//t='A' or .//t='B' or .//t='C']//t").map(&:text))
      .to eq(%w[A B C])
    expect(word.at("//p[.//t='A']/pPr/jc/@val").text).to eq("center")
    expect(paragraphs(word, "license")).to eq(["C"])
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
    word = word_parts(presxml).fetch("document")
    table = word.at("//tbl")
    rows = table.xpath("./tr")
    expect(rows.map { |row| row.xpath("tc").map { |cell| word_text(cell) } })
      .to eq([["Permission 1"], ["/ogc/recommendation/wfs/2"],
              %w[Subject user], ["Dependency", "/ss/584/2015/level/1"],
              ["Dependency", "RFC 2616 (HTTP/1.1)"], %w[Control-class Technical],
              %w[Priority P0], ["Family", "System and Communications Protection"],
              ["Family", "System and Communications Protocols"]])
    expect(table.xpath(".//gridSpan/@val").map(&:text)).to eq(%w[2 2])
    expect(rows.first.at(".//shd/@fill").text).to eq("A5A5A5")
    expect(rows[2].at(".//shd/@fill").text).to eq("C9C9C9")
    expect(table.at(".//bookmarkStart/@name").text).to eq("A1")
  end

  context "when reusing a DOCX adapter" do
    let(:adapter) do
      require "metanorma/ogc/docx/adapter"
      Metanorma::Ogc::Docx::Adapter.new
    end
    let(:model) { Metanorma::Iso::Document::Root.from_xml(presentation("white-paper")) }

    it "rejects a standalone model after a successful conversion" do
      Dir.mktmpdir do |dir|
        adapter.convert(presentation("standard"), File.join(dir, "first.docx"))
        expect { adapter.convert_model(model, File.join(dir, "second.docx")) }
          .to raise_error(NotImplementedError, "OGC DOCX requires presentation XML")
      end
    end

    it "rejects a standalone model after a failed conversion" do
      Dir.mktmpdir do |dir|
        allow(adapter).to receive(:save_document).and_raise(IOError, "save failed")
        expect { adapter.convert(presentation("standard"), File.join(dir, "first.docx")) }
          .to raise_error(IOError, "save failed")
        expect { adapter.convert_model(model, File.join(dir, "second.docx")) }
          .to raise_error(NotImplementedError, "OGC DOCX requires presentation XML")
      end
    end
  end
end
