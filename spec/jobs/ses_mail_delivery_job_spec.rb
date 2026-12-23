require "spec_helper"

describe SesMailDeliveryJob do
  let(:user) { FactoryBot.create(:user) }
  let(:addresses) { Array.new(50) { |i| "example#{i}@example.com" } }
  let(:email) { FactoryBot.create(:mass_email, sent_by: user, email_addresses: addresses) }
  let(:queue) { ActiveJob::Base.queue_adapter }

  before do
    queue.perform_enqueued_jobs = false
    queue.perform_enqueued_at_jobs = false
    ActionMailer::Base.deliveries.clear
    email
    queue.enqueued_jobs.clear # creating the user queues its own email
  end

  def perform(job)
    ActiveJob::Base.execute(job.deep_stringify_keys)
  end

  # Make the next delivery attempt fail the way SES does when we send too fast
  def throttle_next_delivery
    throttled = false
    allow_any_instance_of(Mail::TestMailer).to receive(:deliver!).and_wrap_original do |original, message|
      next original.call(message) if throttled

      throttled = true
      raise Aws::SES::Errors::Throttling.new(nil, "Maximum sending rate exceeded.")
    end
  end

  it "is used to deliver mass emails" do
    email.send_emails

    expect(queue.enqueued_jobs.pluck("job_class").uniq).to eq(["SesMailDeliveryJob"])
  end

  it "tries a throttled email again later, sending it to everybody exactly once" do
    freeze_time
    email.send_emails
    first_job, second_job = queue.enqueued_jobs.dup
    queue.enqueued_jobs.clear
    throttle_next_delivery

    perform(first_job)

    expect(ActionMailer::Base.deliveries).to be_empty
    expect(queue.enqueued_jobs.size).to eq(1)
    retried_job = queue.enqueued_jobs.first
    expect(retried_job[:at]).to be > Time.current.to_f

    perform(second_job)
    perform(retried_job)

    recipients = ActionMailer::Base.deliveries.flat_map(&:bcc)
    expect(recipients).to match_array(addresses + [user.email])
    expect(queue.enqueued_jobs.size).to eq(1) # nothing was queued again
  end
end
