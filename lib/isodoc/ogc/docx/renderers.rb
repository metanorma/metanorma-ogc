# frozen_string_literal: true

module IsoDoc
  module Ogc
    module Docx
      class Contents < IsoDoc::Iso::Docx::TocBuilder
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

        def render_toc_heading_source(node, sink)
          return sink << node if node.is_a?(String)

          variant = toc_variant_title(node)
          return super unless variant

          @inline.with_heading_annotations_suppressed do
            @inline.render(variant, sink)
          end
        end
      end

      class Table < IsoDoc::Iso::Docx::Renderers::TableRenderer
        def initialize(tests:, **)
          super(**)
          @tests = tests
        end

        def build_table_sections(table, builder)
          super
          return unless table.class_attr == "modspec"

          rows = builder.model.rows
          anchor_table(table, rows)
          shade_rows(rows, @tests.include?(table.id))
        end

        private

        def anchor_table(table, rows)
          first = rows.first&.cells&.first
          paragraph = first&.paragraphs&.first
          anchor_paragraph(table, paragraph) if paragraph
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

      class Term < IsoDoc::Iso::Docx::Renderers::TermRenderer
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
