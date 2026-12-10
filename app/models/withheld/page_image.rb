require "zlib"

module Withheld
  class PageImage
    BYTES_PER_PIXEL = 3

    attr_reader :width, :height

    def self.from_ppm(data)
      header = data.match(/\AP6\s+(\d+)\s+(\d+)\s+255\s/n) or raise Error, "Expected a binary PPM page image"
      new(width: header[1].to_i, height: header[2].to_i, pixels: data.byteslice(header.end(0)..))
    end

    def initialize(width:, height:, pixels:)
      unless pixels.bytesize == width * height * BYTES_PER_PIXEL
        raise Error, "Page image is #{pixels.bytesize} bytes, expected #{width * height * BYTES_PER_PIXEL}"
      end

      @width = width
      @height = height
      @pixels = pixels.b
    end

    def fill(x:, y:, width:, height:, padding: 0)
      left = ((x * @width) - padding).floor.clamp(0, @width)
      right = (((x + width) * @width) + padding).ceil.clamp(0, @width)
      top = ((y * @height) - padding).floor.clamp(0, @height)
      bottom = (((y + height) * @height) + padding).ceil.clamp(0, @height)
      return if right <= left

      row = "\0".b * ((right - left) * BYTES_PER_PIXEL)
      (top...bottom).each { |line| @pixels.bytesplice(offset(left, line), row.bytesize, row) }
    end

    def black?(x:, y:, width:, height:)
      left = (x * @width).floor.clamp(0, @width - 1)
      right = ((x + width) * @width).ceil.clamp(left + 1, @width)
      top = (y * @height).floor.clamp(0, @height - 1)
      bottom = ((y + height) * @height).ceil.clamp(top + 1, @height)

      row = "\0".b * ((right - left) * BYTES_PER_PIXEL)
      (top...bottom).all? { |line| @pixels.byteslice(offset(left, line), row.bytesize) == row }
    end

    def to_png
      stride = @width * BYTES_PER_PIXEL
      scanlines = String.new(capacity: (stride + 1) * @height, encoding: Encoding::BINARY)
      @height.times { |line| scanlines << "\0" << @pixels.byteslice(line * stride, stride) }

      "\x89PNG\r\n\x1a\n".b +
        png_chunk("IHDR", [ @width, @height, 8, 2, 0, 0, 0 ].pack("NNC5")) +
        png_chunk("IDAT", Zlib::Deflate.deflate(scanlines)) +
        png_chunk("IEND", "")
    end

    private

    def offset(column, line)
      ((line * @width) + column) * BYTES_PER_PIXEL
    end

    def png_chunk(type, data)
      [ data.bytesize ].pack("N") + type + data + [ Zlib.crc32(type + data) ].pack("N")
    end
  end
end
