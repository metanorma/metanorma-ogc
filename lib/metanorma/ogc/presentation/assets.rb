# frozen_string_literal: true

module Metanorma
  module Ogc
    module Presentation
    # OGC logos and Word cover templates live with the flavor's assets, not
    # in the deleted legacy HTML asset tree.
    ASSET_DIR = File.expand_path("../assets", __dir__).freeze
  end
end
end
