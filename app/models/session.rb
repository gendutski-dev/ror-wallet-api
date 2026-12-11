class Session < ApplicationRecord
  TTL = 24.hours

  belongs_to :user

  validates :token_digest, :expires_at, presence: true

  scope :active, -> { where(expires_at: Time.current..) }

  def self.digest(token)
    Digest::SHA256.hexdigest(token.to_s)
  end

  # Returns [session, original_token]. The original token is only present here,
  # only the digest is stored in the database.
  def self.issue_for(user)
    token   = SecureRandom.urlsafe_base64(32)
    session = create!(
      user:         user,
      token_digest: digest(token),
      expires_at:   TTL.from_now,
      last_used_at: Time.current
    )
    [ session, token ]
  end

  def self.find_active_by_token(token)
    return nil if token.blank?
    active.find_by(token_digest: digest(token))
  end
end
