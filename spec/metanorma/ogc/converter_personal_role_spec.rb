require "spec_helper"

RSpec.describe Metanorma::Ogc::Converter, "#personal_role" do
  def document(attributes)
    <<~INPUT
      = Document title
      :docfile: test.adoc
      :nodoc:
      :novalid:
      :doctype: IS
      :docsubtype: CM
      :committee: TC
      #{attributes}
    INPUT
  end

  def personal_roles(input)
    xml = Nokogiri::XML(Asciidoctor.convert(input, *OPTIONS))
    xml.xpath("//xmlns:bibdata/xmlns:contributor[xmlns:person]").map do |c|
      [c.at_xpath("xmlns:role/@type").text,
       c.at_xpath("xmlns:person/xmlns:name/xmlns:completename").text]
    end
  end

  it "lists every personal contributor as an author when no role is declared" do
    input = document(":fullname: Fred Flintstone\n:fullname_2: Barney Rubble")

    expect(personal_roles(input))
      .to eq([["author", "Fred Flintstone"], ["author", "Barney Rubble"]])
  end

  it "takes each contributor's role from its numbered attribute" do
    input = document(":fullname: Fred Flintstone\n:role_1: editor\n" \
                     ":fullname_2: Barney Rubble\n:role_2: editor")

    expect(personal_roles(input))
      .to eq([["editor", "Fred Flintstone"], ["editor", "Barney Rubble"]])
  end

  it "lets one contributor be an editor beside an author" do
    input = document(":fullname: Fred Flintstone\n:role_2: editor\n" \
                     ":fullname_2: Barney Rubble")

    expect(personal_roles(input))
      .to eq([["author", "Fred Flintstone"], ["editor", "Barney Rubble"]])
  end

  it "still reads the first contributor's role from the unnumbered attribute" do
    input = document(":fullname: Fred Flintstone\n:role: editor")

    expect(personal_roles(input)).to eq([["editor", "Fred Flintstone"]])
  end
end
