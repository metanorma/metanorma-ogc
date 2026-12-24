require "spec_helper"

# The result of script/docx_content_check.rb (metanorma/metanorma) on an OGC
# sample must be recorded in the repo, by element type and count.
RSpec.describe "docs/docx_content_check.md" do # rubocop:disable RSpec/DescribeClass
  let(:path) { File.expand_path("../docs/docx_content_check.md", __dir__) }
  let(:text) { File.read(path) }

  it "exists" do
    expect(File.file?(path)).to be true
  end

  it "lists found/expected counts for every checked element type" do
    %w[headings paragraphs tables table_rows table_cells figures images
       footnotes formulas math].each do |type|
      expect(text).to match(%r{\|\s*#{type}\s*\|\s*\d+/\d+\s*\|})
    end
  end

  it "names the sample it was run on" do
    expect(text).to match(/sample/i)
  end
end
