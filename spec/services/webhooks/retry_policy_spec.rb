require "rails_helper"

RSpec.describe Webhooks::RetryPolicy do
  subject(:policy) { described_class.new }

  describe "#max_attempts" do
    it "defaults to 5" do
      expect(policy.max_attempts).to eq(5)
    end
  end

  describe "#retryable?" do
    it "returns true when attempt count is less than max attempts" do
      expect(policy.retryable?(4)).to be(true)
    end

    it "returns false when attempt count equals max attempts" do
      expect(policy.retryable?(5)).to be(false)
    end
  end

  describe "#exhausted?" do
    it "returns true when attempt count is at least max attempts" do
      expect(policy.exhausted?(5)).to be(true)
      expect(policy.exhausted?(6)).to be(true)
    end
  end

  describe "#next_retry_at" do
    let(:now) { Time.zone.parse("2026-06-21 12:00:00") }

    it "returns the expected deterministic delays" do
      expect(policy.next_retry_at(1, now: now)).to eq(now + 30.seconds)
      expect(policy.next_retry_at(2, now: now)).to eq(now + 2.minutes)
      expect(policy.next_retry_at(3, now: now)).to eq(now + 10.minutes)
      expect(policy.next_retry_at(4, now: now)).to eq(now + 30.minutes)
    end

    it "returns nil when attempts are exhausted" do
      expect(policy.next_retry_at(5, now: now)).to be_nil
    end
  end
end
