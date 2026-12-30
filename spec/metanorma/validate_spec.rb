require "json"
require "spec_helper"

RSpec.describe Metanorma::Ogc do
  before { FileUtils.rm_f "test.diagnostics.json" }

  # Every message of the validation report, one a line.
  def diagnostics
    report = JSON.parse(File.read("test.diagnostics.json", encoding: "utf-8"))
    report["diagnostics"].map { |d| d["message"] }.join("\n")
  end

  it "Warns of version on engineering-report" do
    Asciidoctor.convert(<<~INPUT, *OPTIONS)
      = Document title
      Author
      :edition: 1
      :nodoc:
      :no-isobib:
      :docfile: test.adoc
      :doctype: engineering-report

      text
    INPUT
    expect(diagnostics)
      .to include("Version not permitted for engineering-report")
  end

  it "Warns of missing version on document type other than engineering-report or discussion paper" do
    Asciidoctor.convert(<<~INPUT, *OPTIONS)
      = Document title
      Author
      :nodoc:
      :no-isobib:
      :docfile: test.adoc
      :doctype: standard

      text
    INPUT
    expect(diagnostics)
      .to include("Version required for standard")
  end

  it "Warns of illegal doctype" do
    Asciidoctor.convert(<<~INPUT, *OPTIONS)
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:
      :no-isobib:
      :doctype: pizza

      text
    INPUT
    expect(diagnostics)
      .to include("'pizza' is not a legal document type")
  end

  it "Warns of illegal doc subtype" do
    Asciidoctor.convert(<<~INPUT, *OPTIONS)
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:
      :no-isobib:
      :doctype: standard
      :docsubtype: pizza

      text
    INPUT
    expect(diagnostics)
      .to include \
      ("'pizza' is not a permitted subtype of Standard: reverting to 'implementation'")
  end

  it "Warns of illegal status" do
    Asciidoctor.convert(<<~INPUT, *OPTIONS)
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:
      :no-isobib:
      :status: pizza

      text
    INPUT
    expect(diagnostics)
      .to include("pizza is not a recognised status")
  end

  it "Warns of status inconsistent with doctype" do
    Asciidoctor.convert(<<~INPUT, *OPTIONS)
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:
      :no-isobib:
      :status: draft
      :doctype: abstract-specification-topic

      text
    INPUT
    expect(diagnostics)
      .to include("draft is not an allowed status for abstract-specification-topic")
  end

  it "does not issue section order warnings unless document is a standard" do
    Asciidoctor.convert(<<~INPUT, *OPTIONS)
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:
      :doctype: engineering-report

      == Symbols and Abbreviated Terms
    INPUT
    expect(diagnostics).not_to include("Prefatory material must be followed by (clause) Scope")
  end

  it "Warning if do not start with scope or introduction" do
    Asciidoctor.convert(<<~"INPUT", *OPTIONS)
      #{VALIDATING_BLANK_HDR}

      == Symbols and Abbreviated Terms

      Paragraph
    INPUT
    expect(diagnostics)
      .to include("Prefatory material must be followed by (clause) Scope")
  end

  it "Warning if introduction not followed by scope" do
    Asciidoctor.convert(<<~"INPUT", *OPTIONS)
      #{VALIDATING_BLANK_HDR}

      .Foreword
      Foreword

      == Symbols and Abbreviated Terms

      Paragraph
    INPUT
    expect(diagnostics)
      .to include("Prefatory material must be followed by (clause) Scope")
  end

  it "Warning if scope not followed by conformance" do
    Asciidoctor.convert(<<~"INPUT", *OPTIONS)
      #{VALIDATING_BLANK_HDR}

      .Foreword
      Foreword

      == Scope

      == Symbols and Abbreviated Terms

      Paragraph
    INPUT
    expect(diagnostics)
      .to include("Scope must be followed by Conformance")
  end

  it "Warning if normative references not followed by terms and definitions" do
    Asciidoctor.convert(<<~"INPUT", *OPTIONS)
      #{VALIDATING_BLANK_HDR}

      .Foreword
      Foreword

      == Scope

      [bibliography]
      == Normative References

      == Symbols and Abbreviated Terms

      Paragraph
    INPUT
    expect(diagnostics)
      .to include("Normative References must be followed by Terms and Definitions")
  end

  it "Warning if there are no clauses in the document" do
    Asciidoctor.convert(<<~"INPUT", *OPTIONS)
      #{VALIDATING_BLANK_HDR}

      .Foreword
      Foreword

      == Scope

      == Conformance

      [bibliography]
      == Normative References

      == Terms and Definitions

      == Symbols and Abbreviated Terms

    INPUT
    expect(diagnostics)
      .to include("Document must contain at least one clause")
  end

  it "Warning if no normative references" do
    Asciidoctor.convert(<<~"INPUT", *OPTIONS)
      #{VALIDATING_BLANK_HDR}

      .Foreword
      Foreword

      == Scope

      == Conformance

      == Terms and Definitions

      == Clause

      [appendix]
      == Appendix A

      [appendix]
      == Appendix B

      [appendix]
      == Appendix C

    INPUT
    expect(diagnostics)
      .to include("Normative References are mandatory")
  end

  it "Warning if missing abstract" do
    Asciidoctor.convert(<<~"INPUT", *OPTIONS)
      #{VALIDATING_BLANK_HDR}

      == Symbols and Abbreviated Terms

      Paragraph
    INPUT
    expect(diagnostics)
      .to include("Abstract is missing")
  end

  it "Warning if missing keywords" do
    Asciidoctor.convert(<<~"INPUT", *OPTIONS)
      #{VALIDATING_BLANK_HDR}

      == Symbols and Abbreviated Terms

      Paragraph
    INPUT
    expect(diagnostics)
      .to include("Keywords are missing")
  end

  it "Warning if missing preface" do
    Asciidoctor.convert(<<~"INPUT", *OPTIONS)
      #{VALIDATING_BLANK_HDR}

      == Symbols and Abbreviated Terms

      Paragraph
    INPUT
    expect(diagnostics)
      .to include("Preface is missing")
  end

  it "Warning if missing submitting organizations" do
    Asciidoctor.convert(<<~"INPUT", *OPTIONS)
      #{VALIDATING_BLANK_HDR}

      == Symbols and Abbreviated Terms

      Paragraph
    INPUT
    expect(diagnostics)
      .to include("Submitting Organizations is missing")
  end

  it "Warning if missing submitters" do
    Asciidoctor.convert(<<~"INPUT", *OPTIONS)
      #{VALIDATING_BLANK_HDR}

      == Symbols and Abbreviated Terms

      Paragraph
    INPUT
    expect(diagnostics)
      .to include("Submitters is missing")
  end

  it "does not warn if not missing abstract" do
    Asciidoctor.convert(<<~"INPUT", *OPTIONS)
      #{VALIDATING_BLANK_HDR}

      [abstract]
      == Abstract

      X

      == Symbols and Abbreviated Terms

      Paragraph
    INPUT
    expect(diagnostics).not_to include("Abstract is missing")
  end

  it "does not warn if not missing keywords" do
    Asciidoctor.convert(<<~INPUT, *OPTIONS)
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:
      :keywords: A

      == Symbols and Abbreviated Terms

      Paragraph
    INPUT
    expect(diagnostics).not_to include("Keywords are missing")
  end

  it "does not warn if not missing preface" do
    Asciidoctor.convert(<<~"INPUT", *OPTIONS)
      #{VALIDATING_BLANK_HDR}

      .Title

      Preface

      == Symbols and Abbreviated Terms

      Paragraph
    INPUT
    expect(diagnostics).not_to include("Preface is missing")
  end

  it "does not warn if not missing submitting organizations" do
    Asciidoctor.convert(<<~INPUT, *OPTIONS)
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:
      :submitting-organizations: University of Bern, Switzerland; Amazon, USA

      == Symbols and Abbreviated Terms

      Paragraph
    INPUT
    expect(diagnostics).not_to include("Submitting Organizations is missing")
  end

  it "does not warn if not missing submitters" do
    Asciidoctor.convert(<<~"INPUT", *OPTIONS)
      #{VALIDATING_BLANK_HDR}

      == Submitters

      X

      == Symbols and Abbreviated Terms

      Paragraph
    INPUT
    expect(diagnostics).not_to include("Submitters is missing")
  end

  it "warns of missing executive summary in engineering report" do
    Asciidoctor.convert(<<~INPUT, *OPTIONS)
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:
      :doctype: engineering-report

      Paragraph
    INPUT
    expect(diagnostics)
      .to include("Executive Summary required for Engineering Reports!")

    Asciidoctor.convert(<<~INPUT, *OPTIONS)
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:
      :doctype: engineering-report

      == Executive Summary

      Paragraph
    INPUT
    expect(diagnostics)
      .not_to include("Executive Summary required for Engineering Reports!")
  end

  it "warns of missing executive summary outside of engineering report" do
    Asciidoctor.convert(<<~INPUT, *OPTIONS)
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:

      Paragraph
    INPUT
    expect(diagnostics)
      .not_to include("Executive Summary only allowed for Engineering Reports!")

    Asciidoctor.convert(<<~INPUT, *OPTIONS)
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:

      == Executive Summary

      Paragraph
    INPUT
    expect(diagnostics)
      .to include("Executive Summary only allowed for Engineering Reports!")
  end

  it "validates document against Metanorma XML schema" do
    Asciidoctor.convert(<<~"INPUT", *OPTIONS)
      = A
      X
      :docfile: test.adoc
      :no-pdf:

      [align=mid-air]
      Para
    INPUT
    # leptris (unlike Jing) drops the attribute diagnostic when the element
    # is also position-invalid: leptris#1704
    expect(diagnostics)
      .to include('element "p" not allowed anywhere')
  end
end
