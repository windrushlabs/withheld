module Withheld
  class Page < ApplicationRecord
    # Slanted letters reach past the word boxes Poppler reports, by up to about
    # 0.15 of the text height, so text matches are widened along the line. The
    # narrowest letters are about a fifth as wide as their line is tall, so a
    # line of a few letters can be shaped like upright or sideways text; those
    # matches are widened on every side.
    OVERHANG = 0.2
    NARROWEST_LETTER = 0.2

    # Forms with one box per digit set the digits up to about three times their
    # height apart, measured between centers. The gap to a separate number on the
    # same row can be as little as 15% wider than the gaps inside one.
    BOX_SPACING = 3.5
    SPACING_TOLERANCE = 1.1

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

    # A scan can carry a stamp or a partial or misread text layer, so every word read
    # from its image is added and marked as scanned. Those the PDF already has in the
    # same place are marked as repeated too.
    def self.merge_words(words, scanned)
      first_line = words.map { |word| word[:line] + 1 }.max || 0

      words + scanned.map do |word|
        center_x = word[:x] + (word[:width] / 2)
        center_y = word[:y] + (word[:height] / 2)
        repeated = words.any? { |known| center_x.between?(known[:x], known[:x] + known[:width]) && center_y.between?(known[:y], known[:y] + known[:height]) && searchable(known[:text]) == searchable(word[:text]) }

        word.merge(line: first_line + word[:line], scanned: true, repeated:)
      end
    end

    def self.searchable(text)
      text.to_s.unicode_normalize(:nfkc).downcase
        .tr("\u{2018}\u{2019}\u{201B}\u{02BC}", "'").tr("\u{201C}-\u{201F}", '"').tr("\u{AD}\u{2010}-\u{2015}\u{2212}", "-")
    end

    def unique_words
      words.reject { |word| word["repeated"] }.map { |word| word.except("scanned", "repeated") }
    end

    def text
      unique_words.chunk_while { |first, second| first["line"] == second["line"] }.map { |line| line.pluck("text").join(" ") }.join("\n")
    end

    # Finds every occurrence of a phrase, ignoring case, spacing, and the style of
    # quotes and dashes, and returns one rect per line it touches. A match must
    # start and end at a word edge, so "Ann" does not match inside "Annual", but it
    # may end before punctuation. A soft hyphen or a hyphen that ends a line can be
    # part of the word or only mark a break, so either reading matches. A number
    # typed one digit per box is found too, as one rect. The PDF's own words and
    # those read from its image are searched apart, so neither breaks up a match in
    # the other. A match in both gets one rect that covers both, because the PDF's
    # word boxes on a scan can stop short of the letters.
    def find_text(phrase)
      needle = self.class.searchable(phrase).split.join(" ")
      return [] if needle.empty?

      scanned, own = words.partition { |word| word["scanned"] }
      scanned_rects = rects_for(needle, scanned)
      repeats = rects_for(needle, own).index_with { |rect| scanned_rects.select { |other| centered_in?(other.stringify_keys, **rect) } }
      repeats.map { |rect, others| others.reduce(rect) { |covered, other| enclose(covered, other) } } + (scanned_rects - repeats.values.flatten)
    end

    def text_in(**rect)
      unique_words.select { |word| centered_in?(word, **rect) }.pluck("text").join(" ")
    end

    private

    def rects_for(needle, words)
      haystack = +""
      ranges = words.each_with_index.map do |word, index|
        text = self.class.searchable(word["text"].gsub(/\u{AD}(?=.)/, "-\n"))
        wrapped = text.end_with?("-") && words[index + 1] && words[index + 1]["line"] != word["line"]
        start = haystack.length
        haystack << text
        finish = haystack.length
        haystack << (wrapped ? "\n" : " ")
        start...finish
      end

      pattern = pattern_for(needle)
      rects = []
      position = 0
      while (match = pattern.match(haystack, position))
        found, finish = match.offset(0)
        position = found + 1

        matched = words.each_index.select { |index| ranges[index].begin < finish && ranges[index].end > found }
        rects.concat(matched.group_by { |index| words[index]["line"] }.values.map { |indexes| union(words.values_at(*indexes)) })
      end
      rects + boxed_rects(needle, words)
    end

    def centered_in?(word, x:, y:, width:, height:)
      center_x = word["x"] + (word["width"] / 2)
      center_y = word["y"] + (word["height"] / 2)
      center_x.between?(x, x + width) && center_y.between?(y, y + height)
    end

    def pattern_for(needle)
      parts = needle.scan(/- |./).map do |part|
        case part
        when "- " then "-[ \n]"
        when "-" then "-\n??"
        else Regexp.escape(part)
        end
      end

      /(?<![[:alnum:]])#{parts.join("(?:-\n)*?")}(?![[:alnum:]])/
    end

    # Poppler returns boxed digits as separate words, often on separate lines, so
    # they are matched by position, ignoring dashes. No other word may sit among
    # them, and a match can't be part of a longer boxed number: the next digit on
    # either side must follow a dash or sit farther away than the matched digits do
    # from each other.
    def boxed_rects(needle, words)
      digits = needle.gsub(/[\s\p{Pd}]/, "").chars
      return [] if digits.size < 2

      boxed_rows(words).flat_map do |row|
        typed = row.each_index.reject { |index| dash?(row[index]) }
        typed.each_cons(digits.size).filter_map do |indexes|
          next unless row.values_at(*indexes).pluck("text") == digits

          first, last = indexes.minmax
          boxes = row[first..last]
          reach = SPACING_TOLERANCE * boxes.each_cons(2).map { |left, right| spacing(left, right) }.max
          before = row[first - 1] if first.positive?
          after = row[last + 1]
          next if before && !dash?(before) && spacing(before, boxes.first) <= reach
          next if after && !dash?(after) && spacing(boxes.last, after) <= reach

          left, top, right, bottom = bounds(boxes)
          next if words.count { |word| centered_in?(word, x: left, y: top, width: right - left, height: bottom - top) } > boxes.size

          overhang = OVERHANG * (bottom - top) * height / width
          left = (left - overhang).clamp(0.0, 1.0)
          right = (right + overhang).clamp(0.0, 1.0)
          { x: left, y: top, width: right - left, height: bottom - top }
        end
      end
    end

    def dash?(word)
      word["text"].match?(/\A\p{Pd}\z/)
    end

    def boxed_rows(words)
      boxed = words.select { |word| word["text"].match?(/\A[\d\p{Pd}]\z/) }.sort_by { |word| word["x"] }
      boxed.each_with_object([]) do |word, rows|
        row = rows.find { |candidate| same_row?(candidate.last, word) }
        row ? row << word : rows << [ word ]
      end
    end

    def same_row?(left, right)
      size = [ left["height"], right["height"] ].max
      offset = (left["y"] + (left["height"] / 2)) - (right["y"] + (right["height"] / 2))
      offset.abs < size / 2 && spacing(left, right) <= BOX_SPACING * size * height
    end

    def spacing(left, right)
      ((right["x"] + (right["width"] / 2)) - (left["x"] + (left["width"] / 2))) * width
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

    def enclose(*rects)
      left, top, right, bottom = bounds(rects.map(&:stringify_keys))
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
