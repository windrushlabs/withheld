require "open3"

module Withheld
  class Poppler
    def initialize(path)
      @path = path.to_s
    end

    def page_count
      run("pdfinfo", @path)[/^Pages:\s+(\d+)/, 1]&.to_i or raise Error, "Could not read the PDF's page count"
    end

    def render_page(number, dpi:)
      PageImage.from_ppm(run("pdftoppm", "-cropbox", "-r", dpi.to_s, "-f", number.to_s, "-l", number.to_s, @path))
    end

    # Word boxes are in points from the top-left of each page's crop box, the same
    # area and orientation #render_page draws. The page width and height that
    # pdftotext reports ignore rotation, so take page sizes from the rendered image.
    def words
      Nokogiri::HTML(run("pdftotext", "-cropbox", "-bbox-layout", @path, "-"), nil, "UTF-8").css("page").map do |page|
        page.css("line").each_with_index.flat_map do |line, index|
          line.css("word").filter_map do |word|
            left, top, right, bottom = %w[ xmin ymin xmax ymax ].map { |name| word[name].to_f }
            { text: word.text, line: index, x: left, y: top, width: right - left, height: bottom - top } if word.text.present?
          end
        end
      end
    end

    def pages_with_images
      run("pdfimages", "-list", @path).lines.drop(2).map(&:to_i).uniq
    end

    private

    def run(*command)
      output, error, status = Open3.capture3(*command, binmode: true)
      raise Error, "#{command.first} failed: #{error.to_s.scrub.strip}" unless status.success?

      output
    rescue Errno::ENOENT
      raise Error, "#{command.first} was not found. Withheld needs Poppler's command-line tools installed."
    end
  end
end
