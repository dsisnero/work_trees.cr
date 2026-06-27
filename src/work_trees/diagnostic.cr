# Diagnostic report helpers — Crystal port of worktrunk/src/diagnostic.rs
#
# Formats config file sections, strips ANSI codes, truncates log content
# for diagnostic bug reports.

require "lipgloss"

module WorkTrees
  module Diagnostic
    extend self

    MAX_CONTENT_LEN = 4000
    MAX_LOG_SIZE    = 50 * 1024 # 50KB

    # Format a config file section for a diagnostic report.
    # Reads the file and includes its content, truncated if very long.
    def format_config_section(path : String, label : String) : String
      output = "#{label}: #{path}\n"

      if File.exists?(path)
        begin
          content = File.read(path)
          if content.strip.empty?
            output += "(empty file)\n"
          else
            if content.size > MAX_CONTENT_LEN
              output += content[0..MAX_CONTENT_LEN - 1]
              output += "...\n(truncated)\n"
            else
              output += content
              output += "\n" unless output.ends_with?('\n')
            end
          end
        rescue e : IO::Error
          output += "(read failed: #{e.message})\n"
        end
      else
        output += "(file not found)\n"
      end

      output
    end

    # Strip ANSI escape codes from a string for plain-text diagnostic output.
    def strip_ansi_codes(text : String) : String
      Lipgloss::Text.strip_ansi(text)
    end

    # Truncate log content to MAX_LOG_SIZE, keeping the tail (most recent entries).
    def truncate_log(content : String) : String
      return content if content.size <= MAX_LOG_SIZE
      start = content.size - MAX_LOG_SIZE
      # Find next newline to avoid cutting mid-line
      tail = content[start..]
      if idx = tail.index('\n')
        start += idx + 1
      end
      "(log truncated to last ~#{MAX_LOG_SIZE // 1024}KB)\n" + content[start..].to_s
    end
  end
end
