# DOCX content check on an OGC sample

This records the shared converter only. OGC has since moved to its own adapter,
`IsoDoc::Ogc::Docx::Adapter`, for metanorma/metanorma#1930.

Result of `script/docx_content_check.rb` (metanorma/metanorma) on one OGC
sample, compiled with `Metanorma::Compile` to presentation XML and `:docx`
(the shared `Metanorma::Docx` converter). Follow-up of #2118 / PR #1101.

The sample is a hand-built OGC standard (abstract, preface, security,
submitters, scope, conformance, normative references, a term with its source,
a footnote, a table, an SVG figure, a stem formula with a "where" list, source
code, an example, a modspec requirement, an annex and a bibliography). It is
not committed: the repo has no OGC sample that exercises the converter
(`spec/assets/test.adoc` is only a title).

Command:

    bundle exec ruby script/docx_content_check.rb SAMPLE.presentation.xml SAMPLE.docx

Result: `FAIL` (exit 1).

| type | found/expected | missing |
|---|---|---|
| headings | 14/20 | 6 |
| paragraphs | 32/39 | 7 |
| tables | 1/2 | 1 |
| table_rows | 3/6 | 3 |
| table_cells | 6/11 | 5 |
| figures | 0/1 | 1 |
| images | 0/1 | 1 |
| footnotes | 1/1 | 0 |
| formulas | 1/1 | 0 |
| math | 1/1 | 0 |

One paragraph in the normative references section is out of order.

## What is lost

- headings (6): titles of the boilerplate clauses (copyright, license, legal,
  feedback), the keywords clause, the submitting-organizations clause and one
  depth-2 subclause title.
- paragraphs (7): the paragraphs of those boilerplate clauses, a term
  definition paragraph, the term's `[SOURCE: ...]` line, the formula "where"
  key paragraph and one rendered bibliography entry.
- tables, rows, cells: the modspec requirement table (1 table, 3 rows,
  5 cells).
- figures, images: the captioned SVG figure. This may come from the inline SVG
  in the sample (the compile also reported duplicate ids from it); it was not
  re-run with a PNG.

Footnotes, formulas and math are fully kept.
