require "spec_helper"

logoloc = File.expand_path(
  File.join(File.dirname(__FILE__), "..", "..",
            "lib", "metanorma", "ogc", "assets"),
)

logo_2026_svg = File.read(File.join(logoloc, "Logos_2026", "1_Blue_Logos",
                                    "OGC-new-logo.svg"))
  .sub("preserveaspectratio=", "preserveAspectRatio=")
logo_2026_white_svg = File.read(File.join(logoloc, "Logos_2026",
                                          "3_Reverse_Logos", "OGC-new-logo-white.svg"))
  .sub("preserveaspectratio=", "preserveAspectRatio=")
logo_2026_png = File.join(logoloc, "Logos_2026", "1_Blue_Logos",
                          "OGC-new-logo.png")
logo_2022_svg = File.read(File.join(logoloc, "logo.2021.svg"))
  .sub("<svg ", '<svg preserveAspectRatio="xMidYMin slice" ')
logo_2022_white_svg = File.read(File.join(logoloc, "logo.2021-white.svg"))
  .sub("<svg ", '<svg preserveAspectRatio="xMidYMin slice" ')
logo_2022_png = File.join(logoloc, "logo.2021.png")
logo_2018_png = File.join(logoloc, "logo.2018.png")
logo_2018_white_png = File.join(logoloc, "logo.2018-white.png")

