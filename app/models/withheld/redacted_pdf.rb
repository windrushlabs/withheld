require "tmpdir"

module Withheld
  # Rebuilds a PDF from page images with the redactions painted into the pixels.
  # The output is assembled only from those painted images, so nothing from the
  # source file (text, metadata, bookmarks, attachments) can reach it. Keep it
  # that way: never copy text or objects from the source into the output.
  class RedactedPdf
    DPI = 200
    PADDING = 1.5 * DPI / 72

    def initialize(source_path, rects_by_page)
      @source = Poppler.new(source_path)
      @rects_by_page = rects_by_page
    end

    def write(output_path)
      Dir.mktmpdir("withheld") do |directory|
        images = @rects_by_page.each_with_index.map do |rects, index|
          image = @source.render_page(index + 1, dpi: DPI)
          rects.each { |rect| image.fill(**rect, padding: PADDING) }
          path = File.join(directory, format("page-%05d.png", index + 1))
          File.binwrite(path, image.to_png)
          [ path, image.width * 72.0 / DPI, image.height * 72.0 / DPI ]
        end

        if Tesseract.available?
          Tesseract.new.write_pdf(images.map(&:first), dpi: DPI, output_path:)
        else
          write_image_pdf(images, output_path)
        end
      end

      verify!(output_path)
    end

    private

    def write_image_pdf(images, output_path)
      Prawn::Document.generate(output_path, skip_page_creation: true, margin: 0) do |pdf|
        images.each do |path, width, height|
          pdf.start_new_page(size: [ width, height ], margin: 0)
          pdf.image path, at: [ 0, height ], width:, height:
        end
      end
    end

    def verify!(output_path)
      output = Poppler.new(output_path)
      page_count = output.page_count
      unless page_count == @rects_by_page.size
        raise VerificationError, "The redacted PDF has #{page_count} pages, expected #{@rects_by_page.size}"
      end

      @rects_by_page.each_with_index do |rects, index|
        next if rects.empty?

        image = output.render_page(index + 1, dpi: DPI)
        next if rects.all? { |rect| image.black?(**rect) }

        raise VerificationError, "A redaction on page #{index + 1} is not fully covered in the redacted PDF"
      end
    end
  end
end
