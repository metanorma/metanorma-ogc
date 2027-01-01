# frozen_string_literal: true

require "date"
require "relaton/ogc"

module Metanorma
  module Ogc
    module Document
      class Builder
        # The OGC bibliographic record: the Relaton OGC item built from the
        # document attributes the way the OGC flavor's metadata front end
        # and cleanup shape it — the OGC internal and external identifiers,
        # submitting organizations and personal editors, the technical
        # committee and publisher contributors, the dates, keywords, status
        # (published normalised to approved), copyright and the OGC
        # extension (doctype, subdoctype, flavor and the stage shadow).
        class Bibdata
          B = ::Relaton::Bib

          DATETYPES = %w[
            published accessed created implemented obsoleted confirmed updated
            corrected issued circulated unchanged received vote-started
            vote-ended announced
          ].freeze

          # The OGC extension: the legacy OGC cleanup shadows status/stage
          # into ext/stage, and the legacy OGC ext carries no schema-version
          # attribute.
          class OgcExt < ::Relaton::Ogc::Ext
            attribute :stage, :string

            def get_schema_version = nil

            xml do
              map_element "stage", to: :stage
            end
          end

          def self.build(node, document: nil, converter: nil)
            new(node, document: document, converter: converter).build
          end

          def initialize(node, document: nil, converter: nil)
            @node = node
            @document = document
            @converter = converter
          end

          def build
            item = ::Relaton::Ogc::ItemData.new(
              type: "standard",
              title: titles,
              docidentifier: identifiers,
              docnumber: attr("docnumber"),
              date: dates,
              contributor: contributors,
              edition: edition,
              version: version,
              language: [language],
              script: [script],
              status: status,
              copyright: copyright,
              keyword: keywords,
              source: sources,
              ext: extension,
            )
            item.schema_version = nil
            item
          end

          private

          def attr(name)
            @node&.attr(name.to_s)
          end

          # ---- titles ----

          def titles
            text = attr("title").to_s
            if text.empty?
              text = @document&.title.to_s
            end
            if text.empty?
              text = attr("title-main-#{language}").to_s
            end
            return [] if text.empty?

            text = ::Metanorma::Document::Builder::Source::AsciiDoc
              .replacements(text)
            [B::Title.new(type: "main", content: text,
                          language: language)]
          end

          # ---- identifiers ----

          def identifiers
            list = []
            primary = attr("docidentifier") || attr("docnumber") ||
              attr("docreference")
            unless primary.to_s.empty?
              list << ::Relaton::Ogc::Docidentifier.new(
                type: "ogc-internal",
                content: primary.to_s,
                primary: true,
              )
            end
            external = external_identifier
            unless external.to_s.empty?
              list << ::Relaton::Ogc::Docidentifier.new(
                type: "ogc-external",
                content: external.to_s,
              )
            end
            list
          end

          def external_identifier
            value = attr("external-id")
            return value unless value.nil? || value.empty?

            nil
          end

          # ---- dates ----

          def dates
            DATETYPES.filter_map do |type|
              value = attr("#{type}-date")
              B::Date.new(type: type, at: value) if value && !value.empty?
            end
          end

          # ---- contributors ----

          def contributors
            list = []
            list.concat(submitting_contributors)
            list.concat(personal_contributors)
            list.concat(committee_contributors)
            list << contributor("publisher",
                                organization: ocg_organization)
            list
          end

          # The submitting organizations: each is an author organization
          # whose name is recorded without an abbreviation.
          def submitting_contributors
            value = attr("submitting-organizations")
            return [] if value.nil? || value.empty?

            value.split(";").map(&:strip).reject(&:empty?).map do |name|
              contributor(
                "author",
                organization: B::Organization.new(
                  name: [B::TypedLocalizedString.new(content: name)],
                ),
              )
            end
          end

          def personal_contributors
            list = []
            list << editor_contributor(attr("editor")) if attr("editor")
            return list if attr("fullname").nil? && attr("surname").nil?

            list << personal_contributor("")
            i = 2
            while attr("fullname_#{i}") || attr("surname_#{i}")
              list << personal_contributor("_#{i}")
              i += 1
            end
            list
          end

          def editor_contributor(name)
            contributor(
              "editor",
              person: person_model(completename: name),
            )
          end

          def personal_contributor(suffix)
            role = declared_role(suffix)
            contributor(
              role,
              person: person_model(fullname: attr("fullname#{suffix}"),
                                   givenname: attr("givenname#{suffix}"),
                                   surname: attr("surname#{suffix}")),
              description: (role == "contributor" ? "contributor" : nil),
            )
          end

          # `:role_N:` names the Nth contributor's role (overriding the
          # base `:role:`, which applies to every personal contributor);
          # the first also answers to `:role_1:`.
          def declared_role(suffix)
            value = attr("role#{suffix}")
            if (value.nil? || value.empty?) && !suffix.empty?
              value = attr("role")
            end
            if (value.nil? || value.empty?) && suffix.empty?
              value = attr("role_1")
            end
            value.nil? || value.empty? ? "author" : value.downcase
          end

          def person_model(fullname: nil, givenname: nil, surname: nil,
                           completename: nil)
            name = if completename
                     B::FullName.new(
                       completename: B::LocalizedString.new(content: completename),
                     )
                   elsif fullname
                     B::FullName.new(
                       completename: B::LocalizedString.new(content: fullname),
                     )
                   else
                     B::FullName.new(
                       forename: [B::FullNameType::Forename.new(
                         content: givenname.to_s,
                       )],
                       surname: B::LocalizedString.new(content: surname.to_s),
                     )
                   end
            B::Person.new(name: name)
          end

          # The committee contributor: the publisher's organization carrying
          # the committee subdivision (`:committee:` defaults to technical
          # in the OGC flavor, `:workinggroup:` folds to `:workgroup:`).
          def committee_contributors
            committee = attr("committee")
            workgroup = attr("workinggroup") || attr("workgroup")
            return [] if committee.nil? && workgroup.nil?

            subdivision = committee_subdivision(committee || "technical")
            names = [subdivision]
            if workgroup && !workgroup.empty?
              names << committee_subdivision(workgroup)
            end
            organization = B::Organization.new(
              name: [B::TypedLocalizedString.new(
                content: Metanorma::Ogc::ORGANIZATION_NAME_LONG,
              )],
              abbreviation: B::LocalizedString.new(
                content: Metanorma::Ogc::ORGANIZATION_NAME_SHORT,
              ),
              subdivision: names.compact,
            )
            [contributor("author", description: "committee",
                                   organization: organization)]
          end

          def committee_subdivision(name)
            return nil if name.nil? || name.empty?

            B::Subdivision.new(
              type: "Committee",
              name: [B::TypedLocalizedString.new(content: name)],
            )
          end

          def ocg_organization
            B::Organization.new(
              name: [B::TypedLocalizedString.new(
                content: Metanorma::Ogc::ORGANIZATION_NAME_LONG,
              )],
              abbreviation: B::LocalizedString.new(
                content: Metanorma::Ogc::ORGANIZATION_NAME_SHORT,
              ),
            )
          end

          def contributor(role, organization: nil, person: nil,
                          description: nil)
            role_model = B::Contributor::Role.new(type: role)
            if description
              role_model.description = [
                B::LocalizedMarkedUpString.new(content: description),
              ]
            end
            B::Contributor.new(
              role: [role_model],
              organization: organization,
              person: person,
            )
          end

          # ---- edition, version, language, script ----

          def language
            value = attr("language")
            value.nil? || value.empty? ? "en" : value
          end

          def script
            value = attr("script")
            value.nil? || value.empty? ? Metanorma::Utils.default_script(language) : value
          end

          # The OGC metadata_version turns `version` into `edition` when no
          # edition is stated.
          def edition
            value = attr("edition")
            value = attr("version") if value.nil? || value.empty?
            value.nil? || value.empty? ? nil : B::Edition.new(content: value)
          end

          def version
            value = attr("version")
            value.nil? || value.empty? ? nil : B::Version.new(content: value)
          end

          # ---- status ----

          def status
            stage = attr("status") || attr("docstage") || "published"
            stage = "approved" if stage == "published"
            substage = attr("docsubstage") || attr("substage")
            B::Status.new(
              stage: B::Status::Stage.new(content: stage),
              substage: (B::Status::Stage.new(content: substage) if substage),
              iteration: attr("iteration"),
            )
          end

          # ---- copyright ----

          def copyright
            holder = attr("copyright-holder")
            holder = nil if holder.nil? || holder.empty?
            from = attr("copyright-year") || Date.today.year
            [B::Copyright.new(
              from: from.to_s,
              owner: [B::ContributionInfo.new(
                organization: holder ? organization_named(holder) :
                  ocg_organization,
              )],
            )]
          end

          def organization_named(name)
            abbreviation = begin
              Relaton.organization(name.to_s)&.abbreviation&.to_s
            rescue StandardError
              nil
            end
            B::Organization.new(
              name: [B::TypedLocalizedString.new(content: name.to_s)],
              abbreviation: (B::LocalizedString.new(content: abbreviation) if
                abbreviation && !abbreviation.empty?),
            )
          end

          # ---- keywords, sources, extension ----

          def keywords
            value = attr("keywords")
            return [] if value.nil? || value.empty?

            value.split(/,\s*/).map(&:strip).reject(&:empty?).map do |keyword|
              ::Metanorma::Document::Relaton::Keyword.new(content: keyword)
            end
          end

          def sources
            list = []
            list << B::Uri.new(content: attr("uri")) if attr("uri")
            list << B::Uri.new(type: "doi", content: attr("doi")) if attr("doi")
            %w(xml html pdf doc relaton).each do |type|
              value = attr("#{type}-uri")
              list << B::Uri.new(type: type, content: value) if value
            end
            list
          end

          def extension
            OgcExt.new(
              doctype: doctype_model,
              subdoctype: attr("docsubtype"),
              flavor: "ogc",
              stage: status_stage_value,
            )
          end

          def status_stage_value
            stage = attr("status") || attr("docstage") || "published"
            stage == "published" ? "approved" : stage
          end

          def doctype_model
            value = attr("doctype")
            value = "standard" if value.nil? || value.empty? || value == "article"
            ::Relaton::Ogc::Doctype.new(content: value)
          end
        end
      end
    end
  end
end
