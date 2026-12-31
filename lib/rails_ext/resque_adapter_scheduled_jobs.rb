require "active_job/queue_adapters/resque_adapter"

# Active Job's Resque adapter hands the jobs that are due later to resque-scheduler, and raises without it.
# They wait in ScheduledJobs instead.
module ResqueAdapterScheduledJobs
  def enqueue_at(job, timestamp)
    ScheduledJobs.add job, at: timestamp
  end
end

ActiveJob::QueueAdapters::ResqueAdapter.prepend ResqueAdapterScheduledJobs
