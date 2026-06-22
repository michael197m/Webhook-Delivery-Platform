require "rails_helper"

RSpec.describe Webhooks::Signature do
  describe ".generate" do
    let(:secret) { "test-secret" }
    let(:timestamp) { 1_718_979_200 }
    let(:payload_json) { '{"order_id":123,"total":"99.99"}' }

    it "generates a deterministic signature" do
      signature = described_class.generate(
        secret: secret,
        timestamp: timestamp,
        payload_json: payload_json
      )

      expect(signature).to eq(
        OpenSSL::HMAC.hexdigest(
          "SHA256",
          secret,
          "#{timestamp}.#{payload_json}"
        )
      )
    end

    it "changes when the secret changes" do
      original = described_class.generate(
        secret: secret,
        timestamp: timestamp,
        payload_json: payload_json
      )
      changed = described_class.generate(
        secret: "different-secret",
        timestamp: timestamp,
        payload_json: payload_json
      )

      expect(changed).not_to eq(original)
    end

    it "changes when the payload changes" do
      original = described_class.generate(
        secret: secret,
        timestamp: timestamp,
        payload_json: payload_json
      )
      changed = described_class.generate(
        secret: secret,
        timestamp: timestamp,
        payload_json: '{"order_id":456}'
      )

      expect(changed).not_to eq(original)
    end
  end
end
