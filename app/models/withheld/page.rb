module Withheld
  class Page < ApplicationRecord
    # Slanted letters reach past the word boxes Poppler reports, by up to about
    # 0.15 of the text height, so text matches are widened along the line. The
    # narrowest letters are about a fifth as wide as their line is tall, so a
    # line of a few letters can be shaped like upright or sideways text; those
    # matches are widened on every side.
    OVERHANG = 0.2
    NARROWEST_LETTER = 0.2

    belongs_to :document
    has_many :redactions, dependent: :delete_all
    has_one_attached :image

    def self.normalize_words(words, width:, height:)
      words.filter_map do |word|
        left = (word[:x] / width).clamp(0.0, 1.0)
        top = (word[:y] / height).clamp(0.0, 1.0)
        right = ((word[:x] + word[:width]) / width).clamp(0.0, 1.0)
        bottom = ((word[:y] + word[:height]) / height).clamp(0.0, 1.0)

        { text: word[:text], line: word[:line], x: left, y: top, width: right - left, height: bottom - top } if right > left && bottom > top
      end
    end

    def text
      words.chunk_while { |first, second| first["line"] == second["line"] }.map { |line| line.pluck("text").join(" ") }.join("\n")
    end

    # Finds every occurrence of a phrase, ignoring case and spacing, and returns
    # one rect per line it touches. A match must start and end at a word edge, so
    # "Ann" does not match inside "Annual", but it may end before punctuation.
    def find_text(phrase)
      needle = searchable(phrase).split.join(" ")
      return [] if needle.empty?

      haystack = +""
      ranges = words.map do |word|
        haystack << " " unless haystack.empty?
        start = haystack.length
        haystack << searchable(word["text"])
        start...haystack.length
      end

      rects = []
      position = 0
      while (found = haystack.index(needle, position))
        finish = found + needle.length
        position = found + 1
        next if found.positive? && word_character?(haystack[found - 1])
        next if word_character?(haystack[finish])

        matched = words.each_index.select { |index| ranges[index].begin < finish && ranges[index].end > found }
        rects.concat(matched.group_by { |index| words[index]["line"] }.values.map { |indexes| union(words.values_at(*indexes)) })
      end
      rects
    end

    def text_in(x:, y:, width:, height:)
      words.select do |word|
        center_x = word["x"] + (word["width"] / 2)
        center_y = word["y"] + (word["height"] / 2)
        center_x.between?(x, x + width) && center_y.between?(y, y + height)
      end.pluck("text").join(" ")
    end

    private

    def searchable(text)
      text.to_s.unicode_normalize(:nfkc).downcase
    end

    def word_character?(character)
      character&.match?(/[[:alnum:]]/)
    end

    def union(group)
      left, top, right, bottom = bounds(group).zip([ width, height, width, height ]).map { |fraction, size| fraction * size }
      line = words.select { |word| word["line"] == group.first["line"] }
      line_left, line_top, line_right, line_bottom = bounds(line)
      shape = ((line_right - line_left) * width) / ((line_bottom - line_top) * height)
      shortest = NARROWEST_LETTER * line.sum { |word| word["text"].length }

      if shape.between?(shortest, 1 / shortest)
        across = along = OVERHANG * [ right - left, bottom - top ].max
      elsif shape < 1
        across, along = 0.0, OVERHANG * (right - left)
      else
        across, along = OVERHANG * (bottom - top), 0.0
      end

      left = ((left - across) / width).clamp(0.0, 1.0)
      right = ((right + across) / width).clamp(0.0, 1.0)
      top = ((top - along) / height).clamp(0.0, 1.0)
      bottom = ((bottom + along) / height).clamp(0.0, 1.0)
      { x: left, y: top, width: right - left, height: bottom - top }
    end

    def bounds(group)
      [
        group.map { |word| word["x"] }.min,
        group.map { |word| word["y"] }.min,
        group.map { |word| word["x"] + word["width"] }.max,
        group.map { |word| word["y"] + word["height"] }.max
      ]
    end
  end
end
