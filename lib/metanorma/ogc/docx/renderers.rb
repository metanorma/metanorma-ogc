# frozen_string_literal: true

module Metanorma
  module Ogc
    module Docx
      # The preface sections in the order of the presentation XML.
      module PrefaceOrder
        private

        def each_section(preface)
          sections = section_queues(preface)
          Array(preface.element_order).each do |entry|
            next unless entry.element?

            type = entry.name.to_s
            section = sections[type]&.shift
            yield type, section if section && !toc_clause?(section)
          end
        end

        # ISO maps <clause> to both clause and content. Use only the typed
        # clauses so nested headings and their bookmarks render exactly once.
        def section_queues(preface)
          {
            "abstract" => [preface.abstract],
            "foreword" => Array(preface.foreword).dup,
            "introduction" => [preface.introduction],
            "clause" => Array(preface.clause).dup,
          }
        end
      end

      class Contents < Metanorma::Iso::Docx::TocBuilder
        include PrefaceOrder

        def initialize(*, levels:)
          super(*)
          @levels = levels
        end

        def render_lists(lists, doc)
          lists.each do |title, entries|
            next if entries.empty?

            heading = Uniword::Builder::ParagraphBuilder.new
            heading.style = @resolver.paragraph_style(:contents_title)
            heading << title
            doc << heading
            entries.each do |id, text|
              entry = TocEntry.new(source: text, level: 1,
                                   bookmark_name: @context.bookmark_name(id))
              render_toc_entry(entry, doc)
            end
          end
        end

        private

        def collect_entries(model)
          super.select { |entry| entry.level <= @levels }
        end

        # ISO has no abstract and lists its foreword first.
        def add_preface_entries(entries, preface)
          each_section(preface) do |_type, section|
            add_clause_entries(entries, section, 1)
          end
        end

        # OGC also lists the clauses of an annex, unlike ISO.
        def add_annex_entry(entries, annex)
          super
          section_children(annex).each do |clause|
            add_clause_entries(entries, clause, 2)
          end
        end

        # When Word updates the contents it must find the same levels.
        def instr_text_run(text)
          return super unless text == TOC_FIELD_INSTRUCTION

          super(" TOC \\o \"1-#{@levels}\" \\h \\z \\t \"ANNEX,1\" ")
        end

        def render_toc_heading_source(node, sink)
          return sink << node if node.is_a?(String)

          variant = toc_variant_title(node)
          return super unless variant

          @inline.with_heading_annotations_suppressed do
            @inline.render(variant, sink)
          end
        end
      end

      class Table < Metanorma::Iso::Docx::Renderers::TableRenderer
        def initialize(tests:, **)
          super(**)
          @tests = tests
        end

        # The Word template leaves an empty line under a table. It also keeps
        # two tables in a row apart, which Word would join.
        def render(table, doc)
          super
          nested = doc.is_a?(Metanorma::Iso::Docx::Renderers::TableCellElement::CellTarget)
          doc << Uniword::Builder::ParagraphBuilder.new unless nested
        end

        def build_table_sections(table, builder)
          super
          return unless table.class_attr == "modspec"

          rows = builder.model.rows
          anchor_table(table, rows)
          center(rows.first) if rows.any?
          shade_rows(rows, @tests.include?(table.id))
        end

        private

        def apply_cell_widths(table, widths)
          widths = TableWidths.new(table, widths).twips
          table.grid.columns.zip(widths) { |column, w| column.width = w }
          super
        end

        def anchor_table(table, rows)
          first = rows.first&.cells&.first
          paragraph = first&.paragraphs&.first
          anchor_paragraph(table, paragraph) if paragraph
        end

        def center(row)
          row.cells.flat_map(&:paragraphs).each do |para|
            para.properties ||= Uniword::Wordprocessingml::ParagraphProperties.new
            para.properties.alignment =
              Uniword::Properties::Alignment.new(value: "center")
          end
        end

        def shade_rows(rows, test)
          return if rows.empty?

          shade(rows.first, test ? "C9C9C9" : "A5A5A5")
          return if test

          rows.drop(1).each_slice(2) { |_, row| shade(row, "C9C9C9") if row }
        end

        def shade(row, fill)
          row.cells.each do |cell|
            cell.properties ||= Uniword::Wordprocessingml::TableCellProperties.new
            cell.properties.shading = Uniword::Properties::Shading.new(
              pattern: "clear", fill: fill,
            )
          end
        end
      end

      # A definition list is a table without lines, unless it is the key of a
      # formula or figure. Its first column is as wide as the terms need, not
      # half of the page.
      class DefinitionList < Metanorma::Iso::Docx::Renderers::DefinitionListRenderer
        private

        def render_general(list, doc)
          render_symbol_table(list, doc)
        end

        def render_symbol_table(list, doc)
          return if Array(list.dt).empty?

          super
          total = @context.text_width
          first = term_width(list).clamp(total / 10, total * 2 / 5)
          TableWidths.write(doc.model.tables.last, [first, total - first])
        end

        def term_width(list)
          letters = Array(list.dt).map { |dt| collect_all_text(dt).strip.size }
          TableWidths::CELL_MARGINS + (letters.max.to_i * TableWidths::LETTER)
        end
      end

      # The cover's statements. The legal one stands in a box.
      class Boilerplate < Metanorma::Docx::BoilerplateRenderer
        # Points between the text and each side of the box.
        BOX_SPACE = { top: 1, bottom: 1, left: 4, right: 4 }.freeze

        def initialize(boxed:, **)
          super(**)
          @boxed = boxed
        end

        def render(boilerplate, doc)
          @legal = @boxed ? Array(boilerplate.legal_statement) : []
          super
        end

        private

        def render_section(section, doc)
          return super unless @legal.any? { |legal| legal.equal?(section) }

          paragraphs = doc.model.body.paragraphs
          first = paragraphs.size
          super
          paragraphs.drop(first).each { |para| box(para) }
        end

        # Word joins the borders of paragraphs that follow each other.
        def box(para)
          para.properties ||= Uniword::Wordprocessingml::ParagraphProperties.new
          sides = BOX_SPACE.transform_values do |space|
            Uniword::Properties::Border.new(style: "single", size: 4,
                                            space:, color: "auto")
          end
          para.properties.borders = Uniword::Properties::Borders.new(**sides)
        end
      end

      class Term < Metanorma::Iso::Docx::Renderers::TermRenderer
        private

        # OGC marks deprecated terms with a trailing label in fmt-deprecates.
        def deprecated_prefix(designation)
          return if collect_all_text(designation).strip.end_with?("DEPRECATED")

          super
        end
      end
    end
  end
end
