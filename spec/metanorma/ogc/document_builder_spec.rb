# frozen_string_literal: true

require "tmpdir"
require "fileutils"
require "metanorma"
require "metanorma-ogc"
require "metanorma/ogc/document"

RSpec.describe Metanorma::Ogc::Document::Builder do
  HEADER = <<~ADOC
    = OGC component test
    :docnumber: 20-010
    :edition: 1
    :revdate: 2026-01-01
    :published-date: 2026-01-01
    :copyright-year: 2026
    :language: en
    :title-main-en: OGC component test
    :doctype: standard
    :mn-document-class: ogc
    :mn-output-extensions: xml
    :local-cache-only:
  ADOC

  def compile_model(adoc)
    Dir.mktmpdir("ogc-model-spec") do |dir|
      source = File.join(dir, "document.adoc")
      File.write(source, adoc)
      out = File.join(dir, "out")
      FileUtils.mkdir_p(out)
      compiler = Metanorma::Compile.new
      compiler.compile(source, type: :ogc, extension_keys: [:xml],
                               output_dir: out, agree_to_terms: true,
                               install_fonts: false, novalid: true,
                               base_dir: dir, frontend: :model)
      expect(compiler.errors).to eq([])
      File.read(File.join(out, "document.xml"), encoding: "UTF-8")
    end
  end

  it "nests an abstract-test step component inside its test-method component" do
    xml = compile_model(HEADER + <<~ADOC)

      == Scope

      Body.

      [[ats_component]]
      [abstract_test]
      ====
      [%metadata]
      identifier:: /ats/component
      target:: /req/component

      [.component,class=test method]
      =====

      [.component,class=step]
      ======
      For each UML class:
      ======
      =====
      ====
    ADOC

    expect(xml).to include('<component class="test method" exclude="false">')
    expect(xml).to include('<component class="step" exclude="false">')
    expect(xml).to include("For each UML class:")
    # The outside component is a direct member of the requirement model;
    # the nested step component belongs to the test-method component.
    test_method = xml[/<component class="test method"[^>]*>.*?<\/component>/m]
    expect(test_method).to include("For each UML class:")
  end

  it "emits one inherit element per consecutive inherit line" do
    xml = compile_model(HEADER + <<~ADOC)

      == Scope

      Body.

      [[rc_inherit]]
      [requirement,type="class"]
      ====
      [%metadata]
      identifier:: /req/inherit
      subject:: Implementation Specification

      inherit:[<<first_clause>>]
      inherit:[<<second_clause>>]
      ====

      [[first_clause]]
      == First clause

      One.

      [[second_clause]]
      == Second clause

      Two.
    ADOC

    inherits = xml.scan(%r{<inherit>.*?</inherit>}m)
    expect(inherits.size).to eq(2)
    expect(inherits[0]).to include('target="first_clause"')
    expect(inherits[1]).to include('target="second_clause"')
  end

  it "orders requirement metadata head before nested requirements" do
    xml = compile_model(HEADER + <<~ADOC)

      == Scope

      Body.

      [[rc_head]]
      [requirement,type="class"]
      ====
      [%metadata]
      identifier:: /req/head
      subject:: Implementation Specification
      requirement:: /req/head/child

      inherit:[<<parent_clause>>]
      ====

      [[parent_clause]]
      == Parent clause

      One.
    ADOC

    requirement = xml[/<requirement\b[^>]*anchor="rc_head".*?<\/requirement>/m]
    expect(requirement).not_to be_nil
    body = requirement.sub(/\A<requirement[^>]*>/, "")
    inherit_at = body.index("<inherit>")
    nested_at = body.index("<requirement")
    expect(inherit_at).not_to be_nil
    expect(nested_at).not_to be_nil
    expect(inherit_at).to be < nested_at
    expect(body.index("<identifier>")).to be < body.index("<subject>")
  end

  it "applies column cell styles and percentage widths from the cols spec" do
    xml = compile_model(HEADER + <<~ADOC)

      == Scope

      .Metadata of Thing (class)
      [cols="1a,4a"]
      |===
      h| Definition:
      |
      A thing.

      h| Subclass of:
      |
      None
      |===

      Body.
    ADOC

    expect(xml).to include('<col width="20%"/>')
    expect(xml).to include('<col width="80%"/>')
    expect(xml).to match(%r{<td [^>]*valign="middle">\s*<p })
    expect(xml).to include("A thing.")
  end

  it "reads requirement subject, inherit and recommendation type attributes" do
    xml = compile_model(HEADER + <<~ADOC)

      == Scope

      Body.

      [[rc_attrs]]
      [requirement,type="class",label="http://example.org/req/a",obligation="requirement",subject="Derived model",inherit="http://example.org/req/one;Other Spec -- Part 2"]
      ====

      [recommendation,type="general"]
      ======
      Advice.
      ======

      ====
    ADOC

    requirement = xml[/<requirement\b[^>]*anchor="rc_attrs".*?<\/requirement>/m]
    expect(requirement).not_to be_nil
    expect(requirement).to include("<subject>Derived model</subject>")
    expect(requirement).to include(
      "<inherit>http://example.org/req/one</inherit>",
    )
    expect(requirement).to include(
      "<inherit>Other Spec\u2009—\u2009Part 2</inherit>",
    )
    expect(xml).to match(/<recommendation[^>]*type="general"/)
  end

  it "builds term designations and keeps term source inline markup" do
    xml = compile_model(HEADER + <<~ADOC)

      == Terms and definitions

      === feature
      alt:[characteristic]
      deprecated:[character]

      abstraction of real world phenomena

      [.source]
      <<iso19101,ISO 19101-1:2014>>, added term "`characteristic`".

      [bibliography]
      == References

      * [[[iso19101,ISO 19101]]], ISO: *ISO 19101-1:2014*.
    ADOC

    expect(xml).to include("<admitted>")
    expect(xml).to include("<name>characteristic</name>")
    expect(xml).to include("<deprecates>")
    expect(xml).to include("<name>character</name>")
    expect(xml).to include("<display-text>ISO 19101-1:2014</display-text>")
    expect(xml).to match(
      %r{<modification>.*added term “characteristic”\.}m,
    )
  end

  it "numbers abstract footnotes before body footnotes" do
    xml = compile_model(HEADER + <<~ADOC)

      [abstract]
      == Abstract

      First sentence. footnote:[Abstract note.]

      == Scope

      Body sentence. footnote:[Body note.]
    ADOC

    abstract = xml[/<abstract\b.*?<\/abstract>/m]
    expect(abstract).to include('reference="1"')
    body = xml[/<sections>.*<\/sections>/m]
    expect(body).to include('reference="2"')
  end

  it "ignores a trailing unnumbered style on a table attribute list" do
    xml = compile_model(HEADER + <<~ADOC)

      == Scope

      [cols="2",options="header",%unnumbered]
      |===
      |A |B

      |1 |2
      |===

      Body.
    ADOC

    expect(xml).to match(/<table\b[^>]*>/)
    expect(xml).not_to match(/<table\b[^>]*unnumbered="true"/)
    expect(xml).to include("<thead>")
  end

  it "marks an unnumbered clause and keeps a glossary annex in place" do
    xml = compile_model(HEADER + <<~ADOC)

      == Scope

      Body.

      [%unnumbered]
      === Unnumbered subclause

      Text.

      [[annexA]]
      [appendix,obligation=normative]
      == Terms and Definitions

      Term text.

      [[annexB]]
      [appendix,obligation=informative]
      == Other Annex

      Other.
    ADOC

    expect(xml).to match(
      %r{<clause[^>]*unnumbered="true"[^>]*>\s*<title[^>]*>\s*Unnumbered subclause},
    )
    annex_titles = xml.scan(%r{<annex\b[^>]*>.*?</title>}m).map do |block|
      block[%r{<title[^>]*>(.*?)</title>}m, 1].to_s.gsub(/<[^>]+>/, "").strip
    end
    expect(annex_titles.first).to eq("Terms and Definitions")
    terms = xml[/<annex\b[^>]*anchor="annexA".*?<\/annex>/m]
    expect(terms).to include('obligation="informative"')
  end

  it "uses the general type for a nested requirement block" do
    xml = compile_model(HEADER + <<~ADOC)

      == Scope

      Body.

      [[rc_outer]]
      [requirement,type="abstracttest",label="/ats/outer"]
      ====

      [requirement,type="abstracttest",label="Test Purpose"]
      ======
      Validate the thing.
      ======

      ====
    ADOC

    outer = xml[/<requirement\b[^>]*anchor="rc_outer".*?<\/requirement>/m]
    expect(outer).to include('type="abstracttest"')
    expect(outer).to match(/<requirement\b[^>]*type="general"/)
  end
end
