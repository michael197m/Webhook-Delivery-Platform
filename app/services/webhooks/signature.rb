require "openssl"

module Webhooks
  class Signature
    def self.generate(secret:, timestamp:, payload_json:)
      OpenSSL::HMAC.hexdigest(
        "SHA256",
        secret,
        "#{timestamp}.#{payload_json}"
      )
    end
  end
end
