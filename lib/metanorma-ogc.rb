require "metanorma/ogc"
require "metanorma/ogc/presentation"
require "metanorma-core"

if defined? Metanorma::Registry
  Metanorma::Registry.instance.register(Metanorma::Ogc::Processor)
end
