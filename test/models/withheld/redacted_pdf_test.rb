require "test_helper"

module Withheld
  class RedactedPdfTest < ActiveSupport::TestCase
    SOURCE = "/documents/settlement.pdf"
    RECT = { x: 0.25, y: 0.3, width: 0.5, height: 0.2 }

    setup { @directory = Dir.mktmpdir }
    teardown { FileUtils.remove_entry(@directory) }

    test "write rebuilds the PDF from page images and verifies the redacted pages are black" do
      Tesseract.expects(:available?).returns(false)
      expect_source_pages(2)
      expect_run("pdfinfo", output, output: "Pages:          2\n")
      expect_render(output, 1, ppm("\0"))
      Open3.expects(:capture3).with("pdftoppm", "-cropbox", "-r", "200", "-f", "2", "-l", "2", output, binmode: true).never

      RedactedPdf.new(SOURCE, [ [ RECT ], [] ]).write(output)

      assert File.binread(output, 5).start_with?("%PDF-")
    end

    test "write hands the painted page images to Tesseract when it is available" do
      Tesseract.expects(:available?).returns(true)
      expect_source_pages(2)
      painted = PageImage.from_ppm(ppm("\xFF")).tap { |image| image.fill(**RECT, padding: RedactedPdf::PADDING) }.to_png
      Tesseract.any_instance.expects(:write_pdf).with do |paths, dpi:, output_path:|
        dpi == 200 && output_path == output && paths.map { |path| File.binread(path) } == [ painted, PageImage.from_ppm(ppm("\xFF")).to_png ]
      end
      expect_run("pdfinfo", output, output: "Pages:          2\n")
      expect_render(output, 1, ppm("\0"))

      RedactedPdf.new(SOURCE, [ [ RECT ], [] ]).write(output)
    end

    test "write raises when the output does not match what was asked for" do
      {
        "uncovered redaction" => [ "Pages:          2\n", ppm("\xFF") ],
        "wrong page count" => [ "Pages:          1\n", nil ]
      }.each do |name, (info, render)|
        Tesseract.expects(:available?).returns(false)
        expect_source_pages(2)
        Open3.stubs(:capture3).with("pdfinfo", output, binmode: true).returns([ info, "", stub(success?: true) ])
        expect_render(output, 1, render) if render

        assert_raises(VerificationError, name) { RedactedPdf.new(SOURCE, [ [ RECT ], [] ]).write(output) }
      end
    end

    private

    def output
      File.join(@directory, "redacted.pdf")
    end

    def ppm(byte)
      "P6\n40 20\n255\n".b + (byte.b * 2400)
    end

    def expect_source_pages(count)
      (1..count).each { |number| expect_render(SOURCE, number, ppm("\xFF")) }
    end

    def expect_render(path, number, data)
      expect_run("pdftoppm", "-cropbox", "-r", "200", "-f", number.to_s, "-l", number.to_s, path, output: data)
    end

    def expect_run(*command, output:)
      Open3.expects(:capture3).with(*command, binmode: true).returns([ output.b, "", stub(success?: true) ])
    end
  end
end
