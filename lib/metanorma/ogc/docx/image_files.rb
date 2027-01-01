# frozen_string_literal: true

require "base64"

module Metanorma
  module Ogc
    module Docx
      # The ISO renderers write an embedded picture to a temporary file that
      # nothing refers to. Ruby may delete it before it is read, and the Word
      # file then has "[Image: ...]" in place of the picture. Write the
      # pictures to a directory that stays until the Word file is complete.
      class ImageFiles
        EMBEDDED = %r{\Adata:image/(\w+);base64,(.+)\z}m

        def initialize(directory)
          @directory = directory
        end

        def apply(document)
          Selectors.css(document, "image[src^='data:']")
            .each_with_index do |image, i|
            type, data = image["src"].match(EMBEDDED)&.captures
            next unless type

            path = File.join(@directory, "image#{i + 1}.#{extension(type)}")
            File.binwrite(path, Base64.decode64(data))
            image["src"] = path
          end
        end

        private

        def extension(type)
          type == "jpeg" ? "jpg" : type
        end
      end
    end
  end
end
