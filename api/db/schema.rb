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

ActiveRecord::Schema[8.1].define(version: 2026_12_08_090000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "citext"
  enable_extension "pg_catalog.plpgsql"

  # Custom types defined in this database.
  # Note that some types may not work with other database engines. Be careful if changing database.
  create_enum "link_scan_status", ["pending", "clean", "flagged"]

  create_table "links", force: :cascade do |t|
    t.bigint "user_id"
    t.string "code", null: false
    t.text "destination_url", null: false
    t.boolean "custom_alias", default: false, null: false
    t.integer "clicks_count", default: 0, null: false
    t.boolean "stats_public", default: true, null: false
    t.datetime "disabled_at"
    t.datetime "deleted_at"
    t.enum "scan_status", default: "pending", null: false, enum_type: "link_scan_status"
    t.datetime "flagged_at"
    t.string "flag_reason"
    t.datetime "last_scanned_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "analytics_enabled", default: false, null: false
    t.index ["code"], name: "index_links_on_code", unique: true
    t.index ["user_id", "created_at"], name: "index_links_on_user_id_and_created_at", order: { created_at: :desc }
  end

  create_table "sessions", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "user_agent"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "token_digest", null: false
    t.index ["token_digest"], name: "index_sessions_on_token_digest", unique: true
    t.index ["user_id"], name: "index_sessions_on_user_id"
  end

  create_table "users", force: :cascade do |t|
    t.citext "email", null: false
    t.string "password_digest"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "google_uid"
    t.datetime "legal_accepted_at"
    t.index ["email"], name: "index_users_on_email", unique: true
    t.index ["google_uid"], name: "index_users_on_google_uid", unique: true
  end

  add_foreign_key "links", "users"
  add_foreign_key "sessions", "users"
end
