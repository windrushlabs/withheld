class CreateWithheldTables < ActiveRecord::Migration[8.1]
  def change
    create_table :withheld_documents do |t|
      t.string :title, null: false
      t.string :status, null: false, default: "pending"
      t.text :failure_message

      t.timestamps
    end

    create_table :withheld_pages do |t|
      t.references :document, null: false, foreign_key: { to_table: :withheld_documents }, index: false
      t.integer :number, null: false
      t.float :width, null: false
      t.float :height, null: false
      t.json :words, null: false

      t.timestamps
    end
    add_index :withheld_pages, %i[document_id number], unique: true

    create_table :withheld_redactions do |t|
      t.references :page, null: false, foreign_key: { to_table: :withheld_pages }
      t.float :x, null: false
      t.float :y, null: false
      t.float :width, null: false
      t.float :height, null: false
      t.string :status, null: false, default: "suggested"
      t.string :source, null: false, default: "user"
      t.string :category
      t.text :reason
      t.text :text

      t.timestamps
    end
  end
end
