require "open3"

RSpec.describe "Generated spec artifacts" do
  %w[
    .asciidoc.log.txt
    spec/relatondb/cache/v2/docs/is/iso%2F8000%2F0686cc8eaaf1b9f0.xml
    spec/relatondb/cache/v2/rows/is/iso%2F8000.meta
    test.err.html
    test.pdf.err
    test.xml
    test_htmlimages/generated.png
  ].each do |path|
    it "ignores #{path}" do
      output, status = Open3.capture2e(
        "git", "check-ignore", "--no-index", "--verbose", "--", path,
        chdir: File.expand_path("..", __dir__)
      )

      expect(status.success?).to be(true), "Expected Git to ignore #{path}: #{output}"
      expect(output).to start_with(".gitignore:")
    end
  end
end
