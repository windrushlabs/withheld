module Withheld
  module ApplicationHelper
    def withheld_importmap_json
      modules = %w[ dialog flash refresh review ].to_h do |name|
        [ "withheld/controllers/#{name}_controller", asset_path("withheld/controllers/#{name}_controller.js") ]
      end

      JSON.generate(
        imports: {
          "@hotwired/turbo" => asset_path("withheld/vendor/turbo.js"),
          "@hotwired/stimulus" => asset_path("withheld/vendor/stimulus.js"),
          **modules
        }
      )
    end

    def withheld_status_badge(status)
      tag.span status.titleize, class: "wh-badge wh-badge-#{status}"
    end

    def withheld_redaction_label(redaction)
      covered = redaction.text.presence || "no readable text"
      [ "#{redaction.status.titleize} redaction", covered, redaction.category.presence ].compact.join(", ")
    end

    def withheld_apply_hint(document, suggested:, accepted:)
      if document.redacted?
        "The redacted PDF matches these boxes. Changing a box discards that file until you apply again."
      elsif suggested.positive?
        "Decide the remaining #{pluralize(suggested, "suggestion")} before applying."
      elsif accepted.zero?
        "Accept a redaction or draw a box before applying."
      else
        "Every suggestion is decided. Applying paints #{pluralize(accepted, "box")} into the pages of a new PDF."
      end
    end
  end
end
