require "rails_helper"

RSpec.describe RetryDueWebhookDeliveriesJob, type: :job do
  subject(:perform_job) { described_class.perform_now }

  let(:now) { Time.zone.parse("2026-06-21 12:00:00") }

  before do
    allow(Time).to receive(:current).and_return(now)
  end

  it "enqueues a due retrying delivery" do
    delivery = create(
      :webhook_delivery,
      status: "retrying",
      next_attempt_at: now
    )

    expect { perform_job }.to have_enqueued_job(DeliverWebhookJob).with(delivery.id)
  end

  it "does not enqueue a future retrying delivery" do
    create(
      :webhook_delivery,
      status: "retrying",
      next_attempt_at: now + 1.minute
    )

    expect { perform_job }.not_to have_enqueued_job(DeliverWebhookJob)
  end

  %w[dead delivered pending].each do |status|
    it "does not enqueue a #{status} delivery" do
      create(
        :webhook_delivery,
        status: status,
        next_attempt_at: now - 1.minute
      )

      expect { perform_job }.not_to have_enqueued_job(DeliverWebhookJob)
    end
  end

  it "logs the number of jobs enqueued" do
    create_list(
      :webhook_delivery,
      2,
      status: "retrying",
      next_attempt_at: now
    )
    allow(Rails.logger).to receive(:info)

    expect(perform_job).to eq(2)
    expect(Rails.logger).to have_received(:info).with(
      "Enqueued 2 due webhook deliveries"
    )
  end
end
