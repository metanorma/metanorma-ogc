# frozen_string_literal: true

require "bundler/setup"
require "rspec/matchers"
require "metanorma/ogc/document"
require_relative "support/roundtrip_helper"
require_relative "support/shared_roundtrip_examples"

RSpec.describe "OGC document XML round-trip" do
  it_behaves_like "xml round-trip", flavor_dir: "ogc", doc_class: Metanorma::Ogc::Document::Root

  describe "00-027 Relaton dates" do
    %w[document.xml document.presentation.xml].each do |file|
      it "parses #{file} dates with their type" do
        path = File.expand_path("fixtures/ogc/00-027/#{file}", __dir__)
        doc = RoundtripHelper.fixture_data(
          path, Metanorma::Ogc::Document::Root
        )[:doc]
        date = Array(doc.bibdata.date).first
        expect(date.type).to eq("published")
        expect(date.at.to_s).to eq("2000-05-11")
      end
    end
  end
end
