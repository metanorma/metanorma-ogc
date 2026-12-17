# frozen_string_literal: true

require "metanorma/document"
require "metanorma/html"

module Metanorma
  module Ogc
    # HTML format slice for the OGC flavor.
    module Html
      autoload :Renderer, "#{__dir__}/html/renderer"

      # The flavor's theme directory: theme.yaml under themes/ogc/.
      THEMES_DIR = File.expand_path("themes", __dir__).freeze
      THEME_DIR = File.join(THEMES_DIR, "ogc").freeze

      # The OGC flavor owns its presentation theme: register it so
      # metanorma-document resolves Theme.load(:ogc) to this gem's copy
      # (metanorma-document#219: the engine carries no brand themes).
      Metanorma::Html::Theme.register_themes_dir(THEMES_DIR)
    end
  end
end
