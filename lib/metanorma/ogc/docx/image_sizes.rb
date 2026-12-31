# frozen_string_literal: true

require "vectory"

module Metanorma
  module Ogc
    module Docx
      # Fit images to the page in pixels. Use explicit px units because ISO
      # reads bare numbers as pixels for figures and EMU for inline images.
      class ImageSizes
        # Pixels in one unit, at 96 pixels to the inch.
        UNITS = { "" => 1, "px" => 1, "pt" => 96 / 72.0, "in" => 96,
                  "cm" => 96 / 2.54, "mm" => 96 / 25.4 }.freeze
        TWIPS = 15
        # Twips. Leaves room on the page for a caption.
        MAX_HEIGHT = 11_000

        def initialize(max_width)
          @max_width = max_width
        end

        def apply(document)
          Selectors.css(document, "image[width], image[height]")
            .each do |image|
            size = [pixels(image["width"]), pixels(image["height"])]
            size = fill(size, image["src"]) unless size.all?
            size ? resize(image, *size) : clear(image)
          end
        end

        private

        def resize(image, width, height)
          factor = scale(width, height)
          image["width"] = "#{width * factor}px"
          image["height"] = "#{height * factor}px"
        end

        def scale(width, height)
          [1, @max_width / (width * TWIPS), MAX_HEIGHT / (height * TWIPS)].min
        end

        def pixels(value)
          number, unit = value.to_s.strip.match(/\A(\d+(?:\.\d+)?)([a-z]*)\z/)
            &.captures
          return unless number && UNITS.key?(unit) && number.to_f.positive?

          number.to_f * UNITS[unit]
        end

        # A side that is "auto" follows the shape of the picture.
        def fill((width, height), path)
          across, down = real_size(path)
          return unless across && down

          factor = if width then width / across
                   else height ? height / down : 1.0
                   end
          [across * factor, down * factor]
        end

        def real_size(path)
          ImageSize.path(path).size if File.file?(path.to_s)
        end

        def clear(image)
          image.delete("width")
          image.delete("height")
        end
      end
    end
  end
end
