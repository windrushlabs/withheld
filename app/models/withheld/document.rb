module Withheld
  class Document < ApplicationRecord
    PREVIEW_DPI = 150
    OCR_DPI = 300

    has_one_attached :original
    has_one_attached :redacted
    has_many :pages, -> { order(:number) }, dependent: :destroy
    has_many :redactions, through: :pages

    enum :status, %w[ pending ready applying redacted failed ].index_by(&:itself)

    before_validation -> { self.title = original.filename.base if title.blank? && original.attached? }

    validates :title, presence: true
    validate :original_must_be_pdf

    after_create_commit -> { ExtractJob.perform_later(self) }

    def extract!
      return unless pending?

      prepared = prepare_pages
      published = with_lock do
        if pending?
          prepared.each { |attributes| pages.create!(attributes) }
          update!(status: "ready")
        end
      end
    rescue => error
      with_lock { update!(status: "failed", failure_message: failure_message_for(error)) if pending? }
      raise unless error.is_a?(Error)
    ensure
      prepared&.each { |attributes| attributes[:image].purge_later } unless published
    end

    def includes_text?(text)
      pages.any? { |page| page.find_text(text).any? }
    end

    def suggest_text(text, source: "agent", category: nil, reason: nil)
      raise Error, "Redactions can't be suggested while the document is #{status}" unless editable?

      pages.flat_map do |page|
        page.find_text(text).filter_map do |rect|
          next if page.redactions.exists?(rect)

          page.redactions.create!(**rect, category:, reason:, source:, status: "suggested")
        end
      end
    end

    def appliable?
      ready? && redactions.accepted.exists? && !redactions.suggested.exists?
    end

    def queue_apply!
      with_lock do
        raise Error, "Accept or reject every suggestion, and keep at least one redaction, before applying" unless appliable?

        update!(status: "applying", failure_message: nil)
      end

      ApplyJob.perform_later(self)
    end

    def apply!
      return unless applying?

      rects = accepted_rects

      blob = original.open do |file|
        Tempfile.create([ "withheld", ".pdf" ]) do |output|
          RedactedPdf.new(file.path, rects).write(output.path)
          upload(output.path, filename: "#{original.filename.base}-redacted.pdf", content_type: "application/pdf")
        end
      end

      published = with_lock do
        if applying? && accepted_rects == rects
          redacted.attach(blob)
          update!(status: "redacted")
        end
      end
    rescue => error
      with_lock { update!(status: "ready", failure_message: failure_message_for(error)) if applying? && accepted_rects == rects }
      raise unless error.is_a?(Error)
    ensure
      blob&.purge_later unless published
    end

    def editable?
      ready? || redacted?
    end

    def redactions_changed!
      return unless redacted?

      redacted.purge_later
      update!(status: "ready")
    end

    private

    # A queue can run a job twice, or late. Both jobs do their slow work first and
    # upload the result, then publish it under the document lock only if the
    # document is still in the state that work started from.
    def accepted_rects
      pages.includes(:redactions).map { |page| page.redactions.select(&:accepted?).sort_by(&:id).map(&:rect) }
    end

    def failure_message_for(error)
      error.is_a?(Error) ? error.message : "Something unexpected went wrong. Nothing was changed."
    end

    def prepare_pages
      Dir.mktmpdir("withheld") do |directory|
        rendered = original.open do |file|
          source = Poppler.new(file.path)
          layout = source.words
          ocr = Tesseract.available?
          pages_with_images = ocr ? source.pages_with_images : []

          source.page_count.times.map do |index|
            image = source.render_page(index + 1, dpi: PREVIEW_DPI)
            width = image.width * 72.0 / PREVIEW_DPI
            height = image.height * 72.0 / PREVIEW_DPI
            words = Page.normalize_words(layout[index] || [], width:, height:)
            if ocr && (words.empty? || pages_with_images.include?(index + 1))
              words = Page.merge_words(words, Tesseract.new.words(source.render_page(index + 1, dpi: OCR_DPI), dpi: OCR_DPI))
            end

            path = File.join(directory, "page-#{index + 1}.png")
            File.binwrite(path, image.to_png)
            { number: index + 1, width:, height:, words:, path: }
          end
        end

        rendered.map { |page| page.except(:path).merge(image: upload(page[:path], filename: File.basename(page[:path]), content_type: "image/png")) }
      end
    end

    def upload(path, filename:, content_type:)
      File.open(path, "rb") { |io| ActiveStorage::Blob.create_and_upload!(io:, filename:, content_type:) }
    end

    def original_must_be_pdf
      if !original.attached?
        errors.add(:original, "must be attached")
      elsif original.blob.content_type != "application/pdf"
        errors.add(:original, "must be a PDF file")
      end
    end
  end
end
