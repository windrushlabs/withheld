require "test_helper"

module Withheld
  class DocumentTest < ActiveSupport::TestCase
    include ActiveJob::TestHelper

    test "suggest_text suggests a redaction for every occurrence once" do
      document = withheld_documents(:settlement)

      suggestions = assert_difference -> { Redaction.count }, 4 do
        document.suggest_text("Marguerite Okonkwo-Hallström", source: "user", category: "Name", reason: "Client's legal name")
      end

      assert_equal [ withheld_pages(:settlement_first) ] * 3 + [ withheld_pages(:settlement_second) ], suggestions.map(&:page)
      assert_equal [ [ "suggested", "user", "Name", "Client's legal name" ] ], suggestions.map { |redaction| [ redaction.status, redaction.source, redaction.category, redaction.reason ] }.uniq
      assert_no_difference -> { Redaction.count } do
        assert_empty document.suggest_text("marguerite okonkwo-hallström", source: "user", category: "Name", reason: "Client's legal name")
      end
    end

    test "suggest_text refuses a document whose pages are not ready" do
      error = assert_raises(Error) { withheld_documents(:intake).suggest_text("512-44-9087") }

      assert_match "pending", error.message
    end

    test "includes_text? searches every page" do
      document = withheld_documents(:settlement)

      assert document.includes_text?("Larkspur Canyon")
      assert_not document.includes_text?("Hallström Road")
    end

    test "appliable? needs a ready document with an accepted redaction and no suggestions left" do
      settlement = withheld_documents(:settlement)
      assert_not settlement.appliable?, "with a suggestion left"

      withheld_redactions(:ssn).update!(status: "rejected")
      assert settlement.appliable?, "with only accepted and rejected redactions"

      withheld_redactions(:amount).update!(status: "rejected")
      assert_not settlement.appliable?, "without an accepted redaction"

      assert_not withheld_documents(:lease).appliable?, "when not ready"
    end

    test "queue_apply! marks the document applying and enqueues the apply" do
      document = withheld_documents(:settlement)
      withheld_redactions(:ssn).update!(status: "rejected")
      document.update!(failure_message: "A redaction on page 1 is not fully covered in the redacted PDF")

      assert_enqueued_with(job: ApplyJob, args: [ document ]) { document.queue_apply! }
      assert document.reload.applying?
      assert_nil document.failure_message
    end

    test "queue_apply! refuses a document that is not appliable" do
      document = withheld_documents(:settlement)

      assert_no_enqueued_jobs do
        assert_raises(Error) { document.queue_apply! }
      end
      assert document.reload.ready?
    end

    test "apply! writes the accepted redactions into a redacted copy" do
      document = withheld_documents(:settlement)
      extra = withheld_pages(:settlement_second).redactions.create!(x: 0.48, y: 0.13, width: 0.04, height: 0.015, status: "accepted")
      document.update!(status: "applying")
      pdf = mock("redacted pdf")
      RedactedPdf.expects(:new).with do |path, rects|
        File.binread(path) == file_fixture("settlement.pdf").binread && rects == [ [ withheld_redactions(:amount).rect ], [ extra.rect ] ]
      end.returns(pdf)
      pdf.expects(:write).with { |path| File.binwrite(path, "%PDF-1.7 redacted") }

      document.apply!

      assert document.reload.redacted?
      assert_equal "settlement-redacted.pdf", document.redacted.filename.to_s
      assert_equal "%PDF-1.7 redacted", document.redacted.download
    end

    test "apply! publishes nothing when the document is no longer applying the same redactions" do
      document = withheld_documents(:settlement)
      document.update!(status: "applying")
      pdf = mock("redacted pdf")
      RedactedPdf.expects(:new).returns(pdf)
      pdf.expects(:write).with do |path|
        document.update!(status: "ready")
        withheld_redactions(:exhibit).update!(status: "accepted")
        document.update!(status: "applying")
        File.binwrite(path, "%PDF-1.7 stale")
      end

      document.apply!

      assert document.reload.applying?
      assert_not document.redacted.attached?
    end

    test "apply! removes the redacted copy when the document is deleted while it worked" do
      document = Document.create!(original: { io: file_fixture("settlement.pdf").open, filename: "renewal.pdf" }, status: "applying")
      pdf = mock("redacted pdf")
      RedactedPdf.expects(:new).returns(pdf)
      pdf.expects(:write).with do |path|
        Document.find(document.id).destroy!
        File.binwrite(path, "%PDF-1.7 orphan")
      end

      perform_enqueued_jobs(only: ActiveStorage::PurgeJob) do
        assert_raises(ActiveRecord::RecordNotFound) { document.apply! }
      end

      assert_empty ActiveStorage::Blob.unattached
    end

    test "destroying a redacted document removes it and its redactions" do
      assert_difference [ "Document.count", "Redaction.count" ], -1 do
        withheld_documents(:lease).destroy!
      end
    end

    test "apply! returns the document to ready with the reason when verification fails" do
      document = withheld_documents(:settlement)
      document.update!(status: "applying")
      RedactedPdf.expects(:new).returns(mock("redacted pdf").tap do |pdf|
        pdf.expects(:write).raises(VerificationError, "A redaction on page 1 is not fully covered in the redacted PDF")
      end)

      document.apply!

      assert document.reload.ready?
      assert_equal "A redaction on page 1 is not fully covered in the redacted PDF", document.failure_message
      assert_not document.redacted.attached?
    end

    test "apply! does nothing unless the document is applying" do
      RedactedPdf.expects(:new).never

      withheld_documents(:settlement).apply!

      assert withheld_documents(:settlement).reload.ready?
    end

    test "apply! returns the document to ready and re-raises an unexpected failure" do
      document = withheld_documents(:settlement)
      document.update!(status: "applying")
      RedactedPdf.expects(:new).returns(mock("redacted pdf").tap { |pdf| pdf.expects(:write).raises(Errno::ENOSPC) })

      assert_raises(Errno::ENOSPC) { document.apply! }

      assert document.reload.ready?
      assert_equal "Something unexpected went wrong. Nothing was changed.", document.failure_message
    end

    test "extract! creates a page for each PDF page from its rendered image and text layer" do
      document = withheld_documents(:intake)
      expect_poppler
      Tesseract.expects(:available?).returns(false)

      document.extract!

      assert document.reload.ready?
      assert_equal [ [ 1, 72.0, 144.0 ], [ 2, 72.0, 144.0 ] ], document.pages.map { |page| [ page.number, page.width, page.height ] }
      first, second = document.pages
      assert_equal [ [ "Hallström", 0 ] ], first.words.map { |word| word.values_at("text", "line") }
      { "x" => 0.1, "y" => 0.05, "width" => 0.2, "height" => 0.1 }.each { |key, value| assert_in_delta value, first.words.first[key], 1e-9, key }
      assert_empty second.words
      assert_equal %w[ page-1.png page-2.png ], document.pages.map { |page| page.image.filename.to_s }
      assert_equal "image/png", first.image.content_type
    end

    test "extract! publishes nothing when the document stopped being pending while it worked" do
      document = withheld_documents(:intake)
      Document.find(document.id).update!(status: "failed")
      expect_poppler
      Tesseract.expects(:available?).returns(false)

      assert_no_difference "Page.count" do
        document.extract!
      end

      assert document.reload.failed?
    end

    test "extract! leaves a document that is already prepared alone" do
      Open3.expects(:capture3).never

      assert_no_difference [ "Page.count", "Redaction.count" ] do
        withheld_documents(:settlement).extract!
      end
    end

    test "extract! reads a page without a text layer with Tesseract when it is available" do
      document = withheld_documents(:intake)
      expect_poppler
      Tesseract.expects(:available?).returns(true)
      expect_run("pdfimages", "-list", anything, output: image_list)
      expect_run("pdftoppm", "-cropbox", "-r", "300", "-f", "2", "-l", "2", anything, output: ppm(300, 600))
      Tesseract.any_instance.expects(:words).with(instance_of(PageImage), dpi: 300)
        .returns([ { text: "Scanned", line: 0, x: 0.1, y: 0.2, width: 0.3, height: 0.05 } ])

      document.extract!

      assert_equal [ { "text" => "Scanned", "line" => 0, "x" => 0.1, "y" => 0.2, "width" => 0.3, "height" => 0.05, "scanned" => true, "repeated" => false } ], document.pages.second.words
    end

    test "extract! adds the words Tesseract reads on a page with an image to its text layer" do
      document = withheld_documents(:intake)
      expect_poppler
      Tesseract.expects(:available?).returns(true)
      expect_run("pdfimages", "-list", anything, output: image_list(1))
      expect_run("pdftoppm", "-cropbox", "-r", "300", "-f", "1", "-l", "1", anything, output: ppm(300, 600))
      expect_run("pdftoppm", "-cropbox", "-r", "300", "-f", "2", "-l", "2", anything, output: ppm(300, 600))
      Tesseract.any_instance.stubs(:words).returns([ { text: "Whitfield", line: 0, x: 0.1, y: 0.6, width: 0.3, height: 0.05 } ])

      document.extract!

      assert_equal [ [ "Hallström", 0 ], [ "Whitfield", 1 ] ], document.pages.first.words.map { |word| word.values_at("text", "line") }
    end

    test "extract! removes the page images it uploaded when the document is deleted while it worked" do
      document = Document.create!(original: { io: file_fixture("settlement.pdf").open, filename: "renewal.pdf" })
      expect_poppler
      Tesseract.expects(:available?).with { Document.find(document.id).destroy! }.returns(false)

      perform_enqueued_jobs(only: ActiveStorage::PurgeJob) do
        assert_raises(ActiveRecord::RecordNotFound) { document.extract! }
      end

      assert_empty ActiveStorage::Blob.unattached
    end

    test "extract! marks the document failed when Poppler fails" do
      document = withheld_documents(:intake)
      Open3.expects(:capture3).returns([ "", "Syntax Error: Couldn't find trailer dictionary\n", stub(success?: false) ])

      document.extract!

      assert document.reload.failed?
      assert_equal "pdftotext failed: Syntax Error: Couldn't find trailer dictionary", document.failure_message
      assert_empty document.pages
    end

    test "extract! marks the document failed and re-raises an unexpected failure" do
      document = withheld_documents(:intake)
      Open3.expects(:capture3).raises(Errno::ENOMEM)

      assert_raises(Errno::ENOMEM) { document.extract! }

      assert document.reload.failed?
    end

    test "creating a document enqueues its extraction" do
      job = assert_enqueued_with(job: ExtractJob) do
        Document.create!(title: "Larkspur Canyon Lease Renewal", original: { io: file_fixture("settlement.pdf").open, filename: "renewal.pdf" })
      end

      assert_equal [ Document.last ], job.arguments
    end

    test "a blank title defaults to the file's name" do
      document = Document.create!(original: { io: file_fixture("settlement.pdf").open, filename: "settlement.pdf", content_type: "application/pdf" })

      assert_equal "settlement", document.title
    end

    test "requires an attached PDF" do
      {
        nil => "must be attached",
        { io: file_fixture("page.png").open, filename: "page.png" } => "must be a PDF file"
      }.each do |original, message|
        document = Document.new(title: "Intake Form", original:)

        assert_not document.valid?
        assert_includes document.errors[:original], message
      end
    end

    private

    def expect_poppler
      expect_run("pdftotext", "-cropbox", "-bbox-layout", anything, "-", output: <<~XHTML)
        <?xml version="1.0" encoding="UTF-8"?>
        <html xmlns="http://www.w3.org/1999/xhtml">
        <body>
        <doc>
          <page width="72.000000" height="144.000000">
            <flow>
              <block xMin="7.200000" yMin="7.200000" xMax="21.600000" yMax="21.600000">
                <line xMin="7.200000" yMin="7.200000" xMax="21.600000" yMax="21.600000">
                  <word xMin="7.200000" yMin="7.200000" xMax="21.600000" yMax="21.600000">Hallström</word>
                </line>
              </block>
            </flow>
          </page>
          <page width="72.000000" height="144.000000">
          </page>
        </doc>
        </body>
        </html>
      XHTML
      expect_run("pdfinfo", anything, output: "Pages:          2\n")
      expect_run("pdftoppm", "-cropbox", "-r", "150", "-f", "1", "-l", "1", anything, output: ppm(150, 300))
      expect_run("pdftoppm", "-cropbox", "-r", "150", "-f", "2", "-l", "2", anything, output: ppm(150, 300))
    end

    def expect_run(*command, output:)
      Open3.expects(:capture3).with(*command, binmode: true).returns([ output.b, "", stub(success?: true) ])
    end

    def image_list(*pages)
      ([ "page   num  type   width height", "-" * 31 ] + pages.map { |page| "   #{page}     0 image    1700  2200" }).join("\n")
    end

    def ppm(width, height)
      "P6\n#{width} #{height}\n255\n".b + ("\xFF".b * (width * height * 3))
    end
  end
end
