require "spec_helper"
require_relative "docx_helper"

RSpec.describe Metanorma::Ogc do
  include DocxHelper

  it "processes admonitions" do
    input = <<~INPUT
          <iso-standard xmlns="http://riboseinc.com/isoxml">
      <bibdata/>
       #{METANORMA_EXTENSION}
          <preface><foreword id="A"><title>Preface</title>
          <admonition id="_70234f78-64e5-4dfc-8b6f-f3f037348b6a" type="caution">
        <p id="_e94663cc-2473-4ccc-9a72-983a74d989f2">Only use paddy or parboiled rice for the determination of husked rice yield.</p>
      </admonition>
          </foreword></preface>
          </iso-standard>
    INPUT

    presxml = <<~OUTPUT
      <iso-standard xmlns='http://riboseinc.com/isoxml' type="presentation">
      <bibdata/>
       #{METANORMA_EXTENSION}
          <preface>
             <clause type="toc" id="_" displayorder="1">
                <fmt-title id="_" depth="1">Contents</fmt-title>
             </clause>
             <foreword id="A" displayorder="2">
                <title id="_">Preface</title>
                <fmt-title id="_" depth="1">
                   <span class="fmt-caption-label">
                      <semx element="autonum" source="A">I</semx>
                      <span class="fmt-clause-delim">.</span>
                   </span>
                   <span class="fmt-caption-delim">
                      <tab/>
                   </span>
                   <semx element="title" source="_">Preface</semx>
                </fmt-title>
                <fmt-xref-label>
                   <semx element="title" source="A">Preface</semx>
                </fmt-xref-label>
                <admonition id="_" type="caution">
                   <fmt-name id="_">
                      <span class="fmt-caption-label">
                         <span class="fmt-element-name">CAUTION</span>
                      </span>
                   </fmt-name>
                   <p id="_">Only use paddy or parboiled rice for the determination of husked rice yield.</p>
                </admonition>
             </foreword>
          </preface>
       </iso-standard>
    OUTPUT

    pres_output = Metanorma::Ogc::Presentation::XMLConvert.new(presxml_options)
      .convert("test", input, true)
    xml = Nokogiri::XML(pres_output)
    xml.at("//xmlns:localized-strings").remove
    expect(strip_guid(xml.to_xml))
      .to be_xml_equivalent_to presxml
  end

  it "processes warning admonitions" do
    input = <<~INPUT
          <iso-standard xmlns="http://riboseinc.com/isoxml">
      <bibdata/>
       #{METANORMA_EXTENSION}
          <preface><foreword id="A"><title>Preface</title>
          <admonition id="_70234f78-64e5-4dfc-8b6f-f3f037348b6a" type="warning">
        <p id="_e94663cc-2473-4ccc-9a72-983a74d989f2">Only use paddy or parboiled rice for the determination of husked rice yield.</p>
      </admonition>
          </foreword></preface>
          </iso-standard>
    INPUT

    presxml = <<~OUTPUT
      <iso-standard xmlns='http://riboseinc.com/isoxml' type="presentation">
      <bibdata/>
       #{METANORMA_EXTENSION}
         <preface>
             <clause type="toc" id="_" displayorder="1">
                <fmt-title id="_" depth="1">Contents</fmt-title>
             </clause>
             <foreword id="A" displayorder="2">
                <title id="_">Preface</title>
                <fmt-title id="_" depth="1">
                   <span class="fmt-caption-label">
                      <semx element="autonum" source="A">I</semx>
                      <span class="fmt-clause-delim">.</span>
                   </span>
                   <span class="fmt-caption-delim">
                      <tab/>
                   </span>
                   <semx element="title" source="_">Preface</semx>
                </fmt-title>
                <fmt-xref-label>
                   <semx element="title" source="A">Preface</semx>
                </fmt-xref-label>
                <admonition id="_" type="warning">
                   <fmt-name id="_">
                      <span class="fmt-caption-label">
                         <span class="fmt-element-name">WARNING</span>
                      </span>
                   </fmt-name>
                   <p id="_">Only use paddy or parboiled rice for the determination of husked rice yield.</p>
                </admonition>
             </foreword>
          </preface>
       </iso-standard>
    OUTPUT

    pres_output = Metanorma::Ogc::Presentation::XMLConvert.new(presxml_options)
      .convert("test", input, true)
    xml = Nokogiri::XML(pres_output)
    xml.at("//xmlns:localized-strings").remove
    expect(strip_guid(xml.to_xml))
      .to be_xml_equivalent_to presxml
  end

  it "processes important admonitions" do
    input = <<~INPUT
          <iso-standard xmlns="http://riboseinc.com/isoxml">
      <bibdata/>
       #{METANORMA_EXTENSION}
          <preface><foreword id="A"><title>Preface</title>
          <admonition id="_70234f78-64e5-4dfc-8b6f-f3f037348b6a" type="important">
        <p id="_e94663cc-2473-4ccc-9a72-983a74d989f2">Only use paddy or parboiled rice for the determination of husked rice yield.</p>
      </admonition>
          </foreword></preface>
          </iso-standard>
    INPUT

    presxml = <<~OUTPUT
      <iso-standard xmlns='http://riboseinc.com/isoxml' type="presentation">
      <bibdata/>
       #{METANORMA_EXTENSION}
          <preface>
             <clause type="toc" id="_" displayorder="1">
                <fmt-title id="_" depth="1">Contents</fmt-title>
             </clause>
             <foreword id="A" displayorder="2">
                <title id="_">Preface</title>
                <fmt-title id="_" depth="1">
                   <span class="fmt-caption-label">
                      <semx element="autonum" source="A">I</semx>
                      <span class="fmt-clause-delim">.</span>
                   </span>
                   <span class="fmt-caption-delim">
                      <tab/>
                   </span>
                   <semx element="title" source="_">Preface</semx>
                </fmt-title>
                <fmt-xref-label>
                   <semx element="title" source="A">Preface</semx>
                </fmt-xref-label>
                <admonition id="_" type="important">
                   <fmt-name id="_">
                      <span class="fmt-caption-label">
                         <span class="fmt-element-name">IMPORTANT</span>
                      </span>
                   </fmt-name>
                   <p id="_">Only use paddy or parboiled rice for the determination of husked rice yield.</p>
                </admonition>
             </foreword>
          </preface>
       </iso-standard>
    OUTPUT

    pres_output = Metanorma::Ogc::Presentation::XMLConvert.new(presxml_options)
      .convert("test", input, true)
    xml = Nokogiri::XML(pres_output)
    xml.at("//xmlns:localized-strings").remove
    expect(strip_guid(xml.to_xml))
      .to be_xml_equivalent_to presxml
  end

  it "processes examples with titles" do
    input = <<~INPUT
          <iso-standard xmlns="http://riboseinc.com/isoxml">
      <bibdata/>
       #{METANORMA_EXTENSION}
          <preface><foreword id="A"><title>Preface</title>
                <example id="_"><name>Example Title</name><p id="_">This is an example</p>
      <p id="_">Amen</p></example>
          </foreword></preface>
          </iso-standard>
    INPUT
    presxml = <<~OUTPUT
      <iso-standard xmlns='http://riboseinc.com/isoxml' type="presentation">
      <bibdata/>
       #{METANORMA_EXTENSION}
                  <preface>
              <clause type="toc" id="_" displayorder="1">
                 <fmt-title id="_" depth="1">Contents</fmt-title>
              </clause>
              <foreword id="A" displayorder="2">
                 <title id="_">Preface</title>
                 <fmt-title id="_" depth="1">
                    <span class="fmt-caption-label">
                       <semx element="autonum" source="A">I</semx>
                       <span class="fmt-clause-delim">.</span>
                    </span>
                    <span class="fmt-caption-delim">
                       <tab/>
                    </span>
                    <semx element="title" source="_">Preface</semx>
                 </fmt-title>
                 <fmt-xref-label>
                    <semx element="title" source="A">Preface</semx>
                 </fmt-xref-label>
                 <example id="_" autonum="">
                    <name id="_">Example Title</name>
                    <fmt-name id="_">
                       <span class="fmt-caption-label">
                          <span class="fmt-element-name">Example</span>
                       </span>
                       <span class="fmt-caption-delim"> — </span>
                       <semx element="name" source="_">Example Title</semx>
                    </fmt-name>
                    <fmt-xref-label>
                       <span class="fmt-element-name">Example</span>
                    </fmt-xref-label>
            <fmt-xref-label container="A">
               <span class="fmt-xref-container">
                  <semx element="title" source="A">Preface</semx>
               </span>
               <span class="fmt-comma">,</span>
               <span class="fmt-element-name">Example</span>
            </fmt-xref-label>
                    <p id="_">This is an example</p>
                    <p id="_">Amen</p>
                 </example>
              </foreword>
           </preface>
        </iso-standard>
    OUTPUT

    pres_output = Metanorma::Ogc::Presentation::XMLConvert.new(presxml_options)
      .convert("test", input, true)
    xml = Nokogiri::XML(pres_output)
    xml.at("//xmlns:localized-strings").remove
    expect(strip_guid(xml.to_xml))
      .to be_xml_equivalent_to presxml
  end

  it "processes examples without titles" do
    input = <<~INPUT
          <iso-standard xmlns="http://riboseinc.com/isoxml">
      <bibdata/>
       #{METANORMA_EXTENSION}
          <preface><foreword id="A">
                   <title depth="1">
            Preface
         </title>
                <example id="_"><p id="_">This is an example</p>
      <p id="_">Amen</p></example>
          </foreword></preface>
          </iso-standard>
    INPUT
    presxml = <<~OUTPUT
      <iso-standard xmlns='http://riboseinc.com/isoxml' type="presentation">
      <bibdata/>
       #{METANORMA_EXTENSION}
           <preface>
              <clause type="toc" id="_" displayorder="1">
                 <fmt-title id="_" depth="1">Contents</fmt-title>
              </clause>
              <foreword id="A" displayorder="2">
                 <title depth="1" id="_">
              Preface
           </title>
                 <fmt-title id="_" depth="1">
                    <span class="fmt-caption-label">
                       <semx element="autonum" source="A">I</semx>
                       <span class="fmt-clause-delim">.</span>
                    </span>
                    <span class="fmt-caption-delim">
                       <tab/>
                    </span>
                    <semx element="title" source="_">
              Preface
           </semx>
                 </fmt-title>
                 <fmt-xref-label>
                    <semx element="title" source="A">
              Preface
           </semx>
                 </fmt-xref-label>
                 <example id="_" autonum="">
                    <fmt-name id="_">
                       <span class="fmt-caption-label">
                          <span class="fmt-element-name">Example</span>
                       </span>
                    </fmt-name>
                    <fmt-xref-label>
                       <span class="fmt-element-name">Example</span>
                    </fmt-xref-label>
                                       <fmt-xref-label container="A">
                      <span class="fmt-xref-container">
                         <semx element="title" source="A">
             Preface
          </semx>
                      </span>
                      <span class="fmt-comma">,</span>
                      <span class="fmt-element-name">Example</span>
                   </fmt-xref-label>
                    <p id="_">This is an example</p>
                    <p id="_">Amen</p>
                 </example>
              </foreword>
           </preface>
        </iso-standard>
    OUTPUT

    pres_output = Metanorma::Ogc::Presentation::XMLConvert.new(presxml_options)
      .convert("test", input, true)
    xml = Nokogiri::XML(pres_output)
    xml.at("//xmlns:localized-strings").remove
    expect(strip_guid(xml.to_xml))
      .to be_xml_equivalent_to presxml
  end

  it "processes figures and sourcecode" do
    input = <<~INPUT
          <iso-standard xmlns="http://riboseinc.com/isoxml">
      <bibdata/>
       #{METANORMA_EXTENSION}
          <preface><foreword id="A">
                <figure id="B"><p id="_">This is an example</p></figure>
                <figure id="C" class="pseudocode"><p id="_">This is an example</p></figure>
                <sourcecode id="D"><p id="_">This is an example</p></sourcecode>
          </foreword></preface>
          </iso-standard>
    INPUT
    presxml = <<~OUTPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml" type="presentation">
         <bibdata/>
       #{METANORMA_EXTENSION}
          <preface>
             <clause type="toc" id="_" displayorder="1">
                <fmt-title id="_" depth="1">Contents</fmt-title>
             </clause>
             <foreword id="A" displayorder="2">
                <title id="_">Preface</title>
                <fmt-title id="_" depth="1">
                   <span class="fmt-caption-label">
                      <semx element="autonum" source="A">I</semx>
                      <span class="fmt-clause-delim">.</span>
                   </span>
                   <span class="fmt-caption-delim">
                      <tab/>
                   </span>
                   <semx element="title" source="_">Preface</semx>
                </fmt-title>
                <fmt-xref-label>
                   <semx element="title" source="A">Preface</semx>
                </fmt-xref-label>
                <figure id="B" autonum="1">
                   <fmt-name id="_">
                      <span class="fmt-caption-label">
                         <span class="fmt-element-name">Figure</span>
                         <semx element="autonum" source="B">1</semx>
                      </span>
                   </fmt-name>
                   <fmt-xref-label>
                      <span class="fmt-element-name">Figure</span>
                      <semx element="autonum" source="B">1</semx>
                   </fmt-xref-label>
                   <p id="_">This is an example</p>
                </figure>
                <figure id="C" class="pseudocode" autonum="1">
                   <fmt-name id="_">
                      <span class="fmt-caption-label">
                         <span class="fmt-element-name">Listing</span>
                         <semx element="autonum" source="C">1</semx>
                      </span>
                   </fmt-name>
                   <fmt-xref-label>
                      <span class="fmt-element-name">Listing</span>
                      <semx element="autonum" source="C">1</semx>
                   </fmt-xref-label>
                   <p original-id="_">This is an example</p>
                   <fmt-figure class="pseudocode" autonum="1">
                      <p id="_">This is an example</p>
                   </fmt-figure>
                </figure>
                <sourcecode id="D" autonum="2">
                   <fmt-name id="_">
                      <span class="fmt-caption-label">
                         <span class="fmt-element-name">Listing</span>
                         <semx element="autonum" source="D">2</semx>
                      </span>
                   </fmt-name>
                   <fmt-xref-label>
                      <span class="fmt-element-name">Listing</span>
                      <semx element="autonum" source="D">2</semx>
                   </fmt-xref-label>
                   <p original-id="_">This is an example</p>
                   <fmt-sourcecode id="_" autonum="2">
                      <p id="_">This is an example</p>
                   </fmt-sourcecode>
                </sourcecode>
             </foreword>
          </preface>
       </iso-standard>
    OUTPUT

    pres_output = Metanorma::Ogc::Presentation::XMLConvert.new(presxml_options)
      .convert("test", input, true)
    xml = Nokogiri::XML(pres_output)
    xml.at("//xmlns:localized-strings").remove
    expect(strip_guid(xml.to_xml))
      .to be_xml_equivalent_to presxml
  end

  it "processes hi" do
    presxml = <<~INPUT
          <iso-standard xmlns="http://riboseinc.com/isoxml">
           #{METANORMA_EXTENSION}
          <preface> <clause type="toc" id="_" displayorder="1"> <fmt-title id="_" depth="1">Contents</fmt-title> </clause>
        <foreword id="A" displayorder="2"><fmt-title id="_">Preface</fmt-title>
      <p id="_">Amen <span class="fmt-hi">highlight</span> <span class="random">not highlight</span> Amen</p>
          </foreword></preface>
          </iso-standard>
    INPUT

    parts = word_parts(presxml)
    expect(parts.fetch("document").xpath("//r[t='highlight']").size).to eq(1)
    expect(parts.fetch("document").xpath("//r[t='not highlight']").size).to eq(1)
    marked = parts.fetch("document").xpath("//r[rPr/rStyle/@val='fmt-hi']")
    expect(marked.map { |run| word_text(run) }).to eq(["highlight"])
    expect(parts.fetch("styles").at("//style[@styleId='fmt-hi']/rPr/highlight")["val"])
      .to eq("yellow")
    expect(word_text(marked.first.parent)).to eq("Amen highlight not highlight Amen")
  end

  it "processes notes" do
    input = <<~INPUT
      <iso-standard xmlns="https://www.metanorma.org/ns/ogc">
      <bibdata/>
       #{METANORMA_EXTENSION}
      <preface>
      <foreword id="A">
      <note id="B"><p>Hello</p></note>
      </foreword>
      </preface>
      <sections>
      <clause id="C"><title>Clause</title>
      <note id="D"><p>Hello</p></note>
      </clause>
      </sections>
      </iso-standard>
    INPUT
    presxml = <<~OUTPUT
      <iso-standard xmlns="https://www.metanorma.org/ns/ogc" type="presentation">
                     <bibdata/>
               <metanorma-extension>
               #{METANORMA_EXTENSION.gsub(%r{</?metanorma-extension>}, '')}
               </metanorma-extension>
         <preface>
             <clause type="toc" id="_" displayorder="1">
                <fmt-title id="_" depth="1">Contents</fmt-title>
             </clause>
             <foreword id="A" displayorder="2">
                <title id="_">Preface</title>
                <fmt-title id="_" depth="1">
                   <span class="fmt-caption-label">
                      <semx element="autonum" source="A">I</semx>
                      <span class="fmt-clause-delim">.</span>
                   </span>
                   <span class="fmt-caption-delim">
                      <tab/>
                   </span>
                   <semx element="title" source="_">Preface</semx>
                </fmt-title>
                <fmt-xref-label>
                   <semx element="title" source="A">Preface</semx>
                </fmt-xref-label>
                <note id="B" autonum="">
                   <fmt-name id="_">
                      <span class="fmt-caption-label">
                         <span class="fmt-element-name">NOTE</span>
                      </span>
                      <span class="fmt-label-delim">
                         :
                         <tab/>
                      </span>
                   </fmt-name>
                   <fmt-xref-label>
                      <span class="fmt-element-name">Note</span>
                   </fmt-xref-label>
                   <fmt-xref-label container="A">
                      <span class="fmt-xref-container">
                         <semx element="title" source="A">Preface</semx>
                      </span>
                      <span class="fmt-comma">,</span>
                      <span class="fmt-element-name">Note</span>
                   </fmt-xref-label>
                   <p>Hello</p>
                </note>
             </foreword>
          </preface>
          <sections>
             <clause id="C" displayorder="3">
                <title id="_">Clause</title>
                <fmt-title id="_" depth="1">
                   <span class="fmt-caption-label">
                      <semx element="autonum" source="C">1</semx>
                      <span class="fmt-clause-delim">.</span>
                   </span>
                   <span class="fmt-caption-delim">
                      <tab/>
                   </span>
                   <semx element="title" source="_">Clause</semx>
                </fmt-title>
                <fmt-xref-label>
                   <span class="fmt-element-name">Clause</span>
                   <semx element="autonum" source="C">1</semx>
                </fmt-xref-label>
                <note id="D" autonum="">
                   <fmt-name id="_">
                      <span class="fmt-caption-label">
                         <span class="fmt-element-name">NOTE</span>
                      </span>
                      <span class="fmt-label-delim">
                         :
                         <tab/>
                      </span>
                   </fmt-name>
                   <fmt-xref-label>
                      <span class="fmt-element-name">Note</span>
                   </fmt-xref-label>
                   <fmt-xref-label container="C">
                      <span class="fmt-xref-container">
                         <span class="fmt-element-name">Clause</span>
                         <semx element="autonum" source="C">1</semx>
                      </span>
                      <span class="fmt-comma">,</span>
                      <span class="fmt-element-name">Note</span>
                   </fmt-xref-label>
                   <p>Hello</p>
                </note>
             </clause>
          </sections>
       </iso-standard>
    OUTPUT
    pres_output = Metanorma::Ogc::Presentation::XMLConvert.new(presxml_options)
      .convert("test", input, true)
    xml = Nokogiri::XML(pres_output)
    xml.at("//xmlns:localized-strings").remove
    expect(strip_guid(xml.to_xml))
      .to be_xml_equivalent_to presxml
    word = word_parts(pres_output).fetch("document")
    expect(paragraphs(word, "Note")).to eq(["NOTE:Hello", "NOTE:Hello"])
  end

  it "processes unordered lists" do
    input = <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml">
      <bibdata>
      <ext><doctype>standard</doctype></ext>
      </bibdata>
          <preface>
          <clause type="toc" id="_" displayorder="1"> <fmt-title id="_" depth="1">Table of contents</fmt-title> </clause>
          <foreword displayorder="2" id="fwd"><fmt-title id="_">Foreword</fmt-title>
          <ul id="_61961034-0fb1-436b-b281-828857a59ddb"  keep-with-next="true" keep-lines-together="true">
          <name>Caption</name>
        <li>
          <p id="_cb370dd3-8463-4ec7-aa1a-96f644e2e9a2">Level 1</p>
        </li>
        <li>
          <p id="_60eb765c-1f6c-418a-8016-29efa06bf4f9">deletion of 4.3.</p>
          <ul id="_61961034-0fb1-436b-b281-828857a59ddc"  keep-with-next="true" keep-lines-together="true">
          <li>
          <p id="_cb370dd3-8463-4ec7-aa1a-96f644e2e9a3">Level 2</p>
          <ul id="_61961034-0fb1-436b-b281-828857a59ddc"  keep-with-next="true" keep-lines-together="true">
          <li>
          <p id="_cb370dd3-8463-4ec7-aa1a-96f644e2e9a3">Level 3</p>
          <ul id="_61961034-0fb1-436b-b281-828857a59ddc"  keep-with-next="true" keep-lines-together="true">
          <li>
          <p id="_cb370dd3-8463-4ec7-aa1a-96f644e2e9a3">Level 4</p>
        </li>
        </ul>
        </li>
        </ul>
        </li>
          </ul>
        </li>
      </ul>
      </foreword></preface>
      </iso-standard>
    INPUT
    presxml = <<~INPUT
        <iso-standard xmlns="http://riboseinc.com/isoxml" type="presentation">
          <bibdata>
             <ext>
                <doctype>standard</doctype>
             </ext>
          </bibdata>
          <preface>
             <foreword displayorder="1" id="fwd">
                <title id="_">Preface</title>
                <fmt-xref-label>
                   <semx element="title" source="fwd">Preface</semx>
                </fmt-xref-label>
                <fmt-title id="_" depth="1">Foreword</fmt-title>
                <ul id="_" keep-with-next="true" keep-lines-together="true">
                   <name id="_">Caption</name>
                   <fmt-name id="_">
                      <semx element="name" source="_">Caption</semx>
                   </fmt-name>
                   <li id="_">
                      <fmt-name id="_">
                         <semx element="autonum" source="_">•</semx>
                      </fmt-name>
                      <p id="_">Level 1</p>
                   </li>
                   <li id="_">
                      <fmt-name id="_">
                         <semx element="autonum" source="_">•</semx>
                      </fmt-name>
                      <p id="_">deletion of 4.3.</p>
                      <ul id="_" keep-with-next="true" keep-lines-together="true">
                         <li id="_">
                            <fmt-name id="_">
                               <semx element="autonum" source="_">•</semx>
                            </fmt-name>
                            <p id="_">Level 2</p>
                            <ul id="_" keep-with-next="true" keep-lines-together="true">
                               <li id="_">
                                  <fmt-name id="_">
                                     <semx element="autonum" source="_">•</semx>
                                  </fmt-name>
                                  <p id="_">Level 3</p>
                                  <ul id="_" keep-with-next="true" keep-lines-together="true">
                                     <li id="_">
                                        <fmt-name id="_">
                                           <semx element="autonum" source="_">•</semx>
                                        </fmt-name>
                                        <p id="_">Level 4</p>
                                     </li>
                                  </ul>
                               </li>
                            </ul>
                         </li>
                      </ul>
                   </li>
                </ul>
             </foreword>
             <clause type="toc" id="_" displayorder="2">
                <fmt-title id="_" depth="1">Table of contents</fmt-title>
             </clause>
          </preface>
       </iso-standard>
    INPUT
    pres_output = Metanorma::Ogc::Presentation::XMLConvert.new(presxml_options)
      .convert("test", input, true)
    xml = Nokogiri::XML(pres_output)
    xml.at("//xmlns:localized-strings").remove
    expect(strip_guid(xml.to_xml))
      .to be_xml_equivalent_to presxml
    presxml = <<~INPUT
       <iso-standard xmlns="http://riboseinc.com/isoxml" type="presentation">
          <bibdata>
             <ext>
                <doctype>white-paper</doctype>
             </ext>
          </bibdata>
          <preface>
             <foreword displayorder="1" id="fwd">
                <title id="_">Preface</title>
                <fmt-xref-label>
                   <semx element="title" source="fwd">Preface</semx>
                </fmt-xref-label>
                <fmt-title id="_" depth="1">Foreword</fmt-title>
                <ul id="_" keep-with-next="true" keep-lines-together="true">
                   <name id="_">Caption</name>
                   <fmt-name id="_">
                      <semx element="name" source="_">Caption</semx>
                   </fmt-name>
                   <li id="_">
                      <fmt-name id="_">
                         <semx element="autonum" source="_">—</semx>
                      </fmt-name>
                      <p id="_">Level 1</p>
                   </li>
                   <li id="_">
                      <fmt-name id="_">
                         <semx element="autonum" source="_">—</semx>
                      </fmt-name>
                      <p id="_">deletion of 4.3.</p>
                      <ul id="_" keep-with-next="true" keep-lines-together="true">
                         <li id="_">
                            <fmt-name id="_">
                               <semx element="autonum" source="_">—</semx>
                            </fmt-name>
                            <p id="_">Level 2</p>
                            <ul id="_" keep-with-next="true" keep-lines-together="true">
                               <li id="_">
                                  <fmt-name id="_">
                                     <semx element="autonum" source="_">—</semx>
                                  </fmt-name>
                                  <p id="_">Level 3</p>
                                  <ul id="_" keep-with-next="true" keep-lines-together="true">
                                     <li id="_">
                                        <fmt-name id="_">
                                           <semx element="autonum" source="_">—</semx>
                                        </fmt-name>
                                        <p id="_">Level 4</p>
                                     </li>
                                  </ul>
                               </li>
                            </ul>
                         </li>
                      </ul>
                   </li>
                </ul>
             </foreword>
             <clause type="toc" id="_" displayorder="2">
                <fmt-title id="_" depth="1">Table of contents</fmt-title>
             </clause>
          </preface>
       </iso-standard>
    INPUT
    pres_output = Metanorma::Ogc::Presentation::XMLConvert.new(presxml_options)
      .convert("test", input.sub("<doctype>standard",
                                 "<doctype>white-paper"), true)
    xml = Nokogiri::XML(pres_output)
    xml.at("//xmlns:localized-strings").remove
    expect(strip_guid(xml.to_xml))
      .to be_xml_equivalent_to presxml
  end

  it "processes ordered lists" do
    input = <<~INPUT
          <iso-standard xmlns="http://riboseinc.com/isoxml">
          <preface>
          <foreword id="_" displayorder="2">
          <ol id="_ae34a226-aab4-496d-987b-1aa7b6314026" type="alphabet"  keep-with-next="true" keep-lines-together="true">
          <name>Caption</name>
        <li>
          <p id="_0091a277-fb0e-424a-aea8-f0001303fe78">Level 1</p>
          </li>
          </ol>
        <ol id="A">
        <li>
          <p id="_0091a277-fb0e-424a-aea8-f0001303fe78">Level 1</p>
          </li>
        <li>
          <p id="_8a7b6299-db05-4ff8-9de7-ff019b9017b2">Level 1</p>
        <ol>
        <li>
          <p id="_ea248b7f-839f-460f-a173-a58a830b2abe">Level 2</p>
        <ol>
        <li>
          <p id="_ea248b7f-839f-460f-a173-a58a830b2abe">Level 3</p>
        <ol>
        <li>
          <p id="_ea248b7f-839f-460f-a173-a58a830b2abe">Level 4</p>
        </li>
        </ol>
        </li>
        </ol>
        </li>
        </ol>
        </li>
        </ol>
        </li>
      </ol>
      </foreword></preface>
      </iso-standard>
    INPUT
    presxml = <<~OUTPUT
       <iso-standard xmlns="http://riboseinc.com/isoxml" type="presentation">
          <preface>
             <clause type="toc" id="_" displayorder="1">
                <fmt-title id="_" depth="1">Contents</fmt-title>
             </clause>
             <foreword id="_" displayorder="2">
                <title id="_">Preface</title>
                <fmt-title id="_" depth="1">
                   <span class="fmt-caption-label">
                      <semx element="autonum" source="_">I</semx>
                      <span class="fmt-clause-delim">.</span>
                   </span>
                   <span class="fmt-caption-delim">
                      <tab/>
                   </span>
                   <semx element="title" source="_">Preface</semx>
                </fmt-title>
                <fmt-xref-label>
                   <semx element="title" source="_">Preface</semx>
                </fmt-xref-label>
                <ol id="_" type="alphabet" keep-with-next="true" keep-lines-together="true" autonum="1">
                   <name id="_">Caption</name>
                   <fmt-name id="_">
                      <semx element="name" source="_">Caption</semx>
                   </fmt-name>
                   <li id="_">
                      <fmt-name id="_">
                         <semx element="autonum" source="_">a</semx>
                         <span class="fmt-label-delim">)</span>
                      </fmt-name>
                      <p id="_">Level 1</p>
                   </li>
                </ol>
                <ol id="A" type="alphabet">
                   <li id="_">
                      <fmt-name id="_">
                         <semx element="autonum" source="_">a</semx>
                         <span class="fmt-label-delim">)</span>
                      </fmt-name>
                      <p id="_">Level 1</p>
                   </li>
                   <li id="_">
                      <fmt-name id="_">
                         <semx element="autonum" source="_">b</semx>
                         <span class="fmt-label-delim">)</span>
                      </fmt-name>
                      <p id="_">Level 1</p>
                      <ol type="arabic">
                         <li id="_">
                            <fmt-name id="_">
                               <semx element="autonum" source="_">1</semx>
                               <span class="fmt-label-delim">.</span>
                            </fmt-name>
                            <p id="_">Level 2</p>
                            <ol type="roman">
                               <li id="_">
                                  <fmt-name id="_">
                                     <semx element="autonum" source="_">i</semx>
                                     <span class="fmt-label-delim">)</span>
                                  </fmt-name>
                                  <p id="_">Level 3</p>
                                  <ol type="alphabet_upper">
                                     <li id="_">
                                        <fmt-name id="_">
                                           <semx element="autonum" source="_">A</semx>
                                           <span class="fmt-label-delim">)</span>
                                        </fmt-name>
                                        <p id="_">Level 4</p>
                                     </li>
                                  </ol>
                               </li>
                            </ol>
                         </li>
                      </ol>
                   </li>
                </ol>
             </foreword>
          </preface>
       </iso-standard>
    OUTPUT
    pres_output = Metanorma::Ogc::Presentation::XMLConvert.new(presxml_options)
      .convert("test", input, true)
    xml = Nokogiri::XML(pres_output)
    xml.at("//xmlns:localized-strings")&.remove
    expect(strip_guid(xml.to_xml))
      .to be_xml_equivalent_to presxml
  end
end
