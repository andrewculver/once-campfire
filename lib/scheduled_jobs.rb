# Holds the jobs that are due later, such as the next attempt at a webhook delivery that failed, until it's time to
# run them. Resque runs a job as soon as a worker is free, and its scheduler is a process of its own that would hold
# another copy of the app. So they wait in a Redis sorted set instead, scored by the time they're due, and each
# container's web server enqueues the ones whose time has come.
module ScheduledJobs
  extend self

  KEY = "scheduled_jobs"

  def add(job, at:)
    redis.zadd KEY, at.to_f, ActiveSupport::JSON.encode(job.serialize)
  end

  # Removing a job from the set is what claims it, so when several web servers find it due, one of them enqueues it.
  def enqueue_due(now: Time.current)
    redis.zrangebyscore(KEY, "-inf", now.to_f).each do |payload|
      if redis.zrem(KEY, payload)
        job = ActiveSupport::JSON.decode(payload)
        Resque.enqueue_to job["queue_name"], ActiveJob::QueueAdapters::ResqueAdapter::JobWrapper, job
      end
    end
  end

  private
    def redis
      Resque.redis
    end
end
