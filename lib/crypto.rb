require "openssl"
require "base64"
require "securerandom"

module Crypto
  PBKDF2_ITERATIONS = 100_000
  KEY_LENGTH = 32
  DIGEST = "sha256"

  def self.random_salt
    SecureRandom.hex(32)
  end

  def self.derive_key(password, salt)
    OpenSSL::PKCS5.pbkdf2_hmac(password, salt, PBKDF2_ITERATIONS, KEY_LENGTH, DIGEST)
  end

  def self.encrypt(plaintext, key, iv_str = nil)
    cipher = OpenSSL::Cipher.new("aes-256-cbc")
    cipher.encrypt
    cipher.key = key
    iv = iv_str ? Base64.strict_decode64(iv_str) : cipher.random_iv
    cipher.iv = iv
    encrypted = cipher.update(plaintext) + cipher.final
    { encrypted: Base64.strict_encode64(encrypted), iv: Base64.strict_encode64(iv) }
  end

  def self.decrypt(encrypted_b64, key, iv_b64)
    decipher = OpenSSL::Cipher.new("aes-256-cbc")
    decipher.decrypt
    decipher.key = key
    decipher.iv = Base64.strict_decode64(iv_b64)
    decipher.update(Base64.strict_decode64(encrypted_b64)) + decipher.final
  end
end
