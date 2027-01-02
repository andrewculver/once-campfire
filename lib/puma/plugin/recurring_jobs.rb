require "puma/plugin"

# Enqueues the sweeps for email that's due, and for webhook history that's old enough to delete. Resque can't schedule
# jobs by itself, and a scheduler process would hold another copy of the app. Each container's web server enqueues
# them, which is fine: each sweep claims what it sends or deletes. It also enqueues the jobs that were held for
# later, such as the next attempt at a webhook delivery, once they're due.
Puma::Plugin.create do
  def start(launcher)
    in_background { every(5.minutes) { EmailNotification.deliver_all_later } }
    in_background { every(15.minutes) { EmailDigest.deliver_all_later } }
    in_background { every(1.hour) { Webhooks::Outgoing::DeliveryHistoryCleanupJob.perform_later } }

    if Rails.configuration.active_job.queue_adapter == :resque
      in_background { every(5.seconds) { ScheduledJobs.enqueue_due } }
    end
  end

  private
    def every(interval)
      loop do
        sleep interval
        Rails.application.executor.wrap { yield }
      rescue => error
        Rails.error.report(error)
      end
    end
end
