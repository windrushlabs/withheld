module Withheld
  class Redaction < ApplicationRecord
    belongs_to :page

    enum :status, %w[ suggested accepted rejected ].index_by(&:itself)
    enum :source, %w[ agent user ].index_by(&:itself), prefix: :from

    validates :x, :y, numericality: { greater_than_or_equal_to: 0.0, less_than_or_equal_to: 1.0 }
    validates :width, :height, numericality: { greater_than: 0.0, less_than_or_equal_to: 1.0 }
    validate :within_page
    validate :document_must_be_editable

    before_save :capture_text
    before_save :lock_editable_document
    before_destroy :lock_editable_document
    after_save -> { page.document.redactions_changed! }
    after_destroy -> { page.document.redactions_changed! }

    def rect
      { x:, y:, width:, height: }
    end

    private

    def within_page
      return if x.nil? || y.nil? || width.nil? || height.nil?

      errors.add(:width, "extends beyond the page") if x + width > 1.0001
      errors.add(:height, "extends beyond the page") if y + height > 1.0001
    end

    def document_must_be_editable
      errors.add(:base, "Redactions can't change while the document is #{page.document.status}") if page && !page.document.editable?
    end

    def capture_text
      self.text = page.text_in(**rect) if new_record? || (changed & %w[ x y width height ]).any?
    end

    # Applying takes the same lock before it reads the accepted redactions, so a
    # change either lands before the apply starts or is refused, never lost.
    def lock_editable_document
      document = page.document.lock!
      raise Error, "Redactions can't change while the document is #{document.status}" unless document.editable?
    end
  end
end
