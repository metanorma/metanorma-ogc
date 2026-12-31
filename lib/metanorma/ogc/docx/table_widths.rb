# frozen_string_literal: true

module Metanorma
  module Ogc
    module Docx
      # ISO shares a table's width by the longest text of each column, in a
      # fixed layout. A column of short words next to long sentences then gets
      # too narrow, and Word breaks its words. Widen such a column to its
      # longest word and take the space from the others, as Word did when it
      # laid out the old .doc.
      class TableWidths
        CELL_MARGINS = 230
        # Average advance of a bold 10 pt letter, in twips.
        LETTER = 125
        # Words can break at these characters. A longer word is a URL or an
        # identifier, which no column can be asked to hold.
        BREAKS = %r{[\s/\-–—]+}
        MAX_LETTERS = 18

        # Write the widths into the table's grid and its cells.
        def self.write(table, widths)
          model = Uniword::Wordprocessingml
          table.grid = model::TableGrid.new(
            columns: widths.map { |width| model::GridCol.new(width:) },
          )
          table.rows.each do |row|
            row.cells.zip(widths) { |cell, width| write_cell(cell, width) }
          end
        end

        def self.write_cell(cell, width)
          cell.properties ||= Uniword::Wordprocessingml::TableCellProperties.new
          cell.properties.cell_width =
            Uniword::Properties::CellWidth.new(w: width, type: "dxa")
        end
        private_class_method :write_cell

        def initialize(table, widths)
          @table = table
          @widths = widths
        end

        def twips
          needs = minimums
          return @widths if @widths.zip(needs).all? { |w, need| w >= need }

          needs.sum > @widths.sum ? squeeze(needs) : fit(needs)
        end

        private

        # The words of all columns do not fit side by side, or only just.
        def squeeze(needs)
          total = @widths.sum
          round_up(needs.map { |need| need * total / needs.sum }, needs)
        end

        # The columns that are wide enough share what the others leave, in
        # proportion to the space they have beyond their own longest word.
        def fit(needs)
          spare = @widths.zip(needs).map { |width, need| [width - need, 0].max }
          round_up(needs.zip(shares(spare, needs)).map(&:sum), spare)
        end

        def shares(spare, needs)
          extra = @widths.sum - needs.sum
          spare.map { |room| extra * room / spare.sum }
        end

        # The column with the most space takes what rounding down left over.
        def round_up(fitted, spare)
          fitted[spare.index(spare.max)] += @widths.sum - fitted.sum
          fitted
        end

        # Twips each column needs for its longest word. A cell that spans
        # columns does not count.
        def minimums
          letters = Array.new(@widths.size, 0)
          @table.rows.each do |row|
            each_single_cell(row) do |cell, column|
              letters[column] = [letters[column].to_i, longest_word(cell)].max
            end
          end
          letters.map { |n| CELL_MARGINS + (n * LETTER) }
        end

        def each_single_cell(row)
          column = 0
          row.cells.each do |cell|
            span = [cell.properties&.grid_span&.value.to_i, 1].max
            yield cell, column if span == 1
            column += span
          end
        end

        def longest_word(cell)
          words = cell.paragraphs.flat_map { |para| words(para) }
          words.map(&:length).max.to_i.clamp(1, MAX_LETTERS)
        end

        # The text of a paragraph leaves out its links.
        def words(para)
          links = para.hyperlinks.map { |link| link.runs.map(&:text).join }
          [para.text.to_s, *links].flat_map { |text| text.split(BREAKS) }
        end
      end
    end
  end
end
