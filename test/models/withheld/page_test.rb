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

    def assert_rects(expected, rects, phrase)
      assert_equal expected.size, rects.size, phrase.inspect
      expected.zip(rects).each do |expected_rect, rect|
        expected_rect.each { |key, value| assert_in_delta value, rect[key], 1e-9, "#{phrase.inspect} #{key}" }
      end
    end
  end
end
