require "test_helper"

class ScheduledJobsTest < ActiveSupport::TestCase
  setup do
    @redis = Redis::Namespace.new("scheduled_jobs_test_#{Process.pid}", redis: Resque.redis.redis)
    ScheduledJobs.stubs(:redis).returns(@redis)

    @enqueued = []
    Resque.stubs(:enqueue_to).with { |*arguments| @enqueued << arguments }
  end

  teardown do
    @redis.del ScheduledJobs::KEY
  end

  test "a job that's due later is held until then, and enqueued once" do
    job = Webhooks::Outgoing::DeliveryHistoryCleanupJob.new
    resque_adapter.enqueue_at job, 1.minute.from_now.to_f

    ScheduledJobs.enqueue_due
    ScheduledJobs.enqueue_due now: 59.seconds.from_now
    assert_empty @enqueued

    ScheduledJobs.enqueue_due now: 1.minute.from_now
    ScheduledJobs.enqueue_due now: 2.minutes.from_now

    queue, wrapper, job_data = @enqueued.sole
    assert_equal "default", queue
    assert_equal ActiveJob::QueueAdapters::ResqueAdapter::JobWrapper, wrapper
    assert_equal [ job.job_id, "Webhooks::Outgoing::DeliveryHistoryCleanupJob" ], job_data.values_at("job_id", "job_class")
  end

  test "the next attempt at a webhook delivery goes to the webhooks queue, with the attempt it's for" do
    delivery = webhook_endpoint.deliveries.create!(event: webhook_event, endpoint_url: WEBHOOK_TEST_URL)

    with_resque_adapter do
      Webhooks::Outgoing::DeliveryJob.perform_later_for delivery, wait: 15.seconds, expected_attempt_count: 1
    end
    ScheduledJobs.enqueue_due now: 15.seconds.from_now

    queue, _wrapper, job_data = @enqueued.sole
    assert_equal "webhooks", queue
    assert_equal 1, job_data["expected_attempt_count"]
    assert_equal [ { "_aj_globalid" => delivery.to_global_id.to_s } ], job_data["arguments"]
  end

  test "a job that another web server took isn't enqueued again" do
    resque_adapter.enqueue_at Webhooks::Outgoing::DeliveryHistoryCleanupJob.new, 1.minute.ago.to_f
    @redis.stubs(:zrem).returns(false)

    ScheduledJobs.enqueue_due

    assert_empty @enqueued
  end

  test "jobs that are due now aren't held" do
    job = Webhooks::Outgoing::DeliveryHistoryCleanupJob.new
    resque_adapter.enqueue job

    assert_equal [ "default", job.job_id ], [ @enqueued.sole.first, @enqueued.sole.last["job_id"] ]
    assert_equal 0, @redis.zcard(ScheduledJobs::KEY)
  end

  private
    def resque_adapter
      ActiveJob::QueueAdapters::ResqueAdapter.new
    end

    def with_resque_adapter
      original, ActiveJob::Base.queue_adapter = ActiveJob::Base.queue_adapter, resque_adapter
      yield
    ensure
      ActiveJob::Base.queue_adapter = original
    end

    # Saved as it is: checking its address would stub the resolver that the connection to Redis uses too.
    def webhook_endpoint
      users(:david).webhooks_outgoing_endpoints.new(name: "Notifier", url: WEBHOOK_TEST_URL, webhook_secret: "secret").tap { it.save!(validate: false) }
    end

    def webhook_event
      users(:david).webhooks_outgoing_events.create!(event_type_id: "message.created", subject: messages(:first), data: {}, api_version: 1)
    end
end
