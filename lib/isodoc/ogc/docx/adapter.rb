# frozen_string_literal: true

require "isodoc/iso/docx"
require "metanorma/docx"
require_relative "cover"
require_relative "layout"
require_relative "styles"
require_relative "presentation"
require_relative "renderers"

module IsoDoc
  module Ogc
    module Docx
      # Use ISO's ordered model and body renderers with OGC's own front matter.
      class Adapter < IsoDoc::Iso::Docx::Adapter
        def convert(input, output)
          output = output.to_s
          unless /\.docx\z/i.match?(output)
            output = output.sub(/(?:\.doc)?\z/i, ".docx")
          end
          super
        end

        def convert_model(*)
          raise NotImplementedError, "OGC DOCX requires presentation XML"
        end

        private

        def parse_xml(source)
          @presentation = Presentation.new(source)
          @cover = @presentation.cover
          @style_mapping = Styles.new(@cover.white_paper?)
          super(@presentation.to_xml)
        end

        def create_document
          doc = Uniword::Builder::DocumentBuilder.new
          @style_mapping.apply(doc.model)
          doc
        end

        def build_registry
          super
          # ISO drops repeated terms introductions and the lists after them.
          # OGC keeps every block in presentation order.
          @registry.register(Metanorma::Iso::Document::Sections::IsoTermsSection,
                             new_renderer(IsoDoc::Iso::Docx::Renderers::ClauseRenderer))
          @registry.register(Metanorma::Iso::Document::Terms::IsoTerm,
                             new_renderer(Term))
          @registry.register(Metanorma::Document::Components::Tables::TableBlock,
                             new_renderer(Table, tests: @presentation.tests))
          @registry.register(Metanorma::Document::Components::Lists::UnorderedList,
                             new_renderer(Metanorma::Docx::Renderers::UnorderedListRenderer))
        end

        def visit_root(model, doc)
          layout = Layout.new(@resolver, @cover)
          @context.text_width = layout.text_width(:body)
          render_cover(model, doc)
          layout.insert_cover_section(doc)
          render_front(model, doc)
          layout.finish_front(doc)
          render_body(model, doc)
          layout.finish_body(doc)
        end

        def render_cover(model, doc)
          if model.annotation_container
            @comment_renderer.render(model.annotation_container,
                                     doc)
          end
          @cover.render(doc) do
            next unless model.boilerplate

            new_renderer(Metanorma::Docx::BoilerplateRenderer)
              .render(model.boilerplate, doc)
          end
        end

        def render_front(model, doc)
          contents = Contents.new(@resolver, @inline_renderer, @context)
          contents.render(model, doc)
          contents.render_lists(@presentation.lists, doc)
          new_renderer(Preface).render(model.preface, doc) if model.preface
        end

        def render_body(model, doc)
          visit_sections(model.sections, doc) if model.sections
          Array(model.annex).each { |a| dispatch(a, doc) }
          render_back_matter(model, doc)
        end

        def render_back_matter(model, doc)
          visit_bibliography(model.bibliography, doc) if model.bibliography
          @colophon_renderer.render(model.colophon, doc) if model.colophon
          @indexsect_renderer.render(model.indexsect, doc) if model.indexsect
        end

        # Custom properties and content controls belong to the ISO template.
        def apply_custom_properties(_model, _doc); end

        def apply_custom_xml(_doc); end
      end

      class Preface < IsoDoc::Iso::Docx::PrefaceRenderer
        def render(preface, doc)
          each_section(preface) do |type, section|
            if type == "clause"
              @walker.dispatch(section, doc)
            else
              render_titled_section(section, doc, :introduction)
            end
          end
        end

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
    end
  end
end
