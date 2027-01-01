require "spec_helper"
require "open3"
require "rbconfig"

RSpec.describe "OGC outputs" do
  # In a new process: the deadlock needs outputs that have not been loaded yet.
  it "builds HTML and Word together" do
    script = <<~RUBY
      require "metanorma"
      require "metanorma-ogc"
      Metanorma::Compile.new.compile(
        "document.adoc", type: "ogc", agree_to_terms: true,
        install_fonts: false, extension_keys: %i[xml presentation html doc]
      )
    RUBY
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "document.adoc"), <<~ADOC)
        = Test
        :mn-document-class: ogc
        :docnumber: 18-016
        :doctype: engineering-report
        :no-isobib:

        == Scope

        Text.
      ADOC
      log, status = Open3.capture2e(RbConfig.ruby, "-W0", "-e", script,
                                    chdir: dir)
      expect(status.success?).to be(true), log
      expect(Dir[File.join(dir, "document.{html,docx}")].size).to eq 2
    end
  end

  # A document holds both logos, and a repeated id is a fatal error.
  [%w[logo.2021.svg logo.2021-white.svg],
   %w[Logos_2026/1_Blue_Logos/OGC-new-logo.svg
      Logos_2026/3_Reverse_Logos/OGC-new-logo-white.svg]].each do |logos|
    it "shares no id between #{logos.join(' and ')}" do
      ids = logos.map do |logo|
        path = File.expand_path("../../lib/isodoc/ogc/html/#{logo}", __dir__)
        File.read(path).scan(/\sid="([^"]+)"/).flatten
      end
      expect(ids.reduce(:&)).to be_empty
    end
  end
end
