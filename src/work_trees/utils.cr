# General utilities — Crystal port of worktrunk/src/utils.rs
#
# Time helpers for timestamps, ISO 8601 formatting.

require "time"

module WorkTrees
  module Utils
    extend self

    # Get current Unix timestamp in seconds.
    # When WORKTRUNK_TEST_EPOCH env var is set, returns that value instead.
    def epoch_now : UInt64
      if val = ENV["WORKTRUNK_TEST_EPOCH"]?
        val.to_u64? || Time.utc.to_unix.to_u64!
      else
        Time.utc.to_unix.to_u64!
      end
    end

    # Format a Unix timestamp as ISO 8601 string.
    def format_timestamp_iso8601(timestamp : UInt64) : String
      if timestamp > Int64::MAX.to_u64
        return "invalid-timestamp(#{timestamp})"
      end
      begin
        time = Time.unix(timestamp.to_i64)
        time.to_rfc3339(fraction_digits: 0)
      rescue ArgumentError
        "invalid-timestamp(#{timestamp})"
      end
    end

    # Format the current time as ISO 8601 string.
    def now_iso8601 : String
      format_timestamp_iso8601(epoch_now)
    end
  end
end
