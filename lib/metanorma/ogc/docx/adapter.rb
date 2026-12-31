# frozen_string_literal: true

require "tmpdir"
require "metanorma/iso/docx"
require "metanorma/docx"
require_relative "selectors"
require_relative "cover"
require_relative "layout"
require_relative "styles"
require_relative "image_files"
require_relative "image_sizes"
require_relative "presentation"
require_relative "table_widths"
require_relative "renderers"

module Metanorma
  module Ogc
    module Docx
      # Use ISO's ordered model and body renderers with OGC's own front matter.
      class Adapter < Metanorma::Iso::Docx::Adapter
        def convert(input, output)
          output = output.to_s
          unless /\.docx\z/i.match?(output)
            output = output.sub(/(?:\.doc)?\z/i, ".docx")
          end
          Dir.mktmpdir("ogc-docx") do |directory|
            @image_files = ImageFiles.new(directory)
            super(input, output)
          end
        ensure
          @presentation = nil
          @cover = nil
          @style_mapping = nil
          @image_files = nil
        end

        # The ISO adapter's #convert parses the XML and calls this. Called
        # on its own it has no XML to read the OGC cover from.
        def convert_model(model, output_path, **)
          unless @presentation
            raise NotImplementedError, "OGC DOCX requires presentation XML"
          end

          super
        end

        private

        def parse_xml(source)
          @presentation = Presentation.new(source, @image_files)
          @cover = @presentation.cover
          @style_mapping = Styles.new(@cover.white_paper?)
          super(@presentation.to_xml)
        end

        def create_document
          doc = Uniword::Builder::DocumentBuilder.new
          @style_mapping.apply(doc.model)
          doc
        end

        def build_internal_renderers
          super
          @definition_list_renderer = new_renderer(DefinitionList)
        end

        def build_registry
          super
          # ISO drops repeated terms introductions and the lists after them.
          # OGC keeps every block in presentation order.
          @registry.register(Metanorma::Iso::Document::Sections::IsoTermsSection,
                             new_renderer(Metanorma::Iso::Docx::Renderers::ClauseRenderer))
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

            new_renderer(Boilerplate, boxed: !@cover.white_paper?)
              .render(model.boilerplate, doc)
          end
        end

        def render_front(model, doc)
          contents = Contents.new(@resolver, @inline_renderer, @context,
                                  levels: @presentation.contents_levels)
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

      class Preface < Metanorma::Iso::Docx::PrefaceRenderer
        include PrefaceOrder

        # The abstract starts a page after the contents, and OGC's preface,
        # which is the foreword, always starts one.
        def render(preface, doc)
          first = true
          each_section(preface) do |type, section|
            doc.page_break if first || type == "foreword"
            first = false
            if type == "clause"
              @walker.dispatch(section, doc)
            else
              render_titled_section(section, doc, :introduction)
            end
          end
        end
      end
    end
  end
end
