# frozen_string_literal: true

require "vectory"

module IsoDoc
  module Ogc
    module Docx
      # Presentation XML gives image sizes as in HTML, in pixels. The ISO
      # renderers read a plain number as twips for a figure and as EMU for an
      # inline image, so a figure 700 pixels wide came out 35 points wide.
      # Convert the sizes to what they read, and fit them on the page.
      class ImageSizes
        # Pixels in one unit, at 96 pixels to the inch.
        UNITS = { "" => 1, "px" => 1, "pt" => 96 / 72.0, "in" => 96,
                  "cm" => 96 / 2.54, "mm" => 96 / 25.4 }.freeze
        TWIPS = 15
        EMU = 9525
        # Twips. Leaves room on the page for a caption.
        MAX_HEIGHT = 11_000
        INLINE = %w[p td th].freeze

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
          factor = scale(width, height) * (inline?(image) ? EMU : TWIPS)
          image["width"] = (width * factor).round.to_s
          image["height"] = (height * factor).round.to_s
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

        # A side that is "auto" follows the shape of the picture. ISO draws it
        # 10 points long, or reads the size of the picture from PNG files only.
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

        def inline?(image)
          image.ancestors.any? { |node| INLINE.include?(node.name) } &&
            image.parent.name != "figure"
        end
      end
    end
  end
end
