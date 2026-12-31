# frozen_string_literal: true

module Metanorma
  module Ogc
    module Docx
      class Converter
        def convert(input, file = nil, _debug = nil, output = nil)
          require_relative "adapter"

          output ||= input.to_s.sub(/(?:\.presentation)?\.xml\z/i, "")
          Adapter.new.convert(file || input, output)
        end
      end
    end
  end
end
