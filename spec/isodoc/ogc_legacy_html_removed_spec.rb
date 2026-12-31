require "spec_helper"

# Phase 1A of the teardown (metanorma/mxg #65): the legacy IsoDoc HTML/CSS
# assets are deleted. HTML output is Metanorma::Ogc::Html::Renderer; the
# legacy IsoDoc::HtmlConvert and WordConvert converters are gone from the
# metanorma-core presentation engine. The OGC logos and Word title-page
# templates the live DOCX and presentation paths read move to
# lib/metanorma/ogc/assets.
RSpec.describe "removed legacy IsoDoc HTML and Word stack" do
  let(:root) { File.expand_path("../..", __dir__) }

  it "deletes the legacy lib/isodoc/ogc/html assets" do
    expect(File.exist?(File.join(root, "lib/isodoc/ogc/html"))).to be(false)
    expect(Dir.glob(File.join(root, "lib/isodoc/ogc/**/*.{scss,css,html}")))
      .to be_empty
  end

  it "relocates the live OGC logo and Word cover assets" do
    %w(logo.2018.png logo.2018-white.png logo.2021.png logo.2021.svg
       logo.2021-white.svg word_ogc_titlepage.html
       word_ogc_titlepage_wp.html).each do |file|
      expect(File.file?(File.join(root, "lib/metanorma/ogc/assets", file)))
        .to be(true), file
    end
    expect(File.file?(File.join(root, "lib/metanorma/ogc/assets/Logos_2026",
                                "1_Blue_Logos", "OGC-new-logo.svg")))
      .to be(true)
  end

  it "leaves no legacy HTML asset reference in lib" do
    hits = Dir.glob(File.join(root, "lib/**/*.rb")).select do |f|
      File.read(f, encoding: "UTF-8").match?(
        /html_doc_path|isodoc\/ogc\/html/,
      )
    end
    expect(hits).to be_empty
  end

  it "no longer defines the legacy HTML and Word converters" do
    expect([defined?(IsoDoc::HtmlConvert), defined?(IsoDoc::WordConvert),
            defined?(Metanorma::Ogc::Presentation::WordConvert)]).to all(be_nil)
  end
end
