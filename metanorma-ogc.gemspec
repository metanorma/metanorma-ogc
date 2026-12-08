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
  spec.add_dependency "isodoc", "~> 3.7.9"
  spec.add_dependency "lutaml-model", "~> 0.8.214", "!= 0.8.215", "!= 0.8.216"
  spec.add_dependency "metanorma-core", "~> 0.2.7"
  spec.add_dependency "metanorma-document", "~> 0.5.15"
  spec.add_dependency "metanorma-iso", ">= 3.4.2"
  spec.add_dependency "metanorma-plugin-openapi", "~> 0.1.5"
  spec.add_dependency "metanorma-standoc", "~> 3.5.48"
  spec.add_dependency "relaton", "~> 3.1.30"

  spec.add_development_dependency "canon"
  spec.add_development_dependency "debug"
  spec.add_development_dependency "guard", "~> 2.14"
  spec.add_development_dependency "guard-rspec", "~> 4.7"
  spec.add_development_dependency "rake", "~> 13.0"
  spec.add_development_dependency "rspec", "~> 3.6"
  spec.add_development_dependency "rubocop", "~> 1"
  spec.add_development_dependency "rubocop-performance"
  spec.add_development_dependency "sassc-embedded", "~> 1"
  spec.add_development_dependency "simplecov", "~> 0.15"
  spec.add_development_dependency "timecop", "~> 0.9"
  spec.add_development_dependency "webmock"
end
