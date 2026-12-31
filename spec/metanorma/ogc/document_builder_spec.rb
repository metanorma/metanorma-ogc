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
end
