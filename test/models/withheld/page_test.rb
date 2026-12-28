require "test_helper"

module Withheld
  class PageTest < ActiveSupport::TestCase
    test "find_text returns one rect per line of every occurrence, matching whole words and widened for slanted letters" do
      page = withheld_pages(:settlement_first)
      margin = Page::OVERHANG * 0.015 * 792 / 612

      {
        "Marguerite Okonkwo-Hallström" => [
          { x: 0.71, y: 0.1, width: 0.1, height: 0.015 },
          { x: 0.1, y: 0.13, width: 0.18, height: 0.015 },
          { x: 0.4, y: 0.16, width: 0.28, height: 0.015 }
        ],
        "512-44-9087" => [ { x: 0.61, y: 0.13, width: 0.12, height: 0.015 } ],
        "Ann" => [ { x: 0.1, y: 0.16, width: 0.03, height: 0.015 } ],
        "nual" => [],
        " social\n  Security\tNUMBER " => [ { x: 0.35, y: 0.13, width: 0.22, height: 0.015 } ],
        "final" => [ { x: 0.14, y: 0.19, width: 0.04, height: 0.015 } ],
        "  " => [],
        "Larkspur Canyon" => []
      }.each do |phrase, expected|
        assert_rects expected.map { |rect| rect.merge(x: rect[:x] - margin, width: rect[:width] + (2 * margin)) }, page.find_text(phrase), phrase
      end
    end

    test "find_text finds occurrences that overlap" do
      margin = Page::OVERHANG * 0.015 * 792 / 612

      assert_rects [
        { x: 0.1 - margin, y: 0.13, width: 0.09 + (2 * margin), height: 0.015 },
        { x: 0.15 - margin, y: 0.13, width: 0.09 + (2 * margin), height: 0.015 }
      ], withheld_pages(:lease_first).find_text("very very"), "very very"
    end

    test "find_text widens a short line along its length when its shape shows the direction" do
      page = Page.new(width: 600, height: 800, words: [ { "text" => "ACME", "line" => 0, "x" => 0.1, "y" => 0.1, "width" => 0.12, "height" => 0.03 } ])
      margin = Page::OVERHANG * 0.03 * 800 / 600

      assert_rects [ { x: 0.1 - margin, y: 0.1, width: 0.12 + (2 * margin), height: 0.03 } ], page.find_text("acme"), "acme"
    end

    test "find_text widens a line of a few letters on every side when it could run either way" do
      page = Page.new(width: 600, height: 800, words: [ { "text" => "f", "line" => 0, "x" => 0.5, "y" => 0.5, "width" => 0.02, "height" => 0.04 } ])
      margin = Page::OVERHANG * 0.04 * 800

      assert_rects [ { x: 0.5 - (margin / 600), y: 0.5 - (margin / 800), width: 0.02 + (2 * margin / 600), height: 0.04 + (2 * margin / 800) } ], page.find_text("f"), "f"
    end

    test "find_text widens a match on a vertical line along that line" do
      page = Page.new(width: 612, height: 792, words: [
        { "text" => "Sideways", "line" => 0, "x" => 0.5, "y" => 0.1, "width" => 0.015, "height" => 0.08 },
        { "text" => "note", "line" => 0, "x" => 0.5, "y" => 0.19, "width" => 0.015, "height" => 0.04 }
      ])
      margin = Page::OVERHANG * 0.015 * 612 / 792

      assert_rects [ { x: 0.5, y: 0.1 - margin, width: 0.015, height: 0.13 + (2 * margin) } ], page.find_text("sideways note"), "sideways note"
    end

    test "find_text finds a number typed one digit per box as one rect, without the digits beside or below it" do
      words = boxed_words("512\u{2013}44\u{2013}9087X", x: 0.1, y: 0.3) + boxed_words("7731", x: 0.1, y: 0.5) + boxed_words("0098", x: 0.183, y: 0.5)
      words += [ [ "3", 0.1 ], [ "or", 0.115 ], [ "4", 0.13 ] ].map { |text, x| { "text" => text, "x" => x, "y" => 0.7, "width" => 0.008, "height" => 0.01 } }
      page = Page.new(width: 612, height: 792, words: words.each_with_index.map { |word, line| word.merge("line" => line) })
      margin = Page::OVERHANG * 0.01 * 792 / 612

      {
        "512-44-9087" => [ { x: 0.1, y: 0.3, width: 0.208 } ],
        "512449087" => [ { x: 0.1, y: 0.3, width: 0.208 } ],
        "44" => [ { x: 0.18, y: 0.3, width: 0.028 } ],
        "9087" => [ { x: 0.24, y: 0.3, width: 0.068 } ],
        "2449" => [],
        "7731" => [ { x: 0.1, y: 0.5, width: 0.068 } ],
        "0098" => [ { x: 0.183, y: 0.5, width: 0.068 } ],
        "773" => [],
        "731" => [],
        "34" => []
      }.each do |phrase, expected|
        assert_rects expected.map { |rect| rect.merge(x: rect[:x] - margin, width: rect[:width] + (2 * margin), height: 0.01) }, page.find_text(phrase), phrase
      end
    end

    test "find_text ignores the style of quotes and dashes" do
      page = Page.new(width: 612, height: 792, words: line_words("Fiona O\u{2019}Halloran", "7731\u{2013}0098\u{2011}44", "\u{201C}Vane\u{201D}"))

      [ "Fiona O'Halloran", "Fiona O\u{2019}Halloran", "7731-0098-44", '"Vane"' ].each do |phrase|
        assert_equal 1, page.find_text(phrase).size, phrase
      end
    end

    test "find_text reads a soft hyphen inside a word either way" do
      page = Page.new(width: 612, height: 792, words: line_words("Feather\u{AD}stonehaugh", "Feather\u{AD}\u{2010}", "stonehaugh"))

      { "Featherstonehaugh" => 3, "Feather-stonehaugh" => 3, "Feather" => 2 }.each { |phrase, rects| assert_equal rects, page.find_text(phrase).size, phrase }
    end

    test "find_text finds words split by a hyphen at the end of a line" do
      page = Page.new(width: 612, height: 792, words: line_words("met Rosalind Feather-", "stonehaugh and Harriet Vane-", "Tempest of Thistle\u{AD}", "wood -", "Annex"))

      {
        "Rosalind Featherstonehaugh" => 2,
        "Harriet Vane-Tempest" => 2,
        "Rosalind Featherstonehaugh and Harriet Vane-Tempest" => 3,
        "Vane-" => 1,
        "Tempest" => 1,
        "Thistlewood" => 2,
        "Thistle\u{AD}\nwood" => 2,
        "wood - Annex" => 2,
        "-\nAnnex" => 2,
        "Annex" => 1
      }.each { |phrase, rects| assert_equal rects, page.find_text(phrase).size, phrase }
    end

    test "find_text finds a name in a scan whose text layer misreads one word, with one box over both readings where they match" do
      own = line_words("Rosalind Featherst0nehaugh", "Rosalind Featherstonehaugh", "Fiona O\u{2019}Halloran")
      scanned = line_words("Rosalind Featherstonehaugh", "Rosalind Featherstonehaugh", "Fiona O'Halloran")
      scanned.last["height"] = 0.02
      page = scanned_page(own, scanned)

      assert_equal [ 0.13, 0.1 ], page.find_text("Rosalind Featherstonehaugh").map { |rect| rect[:y].round(3) }
      assert_rects [ { y: 0.16, height: 0.02 } ], page.find_text("Fiona O'Halloran"), "Fiona O'Halloran"
      assert_equal own + [ own.second.merge("text" => "Featherstonehaugh", "line" => 3) ], page.unique_words
    end

    test "find_text finds a number typed one digit per box when the words read from the page's image garble it" do
      own = boxed_words("512449087", x: 0.1, y: 0.3).each_with_index.map { |word, line| word.merge("line" => line) }
      garbled = [ [ "(51244908", 0.095, 0.16 ], [ "7]", 0.258, 0.02 ] ].map { |text, x, width| { "text" => text, "line" => 0, "x" => x, "y" => 0.3, "width" => width, "height" => 0.01 } }
      margin = Page::OVERHANG * 0.01 * 792 / 612

      assert_rects [ { x: 0.1 - margin, y: 0.3, width: 0.168 + (2 * margin), height: 0.01 } ], scanned_page(own, garbled).find_text("512-44-9087"), "512-44-9087"
    end

    test "text joins each line's words" do
      assert_equal "Exhibit A\nMarguerite Okonkwo-Hallström lives at 1187 Larkspur Canyon Road.", withheld_pages(:settlement_second).text
    end

    test "text_in returns the words whose centers fall inside the rect" do
      assert_equal "whose Social", withheld_pages(:settlement_first).text_in(x: 0.29, y: 0.12, width: 0.15, height: 0.03)
    end

    test "normalize_words converts points to page fractions, clamps overhanging words, and drops words off the page" do
      words = Page.normalize_words([
        { text: "Inside", line: 0, x: 20.0, y: 10.0, width: 40.0, height: 10.0 },
        { text: "Overhang", line: 1, x: 180.0, y: 95.0, width: 40.0, height: 10.0 },
        { text: "Margin", line: 2, x: -10.0, y: -5.0, width: 30.0, height: 10.0 },
        { text: "Beyond", line: 3, x: 210.0, y: 10.0, width: 40.0, height: 10.0 },
        { text: "Above", line: 4, x: 10.0, y: -20.0, width: 40.0, height: 10.0 }
      ], width: 200.0, height: 100.0)

      expected = [
        { text: "Inside", line: 0, x: 0.1, y: 0.1, width: 0.2, height: 0.1 },
        { text: "Overhang", line: 1, x: 0.9, y: 0.95, width: 0.1, height: 0.05 },
        { text: "Margin", line: 2, x: 0.0, y: 0.0, width: 0.1, height: 0.05 }
      ]
      assert_equal expected.pluck(:text, :line), words.pluck(:text, :line)
      expected.zip(words).each do |expected_word, word|
        %i[ x y width height ].each { |key| assert_in_delta expected_word[key], word[key], 1e-9, "#{word[:text]} #{key}" }
      end
    end

    private

    def boxed_words(text, x:, y:)
      text.chars.each_with_index.map { |character, index| { "text" => character, "x" => x + (index * 0.02), "y" => y, "width" => 0.008, "height" => 0.01 } }
    end

    def line_words(*lines)
      lines.each_with_index.flat_map do |line, index|
        line.split.each_with_index.map { |text, position| { "text" => text, "line" => index, "x" => 0.1 + (position * 0.2), "y" => 0.1 + (index * 0.03), "width" => 0.15, "height" => 0.015 } }
      end
    end

    def scanned_page(own, scanned)
      words = Page.merge_words(own.map(&:symbolize_keys), scanned.map(&:symbolize_keys))
      Page.new(width: 612, height: 792, words: words.map(&:stringify_keys))
    end

    def assert_rects(expected, rects, phrase)
      assert_equal expected.size, rects.size, phrase.inspect
      expected.zip(rects).each do |expected_rect, rect|
        expected_rect.each { |key, value| assert_in_delta value, rect[key], 1e-9, "#{phrase.inspect} #{key}" }
      end
    end
  end
end
