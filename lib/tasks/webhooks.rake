namespace :webhooks do
  desc "Enqueue deliveries whose retry time is due"
  task retry_due_deliveries: :environment do
    enqueued_count = RetryDueWebhookDeliveriesJob.perform_now
    puts "Enqueued #{enqueued_count} due webhook deliveries"
  end
end
