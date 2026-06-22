require "rails_helper"

RSpec.describe DeliverWebhookJob, type: :job do
  let(:delivery_id) { 123 }

  it "calls Webhooks::Deliver with the delivery ID" do
    result = ApplicationServiceResult.success
    allow(Webhooks::Deliver).to receive(:call).and_return(result)
    allow(Rails.logger).to receive(:info)

    described_class.perform_now(delivery_id)

    expect(Webhooks::Deliver).to have_received(:call).with(delivery_id: delivery_id)
  end

  it "logs a failure without raising" do
    result = ApplicationServiceResult.failure(error: Webhooks::Errors::DELIVERY_NOT_FOUND)
    allow(Webhooks::Deliver).to receive(:call).and_return(result)
    allow(Rails.logger).to receive(:error)

    expect { described_class.perform_now(delivery_id) }.not_to raise_error
    expect(Rails.logger).to have_received(:error).with(
      include(
        "delivery_id=#{delivery_id}",
        Webhooks::Errors::DELIVERY_NOT_FOUND
      )
    )
  end
end
