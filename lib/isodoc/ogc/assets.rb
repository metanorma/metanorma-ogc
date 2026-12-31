# frozen_string_literal: true

module IsoDoc
  module Ogc
    # OGC logos and Word cover templates live with the flavor's assets, not
    # in the deleted legacy HTML asset tree.
    ASSET_DIR = File.expand_path("../../metanorma/ogc/assets", __dir__).freeze
  end
end
