require "rails_helper"

RSpec.describe ApplicationServiceResult do
  describe ".success" do
    it "builds a successful result" do
      result = described_class.success

      expect(result).to be_success
      expect(result).not_to be_failure
      expect(result.error).to be_nil
    end

    it "supports data" do
      data = { delivery_id: 123 }

      result = described_class.success(data: data)

      expect(result.data).to eq(data)
    end

    it "supports metadata" do
      metadata = { request_id: "request-123" }

      result = described_class.success(metadata: metadata)

      expect(result.metadata).to eq(metadata)
    end
  end

  describe ".failure" do
    it "builds a failed result" do
      result = described_class.failure(error: Webhooks::Errors::HTTP_ERROR)

      expect(result).to be_failure
      expect(result).not_to be_success
      expect(result.error).to eq(Webhooks::Errors::HTTP_ERROR)
    end

    it "supports data and metadata" do
      data = { response_code: 503 }
      metadata = { retryable: true }

      result = described_class.failure(
        error: Webhooks::Errors::HTTP_ERROR,
        data: data,
        metadata: metadata
      )

      expect(result.data).to eq(data)
      expect(result.metadata).to eq(metadata)
    end
  end
end
