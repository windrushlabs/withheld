require "test_helper"

module Withheld
  class PageImageTest < ActiveSupport::TestCase
    test "from_ppm reads the header and keeps every byte after one separator as pixels" do
      pixels = "\n \xFF\x00\x01\x02\x03\x04\x05\x06\x07\x08".b
      image = PageImage.from_ppm("P6\n2 2\n255\n".b + pixels)

      assert_equal [ 2, 2 ], [ image.width, image.height ]
      assert_equal [ pixels.byteslice(0, 6), pixels.byteslice(6, 6) ], scanlines(image)
    end

    test "from_ppm rejects data that is not a binary PPM of the stated size" do
      [
        "P3\n2 2\n255\n0 0 0 0 0 0 0 0 0 0 0 0",
        "%PDF-1.7\n",
        "P6\n2 2\n255\n" + ("\xFF".b * 11),
        "P6\n2 2\n255\n" + ("\xFF".b * 13)
      ].each do |data|
        assert_raises(Error, data.inspect) { PageImage.from_ppm(data.b) }
      end
    end

    test "fill rounds outward, applies padding in pixels, clamps at the edges, and leaves other pixels alone" do
      image = white(10, 10)

      image.fill(x: 0.15, y: 0.21, width: 0.3, height: 0.2)
      image.fill(x: 0.82, y: 0.0, width: 0.1, height: 0.05, padding: 1)

      expected = [ *(1..4).to_a.product((2..4).to_a), *(7..9).to_a.product((0..1).to_a) ].sort
      assert_equal expected, black_pixels(image)
    end

    test "black? checks every pixel the rect touches" do
      rect = { x: 0.2, y: 0.2, width: 0.4, height: 0.3 }
      within_one_pixel = { x: 0.22, y: 0.22, width: 0.05, height: 0.05 }
      painted = white(10, 10).tap { |image| image.fill(**rect) }

      {
        [ white(10, 10), rect ] => false,
        [ painted, rect ] => true,
        [ painted, within_one_pixel ] => true,
        [ painted, { x: 0.15, y: 0.2, width: 0.4, height: 0.3 } ] => false,
        [ all_black_but(5, 4), rect ] => false,
        [ all_black_but(2, 2), within_one_pixel ] => false,
        [ all_black_but(6, 5), rect ] => true
      }.each do |(image, area), expected|
        assert_equal expected, image.black?(**area), area.inspect
      end
    end

    test "to_png encodes an 8-bit RGB PNG with unfiltered scanlines" do
      pixels = (0...18).map(&:chr).join.b
      png = PageImage.new(width: 2, height: 3, pixels:).to_png

      assert png.start_with?("\x89PNG\r\n\x1a\n".b)
      assert_equal %w[ IHDR IDAT IEND ], chunks(png).map(&:first)
      assert_equal [ 2, 3, 8, 2, 0, 0, 0 ], chunks(png).first.last.unpack("NNC5")
      assert_equal "\0".b + pixels.byteslice(0, 6) + "\0".b + pixels.byteslice(6, 6) + "\0".b + pixels.byteslice(12, 6),
        Zlib::Inflate.inflate(chunks(png)[1].last)
    end

    private

    def white(width, height)
      PageImage.new(width:, height:, pixels: "\xFF".b * (width * height * 3))
    end

    def all_black_but(column, line)
      pixels = "\0".b * 300
      pixels.bytesplice(((line * 10) + column) * 3, 3, "\xFF\xFF\xFF".b)
      PageImage.new(width: 10, height: 10, pixels:)
    end

    def chunks(png)
      data = png.byteslice(8..)
      result = []
      until data.empty?
        length = data.unpack1("N")
        type = data.byteslice(4, 4)
        body = data.byteslice(8, length)
        assert_equal Zlib.crc32(type + body), data.byteslice(8 + length, 4).unpack1("N"), "#{type} CRC"
        result << [ type, body ]
        data = data.byteslice((12 + length)..)
      end
      result
    end

    def scanlines(image)
      stride = (image.width * 3) + 1
      raw = Zlib::Inflate.inflate(chunks(image.to_png).find { |type, _| type == "IDAT" }.last)
      raw.bytes.each_slice(stride).map { |line| line.drop(1).pack("C*") }
    end

    def black_pixels(image)
      scanlines(image).each_with_index.flat_map do |line, row|
        line.bytes.each_slice(3).each_with_index.filter_map { |pixel, column| [ column, row ] if pixel == [ 0, 0, 0 ] }
      end.sort
    end
  end
end
