require "open3"

module Withheld
  class Tesseract
    def self.available?
      !!system("tesseract", "--version", out: File::NULL, err: File::NULL)
    end

    def initialize(languages: Withheld.configuration.ocr_languages)
      @languages = languages
    end

    def words(image, dpi:)
      lines = {}
      run("stdin", "stdout", "--dpi", dpi.to_s, "-l", @languages, "tsv", stdin_data: image.to_png).force_encoding(Encoding::UTF_8).scrub.lines.filter_map do |row|
        level, _page, block, paragraph, line, _word, left, top, width, height, _confidence, text = row.chomp.split("\t", 12)
        next unless level == "5" && text.present?

        {
          text:,
          line: lines[[ block, paragraph, line ]] ||= lines.size,
          x: left.to_f / image.width,
          y: top.to_f / image.height,
          width: width.to_f / image.width,
          height: height.to_f / image.height
        }
      end
    end

    def write_pdf(image_paths, dpi:, output_path:)
      list = "#{output_path}.txt"
      File.write(list, image_paths.join("\n"))
      run(list, output_path.delete_suffix(".pdf"), "--dpi", dpi.to_s, "-l", @languages, "pdf")
    ensure
      File.delete(list) if list && File.exist?(list)
    end

    private

    def run(*arguments, **options)
      output, error, status = Open3.capture3("tesseract", *arguments, binmode: true, **options)
      raise Error, "tesseract failed: #{error.to_s.scrub.strip}" unless status.success?

      output
    end
  end
end
