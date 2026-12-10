module Withheld
  module RedactionJson
    private

    def redaction_json(redaction)
      {
        id: redaction.id,
        page: redaction.page.number,
        **redaction.rect,
        status: redaction.status,
        source: redaction.source,
        category: redaction.category,
        reason: redaction.reason,
        text: redaction.text
      }
    end
  end
end
