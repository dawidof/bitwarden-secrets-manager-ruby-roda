require "sqlite3"
require_relative "crypto"

class Storage
  DB_PATH = File.join(__dir__, "..", "data", "bw_editor.db")

  def initialize
    FileUtils.mkdir_p(File.dirname(DB_PATH))
    @db = SQLite3::Database.new(DB_PATH)
    setup_schema
  end

  def setup_schema
    @db.execute_batch(<<~SQL)
      CREATE TABLE IF NOT EXISTS master_key (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        password_salt TEXT NOT NULL,
        password_verifier TEXT NOT NULL,
        verifier_iv TEXT NOT NULL
      );

      CREATE TABLE IF NOT EXISTS profiles (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL UNIQUE,
        encrypted_access_token TEXT NOT NULL,
        encrypted_organization_id TEXT NOT NULL,
        salt TEXT NOT NULL,
        iv TEXT NOT NULL,
        created_at TEXT DEFAULT (datetime('now'))
      );
    SQL
  end

  def master_password_set?
    @db.get_first_value("SELECT COUNT(*) FROM master_key") > 0
  end

  def set_master_password(password)
    salt = Crypto.random_salt
    @db.execute("DELETE FROM master_key")
    @db.execute("DELETE FROM profiles")
    key = Crypto.derive_key(password, salt)
    result = Crypto.encrypt("VERIFIED", key)
    @db.execute(
      "INSERT INTO master_key (id, password_salt, password_verifier, verifier_iv) VALUES (1, ?, ?, ?)",
      [salt, result[:encrypted], result[:iv]]
    )
  end

  def verify_master_password(password)
    row = @db.get_first_row("SELECT password_salt, password_verifier, verifier_iv FROM master_key WHERE id = 1")
    return nil unless row
    salt, verifier, iv = row
    key = Crypto.derive_key(password, salt)
    Crypto.decrypt(verifier, key, iv) == "VERIFIED"
  rescue
    false
  end

  def master_key(password)
    row = @db.get_first_row("SELECT password_salt FROM master_key WHERE id = 1")
    return nil unless row
    Crypto.derive_key(password, row[0])
  end

  def list_profiles(master_key)
    rows = @db.execute("SELECT id, name, encrypted_access_token, encrypted_organization_id, salt, iv FROM profiles ORDER BY name")
    rows.map do |id, name, enc_token, enc_org_id, salt, iv|
      begin
        profile_key = Crypto.derive_key(master_key[0, 32], salt)
        token = Crypto.decrypt(enc_token, profile_key, iv)
        org_id = Crypto.decrypt(enc_org_id, profile_key, iv)
        { id: id, name: name, access_token: token, organization_id: org_id }
      rescue => e
        $stderr.puts "[DEBUG] list_profiles: failed to decrypt profile #{id} (#{name}): #{e.message}"
        nil
      end
    end.compact
  end

  def add_profile(name, access_token, organization_id, master_key)
    salt = Crypto.random_salt
    profile_key = Crypto.derive_key(master_key[0, 32], salt)
    token_enc = Crypto.encrypt(access_token, profile_key)
    org_enc = Crypto.encrypt(organization_id, profile_key, token_enc[:iv])
    @db.execute(
      "INSERT INTO profiles (name, encrypted_access_token, encrypted_organization_id, salt, iv) VALUES (?, ?, ?, ?, ?)",
      [name, token_enc[:encrypted], org_enc[:encrypted], salt, token_enc[:iv]]
    )
  rescue SQLite3::ConstraintException
    raise "A profile with that name already exists"
  end

  def delete_profile(id)
    @db.execute("DELETE FROM profiles WHERE id = ?", [id])
  end

  def unlock_profile(id, master_key)
    row = @db.get_first_row("SELECT encrypted_access_token, encrypted_organization_id, salt, iv FROM profiles WHERE id = ?", [id])
    return nil unless row
    enc_token, enc_org_id, salt, iv = row
    profile_key = Crypto.derive_key(master_key[0, 32], salt)
    {
      access_token: Crypto.decrypt(enc_token, profile_key, iv),
      organization_id: Crypto.decrypt(enc_org_id, profile_key, iv)
    }
  rescue
    nil
  end
end
