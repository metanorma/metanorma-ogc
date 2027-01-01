# frozen_string_literal: true

require "liquid"
require "relaton/render"
require "metanorma/standoc"
require "metanorma/document"

# The OGC i18n label pack layers over the core packs.
Metanorma::Document::Builder::Labels.register_pack_dir(
  File.expand_path("../i18n", __dir__),
)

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
        autoload :RequirementComponent,
                 "#{__dir__}/builder/requirement_component"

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

        # The legacy section type streamlines ("terms and definitions"):
        # every title in this family classifies as a terms section.
        TERMS_TITLES = [
          "terms and definitions",
          "terms, definitions and abbreviated terms",
          "terms, definitions and symbols",
          "terms, definitions and abbreviations",
          "terms, definitions, symbols and abbreviations",
          "terms, definitions, symbols and abbreviated terms",
          "glossary",
        ].freeze

        # The legacy section type streamline ("symbols and abbreviated
        # terms"): every title in this family classifies as a definitions
        # section.
        DEFINITIONS_TITLES = [
          "symbols and abbreviated terms",
          "symbols and abbreviations",
          "symbols",
          "abbreviated terms",
          "abbreviations",
        ].freeze

        # The stages the OGC cleanup counts as published (Cleanup#published?).
        PUBLISHED_STAGES = %w[approved deprecated retired published].freeze

        # The OGC presentation colour palette (Converter::OGC_COLORS).
        OGC_COLORS = {
          "text" => "rgb(88, 89, 91)",
          "secondary-shade-1" => "rgb(237, 193, 35)",
          "secondary-shade-2" => "rgb(246, 223, 140)",
          "background-definition-term" => "rgb(215, 243, 255)",
          "background-definition-description" => "rgb(242, 251, 255)",
          "text-title" => "rgb(33, 55, 92)",
          "background-page" => "rgb(33, 55, 92)",
          "background-text-label-legacy" => "rgb(33, 60, 107)",
          "background-term-preferred-label" => "rgb(249, 235, 187)",
          "background-term-deprecated-label" => "rgb(237, 237, 238)",
          "background-term-admitted-label" => "rgb(223, 236, 249)",
          "background-table-header" => "rgb(33, 55, 92)",
          "background-table-row-even" => "rgb(252, 246, 222)",
          "background-table-row-odd" => "rgb(254, 252, 245)",
          "admonition-note" => "rgb(79, 129, 189)",
          "admonition-tip" => "rgb(79, 129, 189)",
          "admonition-editor" => "rgb(79, 129, 189)",
          "admonition-important" => "rgb(79, 129, 189)",
          "admonition-warning" => "rgb(79, 129, 189)",
          "admonition-caution" => "rgb(79, 129, 189)",
          "admonition-todo" => "rgb(79, 129, 189)",
          "admonition-safety-precaution" => "rgb(79, 129, 189)",
        }.freeze

        def build(document)
          @bibdata_abstract = nil
          root = super
          refresh_citation_erefs
          refresh_bibdata_abstract(root)
          root
        end

        # The bibdata abstract copied during the preface assembly carries
        # the footnote references assigned before the document-order
        # renumbering; refresh its serialized copy once they are settled.
        def apply_build_cleanups
          renumber_footnotes(@bibdata_abstract) if @bibdata_abstract
          super
        end

        def refresh_bibdata_abstract(root)
          return unless @bibdata_abstract && root.bibdata

          attach_bibdata_abstract(root, @bibdata_abstract)
        end

        def build_body(root, body)
          root.preface ||= S::Preface.new
          root.sections ||= S::Sections.new
          root.sections.clause ||= []
          root.annex ||= []

          prefetch_bibliography(body)
          register_document_terms(body)
          @preface_items = { clauses: [] }
          @security_clause = nil
          @submitters = nil
          leading = ogc_preamble_blocks(body)
          @preface_items[:preamble] = [leading, "document/preamble"] unless
            leading.empty?
          body.each_with_index do |node, index|
            at = "document/#{index}"
            if comment?(node) || node.is_a?(CORE::FrontmatterBlock)
              next
            elsif node.is_a?(CORE::HeaderElement)
              next
            elsif node.is_a?(CORE::Bibliography)
              add_bibliography(root, node, at)
            elsif node.is_a?(CORE::SectionElement)
              add_top_section(root, node, at)
            end
          end
          add_preface(root)
          sort_bibliography(root)
          refresh_citation_erefs
          sort_annexes(root)
          add_boilerplate(root)
          root
        end

        private

        def bibliography_data(document)
          Bibdata.build(@node, document: document, converter: @converter)
        end

        # The OGC presentation metadata: the OGC colour palette, with the
        # 2022/2026 document scheme shades and the white-paper title/background
        # palette (Converter#update_colors).
        def presentation_metadata
          metadata = super
          ogc_colors.each do |name, value|
            setter = :"color_#{name.tr('-', '_').sub(/_(\d)\z/, '\1')}="
            metadata.public_send(setter, value)
          end
          metadata
        end

        # The OGC modspec cleanup records every requirement anchor beside
        # its identifier(s), and the NCName form of each identifier when it
        # differs, in the misc-container alias table.
        def metanorma_extension(root)
          extension = super
          table = anchor_aliases_table
          extension.table = [table] if table
          extension
        end

        def anchor_aliases_table
          aliases = @requirement_aliases
          return nil if aliases.nil? || aliases.empty?

          table = C::Tables::TableBlock.new(
            id: "_#{Metanorma::Utils.random_uuid}",
            anchor: "_misccontainer_anchor_aliases",
          )
          tbody = C::Tables::TableBodySection.new
          aliases.each do |anchor, identifiers|
            row = C::Tables::TextTableRow.new
            append_cell(row, "th", anchor)
            identifiers.each do |identifier|
              append_cell(row, "td", identifier)
              ncname = Metanorma::Utils.to_ncname(identifier)
              append_cell(row, "td", ncname) if ncname != identifier
            end
            append(tbody, "tr", row)
          end
          table.tbody = tbody
          table
        end

        def append_cell(row, tag, text)
          cell = if tag == "th"
                   C::Tables::HeaderTableCell.new
                 else
                   C::Tables::TextTableCell.new
                 end
          cell.text = text.to_s
          append(row, tag, cell)
        end

        def record_requirement_alias(model)
          return if model.anchor.to_s.empty?

          identifiers = Array(model.identifier)
            .map { |value| value.to_s.strip }.reject(&:empty?)
          return if identifiers.empty?

          (@requirement_aliases ||= []) << [model.anchor, identifiers]
        end

        def ogc_colors
          colors = OGC_COLORS.dup
          scheme = @converter&.document_scheme(@node).to_s
          if %w[2026 2022].include?(scheme)
            colors["secondary-shade-1"] = "rgb(0, 177, 255)"
            colors["secondary-shade-2"] = "rgb(0, 177, 255)"
          end
          if @node&.attr("doctype") == "white-paper"
            colors["text-title"] = "rgb(68, 84, 106)"
            colors["background-page"] = "rgb(68, 84, 106)"
          end
          colors
        end

        # The OGC cleanup counts the approved/deprecated/retired/published
        # stages as published (Cleanup#published?).
        def extension_stage_published(root)
          declared = @node&.attr("docstage-published")
          unless declared.nil?
            return declared == "true" ? "true" : "false"
          end

          stage = root.bibdata&.status&.stage&.content.to_s
          published = PUBLISHED_STAGES.include?(stage.downcase) ||
            (!stage.empty? && stage.to_i.positive? && stage.to_i >= 60)
          published ? "true" : "false"
        end

        # Every OGC table cell is vertically middle (Converter#table_cell);
        # the submitters table is unnumbered (Cleanup#insert_submitters).
        def table(node, path)
          normalize_table_columns(node)
          result = super
          result.unnumbered = true if @in_submitters
          each_table_cell(result) { |cell| cell.valign = "middle" }
          result
        end

        def each_table_cell(table)
          [table.thead, table.tbody, table.tfoot].compact.each do |section|
            Array(section.tr).each do |row|
              (Array(row.th) + Array(row.td)).each { |cell| yield cell }
            end
          end
        end

        # ---- top-level sections -------------------------------------------

        def add_top_section(root, node, path)
          style = section_style(node)
          title = section_title(node)
          case
          when style == "abstract"
            @preface_items[:abstract] = [node, path]
          when style == "preface"
            add_preface_section(node, path, title)
          when %w[bibliography normative-references].include?(style)
            add_bibliography(root, node, path)
          when style == "appendix"
            append(root, "annex", build_annex(node, path))
          when title.casecmp("submitters").zero? ||
               title.casecmp("contributors").zero?
            @submitters = [node, path]
          when terms_title?(node)
            append(root.sections, "terms", build_terms_clause(node, path))
          else
            type = legacy_clause_type(node)
            if type == "security" && !engineering_report?
              @security_clause = [node, path]
            elsif type == "security"
              append(root.sections, "clause",
                     build_clause(node, path,
                                  obligation: section_obligation(node)))
            else
              append(root.sections, "clause",
                     build_clause(node, path,
                                  type: type,
                                  obligation: section_obligation(node)))
            end
          end
        end

        def add_preface_section(node, path, title)
          case normalized_title(title)
          when "preface"
            @preface_items[:foreword] = [node, path]
          when "acknowledgements"
            @preface_items[:acknowledgements] = [node, path]
          when "submitters", "contributors"
            @submitters = [node, path]
          else
            @preface_items[:clauses] << [node, path]
          end
        end

        # The preamble blocks before the first section: the `.Preface`
        # paragraph(s) the legacy converter turns into the foreword section.
        def ogc_preamble_blocks(body)
          leading = []
          body.each do |node|
            break if node.is_a?(CORE::SectionElement)

            next if comment?(node) || node.is_a?(CORE::Bibliography) ||
                    node.is_a?(CORE::FrontmatterBlock) ||
                    node.is_a?(CORE::HeaderElement) ||
                    node.is_a?(CORE::ReviewerBlock)

            leading << node
          end
          leading
        end

        def preamble_title(nodes)
          first = Array(nodes).find { |node| !comment?(node) }
          title = first.respond_to?(:title) ? first.title.to_s.strip : ""
          title.empty? ? nil : title
        end

        def preamble_foreword(leading, path)
          foreword = S::Foreword.new(
            id: "_#{Metanorma::Utils.random_uuid}",
          )
          foreword.obligation = "informative"
          title = preamble_title(leading) ||
            document_label("foreword") || "Foreword"
          foreword.title = title_element(title)
          leading.each_with_index do |child, index|
            next if comment?(child)

            block(foreword, child, "#{path}/#{index}")
          end
          foreword
        end

        # The preface in the order the legacy Standoc/OGC cleanup assembles:
        # abstract, foreword, preface clauses (in document order),
        # acknowledgements, executivesummary, security, submitters.
        def add_preface(root)
          items = @preface_items
          if (node, path = items[:abstract])
            abstract = build_content_section(node, path, S::Abstract)
            append(root.preface, "abstract", abstract)
            # The legacy make_abstract copies the abstract before the
            # smartquotes cleanup, which skips bibdata entirely.
            bib_abstract = with_smartquotes_disabled do
              build_content_section(node, path, S::Abstract)
            end
            @bibdata_abstract = bib_abstract
            attach_bibdata_abstract(root, bib_abstract)
          end
          if (node, path = items[:foreword])
            foreword = build_content_section(node, path, S::Foreword)
            foreword.obligation = "informative"
            append(root.preface, "foreword", foreword)
          elsif (entry = items[:preamble])
            append(root.preface, "foreword", preamble_foreword(*entry))
          end
          items[:clauses].each do |node, path|
            append(root.preface, "clause",
                   build_clause(node, path, obligation: "informative"))
          end
          if (node, path = items[:acknowledgements])
            acknowledgements = build_content_section(node, path,
                                                     S::Acknowledgements)
            acknowledgements.obligation = "informative"
            append(root.preface, "acknowledgements", acknowledgements)
          end
          add_security_clause(root.preface)
          add_submitters_clause(root.preface)
        end

        # OGC Cleanup#insert_security: an authored security clause moves into
        # the preface; an absent one is created ("Security considerations").
        def add_security_clause(preface)
          if @security_clause
            node, path = @security_clause
            append(preface, "clause",
                   build_clause(node, path, type: "security",
                                obligation: "informative"))
            return
          end
          return if engineering_report?

          clause = S::ClauseSection.new(id: "_#{Metanorma::Utils.random_uuid}")
          clause.type = "security"
          clause.obligation = "informative"
          clause.title = title_element("Security considerations")
          label = document_label("security_empty") ||
            "No security considerations have been made for this document."
          append(clause, "p",
                 paragraph(CORE::ParagraphBlock.new(content: label),
                           "document/preface/security"))
          append(preface, "clause", clause)
        end

        # OGC Cleanup#insert_submitters: the Submitters/Contributors clause
        # moves into the preface, its tables unnumbered.
        def add_submitters_clause(preface)
          return unless @submitters

          node, path = @submitters
          title = section_title(node)
          type = title.casecmp("contributors").zero? ? "contributors" :
            "submitters"
          previous = @in_submitters
          @in_submitters = true
          append(preface, "clause",
                 build_clause(node, path, type: type,
                              obligation: "informative"))
        ensure
          @in_submitters = previous
        end

        def engineering_report?
          doctype_name == "engineering-report"
        end

        def doctype_name
          value = @node&.attr("doctype").to_s.gsub(/\s+/, "-").downcase
          value = "standard" if value.empty? || value == "article"
          value
        end

        # The bibliography abstract: the abstract section's paragraphs
        # without ids, copied into the bibliographic record (Standoc
        # Cleanup#make_abstract).
        def attach_bibdata_abstract(root, abstract)
          blocks = abstract_ordered_blocks(abstract)
          blocks = Array(abstract.paragraphs) if blocks.empty?
          return if blocks.empty? || !root.bibdata

          content = blocks.map do |block|
            block.to_xml(declaration: false)
          end.join("\n")
          content = content.gsub(/\s(?:id|anchor)="[^"]*"/, "")
          root.bibdata.abstract = [
            ::Metanorma::Document::Relaton::Abstract.new(content: content),
          ]
        end

        # The abstract's block children in document order (paragraphs,
        # lists, tables, ...), excluding the section title.
        def abstract_ordered_blocks(abstract)
          rules = abstract.class.mappings_for(:xml).elements.select(&:to)
          by_name = rules.to_h { |rule| [rule.name.to_s, rule] }
          counts = Hash.new(0)
          Array(abstract.element_order).filter_map do |entry|
            next unless entry.respond_to?(:element?) && entry.element?

            rule = by_name[entry.name.to_s] or next
            definition = abstract.class.attributes[rule.to]
            value = abstract.public_send(rule.to)
            if definition&.collection?
              value = Array(value)[counts[rule]]
              counts[rule] += 1
            else
              next if counts[rule].positive?

              counts[rule] += 1
            end
            value
          end
        end

        def build_clause(node, path, type: nil, obligation: nil,
                         klass: S::ClauseSection)
          clause = klass.new(id: "_#{Metanorma::Utils.random_uuid}")
          clause.obligation = obligation || "normative"
          clause.type = type if type && !type.empty?
          clause.unnumbered = true if unnumbered_section?(node)
          anchor = authored_anchor(node)
          clause.anchor = anchor if anchor
          clause.title = title_element(node)
          add_section_children(clause, node, path, obligation: clause.obligation)
          clause
        end

        def unnumbered_section?(node)
          return true if section_attr(node, "unnumbered") == "true"

          options = section_attr(node, "options").to_s.split(/[ ,]/)
          return true if options.include?("unnumbered")

          section_style(node).to_s.start_with?("%unnumbered")
        end

        def build_content_section(node, path, klass)
          section = klass.new(id: "_#{Metanorma::Utils.random_uuid}")
          section.title = title_element(node)
          add_section_children(section, node, path, obligation: nil)
          section
        end

        def build_annex(node, path)
          annex = S::AnnexSection.new(id: "_#{Metanorma::Utils.random_uuid}")
          anchor = authored_anchor(node)
          annex.anchor = anchor if anchor
          annex.obligation = section_obligation(node, default: "informative")
          annex.unnumbered = true if unnumbered_section?(node)
          annex.title = title_element(node)
          if terms_title?(node)
            @terms_annex = annex
            annex.obligation = "informative"
            add_terms_annex_content(annex, node, path)
          else
            add_section_children(annex, node, path, obligation: annex.obligation)
          end
          if Array(annex.references).any? && annex.title.nil?
            annex.obligation = ""
            annex.language = ""
            annex.script = ""
          end
          annex
        end

        # OGC Cleanup#sort_annexes: the glossary annex (the annex holding
        # term entries) and the revision history annex move to the end, in
        # that order. A terms-titled annex without term entries stays in
        # place.
        def sort_annexes(root)
          annexes = Array(root.annex)
          return if annexes.size < 2

          glossary = annexes.find do |annex|
            annex.equal?(@terms_annex) && annex_terms?(annex)
          end
          revision = annexes.find do |a|
            !a.equal?(glossary) && revision_history_annex?(a)
          end
          bibliography = annexes.find do |a|
            !a.equal?(glossary) && !a.equal?(revision) &&
              a.title.nil? && Array(a.references).any?
          end
          rest = annexes - [glossary, bibliography, revision].compact
          root.annex = rest + [glossary, bibliography, revision].compact
        end

        def annex_terms?(annex)
          Array(annex.terms).any? { |terms| terms_block_has_term?(terms) }
        end

        def terms_block_has_term?(terms)
          return true if Array(terms.terms).any?

          Array(terms.term_sections).any? do |nested|
            terms_block_has_term?(nested)
          end
        end

        def revision_history_annex?(annex)
          title = Array(annex.title&.text).join
          normalized_title(title) == "revision history"
        end

        # The OGC glossary annex: the OGC terms_annex_parse places the terms
        # directly in a terms element inside the annex, without a terms
        # clause (the cleanup terms_terms_cleanup renames only a terms
        # element that holds terms subsections and no term).
        def add_terms_annex_content(annex, node, path)
          terms = S::TermsSection.new(
            id: "_#{Metanorma::Utils.random_uuid}",
            obligation: section_obligation(node, default: "normative"),
          )
          add_terms_content(terms, node, path)
          append(annex, "terms", terms)
        end

        # A terms section's children: direct term headings are terms; a
        # definitions subsection is a definitions section; a heading with
        # subsections is a nested terms section.
        def add_terms_content(terms, node, path)
          Array(node.children).each_with_index do |child, index|
            next if comment?(child)

            at = "#{path}/children/#{index}"
            if child.is_a?(CORE::SectionElement)
              if definitions_title?(child)
                append(terms, "definitions",
                       build_definitions_section(child, at))
              elsif term_entry_node?(child)
                append(terms, "term", build_term(child, at))
              else
                append(terms, "terms", build_terms_section(child, at))
              end
            else
              block(terms, child, at)
            end
          end
        end

        def term_entry_node?(node)
          node.is_a?(CORE::SectionElement) &&
            !terms_title?(node) && !definitions_title?(node) &&
            !Array(node.children).any? { |c| c.is_a?(CORE::SectionElement) }
        end

        def add_section_children(parent, node, path, obligation:,
                                 terms_names: nil)
          Array(node.children).each_with_index do |child, index|
            next if comment?(child)

            at = "#{path}/children/#{index}"
            if child.is_a?(CORE::SectionElement) &&
                %w[bibliography normative-references].include?(
                  section_style(child),
                )
              add_bibliography(parent, child, at)
            elsif child.is_a?(CORE::SectionElement)
              append_section(parent, child, at, obligation,
                             terms_names: terms_names)
            elsif child.is_a?(CORE::Bibliography)
              add_bibliography(parent, child, at)
            else
              block(parent, child, at)
            end
          end
        end

        def append_section(parent, child, path, obligation, terms_names: nil)
          if terms_title?(child) && !definitions_title?(child)
            title = terms_names && terms_names[:terms]
            append(parent, "terms", build_terms_section(child, path,
                                                        title: title))
          elsif definitions_title?(child)
            title = terms_names && terms_names[:definitions]
            append(parent, "definitions",
                   build_definitions_section(child, path, title: title))
          else
            append(parent, "clause",
                   build_clause(child, path,
                                type: legacy_clause_type(child),
                                obligation: section_obligation(child,
                                                               default: obligation)))
          end
        end

        # A section title as the CoreModel states it. Inline syntax inside
        # a title is Ceradoc's to resolve; the CoreModel title carries text
        # only here.
        def title_element(text)
          if text.is_a?(CORE::SectionElement) ||
              text.is_a?(CORE::HeaderElement)
            node = text
            title_children = Array(node.title_children)
            unless title_children.empty?
              title = C::Inline::TitleWithAnnotationElement.new(
                id: "_#{Metanorma::Utils.random_uuid}",
              )
              with_smartquotes_state do
                inline_content(title, node, "document/title",
                               children: title_children)
              end
              return title
            end
            text = section_title(node)
          elsif text.is_a?(CORE::Bibliography)
            text = section_title(text)
          end
          value = text.to_s
          return nil if value.empty?

          title = C::Inline::TitleWithAnnotationElement.new(
            id: "_#{Metanorma::Utils.random_uuid}",
          )
          append(title, "#text", value)
          title
        end

        # ---- section classification ---------------------------------------

        def normalized_title(title)
          title.to_s.strip.downcase.sub(/\.\z/, "")
        end

        def section_title(node)
          node.title.to_s.strip
        end

        # The section type classification title: the authored `heading`
        # attribute when present (the legacy sectiontype1), else the title.
        def classification_title(node)
          heading = section_attr(node, "heading")
          return heading unless heading.nil? || heading.empty?

          section_title(node)
        end

        def terms_title?(node)
          title = normalized_title(classification_title(node))
          TERMS_TITLES.include?(title) || section_style(node) == "glossary"
        end

        def definitions_title?(node)
          title = normalized_title(classification_title(node))
          DEFINITIONS_TITLES.include?(title)
        end

        # The definitions section type (Standoc Converter#symbols_attrs).
        def definitions_type(node)
          case normalized_title(classification_title(node))
          when "abbreviated terms", "abbreviations" then "abbreviated_terms"
          when "symbols" then "symbols"
          end
        end

        # The OGC cleanup auto-names a terms clause and its subsection when
        # the clause holds a single terms subsection and at most one
        # definitions subsection (SectionNames#auto_name_terms).
        def terms_auto_names(node)
          sections = Array(node.children).grep(CORE::SectionElement)
          terms_sub = sections.select do |s|
            terms_title?(s) && !definitions_title?(s)
          end
          defs_sub = sections.select { |s| definitions_title?(s) }
          return {} unless terms_sub.size == 1 && defs_sub.size <= 1 &&
            (sections - terms_sub - defs_sub).empty?

          type = defs_sub.first ? definitions_type(defs_sub.first) : :none
          {
            clause: terms_clause_label(type),
            terms: "Terms and definitions",
            definitions: definitions_label(type),
          }
        end

        def terms_clause_label(definitions_type)
          case definitions_type
          when :none then "Terms and definitions"
          when "symbols" then "Terms, definitions and symbols"
          when "abbreviated_terms"
            "Terms, definitions and abbreviated terms"
          else "Terms, definitions, symbols and abbreviated terms"
          end
        end

        def definitions_label(type)
          case type
          when "symbols" then "Symbols"
          when "abbreviated_terms" then "Abbreviated terms"
          when :none then nil
          else "Symbols and abbreviated terms"
          end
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

        # Legacy Standoc block id_attr: an authored block anchor is the
        # element's anchor, while its id is a generated UUID.
        def paragraph(node, path, authored: true, children: nil)
          para = super
          if node.is_a?(CORE::ParagraphBlock)
            anchor = node.id.to_s
            unless anchor.empty?
              para.anchor = anchor
              para.id = "_#{Metanorma::Utils.random_uuid}"
            end
          end
          para
        end

        # The OGC source tables carry their cell style and relative column
        # widths in the `[cols="..."]` attribute (`2a,6a`, `1h,4a`,
        # `15a,20a,60a`). The source front end keeps the column spec on the
        # table but applies neither the column cell style nor the percentage
        # width the legacy table builder emits; `table` applies the cell
        # style, and the shared table builder derives the widths from the
        # same column specs.
        def normalize_table_columns(node)
          cols = Array(node.cols)
          return if cols.empty?

          apply_column_cell_styles(node, cols)
        end

        def apply_column_cell_styles(node, cols)
          styles = cols.map { |spec| column_cell_style(spec) }
          return if styles.compact.empty?

          Array(node.rows).each do |row|
            next if row.header

            Array(row.cells).each_with_index do |cell, index|
              next if cell.header || !cell.style.to_s.empty?

              style = styles[index]
              cell.style = (style == "a" ? "asciidoc" : style) if style
            end
          end
        end

        def column_cell_style(spec)
          spec.to_s[/[a-z]/]
        end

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

          !requirement_role(node).nil?
        end

        # The AsciiDoc role selecting a requirement-style block: the
        # block semantic type when the parser records one, otherwise the
        # block role attribute (`[.recommendation]` reaches the CoreModel
        # as an element attribute instead of a block semantic type).
        def requirement_role(node)
          type = node.block_semantic_type.to_s.delete_prefix(".")
          return type if REQUIREMENT_ROLES.key?(type)

          role = element_attr(node, "role").to_s
          role.split(/[\s,]+/).find do |token|
            REQUIREMENT_ROLES.key?(token)
          end
        end

        def component_block?(node)
          return false unless node.is_a?(CORE::ExampleBlock) ||
            node.is_a?(CORE::OpenBlock)

          role = element_attr(node, "role").to_s
          return true if role.split(/\s+/).include?("component")

          node.block_semantic_type.to_s == ".component" ||
            (node.block_semantic_type.to_s.empty? &&
             !element_attr(node, "class").nil? &&
             node.is_a?(CORE::OpenBlock))
        end

        # A component block outside a requirement: no requirement model to
        # attach it to, so its blocks stand in its place.
        def add_component(parent, node, path)
          Array(node.children).each_with_index do |child, index|
            next if comment?(child)

            block(parent, child, "#{path}/component/#{index}")
          end
        end

        # An OGC `[.definition]` block outside a term entry (a glossary
        # definition): its blocks stand in its place.
        def add_definition_block(parent, node, path)
          Array(node.children).each_with_index do |child, index|
            block(parent, child, "#{path}/definition/#{index}")
          end
        end

        def add_requirement(parent, node, path, nested: false)
          role = requirement_role(node).to_s
          element = REQUIREMENT_ROLES.fetch(role, "requirement")
          model = requirement_model(node, role, element, path, nested: nested)
          append(parent, element, model)
        end

        def requirement_model(node, role, element, path, nested: false)
          klass = case element
                  when "recommendation" then B::RecommendationModel
                  when "permission" then B::PermissionModel
                  else B::RequirementModel
                  end
          model = klass.new(id: "_#{Metanorma::Utils.random_uuid}",
                            model: "ogc")
          anchor = authored_anchor(node)
          model.anchor = anchor if anchor
          type = unquote(element_attr(node, "type"))
          if nested
            type = REQUIREMENT_TYPES[role] if
              %w[requirement recommendation permission].include?(element)
          elsif type.to_s.empty? &&
              !%w[requirement recommendation permission].include?(role)
            type = REQUIREMENT_TYPES[role]
          end
          model.type = type if type && !type.empty?
          model.obligation = unquote(element_attr(node, "obligation")) if
            element_attr(node, "obligation")
          populate_requirement(model, node, path)
          record_requirement_alias(model)
          model
        end

        # The legacy requirement_metadata_reorder moves the metadata head
        # (title, identifier, subject, inherit, classification) in front of
        # the other requirement children, preserving relative order within
        # each element type.
        REQUIREMENT_METADATA_HEAD = %w[title identifier subject inherit
                                       classification].freeze

        def populate_requirement(model, node, path)
          metadata, content = split_requirement_children(node)
          metadata.each do |key, value|
            add_requirement_metadata(model, key, value)
          end
          content.each_with_index do |child, index|
            add_requirement_content(model, child, "#{path}/content/#{index}")
          end
          attribute_requirement_metadata(node).each do |key, value|
            add_requirement_metadata(model, key, value)
          end
          reorder_requirement_metadata(model)
          model
        end

        # The requirement metadata the AsciiDoc block attributes carry:
        # `subject="..."` and the semicolon-separated `inherit="..."`, in
        # their source attribute order.
        def attribute_requirement_metadata(node)
          pairs = []
          Array(node.element_attributes).each do |attribute|
            name = attribute.name.to_s
            value = unquote(attribute.value)
            next if value.to_s.empty?
            next unless %w[subject inherit].include?(name)

            if name == "subject"
              pairs << ["subject", format_inline_text(value)]
            else
              value.to_s.split(";").map(&:strip).reject(&:empty?).each do |entry|
                pairs << ["inherit", format_inline_text(entry)]
              end
            end
          end
          pairs
        end

        def format_inline_text(value)
          with_smartquotes_state { smart_text(value.to_s) }
        end

        def reorder_requirement_metadata(model)
          order = Array(model.element_order)
          return if order.size < 2

          head, rest = order.partition do |entry|
            REQUIREMENT_METADATA_HEAD.include?(entry.name.to_s)
          end
          model.element_order = head + rest
        end

        # The requirement block's `[%metadata]` definition list and its
        # content children.
        def split_requirement_children(node)
          children = Array(node.children).reject { |c| comment?(c) }
          if children.first.is_a?(CORE::DefinitionList) &&
              metadata_list?(children.first)
            [definition_list_pairs(children.first), children[1..]]
          else
            [[], children]
          end
        end

        def metadata_list?(list)
          return true if Array(list.element_attributes).any? do |attr|
            name = attr.name.to_s
            value = attr.value.to_s
            name == "metadata" ||
              (name == "positional" &&
                value.split(/\s*,\s*/).include?("%metadata"))
          end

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
          if (inherits = inherit_inlines(child)).any?
            inherits.each_with_index do |inherit, index|
              inherit_model = build_inherit(inherit, "#{path}/inherit/#{index}")
              append(model, "inherit", inherit_model)
            end
          elsif requirement_block?(child)
            add_requirement(model, child, path, nested: true)
          elsif component_block?(child)
            add_requirement_component(model, child, path)
          else
            add_description_block(model, child, path)
          end
        end

        # The legacy requirement_identifier_cleanup replaces an `inherit`
        # whose child is a link with the link's target text; the CoreModel
        # carries `inherit:[http://...]` as a link inline element.
        def build_inherit(inherit, path)
          if (link = inherit_link(inherit))
            return B::RequirementInherit.new(text: [link.target.to_s])
          end

          model = B::RequirementInherit.new
          inline_content(model, inherit, path)
          model
        end

        def inherit_link(inherit)
          children = Array(inherit.children)
          children = Array(inherit.nested_elements) if children.empty?
          children.find do |child|
            child.is_a?(CORE::InlineElement) &&
              child.resolve_format_type == "link"
          end
        end

        # A requirement's `inherit:[...]` lines: the Ceradoc CoreModel
        # carries them as typed inline nodes in one paragraph (consecutive
        # lines join into one paragraph); each node's content is text or a
        # cross-reference to the inherited clause.
        def inherit_inlines(child)
          return [] unless child.is_a?(CORE::ParagraphBlock)

          inlines = Array(child.children).reject do |item|
            item.is_a?(CORE::TextContent) && item.text.to_s.strip.empty?
          end
          return [] if inlines.empty?
          return [] unless inlines.all? do |node|
            node.is_a?(CORE::InlineElement) &&
              node.resolve_format_type == "inherit"
          end

          inlines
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

        def add_requirement_component(parent, node, path)
          component = RequirementComponent.new
          class_attr = element_attr(node, "class") ||
            node.block_semantic_type.to_s.delete_prefix(".")
          component.class_attr = class_attr unless class_attr.to_s.empty?
          Array(node.children).each_with_index do |child, index|
            next if comment?(child)

            at = "#{path}/children/#{index}"
            if component_block?(child)
              add_requirement_component(component, child, at)
            elsif child.is_a?(CORE::ExampleBlock) &&
                child.block_semantic_type.to_s.empty? &&
                child.children.to_a.empty? && child.content.to_s.strip == "===="
              next
            else
              block(component, child, at)
            end
          end
          append(parent, "component", component)
        end

        # ---- terms ---------------------------------------------------------

        def build_terms_clause(node, path)
          terms = S::TermsSection.new(
            id: "_#{Metanorma::Utils.random_uuid}",
            obligation: section_obligation(node),
          )
          anchor = authored_anchor(node)
          terms.anchor = anchor if anchor
          names = terms_auto_names(node)
          terms.title = title_element(names[:clause] || terms_clause_title(node))
          add_terms_boilerplate(terms, node)
          add_terms_content(terms, node, path)
          terms
        end

        # The legacy section_names_terms_cleanup titles a terms section of
        # the "Terms and definitions" family with the canonical terms label.
        def terms_clause_title(node)
          normalized_title(section_title(node)) == "terms and definitions" ?
            (document_label("termsdef") || node) : node
        end

        # The terms boilerplate the legacy termdef_boilerplate_insert places
        # after the terms clause title: the internal terms statement when the
        # clause carries terms and no termdocsource.
        def add_terms_boilerplate(clause, node)
          has_terms = Array(node.children).any? do |child|
            term_entry_node?(child) ||
              (child.is_a?(CORE::SectionElement) && terms_title?(child) &&
                !definitions_title?(child))
          end
          return unless has_terms

          label = document_label("internal_terms_boilerplate")
          return if label.nil? || label.empty?

          core = ::Metanorma::Document::Builder::Source.parse(
            label, format: :asciidoc, resolve_includes: false,
          )
          Array(core.children).each_with_index do |child, index|
            block(clause, child, "document/terms/boilerplate/#{index}")
          end
        end

        def build_terms_section(node, path, title: nil)
          terms = S::TermsSection.new(
            id: "_#{Metanorma::Utils.random_uuid}",
            obligation: section_obligation(node),
          )
          terms.title = title_element(title || node)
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

        def build_definitions_section(node, path, title: nil)
          definitions = S::DefinitionSection.new(
            id: "_#{Metanorma::Utils.random_uuid}",
            obligation: section_obligation(node),
          )
          type = definitions_type(node)
          definitions.type = type if type
          definitions.title = title_element(
            title || definitions_label(type) || node
          )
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

        # The OGC symbols_cleanup sorts a definitions list by its symbol key
        # (case-insensitively, punctuation after the letter, digits last).
        def definition_list_block(parent, node, path)
          return super unless @in_definitions

          items = Array(node.items).sort_by do |item|
            term = definition_item_term(item)
            key = symbol_key(term)
            [key.downcase, key, term.to_s]
          end
          ordered = node.dup
          ordered.items = items
          super(parent, ordered, path)
        end

        def definition_item_term(item)
          terms = Array(item.terms)
          terms = [item.term] if terms.empty?
          terms.first.to_s
        end

        def symbol_key(term)
          term.to_s
            .gsub(/[\[\]{}<>()]/, "").gsub(/\s/m, "")
            .gsub(/[[:punct:]]|[_^]/, ":\\0").delete("`")
        end

        # Term references anywhere in the document resolve against every
        # term entry, including entries defined later in the document (the
        # legacy lookup reads the whole document). Register the designations
        # and reserve the anchors before the body is built.
        def register_document_terms(body)
          @preterm_anchors = {}.compare_by_identity
          sections = []
          collect_sections(body, sections)
          sections.each do |section|
            next unless terms_title?(section) && !definitions_title?(section)

            register_terms_in(section)
          end
        end

        # Every term entry under a terms section: direct term headings and
        # the term headings of a terms subsection alike.
        def register_terms_in(node)
          Array(node.children).each do |child|
            next unless child.is_a?(CORE::SectionElement)
            next if definitions_title?(child)

            if terms_title?(child) ||
                Array(child.children).any? { |c| c.is_a?(CORE::SectionElement) }
              register_terms_in(child)
            else
              register_term(child)
            end
          end
        end

        def register_term(term_node)
          return if @preterm_anchors.key?(term_node)

          name = section_title(term_node)
          anchor = authored_anchor(term_node) || unique_anchor("term", name)
          @preterm_anchors[term_node] = anchor
          register_term_designation(name, anchor, designation: name)
        end

        def collect_sections(nodes, result)
          Array(nodes).each do |node|
            next unless node.is_a?(CORE::SectionElement)

            result << node
            collect_sections(node.children, result)
          end
        end

        def build_term(node, path)
          name = section_title(node)
          anchor = @preterm_anchors[node] if @preterm_anchors
          anchor ||= authored_anchor(node) || unique_anchor("term", name)
          term = T::Term.new(id: "_#{Metanorma::Utils.random_uuid}",
                             anchor: anchor)
          register_term_designation(name, anchor, designation: name)
          add_term_body(term, node, path, name)
          term
        end

        def preferred_designation(name)
          plain_designation(name)
        end

        def plain_designation(value)
          text = with_smartquotes_state { smart_text(value.to_s) }
          T::Designation.new(
            expression: T::TermExpression.new(
              name: [T::TermNameElement.new(text: [text])],
            ),
          )
        end

        # The Metanorma term designation macros `preferred:[...]`,
        # `alt:[...]`, `admitted:[...]` and `deprecated:[...]`: the CoreModel
        # carries them as a paragraph of typed TermElements whose own
        # format_type names the designation status.
        def term_designation_paragraph?(node)
          return false unless node.is_a?(CORE::ParagraphBlock)

          children = Array(node.children).reject do |child|
            child.is_a?(CORE::TextContent) && child.text.to_s.strip.empty?
          end
          return false if children.empty?

          children.all? do |child|
            child.is_a?(CORE::TermElement) &&
              term_designation_format?(child.format_type.to_s)
          end
        end

        def term_designation_format?(format)
          %w[preferred alt admitted deprecated].include?(format)
        end

        def collect_term_designations(paragraph, preferred, admitted,
                                      deprecates)
          Array(paragraph.children).each do |child|
            next unless child.is_a?(CORE::TermElement)

            designation = plain_designation(child.content.to_s)
            case child.format_type.to_s
            when "preferred" then preferred << designation
            when "alt", "admitted" then admitted << designation
            when "deprecated" then deprecates << designation
            end
          end
        end

        # The term's children are assigned by their model slots; the term
        # mapping orders them (preferred, admitted, deprecates, definition,
        # termnote, termexample, source) as the legacy cleanup does.
        def add_term_body(term, node, path, name)
          direct = []
          definitions = []
          notes = []
          examples = []
          sources = []
          preferred = []
          admitted = []
          deprecates = []
          flush = lambda do
            next if direct.empty?

            definitions << T::TermDefinition.new(
              id: "_#{Metanorma::Utils.random_uuid}",
              verbalexpression: direct_verbal_expression(direct, path),
            )
            direct = []
          end
          Array(node.children).each_with_index do |child, index|
            next if comment?(child)

            at = "#{path}/children/#{index}"
            if term_designation_paragraph?(child)
              collect_term_designations(child, preferred, admitted, deprecates)
            elsif term_source_block?(child)
              flush.call
              source = build_term_source(child, at)
              sources << source if source
            elsif term_note_block?(child)
              flush.call
              notes << build_term_note(child, at)
            elsif term_example_block?(child)
              flush.call
              examples << build_term_example(child, at)
            elsif definition_open_block?(child)
              flush.call
              definitions << build_term_definition(child, at)
            else
              direct << child
            end
          end
          flush.call
          preferred = [preferred_designation(name)] if preferred.empty?
          term.preferred = preferred
          term.admitted = admitted unless admitted.empty?
          term.deprecates = deprecates unless deprecates.empty?
          term.definition = definitions unless definitions.empty?
          term.note = notes unless notes.empty?
          term.example = examples unless examples.empty?
          term.source = sources unless sources.empty?
        end

        # The direct blocks of a term entry (the legacy
        # generate_termdefinitions wraps them all in one definition).
        def direct_verbal_expression(blocks, path)
          verbal = T::VerbalExpression.new(
            id: "_#{Metanorma::Utils.random_uuid}",
          )
          blocks.each_with_index do |child, index|
            block(verbal, child, "#{path}/definition/#{index}")
          end
          verbal
        end

        def definition_open_block?(node)
          node.is_a?(CORE::OpenBlock) &&
            node.block_semantic_type.to_s == ".definition"
        end

        def term_source_block?(node)
          return false unless node.is_a?(CORE::ParagraphBlock)

          children = Array(node.children).reject do |c|
            c.is_a?(CORE::TextContent) && c.text.to_s.strip.empty?
          end
          children.first.is_a?(CORE::CrossReferenceElement)
        end

        def add_term_source(target, node, path)
          source = build_term_source(node, path)
          append(target, "source", source) if source
        end

        # The legacy termsource(): the cross reference's target and locality
        # as the origin, the status (identical/modified) and the source type
        # (authoritative).
        def build_term_source(node, path)
          children = Array(node.children).reject do |c|
            c.is_a?(CORE::TextContent) && c.text.to_s.strip.empty?
          end
          target, content = term_source_reference(children.first)
          return nil unless target

          citeas = bibitem_citeas(target)
          origin = ::Metanorma::Document::Components::ReferenceElements::Citation.new(
            bibitemid: target,
            type: "inline",
            citeas: citeas,
          )
          localities = term_source_localities(children.first, content)
          origin.locality_stack = localities unless localities.empty?
          display = term_source_display_text(content)
          origin.display_text = display if display
          source = T::TermSource.new(
            status: term_source_status(children),
            type: "authoritative",
            origin: origin,
          )
          modification = term_source_modification(children, path)
          source.modification = modification if modification
          source
        end

        # The reference display text the legacy origin cleanup leaves after
        # the locality is read, as the origin's display-text.
        def term_source_display_text(content)
          text = content.to_s
          return nil if text.empty?

          remainder = ::Metanorma::Document::Builder::Locality.parse(text).text
          return nil if remainder.empty?

          display = C::Inline::DisplayTextElement.new
          with_smartquotes_state do
            append(display, "#text", smart_text(remainder))
          end
          display
        end

        def term_source_reference(first)
          return nil unless first.is_a?(CORE::CrossReferenceElement)

          [first.target.to_s, first.content.to_s]
        end

        # The locality of a term source: the citation arguments Ceradoc
        # parsed from the cross reference, else the locality grammar of the
        # reference display text the CoreModel carries.
        def term_source_localities(first, content)
          args = first.is_a?(CORE::CrossReferenceElement) ?
            Array(first.reference_args) : []
          unless args.empty?
            stack = ::Metanorma::Document::Relaton::LocalityStack.new
            args.each do |arg|
              locality = ::Metanorma::Document::Relaton::BibItemLocality.new(
                type: arg.name.to_s,
              )
              locality.reference_from = arg.value.to_s
              stack.locality << locality
            end
            return [stack]
          end
          ::Metanorma::Document::Builder::Locality.parse(content.to_s).stacks
        end

        def term_source_status(children)
          term_source_modification_children(children).empty? ?
            "identical" : "modified"
        end

        def term_source_modification(children, path)
          rest = term_source_modification_children(children)
          return nil if rest.empty?

          modification = ::Metanorma::Document::Components::ReferenceElements::SourceModification.new
          modification.p = [paragraph(CORE::ParagraphBlock.new(children: rest),
                                     "#{path}/modification", authored: false)]
          modification
        end

        # The modification text after the source cross reference as typed
        # CoreModel inline children, with the separator comma the legacy
        # text cleanup strips removed.
        def term_source_modification_children(children)
          rest = children[1..].to_a.dup
          rest.each_index do |index|
            child = rest[index]
            break unless child.is_a?(CORE::TextContent)

            text = child.text.to_s.sub(/\A[,\s]+/, "")
            if text.empty?
              rest[index] = nil
              next
            end

            replacement = CORE::TextContent.new(text: text)
            replacement.source_line = child.source_line if child.source_line
            rest[index] = replacement
            break
          end
          rest.compact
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

        def term_example_block?(node)
          return false unless node.is_a?(CORE::ParagraphBlock) ||
            node.is_a?(CORE::ExampleBlock)

          node.attr("style").to_s.strip == "example"
        end

        def build_term_example(node, path)
          example = T::TermExample.new(id: id(node, path))
          if node.is_a?(CORE::ParagraphBlock)
            append(example, "p",
                   paragraph(node, "#{path}/p", authored: false))
            return example
          end
          children = Array(node.children)
          if children.empty? || children.all? { |c| inline_child?(c) }
            append(example, "p",
                   paragraph(node, "#{path}/p", authored: false))
          else
            children.each_with_index do |child, index|
              block(example, child, "#{path}/#{index}")
            end
          end
          example
        end

        def build_term_definition(node, path)
          definition = T::TermDefinition.new(
            id: "_#{Metanorma::Utils.random_uuid}",
          )
          verbal = T::VerbalExpression.new(
            id: "_#{Metanorma::Utils.random_uuid}",
          )
          blocks = if definition_open_block?(node)
                     Array(node.children).reject do |c|
                       component_block?(c) || term_source_block?(c)
                     end
                   else
                     [node]
                   end
          blocks.each_with_index do |child, index|
            block(verbal, child, "#{path}/blocks/#{index}")
          end
          definition.verbalexpression = verbal
          if definition_open_block?(node)
            sources = Array(node.children).select { |c| term_source_block?(c) }
              .each_with_index.filter_map do |child, index|
                build_term_source(child, "#{path}/source/#{index}")
              end
            definition.source = sources unless sources.empty?
          end
          definition
        end

        # ---- bibliography --------------------------------------------------

        def bibliography
          @bibliography ||=
            ::Metanorma::Document::Builder::Bibliography.new(@converter, @node)
        end

        # Resolve every bibliography entry before the body is built: an
        # in-text citation (`<<anchor>>`) resolves to its bibitem's
        # rendered identifier, and a term source reads its cited item's
        # identifier (the legacy cleanup's xref resolution).
        def prefetch_bibliography(body)
          @resolved_entries = {}
          @bibitems = {}
          @structured_bibitems = {}.compare_by_identity
          each_bibliography_entry(body, "document") do |entry, at|
            if structured_bibitem_section?(entry)
              resolve_structured_bibitem(entry)
            else
              resolve_entry(entry, entry.anchor_name || id(entry, at))
            end
          end
        end

        # Every bibliography entry in the body, including the entry nodes a
        # bibliography-style section carries among its prose blocks.
        def each_bibliography_entry(nodes, path, &block)
          Array(nodes).each_with_index do |node, index|
            at = "#{path}/#{index}"
            case node
            when CORE::Bibliography
              Array(node.entries).each_with_index do |entry, i|
                block.call(entry, "#{at}/entries/#{i}")
              end
              each_bibliography_entry(node.children, "#{at}/children", &block)
            when CORE::BibliographyEntry
              block.call(node, at)
            when CORE::SectionElement
              if structured_bibitem_section?(node)
                block.call(node, at)
              else
                each_bibliography_entry(node.children, "#{at}/children", &block)
              end
            when CORE::Block
              each_bibliography_entry(node.children, "#{at}/children", &block)
            end
          end
        end

        def structured_bibitem_section?(node)
          node.is_a?(CORE::SectionElement) &&
            %w[%bibitem bibitem].include?(section_attr(node, "style").to_s)
        end

        def resolve_structured_bibitem(section)
          @structured_bibitems ||= {}.compare_by_identity
          @structured_bibitems[section] ||= begin
            item = bibliography.resolve_structured_section(section)
            anchor = item.anchor.to_s
            unless anchor.empty?
              @resolved_entries[anchor] ||= item if @resolved_entries
              @bibitems[anchor] = item if @bibitems
              track_refid(anchor)
            end
            item
          end
        end

        def add_bibliography(root, node, path)
          normative = bibliography_normative?(node)
          container = if root.is_a?(S::AnnexSection) ||
              root.is_a?(S::ClauseSection)
                        root
                      else
                        root.bibliography ||= S::BibliographySection.new
                        root.bibliography
                      end
          container.references ||= []
          section = S::StandardReferencesSection.new(
            id: "_#{Metanorma::Utils.random_uuid}",
            normative: normative,
            obligation: "informative",
          )
          section.title = title_element(
            document_label(normative ? "normref" : "bibliography") || node,
          )
          if node.is_a?(CORE::Bibliography)
            section.references = Array(node.entries).each_with_index.map do |entry, i|
              track_refid(entry.anchor_name)
              resolve_entry(entry, entry.anchor_name || id(entry, "#{path}/#{i}"))
            end
            add_normative_preface(section) if normative
            Array(node.children).each_with_index do |child, i|
              next if comment?(child)

              if structured_bibitem_section?(child)
                append(section, "bibitem",
                       resolve_structured_bibitem(child))
              end
            end
          else
            has_boilerplate = add_bibliography_section_content(section, node,
                                                               path)
            add_normative_preface(section) if normative && !has_boilerplate
          end
          append(container, "references", section)
        end

        # OGC bibliography sections whose source is a `[bibliography]` section
        # with prose around the entries: a title naming a bibliography is the
        # informative references section; anything else is the normative
        # references section.
        def bibliography_normative?(node)
          title = normalized_title(section_title(node))
          return false if title.include?("bibliography")
          return false if title.start_with?("informative")

          true
        end

        def add_bibliography_section_content(section, node, path)
          has_boilerplate = false
          Array(node.children).each_with_index do |child, index|
            next if comment?(child)

            at = "#{path}/children/#{index}"
            if structured_bibitem_section?(child)
              append(section, "bibitem", resolve_structured_bibitem(child))
            elsif child.is_a?(CORE::BibliographyEntry)
              track_refid(child.anchor_name)
              append(section, "bibitem",
                     resolve_entry(child,
                                   child.anchor_name || id(child, at)))
            elsif child.is_a?(CORE::Bibliography)
              Array(child.entries).each_with_index do |entry, i|
                track_refid(entry.anchor_name)
                append(section, "bibitem",
                       resolve_entry(entry,
                                     entry.anchor_name || id(entry, "#{at}/#{i}")))
              end
            elsif boilerplate_note?(child)
              has_boilerplate = true
              unwrap_boilerplate_note(section, child, at)
            else
              block(section, child, at)
            end
          end
          has_boilerplate
        end

        # A `[NOTE,type=boilerplate]` block in a references section: the
        # legacy norm_ref_preface unwraps it to its paragraphs and does not
        # insert the default references preface.
        def boilerplate_note?(node)
          node.is_a?(CORE::AnnotationBlock) &&
            (node.attr("type").to_s == "boilerplate" ||
              node.annotation_type.to_s == "boilerplate")
        end

        def unwrap_boilerplate_note(section, node, path)
          children = Array(node.children)
          if children.empty?
            text = node.content.to_s
            return if text.strip.empty?

            append(section, "p",
                   paragraph(CORE::ParagraphBlock.new(content: text), path))
            return
          end
          children.each_with_index do |child, index|
            at = "#{path}/#{index}"
            if child.is_a?(CORE::ParagraphBlock)
              append(section, "p", paragraph(child, at))
            else
              block(section, child, at)
            end
          end
        end

        def resolve_entry(entry, anchor)
          key = entry.anchor_name.to_s
          cached = @resolved_entries && @resolved_entries[key]
          return cached if cached

          item = bibliography.resolve(entry)
          item.extend(::Metanorma::Document::ReferenceAnchor)
          item.anchor = entry.anchor_name.to_s unless entry.anchor_name.to_s.empty?
          item.id = "_#{Metanorma::Utils.random_uuid}"
          if @resolved_entries && entry.anchor_name
            @resolved_entries[key] = item
            @bibitems[key] = item
          end
          item
        end

        # A cross reference to a bibliography anchor is the citation eref.
        def reference_citation(target)
          bibitem_citeas(target)
        end

        # The legacy format_ref/docid_prefix: a typed docidentifier whose
        # content does not already lead with its type gets the type prefixed
        # ("OGC 17-014r7"); spaces are non-breaking.
        DOCID_PREFIX_OMIT = %w[
          ISO IEC IEV ITU W3C BIPM NIST BSI CEN EASC csd metanorma
          repository metanorma-ordinal author-date title biblio-tag-display
        ].freeze

        def bibitem_citeas(target)
          item = @bibitems && @bibitems[target.to_s]
          return nil unless item

          formatted_citeas_identifier(citeas_identifier(item))
        end

        def add_normative_preface(references)
          empty = Array(references.references).empty? &&
            Array(references.subsections).empty?
          label = document_label(empty ? "norm_empty_pref" : "norm_with_refs_pref")
          return if label.nil? || label.empty?

          append(references, "p",
                 paragraph(CORE::ParagraphBlock.new(content: label),
                           "document/references/preface"))
        end

        # OGC Cleanup#sort_biblio / #biblio_reorder: the informative
        # bibliography is sorted (OGC first, then other standards, then
        # other references) and its metanorma numeric identifiers renumbered.
        def sort_bibliography(root)
          sections = Array(root.bibliography&.references).dup
          Array(root.annex).each do |annex|
            collect_annex_bibliography_sections(annex, sections)
          end
          sections.each do |references|
            next if references.normative

            items = Array(references.references)
            next if items.size < 2

            references.references = items.sort_by { |item| ogc_biblio_key(item) }
            renumber_section_bibliography(references.references)
          end
        end

        def collect_annex_bibliography_sections(node, out)
          return if node.nil?

          out.concat(Array(node.references))
          Array(node.clause).each do |child|
            collect_annex_bibliography_sections(child, out)
          end
        end

        # Renumber one references section's items. Named apart from the
        # document-wide renumber_bibliography cleanup the shared builder
        # runs after build_body.
        def renumber_section_bibliography(items)
          counter = 0
          items.each do |item|
            counter += 1
            identifier = Array(item.docidentifier).find do |docid|
              docid.type == "metanorma" && /\A\[\d+\]\z/.match?(docid.content.to_s)
            end
            identifier.content = "[#{counter}]" if identifier
          end
        end

        def ogc_biblio_key(item)
          pubclass = ogc_pub_class(item)
          ids = ogc_biblio_ids(item)
          title = ogc_title_key(item)
          sortkey3 = pubclass == 3 ? ogc_author_key(item) : ogc_title_key(item)
          num = ids[:num].nil? ? ids[:abbrid].to_s :
            format("%09d", ids[:num].to_i)
          "#{pubclass} :: #{ids[:type]} :: #{sortkey3} :: #{num} :: " \
            "#{format('%09d', ids[:partid])} :: #{ids[:id]} :: #{title}"
        end

        # The publisher class: OGC (rank 1), another standards body (rank 2),
        # anything else (rank 3).
        def ogc_pub_class(item)
          publishers = Array(item.contributor).select do |contributor|
            Array(contributor.role).any? { |role| role.type.to_s == "publisher" }
          end
          orgs = publishers.filter_map(&:organization)
          return 1 if orgs.any? { |org| ogc_org?(org) }
          return 2 if ogc_standards_reference?(item)

          3
        end

        def ogc_org?(organization)
          name = Array(organization.name).map(&:content).compact.first.to_s
          abbr = organization.abbreviation&.content.to_s
          abbr.casecmp("OGC").zero? ||
            name.casecmp("Open Geospatial Consortium").zero?
        end

        OGC_SKIP_DOCID_TYPES = %w[DOI ISSN ISBN metanorma].freeze

        def ogc_standards_reference?(item)
          Array(item.docidentifier).any? do |docid|
            type = docid.type.to_s
            !type.empty? && !OGC_SKIP_DOCID_TYPES.include?(type)
          end
        end

        def ogc_biblio_ids(item)
          identifiers = Array(item.docidentifier)
          docid = identifiers.find { |d| d.primary } ||
            identifiers.find do |d|
              type = d.type.to_s
              !type.empty? && !OGC_SKIP_DOCID_TYPES.include?(type)
            end || identifiers.first
          metaid = identifiers.find { |d| d.type.to_s == "metanorma" }&.content.to_s
          text = docid&.content.to_s
          match = /\d-(?<partid>\d+)/.match(text)
          num = item.docnumber.to_s
          { id: text, num: (num.empty? ? nil : num),
            abbrid: /\A\[\d+\]\z/.match?(metaid) ? metaid : nil,
            partid: match ? match[:partid].to_i : 0,
            type: docid&.type }
        end

        def ogc_title_key(item)
          title = Array(item.title).find { |t| t.type.to_s == "main" } ||
            Array(item.title).first || item.formattedref
          title&.content.to_s.sub(/\A(OGC|Open Geospatial Consortium)\b/, "")
        end

        def ogc_author_key(item)
          cite = ::Relaton::Render::General.new
            .render_all("<references>#{item.to_xml}</references>")
          cite[:author].to_s
        rescue StandardError
          ""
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
          anchor = node.id.to_s
          clause.anchor = anchor unless anchor.empty?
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