RSpec.describe Metanorma::Ogc do

  it "processes metadata with 2026 logo" do
    input = <<~INPUT
      <ogc-standard xmlns="https://standards.opengeospatial.org/document">
      <bibdata type="standard">
        <title language="en" format="text/plain">Main Title</title>
        <docidentifier type="ogc-external">http://www.example2.com</docidentifier>
        <docidentifier type="ogc-internal">1000</docidentifier>
        <docnumber>1000</docnumber>
        <date type="published"><on>1900-01-01</on></date>
        <contributor>
          <role type="publisher"/>
          <organization>
            <name>Open Geospatial Consortium</name>
            <abbreviation>OGC</abbreviation>
          </organization>
        </contributor>
      </bibdata>
      <metaorma-extension>
      <presentation-metadata><document-scheme>2026</document-scheme></presentation-metadata>
      </metaorma-extension>
      </ogc-standard>
    INPUT
    presxml = <<~OUTPUT
      <contributor>
       <role type="publisher"/>
          <organization>
             <name>Open Geospatial Consortium</name>
             <abbreviation>OGC</abbreviation>
             <logo type="html-blue">
                <image src="" mimetype="image/svg+xml">
            #{logo_2026_svg}
            </image>
            </logo>
             <logo type="html-white">
                <image src="" mimetype="image/svg+xml">
            #{logo_2026_white_svg}
            </image>
            </logo>
            <logo type="word">
                <image src="#{logo_2026_png}" mimetype="image/png"/>
             </logo>
          </organization>
       </contributor>
    OUTPUT

    pres_output = Metanorma::Ogc::Presentation::XMLConvert.new(presxml_options)
      .convert("test", input, true)
    test = Nokogiri::XML(pres_output).at("//xmlns:contributor[xmlns:role/@type='publisher']").to_xml
    expect(strip_guid(test))
      .to be_xml_equivalent_to presxml
  end

  it "processes metadata with 2022 logo" do
    input = <<~INPUT
      <ogc-standard xmlns="https://standards.opengeospatial.org/document">
      <bibdata type="standard">
        <title language="en" format="text/plain">Main Title</title>
        <docidentifier type="ogc-external">http://www.example2.com</docidentifier>
        <docidentifier type="ogc-internal">1000</docidentifier>
        <docnumber>1000</docnumber>
        <date type="published">
          <on>2026-01-01</on>
        </date>
        <contributor>
          <role type="publisher"/>
          <organization>
            <name>Open Geospatial Consortium</name>
            <abbreviation>OGC</abbreviation>
          </organization>
        </contributor>
      </bibdata>
      <presentation-metadata><document-scheme>2022</document-scheme></presentation-metadata>
      </ogc-standard>
    INPUT

    presxml = <<~OUTPUT
      <contributor>
       <role type="publisher"/>
          <organization>
             <name>Open Geospatial Consortium</name>
             <abbreviation>OGC</abbreviation>
             <logo type="html-blue">
                <image src="" mimetype="image/svg+xml">
            #{logo_2022_svg}
            </image>
            </logo>
             <logo type="html-white">
                <image src="" mimetype="image/svg+xml">
            #{logo_2022_white_svg}
            </image>
            </logo>
            <logo type="word">
                <image src="#{logo_2022_png}" mimetype="image/png"/>
             </logo>
          </organization>
       </contributor>
    OUTPUT
    pres_output = Metanorma::Ogc::Presentation::XMLConvert.new(presxml_options)
      .convert("test", input, true)
    test = Nokogiri::XML(pres_output).at("//xmlns:contributor[xmlns:role/@type='publisher']").to_xml
    expect(strip_guid(test))
      .to be_xml_equivalent_to presxml
  end

  it "processes metadata with 2018 logo" do
    input = <<~INPUT
      <ogc-standard xmlns="https://standards.opengeospatial.org/document">
      <bibdata type="standard">
        <title language="en" format="text/plain">Main Title</title>
        <docidentifier type="ogc-external">http://www.example2.com</docidentifier>
        <docidentifier type="ogc-internal">1000</docidentifier>
        <docnumber>1000</docnumber>
        <date type="published"><on>2040-01-01</on></date>
        <contributor>
          <role type="publisher"/>
          <organization>
            <name>Open Geospatial Consortium</name>
            <abbreviation>OGC</abbreviation>
          </organization>
        </contributor>
      </bibdata>
      <metaorma-extension>
      <presentation-metadata><document-scheme>2018</document-scheme></presentation-metadata>
      </metaorma-extension>
      </ogc-standard>
    INPUT

    presxml = <<~OUTPUT
         <contributor>
      <role type="publisher"/>
         <organization>
            <name>Open Geospatial Consortium</name>
            <abbreviation>OGC</abbreviation>
            <logo type="html-blue">
               <image src="#{logo_2018_png}" mimetype="image/png"/>
           </logo>
            <logo type="html-white">
               <image src="#{logo_2018_white_png}" mimetype="image/png"/>
           </logo>
           <logo type="word">
               <image src="#{logo_2018_png}" mimetype="image/png"/>
            </logo>
         </organization>
      </contributor>
    OUTPUT

    pres_output = Metanorma::Ogc::Presentation::XMLConvert.new(presxml_options)
      .convert("test", input, true)
    test = Nokogiri::XML(pres_output).at("//xmlns:contributor[xmlns:role/@type='publisher']").to_xml
    expect(strip_guid(test))
      .to be_xml_equivalent_to presxml
  end

  it "uses new logo for invalid data" do
    input = <<~INPUT
      <ogc-standard xmlns="https://standards.opengeospatial.org/document">
      <bibdata type="standard">
        <title language="en" format="text/plain">Main Title</title>
        <docidentifier type="ogc-external">http://www.example2.com</docidentifier>
        <docidentifier type="ogc-internal">1000</docidentifier>
        <docnumber>1000</docnumber>
        <date type="published">
          <on>yyyy-mm-dd</on>
        </date>
        <contributor>
          <role type="publisher"/>
          <organization>
            <name>Open Geospatial Consortium</name>
            <abbreviation>OGC</abbreviation>
          </organization>
        </contributor>
      </bibdata>
      </ogc-standard>
    INPUT

    presxml = <<~OUTPUT
          <contributor>
         <role type="publisher"/>
         <organization>
            <name>Open Geospatial Consortium</name>
            <abbreviation>OGC</abbreviation>
            <logo type="html-blue">
               <image src="" mimetype="image/svg+xml">
           #{logo_2026_svg}
           </image>
           </logo>
            <logo type="html-white">
               <image src="" mimetype="image/svg+xml">
           #{logo_2026_white_svg}
           </image>
           </logo>
           <logo type="word">
               <image src="#{logo_2026_png}" mimetype="image/png"/>
            </logo>
         </organization>
      </contributor>
    OUTPUT

    pres_output = Metanorma::Ogc::Presentation::XMLConvert.new(presxml_options)
      .convert("test", input, true)
    test = Nokogiri::XML(pres_output).at("//xmlns:contributor[xmlns:role/@type='publisher']").to_xml
    expect(strip_guid(test))
      .to be_xml_equivalent_to presxml
  end
end
