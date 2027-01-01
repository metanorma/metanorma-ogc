# frozen_string_literal: true

require "spec_helper"
require "metanorma/ogc/docx/image_sizes"
require "metanorma/ogc/docx/selectors"

RSpec.describe Metanorma::Ogc::Docx::ImageSizes do
  let(:logo) do
    File.expand_path("../../../../lib/metanorma/ogc/assets/logo.2021.png",
                     __dir__)
  end

  def applied(attrs, src: logo, max_width: 9752)
    doc = Moxml.new.parse(
      "<root><image src='#{src}' #{attrs}/></root>",
    )
    described_class.new(max_width).apply(doc)
    image = doc.root.elements.first
    [image["width"], image["height"]]
  end

  it "converts explicit pixel and physical units to px attributes" do
    expect(applied("width='300' height='100'"))
      .to eq ["300.0px", "100.0px"]
    expect(applied("width='72pt' height='1in'"))
      .to eq ["96.0px", "96.0px"]
    width, height = applied("width='2.54cm' height='25.4mm'")
    expect(width.to_f).to be_within(1e-9).of(96.0)
    expect(height.to_f).to be_within(1e-9).of(96.0)
  end

  it "fills an auto side from the picture's intrinsic aspect ratio" do
    width, height = applied("width='300' height='auto'")
    expect(width.to_f).to eq 300.0
    expect(height.to_f).to be_within(1e-9).of(300 * 506.0 / 1511)
    width, height = applied("width='auto' height='100'")
    expect(height.to_f).to eq 100.0
    expect(width.to_f).to be_within(1e-9).of(100 * 1511.0 / 506)
  end

  it "caps an oversized picture within the page preserving its shape" do
    width, height = applied("width='1400' height='140'")
    expect(width.to_f).to be_within(1e-9).of(650.1333333333333)
    expect(height.to_f).to be_within(1e-9).of(65.01333333333334)
    width, height = applied("width='100' height='2000'")
    expect(width.to_f).to be_within(1e-9).of(36.66666666666667)
    expect(height.to_f).to be_within(1e-9).of(733.3333333333334)
  end

  it "caps an auto/auto picture preserving its aspect ratio" do
    width, height = applied("width='auto' height='auto'")
    expect(width.to_f.fdiv(height.to_f)).to be_within(0.05).of(1511 / 506.0)
  end

  it "clears the size when the picture file is missing or unknown" do
    expect(applied("width='auto' height='auto'", src: "missing.png"))
      .to eq [nil, nil]
    expect(applied("width='banana' height='10em'", src: "missing.png"))
      .to eq [nil, nil]
  end

  it "falls back to the intrinsic shape for unparseable sizes with a known file" do
    width, height = applied("width='banana' height='10em'")
    expect(width.to_f.fdiv(height.to_f)).to be_within(0.05).of(1511 / 506.0)
  end

  it "fills an invalid side from the valid side and intrinsic ratio" do
    width, height = applied("width='banana' height='100'")
    expect(height.to_f).to eq 100.0
    expect(width.to_f).to be_within(1e-9).of(100 * 1511.0 / 506)
  end
end
