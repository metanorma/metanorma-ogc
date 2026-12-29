# frozen_string_literal: true

require "liquid"
require "metanorma/standoc"
require "metanorma/document"

module Metanorma
  module Ogc
    module Document
      # The OGC document builder: the Standoc document structure (preface,
      # clauses, annexes, bibliography, boilerplate) as the OGC flavor's
      # legacy converter and cleanup shape it — the OGC clause types, the
      # OGC requirement/conformance-test blocks and the OGC bibliographic
      # record as a Relaton OGC item.
      class Builder < ::Metanorma::Document::Builder
        S = ::Metanorma::Standoc::Document::Sections
        T = ::Metanorma::Standoc::Document::Terms
        C = ::Metanorma::Document::Components
        B = ::Metanorma::Document::Components::Blocks
        CORE = ::Ceradoc::CoreModel

        autoload :Bibdata, "#{__dir__}/builder/bibdata"

        # OGC requirement-style blocks: the AsciiDoc role of an example
        # block selects the provision element.
        REQUIREMENT_ROLES = {
          "requirement" => "requirement",
          "requirements_class" => "requirement",
          "requirement_class" => "requirement",
          "recommendation" => "recommendation",
          "recommendation_class" => "recommendation",
          "permission" => "permission",
          "permission_class" => "permission",
          "conformance_class" => "requirement",
          "conformance_test" => "requirement",
          "abstract_test" => "requirement",
        }.freeze

        # The legacy OGC requirement type normalization (modspec
        # requirement_type_cleanup).
        REQUIREMENT_TYPES = {
          "requirement" => "general",
          "recommendation" => "general",
          "permission" => "general",
          "requirements_class" => "class",
          "requirement_class" => "class",
          "recommendation_class" => "class",
          "permission_class" => "class",
          "conformance_test" => "verification",
          "conformance_class" => "conformanceclass",
          "abstract_test" => "abstracttest",
        }.freeze

        def build_body(root, body)
          root.preface ||= S::Preface.new
          root.preface.content ||= []
          root.sections ||= S::Sections.new
          root.sections.clause ||= []
          root.annex ||= []
          root.bibliography ||= S::BibliographySection.new
          root.bibliography.references ||= []

          @bibliography_entries = nil
          body.each_with_index do |node, index|
            at = "document/#{index}"
            if comment?(node) || node.is_a?(CORE::FrontmatterBlock)
              next
            elsif node.is_a?(CORE::HeaderElement)
              next if node.document_title?

              start_loose_bibliography(node) if bibliography_heading?(node)
            elsif node.is_a?(CORE::Bibliography)
              add_bibliography(root, node, at)
            elsif node.is_a?(CORE::SectionElement)
              add_top_section(root, node, at)
            elsif node.is_a?(CORE::ParagraphBlock) && @bibliography_entries
              add_loose_bibliography_entry(node, at)
            end
          end
          add_loose_bibliography_section(root) if @bibliography_entries
          add_boilerplate(root)
          root
        end

        private

        def bibliography_data(document)
          Bibdata.build(@node, document: document, converter: @converter)
        end

        # ---- top-level sections -------------------------------------------

        def add_top_section(root, node, path)
          style = section_style(node)
          title = section_title(node)
          case
          when style == "abstract"
            root.preface.abstract = build_content_section(node, path, S::Abstract)
          when style == "preface"
            add_preface_section(root, node, path, title)
          when style == "appendix"
            append(root, "annex", build_annex(node, path))
          when title.casecmp("submitters").zero? ||
               title.casecmp("contributors").zero?
            append(root.preface, "clause",
                   build_clause(node, path, type: "submitters",
                                         obligation: "informative"))
          when terms_title?(node)
            append(root.sections, "clause", build_terms_clause(node, path))
          else
            append(root.sections, "clause",
                   build_clause(node, path,
                                type: legacy_clause_type(node),
                                obligation: section_obligation(node)))
          end
        end

        def add_preface_section(root, node, path, title)
          case normalized_title(title)
          when "preface"
            root.preface.foreword =
              build_content_section(node, path, S::Foreword)
          when "acknowledgements"
            root.preface.acknowledgements =
              build_content_section(node, path, S::Acknowledgements)
          else
            append(root.preface, "clause",
                   build_clause(node, path, obligation: "informative"))
          end
        end

        def build_clause(node, path, type: nil, obligation: nil,
                         klass: S::ClauseSection)
          clause = klass.new(id: "_#{Metanorma::Utils.random_uuid}")
          clause.obligation = obligation || "normative"
          clause.type = type if type && !type.empty?
          anchor = authored_anchor(node)
          clause.anchor = anchor if anchor
          clause.title = title_element(section_title(node))
          add_section_children(clause, node, path, obligation: clause.obligation)
          clause
        end

        def build_content_section(node, path, klass)
          section = klass.new(id: "_#{Metanorma::Utils.random_uuid}")
          section.title = title_element(section_title(node))
          add_section_children(section, node, path, obligation: nil)
          section
        end

        def build_annex(node, path)
          annex = S::AnnexSection.new(id: "_#{Metanorma::Utils.random_uuid}")
          anchor = authored_anchor(node)
          annex.anchor = anchor if anchor
          annex.obligation = section_obligation(node, default: "informative")
          annex.title = title_element(section_title(node))
          add_section_children(annex, node, path, obligation: annex.obligation)
          annex
        end

        def add_section_children(parent, node, path, obligation:)
          Array(node.children).each_with_index do |child, index|
            next if comment?(child)

            at = "#{path}/children/#{index}"
            if child.is_a?(CORE::SectionElement)
              append_section(parent, child, at, obligation)
            elsif child.is_a?(CORE::Bibliography)
              add_bibliography(@root, child, at)
            else
              block(parent, child, at)
            end
          end
        end

        def append_section(parent, child, path, obligation)
          if terms_title?(child)
            append(parent, "terms", build_terms_section(child, path))
          elsif definitions_title?(child)
            append(parent, "definitions",
                   build_definitions_section(child, path))
          else
            append(parent, "clause",
                   build_clause(child, path,
                                type: legacy_clause_type(child),
                                obligation: section_obligation(child,
                                                               default: obligation)))
          end
        end

        # A section title with the cross references the source wrote in it
        # (a bare <<target>> or <<target,display>>) as xref elements.
        def title_element(text)
          value = title_text(text)
          return nil if value.empty?

          title = C::Inline::TitleWithAnnotationElement.new(
            id: "_#{Metanorma::Utils.random_uuid}",
          )
          title_content(title, value)
          title
        end

        def title_content(title, text)
          text.split(/(<<[^<>]+>>)/).each do |part|
            next if part.empty?

            match = /\A<<([^,<>]+)(?:,([^<>]+))?>>\z/.match(part)
            if match
              xref = C::Inline::XrefElement.new(target: match[1].strip)
              if match[2] && !match[2].strip.empty?
                xref.display_text = C::Inline::DisplayTextElement.new(
                  text: [smart_text(match[2].strip)],
                )
              end
              append(title, "xref", xref)
            else
              append(title, "#text", part)
            end
          end
        end

        # ---- section classification ---------------------------------------

        def normalized_title(title)
          title.to_s.strip.downcase.sub(/\.\z/, "")
        end

        def section_title(node)
          title = node.title.to_s.gsub(/<[^<>]+>/, "").strip
          heading = section_attr(node, "heading")
          return heading unless heading.nil? || heading.empty?

          title
        end

        def terms_title?(node)
          title = normalized_title(section_title(node))
          %w[
            terms and definitions
            terms, definitions and abbreviated terms
            terms, definitions, symbols and abbreviations
            terms, definitions, symbols and abbreviated terms
            glossary
          ].include?(title) || section_style(node) == "glossary"
        end

        def definitions_title?(node)
          title = normalized_title(section_title(node))
          title.include?("abbreviated") || title == "symbols"
        end

        # The OGC legacy clause type: the authored type style plus the
        # OGC title classification (scope, conformance, security,
        # submitters, terms).
        def legacy_clause_type(node)
          type = section_attr(node, "type")
          return type unless type.nil? || type.empty?

          style = section_style(node)
          return style if %w[
            overview future_outlook value_proposition contributors aims
            objectives topics outlook security
          ].include?(style)

          case normalized_title(node.title)
          when "conformance" then "conformance"
          when "security considerations" then "security"
          when "scope" then "scope"
          end
        end

        def section_obligation(node, default: "normative")
          value = section_attr(node, "obligation")
          value.nil? || value.empty? ? default : value
        end

        def section_style(node)
          value = section_attr(node, "style")
          value = section_attr(node, "role") if value.nil? || value.empty?
          value.to_s.strip.sub(/\A\./, "")
        end

        # A section attribute from the section's block-header attribute list.
        def section_attr(node, name)
          return nil unless node.is_a?(CORE::SectionElement)

          entry = Array(node.attributes&.entries).find do |item|
            item.key.to_s == name.to_s
          end
          unquote(entry&.value)
        end

        def element_attr(node, name)
          entry = Array(node.element_attributes).find do |item|
            item.name.to_s == name.to_s
          end
          unquote(entry&.value)
        end

        def unquote(value)
          return nil if value.nil?

          text = value.to_s.strip
          if text.length >= 2 &&
              ((text.start_with?('"') && text.end_with?('"')) ||
               (text.start_with?("'") && text.end_with?("'")))
            text = text[1..-2]
          end
          text
        end

        # ---- blocks (OGC requirement and component blocks) ----------------

        def block(parent, node, path)
          if requirement_block?(node)
            add_requirement(parent, node, path)
          elsif component_block?(node)
            add_component(parent, node, path)
          elsif node.is_a?(CORE::OpenBlock) &&
              node.block_semantic_type.to_s == ".definition"
            add_definition_block(parent, node, path)
          else
            super
          end
        end

        def requirement_block?(node)
          return false unless node.is_a?(CORE::ExampleBlock) ||
            node.is_a?(CORE::OpenBlock)

          type = node.block_semantic_type.to_s
          type = type.delete_prefix(".")
          REQUIREMENT_ROLES.key?(type) ||
            type == "conformance_class" || type == "abstract_test"
        end

        def component_block?(node)
          return false unless node.is_a?(CORE::ExampleBlock) ||
            node.is_a?(CORE::OpenBlock)

          node.block_semantic_type.to_s == ".component" ||
            (node.block_semantic_type.to_s.empty? &&
             !element_attr(node, "class").nil? &&
             node.is_a?(CORE::OpenBlock))
        end

        # An OGC `[.definition]` block outside a term entry (a glossary
        # definition): its blocks stand in its place.
        def add_definition_block(parent, node, path)
          Array(node.children).each_with_index do |child, index|
            block(parent, child, "#{path}/definition/#{index}")
          end
        end

        def add_requirement(parent, node, path)
          role = node.block_semantic_type.to_s.delete_prefix(".")
          element = REQUIREMENT_ROLES.fetch(role, "requirement")
          model = requirement_model(node, role, element, path)
          append(parent, element, model)
        end

        def requirement_model(node, role, element, path)
          klass = case element
                  when "recommendation" then B::RecommendationModel
                  when "permission" then B::PermissionModel
                  else B::RequirementModel
                  end
          model = klass.new(id: "_#{Metanorma::Utils.random_uuid}",
                            model: "ogc")
          anchor = authored_anchor(node)
          model.anchor = anchor if anchor
          type = unquote(element_attr(node, "type")) ||
            REQUIREMENT_TYPES[role]
          model.type = type if type && element == "requirement"
          model.obligation = unquote(element_attr(node, "obligation")) if
            element_attr(node, "obligation")
          populate_requirement(model, node, path)
          model
        end

        def populate_requirement(model, node, path)
          metadata, content = split_requirement_children(node)
          metadata.each do |key, value|
            add_requirement_metadata(model, key, value)
          end
          content.each_with_index do |child, index|
            add_requirement_content(model, child, "#{path}/content/#{index}")
          end
          model
        end

        # The requirement block's `[%metadata]` definition list and its
        # content children.
        def split_requirement_children(node)
          children = Array(node.children).reject { |c| comment?(c) }
          metadata = []
          rest = children
          if children.first.is_a?(CORE::DefinitionList) &&
              metadata_list?(children.first)
            metadata = definition_list_pairs(children.first)
            rest = children[1..]
          else
            metadata = [["inherit", inherit_value(node)]] if inherit_value(node)
            rest = children.reject { |c| inherit_paragraph?(c) }
          end
          [metadata, rest]
        end

        def metadata_list?(list)
          terms = Array(list.items).map { |item| item.term.to_s }
          terms.any? { |t| %w[identifier target subject requirement
                               conformance-test].include?(t) }
        end

        def definition_list_pairs(list)
          Array(list.items).flat_map do |item|
            values = Array(item.definitions)
            values = [""] if values.empty?
            values.map { |value| [item.term.to_s.strip, value.to_s.strip] }
          end
        end

        def inherit_paragraph?(node)
          node.is_a?(CORE::ParagraphBlock) &&
            node.content.to_s.strip.start_with?("inherit:")
        end

        def inherit_value(node)
          Array(node.children).each do |child|
            if child.is_a?(CORE::LinkElement)
              return child.target.to_s
            end
          end
          text = node.content.to_s.strip
          match = /\Ainherit:\[(.*)\]\z/.match(text)
          match && match[1]
        end

        def add_requirement_metadata(model, key, value)
          case key
          when "identifier"
            append(model, "identifier", value)
          when "subject"
            append(model, "subject", value)
          when "inherit"
            inherit = B::RequirementInherit.new(text: [value])
            append(model, "inherit", inherit)
          when "target"
            append(model, "classification",
                   classification("target", value))
          when "requirement", "recommendation", "permission",
               "conformance-test", "conformance-class", "abstract-test"
            add_nested_requirement(model, key, value)
          end
        end

        def classification(tag, value)
          B::RequirementClassification.new(
            tag: tag,
            value: B::ClassificationValue.new(text: [value]),
          )
        end

        def add_nested_requirement(model, key, value)
          element = key.start_with?("recommendation") ? "recommendation" :
            (key.start_with?("permission") ? "permission" : "requirement")
          klass = case element
                  when "recommendation" then B::RecommendationModel
                  when "permission" then B::PermissionModel
                  else B::RequirementModel
                  end
          nested_type = case key
                        when "conformance-test" then "verification"
                        when "abstract-test" then "abstracttest"
                        when "conformance-class" then "conformanceclass"
                        else "general"
                        end
          nested = klass.new(
            id: "_#{Metanorma::Utils.random_uuid}",
            model: "ogc",
            type: nested_type,
            identifier: value,
          )
          append(model, element, nested)
        end

        def add_requirement_content(model, child, path)
          if component_block?(child)
            add_requirement_component(model, child, path)
          elsif inherit_paragraph?(child)
            value = inherit_value(child)
            append(model, "inherit",
                   B::RequirementInherit.new(text: [value])) if value
          elsif child.is_a?(CORE::ParagraphBlock) &&
              child.content.to_s.strip.start_with?("inherit:")
            nil
          else
            add_description_block(model, child, path)
          end
        end

        def add_description_block(model, child, path)
          description = last_description(model) || B::RequirementDescription.new
          before = Array(description.p).size + Array(description.ul).size +
            Array(description.table).size + Array(description.ol).size
          block(description, child, path)
          unless Array(model.description).include?(description)
            append(model, "description", description)
          end
          before
        end

        def last_description(model)
          Array(model.description).last
        end

        def add_requirement_component(model, node, path)
          component = B::RequirementComponent.new
          class_attr = element_attr(node, "class") ||
            node.block_semantic_type.to_s.delete_prefix(".")
          component.class_attr = class_attr unless class_attr.to_s.empty?
          Array(node.children).each_with_index do |child, index|
            next if comment?(child)

            at = "#{path}/children/#{index}"
            if component_block?(child)
              # RequirementComponent has no nested component attribute;
              # nested components are carried as siblings of this one.
              add_requirement_component(model, child, at)
            elsif child.is_a?(CORE::ExampleBlock) &&
                child.block_semantic_type.to_s.empty? &&
                child.children.to_a.empty? && child.content.to_s.strip == "===="
              next
            else
              block(component, child, at)
            end
          end
          append(model, "component", component)
        end

        # ---- terms ---------------------------------------------------------

        def build_terms_clause(node, path)
          clause = S::ClauseSection.new(
            id: "_#{Metanorma::Utils.random_uuid}",
            type: "terms",
            obligation: section_obligation(node),
          )
          anchor = authored_anchor(node)
          clause.anchor = anchor if anchor
          clause.title = title_element(section_title(node))
          add_section_children(clause, node, path, obligation: clause.obligation)
          clause
        end

        def build_terms_section(node, path)
          terms = S::TermsSection.new(
            id: "_#{Metanorma::Utils.random_uuid}",
            obligation: section_obligation(node),
          )
          terms.title = title_element(section_title(node))
          Array(node.children).each_with_index do |child, index|
            next if comment?(child)

            at = "#{path}/children/#{index}"
            if child.is_a?(CORE::SectionElement)
              append(terms, "term", build_term(child, at))
            else
              block(terms, child, at)
            end
          end
          terms
        end

        def build_definitions_section(node, path)
          definitions = S::DefinitionSection.new(
            id: "_#{Metanorma::Utils.random_uuid}",
            obligation: section_obligation(node),
          )
          definitions.type = "abbreviated_terms"
          definitions.title = title_element(section_title(node))
          previous = @in_definitions
          @in_definitions = true
          Array(node.children).each_with_index do |child, index|
            next if comment?(child)

            block(definitions, child, "#{path}/children/#{index}")
          end
          definitions
        ensure
          @in_definitions = previous
        end

        def build_term(node, path)
          name = section_title(node)
          term = T::Term.new(
            id: "_#{Metanorma::Utils.random_uuid}",
            anchor: authored_anchor(node) || unique_anchor("term", name),
            preferred: [preferred_designation(name)],
          )
          add_term_body(term, node, path)
          term
        end

        def preferred_designation(name)
          T::Designation.new(
            expression: T::TermExpression.new(
              name: [T::TermNameElement.new(text: [smart_text(name)])],
            ),
          )
        end

        def add_term_body(term, node, path)
          definition_blocks = []
          Array(node.children).each_with_index do |child, index|
            next if comment?(child)

            at = "#{path}/children/#{index}"
            if term_source_block?(child)
              # Term source resolution (Relaton citation) is not part of
              # the minimal builder yet.
              next
            elsif child.is_a?(CORE::OpenBlock) &&
                child.block_semantic_type.to_s == ".definition"
              definition_blocks << child
            elsif term_note_block?(child)
              term.note = Array(term.note) + [build_term_note(child, at)]
            elsif child.is_a?(CORE::ParagraphBlock)
              definition_blocks << child
            else
              definition_blocks << child
            end
          end
          definitions = definition_blocks.each_with_index.map do |child, index|
            build_term_definition(child, "#{path}/definition/#{index}")
          end
          term.definition = definitions unless definitions.empty?
        end

        def term_source_block?(node)
          return false unless node.is_a?(CORE::ParagraphBlock)

          children = Array(node.children).reject do |c|
            c.is_a?(CORE::TextContent) && c.text.to_s.strip.empty?
          end
          children.first.is_a?(CORE::CrossReferenceElement) ||
            (children.first.is_a?(CORE::TextContent) &&
             children.first.text.to_s.strip.start_with?("<<") &&
             node.content.to_s.strip.start_with?("<<"))
        end

        def term_note_block?(node)
          node.is_a?(CORE::AnnotationBlock) &&
            node.annotation_type.to_s.casecmp("note").zero?
        end

        def build_term_note(node, path)
          note = T::TermNote.new(id: id(node, path))
          Array(node.children).each_with_index do |child, index|
            block(note, child, "#{path}/#{index}")
          end
          note
        end

        def build_term_definition(node, path)
          verbal = T::VerbalExpression.new
          blocks = if node.is_a?(CORE::OpenBlock) &&
              node.block_semantic_type.to_s == ".definition"
                     Array(node.children).reject { |c| component_block?(c) }
                   else
                     [node]
                   end
          blocks.each_with_index do |child, index|
            block(verbal, child, "#{path}/blocks/#{index}")
          end
          T::TermDefinition.new(verbalexpression: verbal)
        end

        # ---- bibliography --------------------------------------------------

        def bibliography
          @bibliography ||=
            ::Metanorma::Document::Builder::Bibliography.new(@converter, @node)
        end

        def add_bibliography(root, node, path)
          section = S::StandardReferencesSection.new(
            id: "_#{Metanorma::Utils.random_uuid}",
            normative: true,
            obligation: "informative",
          )
          section.title = title_element(
            document_label("normref") || section_title(node)
          )
          section.references = Array(node.entries).each_with_index.map do |entry, i|
            track_refid(entry.anchor_name)
            resolve_entry(entry, entry.anchor_name || id(entry, "#{path}/#{i}"))
          end
          add_normative_preface(section)
          append(root.bibliography, "references", section)
        end

        def resolve_entry(entry, anchor)
          item = bibliography.resolve(entry)
          item.extend(::Metanorma::Document::ReferenceAnchor)
          item.anchor = entry.anchor_name.to_s unless entry.anchor_name.to_s.empty?
          item.id = "_#{Metanorma::Utils.random_uuid}"
          item
        end

        def add_normative_preface(references)
          empty = references.references.empty? &&
            Array(references.subsections).empty?
          label = document_label(empty ? "norm_empty_pref" : "norm_with_refs_pref")
          return if label.nil? || label.empty?

          append(references, "p",
                 paragraph(CORE::ParagraphBlock.new(content: label),
                           "document/references/preface"))
        end

        def bibliography_heading?(node)
          normalized_title(node.title) == "bibliography"
        end

        def start_loose_bibliography(_node)
          @bibliography_entries = []
        end

        def add_loose_bibliography_entry(node, path)
          text = node.content.to_s.strip
          return if text.start_with?("bibliography]")

          match = /\A\*\s*\[\[\[(?<anchor>[^,\]]+),\s*(?<id>[^\]]+)\]\]\]\s*(?<ref>.*)\z/m
            .match(text)
          return unless match

          entry = CORE::BibliographyEntry.new(
            anchor_name: match[:anchor].strip,
            document_id: match[:id].strip,
            ref_text: match[:ref].strip,
          )
          @bibliography_entries << [entry, path]
        end

        def add_loose_bibliography_section(root)
          entries = @bibliography_entries
          @bibliography_entries = nil
          return if entries.empty?

          section = S::StandardReferencesSection.new(
            id: "_#{Metanorma::Utils.random_uuid}",
            normative: false,
            obligation: "informative",
          )
          section.title = title_element(document_label("bibliography") ||
                                       "Bibliography")
          section.references = entries.each_with_index.map do |(entry, path), i|
            track_refid(entry.anchor_name)
            resolve_entry(entry, entry.anchor_name || id(entry, "#{path}/#{i}"))
          end
          append(root.bibliography, "references", section)
        end

        # ---- boilerplate ---------------------------------------------------

        def add_boilerplate(root)
          return unless root.class.attributes.key?(:boilerplate)

          path = File.expand_path("../../ogc/boilerplate.adoc", __dir__)
          return unless File.file?(path)

          rendered = ::Liquid::Template.parse(
            File.read(path, encoding: "UTF-8"),
          ).render(boilerplate_template_vars(root))
          root.boilerplate = boilerplate_model(rendered)
        end

        def boilerplate_template_vars(root)
          bibdata = root.bibdata
          %w[
            docyear copyright_holder doctype stage
          ].each_with_object({ "blank" => "" }) do |name, vars|
            vars[name] = boilerplate_var(bibdata, name)
          end
        end

        def boilerplate_var(bibdata, name)
          case name
          when "docyear"
            Array(bibdata&.copyright).first&.from.to_s
          when "copyright_holder"
            Array(bibdata&.copyright).first&.owner&.first&.
              organization&.name&.first&.content.to_s
          when "doctype"
            doctype_display(bibdata)
          when "stage"
            stage_display(bibdata)
          end
        end

        def doctype_display(bibdata)
          value = bibdata&.ext&.doctype&.content.to_s
          value.empty? ? "" : title_case(value)
        end

        def stage_display(bibdata)
          value = bibdata&.status&.stage&.content.to_s
          value.empty? ? "" : title_case(value)
        end

        def title_case(value)
          value.to_s.split(/[- ]/).map(&:capitalize).join(" ")
        end

        def boilerplate_model(rendered)
          core = ::Metanorma::Document::Builder::Source.parse(
            rendered, format: :asciidoc, resolve_includes: false,
          )
          boilerplate = ::Metanorma::Standoc::Document::Boilerplate.new
          Array(core.children).each_with_index do |node, index|
            next unless node.is_a?(CORE::SectionElement)

            element = node.title.to_s.strip
            attr_name = element.tr("-", "_").to_sym
            next unless boilerplate.class.attributes.key?(attr_name)

            append(boilerplate, element,
                   boilerplate_statement(node,
                                         "document/boilerplate/#{index}"))
          end
          boilerplate
        end

        def boilerplate_statement(node, path)
          statement = S::ContentSection.new
          Array(node.children).each_with_index do |child, index|
            if child.is_a?(CORE::SectionElement)
              append(statement, "clause",
                     boilerplate_clause(child, "#{path}/#{index}"))
            elsif child.is_a?(CORE::ParagraphBlock)
              append(statement, "p",
                     boilerplate_paragraph(child, "#{path}/#{index}"))
            else
              block(statement, child, "#{path}/#{index}")
            end
          end
          statement
        end

        def boilerplate_clause(node, path)
          clause = S::ContentSection.new(
            id: "_#{Metanorma::Utils.random_uuid}",
            obligation: "normative",
          )
          title = node.title.to_s.strip
          title = "" if title == "{blank}"
          clause.title = title_element(title) unless title.empty?
          Array(node.children).each_with_index do |child, index|
            if child.is_a?(CORE::ParagraphBlock)
              append(clause, "p",
                     boilerplate_paragraph(child, "#{path}/#{index}"))
            else
              block(clause, child, "#{path}/#{index}")
            end
          end
          clause
        end

        def boilerplate_paragraph(node, path)
          paragraph = C::Paragraphs::ParagraphBlock.new(
            id: "_#{Metanorma::Utils.random_uuid}",
          )
          align = element_attr(node, "align") ||
            section_attr(node, "align")
          paragraph.alignment = align if align
          inline_content(paragraph, node, path)
          paragraph
        end

        # ---- reservation of ids -------------------------------------------

        def reserve_ids(node, path)
          return unless node.is_a?(CORE::Base)

          unless Array(node.metadata_entries).empty?
            unsupported(node, path, "metadata entries")
          end
          if node.is_a?(CORE::HeaderElement) && node.document_title?
            return
          end
          unless node.id.to_s.empty? || @generated_section_ids.include?(node.id)
            if @ids.key?(node.id)
              raise ArgumentError,
                    "Duplicate authored ID #{node.id.inspect} at #{path}"
            end
            @ids[node.id] = path
          end
          if node.is_a?(CORE::BibliographyEntry) &&
              node.anchor_name && node.anchor_name != node.id
            if @ids.key?(node.anchor_name)
              raise ArgumentError,
                    "Duplicate authored ID #{node.anchor_name.inspect} at #{path}"
            end
            @ids[node.anchor_name] = path
          end
          node.class.attributes.each_key do |name|
            next if name == :id

            Array(node.public_send(name)).each_with_index do |value, i|
              next unless value.is_a?(CORE::Base)

              reserve_ids(value, "#{path}/#{name}/#{i}")
            end
          end
        end
      end
    end
  end
end
