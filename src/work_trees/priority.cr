# Process priority management — Crystal port of worktrunk/src/priority.rs
#
# Lowers process priority for background work (background `wt remove` cleanup,
# stale-trash sweeps, `step copy-ignored`). Wraps the current process in
# `taskpolicy -b` on macOS (PRIO_DARWIN_BG) or `nice`/`ionice` on Linux.
#
# Also exports FOREGROUND_ENV_VAR for background hook context signalling
# so background-hook descendants can yield priority.

module WorkTrees
  module Priority
    FOREGROUND_ENV_VAR    = "WORKTRUNK_FOREGROUND"
    BACKGROUND_HOOK_VALUE = "-1"

    # Returns true when wt detects the current process is running inside
    # a background hook pipeline.
    def self.in_background_hook? : Bool
      val = ENV[FOREGROUND_ENV_VAR]?
      background_hook_value?(val)
    end

    # Check if the given value matches the background hook sentinel.
    def self.background_hook_value?(value : String?) : Bool
      value == BACKGROUND_HOOK_VALUE
    end

    # Build a command tuple `{program, args}`.
    #
    # When `lower` is true on macOS, wraps in `taskpolicy -b`. On Linux,
    # wraps in `nice`/`ionice`. On other platforms, returns bare command.
    def self.command(program : String, lower : Bool) : NamedTuple(program: String, args: Array(String))
      return {program: program, args: [] of String} unless lower

      {% if flag?(:darwin) %}
        {program: "/usr/sbin/taskpolicy", args: ["-b", program]}
      {% elsif flag?(:linux) %}
        linux_low_priority_command(program, has_ionice?)
      {% else %}
        {program: program, args: [] of String}
      {% end %}
    end

    # Lower the current process's scheduling and I/O priority.
    # Non-fatal: if a helper binary is missing or fails, we proceed at
    # normal priority. No-op on non-Unix.
    def self.lower_current_process : Nil
      {% if flag?(:darwin) %}
        pid = Process.pid.to_s
        Process.run("/usr/sbin/taskpolicy", ["-b", "-p", pid],
          input: :close, output: :close, error: :close,
        )
      {% elsif flag?(:linux) %}
        pid = Process.pid.to_s
        Process.run("renice", ["-n", "19", "-p", pid],
          input: :close, output: :close, error: :close,
        )
        if has_ionice?
          Process.run("ionice", ["-c", "3", "-p", pid],
            input: :close, output: :close, error: :close,
          )
        end
      {% end %}
    rescue
      nil
    end

    # Check if `ionice` is available on PATH (Linux only).
    private def self.has_ionice? : Bool
      {% if flag?(:linux) %}
        Process.find_executable("ionice") ? true : false
      {% else %}
        false
      {% end %}
    end

    # Build Linux low-priority command wrapping logic (testable).
    private def self.linux_low_priority_command(
      program : String,
      has_ionice : Bool,
    ) : NamedTuple(program: String, args: Array(String))
      if has_ionice
        {program: "ionice", args: ["-c", "3", "--", "nice", "-n", "19", "--", program]}
      else
        {program: "nice", args: ["-n", "19", "--", program]}
      end
    end
  end
end
