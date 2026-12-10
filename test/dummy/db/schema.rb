# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_09_050647) do
  create_table "active_storage_attachments", force: :cascade do |t|
    t.string "name", null: false
    t.string "record_type", null: false
    t.bigint "record_id", null: false
    t.bigint "blob_id", null: false
    t.datetime "created_at", null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", force: :cascade do |t|
    t.string "key", null: false
    t.string "filename", null: false
    t.string "content_type"
    t.text "metadata"
    t.string "service_name", null: false
    t.bigint "byte_size", null: false
    t.string "checksum"
    t.datetime "created_at", null: false
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
  end

  create_table "active_storage_variant_records", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "withheld_documents", force: :cascade do |t|
    t.string "title", null: false
    t.string "status", default: "pending", null: false
    t.text "failure_message"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "withheld_pages", force: :cascade do |t|
    t.integer "document_id", null: false
    t.integer "number", null: false
    t.float "width", null: false
    t.float "height", null: false
    t.json "words", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["document_id", "number"], name: "index_withheld_pages_on_document_id_and_number", unique: true
  end

  create_table "withheld_redactions", force: :cascade do |t|
    t.integer "page_id", null: false
    t.float "x", null: false
    t.float "y", null: false
    t.float "width", null: false
    t.float "height", null: false
    t.string "status", default: "suggested", null: false
    t.string "source", default: "user", null: false
    t.string "category"
    t.text "reason"
    t.text "text"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["page_id"], name: "index_withheld_redactions_on_page_id"
  end

  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "withheld_pages", "withheld_documents", column: "document_id"
  add_foreign_key "withheld_redactions", "withheld_pages", column: "page_id"
end
