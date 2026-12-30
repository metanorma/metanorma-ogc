lib = File.expand_path("lib", __dir__)
$LOAD_PATH.unshift(lib) unless $LOAD_PATH.include?(lib)
require "metanorma/ogc/version"

Gem::Specification.new do |spec|
  spec.name          = "metanorma-ogc"
  spec.version       = Metanorma::Ogc::VERSION
  spec.authors       = ["Ribose Inc."]
  spec.email         = ["open.source@ribose.com"]

  spec.summary       = "Metanorma for the Open Geospatial Consortium."
  spec.description   = <<~DESCRIPTION
    Metanorma for the Open Geospatial Consortium.
  DESCRIPTION

  spec.homepage      = "https://github.com/metanorma/metanorma-ogc"
  spec.license       = "BSD-2-Clause"

  spec.files         = `git ls-files -z`.split("\x0").reject do |f|
    f.match(%r{^(test|spec|features|bin|.github)/}) \
    || f.match(%r{Rakefile|bin/rspec})
  end
  spec.bindir        = "exe"
  spec.executables   = spec.files.grep(%r{^exe/}) { |f| File.basename(f) }
  spec.require_paths = ["lib"]
  spec.required_ruby_version = Gem::Requirement.new(">= 3.3.0")

  spec.add_dependency "asciidoctor"
  spec.add_dependency "iso-639"
  spec.add_dependency "metanorma", "~> 3.6.0"
  spec.add_dependency "metanorma-plugin-glossarist", "~> 0.5"
  spec.add_dependency "metanorma-plugin-lutaml", "~> 0.7", ">= 0.7.121"
  spec.add_dependency "metanorma-plugin-plantuml", "~> 1.0.0"
  spec.add_dependency "lutaml", "~> 0.12.48"
  # OGC uses generated_part and ISO's pixel-based figure dimensions.
  spec.add_dependency "metanorma-iso", ">= 3.5.75"
  spec.add_dependency "metanorma-plugin-openapi", "~> 0.1.5"
  spec.add_dependency "relaton", "~> 3.1.30"
end
