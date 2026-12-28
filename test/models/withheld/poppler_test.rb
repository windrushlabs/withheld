require "test_helper"

module Withheld
  class PopplerTest < ActiveSupport::TestCase
    BBOX_LAYOUT = <<~XHTML.b
      <?xml version="1.0" encoding="UTF-8"?>
      <!DOCTYPE html PUBLIC "-//W3C//DTD XHTML 1.0 Transitional//EN" "http://www.w3.org/TR/xhtml1/DTD/xhtml1-transitional.dtd">
      <html xmlns="http://www.w3.org/1999/xhtml">
      <head>
      <title></title>
      <meta name="Producer" content="Acme Conglomerated Enterprises Document Pipeline"/>
      </head>
      <body>
      <doc>
        <page width="612.000000" height="792.000000">
          <flow>
            <block xMin="72.000000" yMin="70.000000" xMax="180.500000" yMax="84.000000">
              <line xMin="72.000000" yMin="70.000000" xMax="180.500000" yMax="84.000000">
                <word xMin="72.000000" yMin="70.000000" xMax="122.500000" yMax="84.000000">Marguerite</word>
                <word xMin="126.250000" yMin="70.500000" xMax="180.500000" yMax="84.000000">Hallström</word>
              </line>
            </block>
            <block xMin="72.000000" yMin="100.000000" xMax="140.000000" yMax="112.000000">
              <line xMin="72.000000" yMin="100.000000" xMax="140.000000" yMax="112.000000">
                <word xMin="72.000000" yMin="100.000000" xMax="140.000000" yMax="112.000000">512-44-9087</word>
              </line>
            </block>
          </flow>
        </page>
        <page width="792.000000" height="612.000000">
          <flow>
            <block xMin="36.000000" yMin="40.000000" xMax="90.000000" yMax="52.000000">
              <line xMin="36.000000" yMin="40.000000" xMax="90.000000" yMax="52.000000">
                <word xMin="36.000000" yMin="40.000000" xMax="90.000000" yMax="52.000000">Exhibit</word>
              </line>
            </block>
          </flow>
        </page>
      </doc>
      </body>
      </html>
    XHTML

    setup { @poppler = Poppler.new(Pathname("/documents/settlement.pdf")) }

    test "page_count reads the page count from pdfinfo" do
      expect_run("pdfinfo", "/documents/settlement.pdf", output: "Title:          Settlement\nPages:          12\nEncrypted:      no\n")

      assert_equal 12, @poppler.page_count
    end

    test "page_count raises when pdfinfo reports no page count" do
      expect_run("pdfinfo", "/documents/settlement.pdf", output: "Title:          Settlement\n")

      assert_raises(Error) { @poppler.page_count }
    end

    test "render_page renders one page of the crop box at the given resolution" do
      expect_run("pdftoppm", "-cropbox", "-r", "200", "-f", "2", "-l", "2", "/documents/settlement.pdf", output: "P6\n3 1\n255\n".b + ("\xFF".b * 9))

      image = @poppler.render_page(2, dpi: 200)

      assert_equal [ 3, 1 ], [ image.width, image.height ]
    end

    test "words reads each page's word boxes in points with a line index per page" do
      expect_run("pdftotext", "-cropbox", "-bbox-layout", "/documents/settlement.pdf", "-", output: BBOX_LAYOUT)

      assert_equal [
        [
          { text: "Marguerite", line: 0, x: 72.0, y: 70.0, width: 50.5, height: 14.0 },
          { text: "Hallström", line: 0, x: 126.25, y: 70.5, width: 54.25, height: 13.5 },
          { text: "512-44-9087", line: 1, x: 72.0, y: 100.0, width: 68.0, height: 12.0 }
        ],
        [
          { text: "Exhibit", line: 0, x: 36.0, y: 40.0, width: 54.0, height: 12.0 }
        ]
      ], @poppler.words
    end

    test "pages_with_images lists each page that draws an image once" do
      expect_run("pdfimages", "-list", "/documents/settlement.pdf", output: <<~LIST)
        page   num  type   width height color comp bpc  enc interp  object ID x-ppi y-ppi size ratio
        --------------------------------------------------------------------------------------------
           2     0 image    1700  2200  gray    1   8  jpeg   no        12  0   200   200  193K 5.3%
           2     1 smask     400   120  gray    1   8  image  no        13  0   300   300 4096B 8.5%
          11     2 image    1700  2200  gray    1   8  jpeg   no        31  0   200   200  201K 5.5%
      LIST

      assert_equal [ 2, 11 ], @poppler.pages_with_images
    end

    test "a failing command raises with the command name and its error output" do
      expect_run("pdfinfo", "/documents/settlement.pdf", output: "", error: "Syntax Error: Couldn't find trailer dictionary\n", success: false)

      error = assert_raises(Error) { @poppler.page_count }
      assert_equal "pdfinfo failed: Syntax Error: Couldn't find trailer dictionary", error.message
    end

    test "a missing command raises an error saying Poppler is needed" do
      Open3.expects(:capture3).raises(Errno::ENOENT)

      error = assert_raises(Error) { @poppler.render_page(1, dpi: 150) }
      assert_match "pdftoppm was not found", error.message
      assert_match "Poppler", error.message
    end

    private

    def expect_run(*command, output:, error: "", success: true)
      Open3.expects(:capture3).with(*command, binmode: true).returns([ output.b, error.b, stub(success?: success) ])
    end
  end
end
