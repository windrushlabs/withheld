require "test_helper"

module Withheld
  class TesseractTest < ActiveSupport::TestCase
    TSV = <<~TSV.b
      level\tpage_num\tblock_num\tpar_num\tline_num\tword_num\tleft\ttop\twidth\theight\tconf\ttext
      1\t1\t0\t0\t0\t0\t0\t0\t200\t100\t-1\t
      2\t1\t1\t0\t0\t0\t10\t10\t150\t35\t-1\t
      3\t1\t1\t1\t0\t0\t10\t10\t150\t35\t-1\t
      4\t1\t1\t1\t1\t0\t10\t10\t150\t15\t-1\t
      5\t1\t1\t1\t1\t1\t10\t10\t50\t15\t96.48\tMarguerite
      5\t1\t1\t1\t1\t2\t70\t10\t90\t15\t95.12\tHallström
      4\t1\t1\t1\t2\t0\t20\t30\t60\t15\t-1\t
      5\t1\t1\t1\t2\t1\t20\t30\t40\t15\t91.07\t512-44-9087
      5\t1\t1\t1\t2\t2\t64\t30\t16\t15\t12.50\t\s
      2\t1\t2\t0\t0\t0\t100\t60\t50\t20\t-1\t
      3\t1\t2\t1\t0\t0\t100\t60\t50\t20\t-1\t
      4\t1\t2\t1\t1\t0\t100\t60\t50\t20\t-1\t
      5\t1\t2\t1\t1\t1\t100\t60\t50\t20\t90.00\tExhibit
    TSV

    test "words reads the recognized words of an image, relative to its size, with a line index per text line" do
      Withheld.configuration.stubs(:ocr_languages).returns("eng+swe")
      image = PageImage.new(width: 200, height: 100, pixels: "\xFF".b * 60_000)
      Open3.expects(:capture3)
        .with("tesseract", "stdin", "stdout", "--dpi", "300", "-l", "eng+swe", "tsv", binmode: true, stdin_data: image.to_png)
        .returns([ TSV, "", stub(success?: true) ])

      assert_equal [
        { text: "Marguerite", line: 0, x: 0.05, y: 0.1, width: 0.25, height: 0.15 },
        { text: "Hallström", line: 0, x: 0.35, y: 0.1, width: 0.45, height: 0.15 },
        { text: "512-44-9087", line: 1, x: 0.1, y: 0.3, width: 0.2, height: 0.15 },
        { text: "Exhibit", line: 2, x: 0.5, y: 0.6, width: 0.25, height: 0.2 }
      ], Tesseract.new.words(image, dpi: 300)
    end

    test "write_pdf builds a searchable PDF from a list of the image paths and removes the list" do
      Dir.mktmpdir do |directory|
        list = File.join(directory, "out.pdf.txt")
        Open3.expects(:capture3).with do |*arguments|
          arguments == [ "tesseract", list, File.join(directory, "out"), "--dpi", "200", "-l", "eng", "pdf", { binmode: true } ] &&
            File.read(list) == "/scratch/page-00001.png\n/scratch/page-00002.png"
        end.returns([ "", "", stub(success?: true) ])

        Tesseract.new.write_pdf([ "/scratch/page-00001.png", "/scratch/page-00002.png" ], dpi: 200, output_path: File.join(directory, "out.pdf"))

        assert_not File.exist?(list)
      end
    end

    test "a failing run raises" do
      Open3.expects(:capture3).returns([ "", "Error opening data file eng.traineddata\n", stub(success?: false) ])

      error = assert_raises(Error) { Tesseract.new.words(PageImage.new(width: 1, height: 1, pixels: "\0\0\0"), dpi: 300) }
      assert_equal "tesseract failed: Error opening data file eng.traineddata", error.message
    end
  end
end
