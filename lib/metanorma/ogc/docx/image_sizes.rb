# frozen_string_literal: true

require "metanorma/image"

module Metanorma
  module Ogc
    module Docx
      # Fit images to the page in pixels. Use explicit px units because ISO
      # reads bare numbers as pixels for figures and EMU for inline images.
      class ImageSizes
        TWIPS = 15
        # Twips. Leaves room on the page for a caption.
        MAX_HEIGHT = 11_000

        def initialize(max_width)
          @max_width = max_width
        end

        def apply(document)
          Selectors.css(document, "image[width], image[height]")
            .each do |image|
            size = explicit_size(image)
            size = fill(size, image["src"]) unless size.complete?
            size ? resize(image, size) : clear(image)
          end
        end

        private

        def explicit_size(image)
          Metanorma::Image::Size.new(
            Metanorma::Image::Size.parse_px(image["width"], positive: true),
            Metanorma::Image::Size.parse_px(image["height"], positive: true),
          )
        end

        def resize(image, size)
          fitted = size.fit_within(@max_width.fdiv(TWIPS),
                                   MAX_HEIGHT.fdiv(TWIPS))
          image["width"] = "#{fitted.width}px"
          image["height"] = "#{fitted.height}px"
        end

        # A side that is "auto" follows the shape of the picture.
        def fill(size, path)
          intrinsic = real_size(path)
          return unless intrinsic&.complete?
          return intrinsic if size.empty?

          size.fill(intrinsic)
        end

        def real_size(path)
          Metanorma::Image.dimensions(path) if File.file?(path.to_s)
        end

        def clear(image)
          image.delete("width")
          image.delete("height")
        end
      end
    end
  end
end
