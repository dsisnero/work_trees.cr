# Pager detection and configuration — Crystal port of worktrunk/src/pager.rs
# and worktrunk/src/help_pager.rs
#
# Following git's pager precedence: GIT_PAGER → core.pager → PAGER → "less"

module WorkTrees
  module Pager
    extend self

    # Parse a pager value, treating empty strings and "cat" as "no pager".
    def parse_pager_value(value : String) : String?
      trimmed = value.strip
      return nil if trimmed.empty? || trimmed == "cat"
      trimmed
    end

    # Compute LESS flags by appending our required flags to the user's
    # existing LESS setting. Ensures F (quit if one screen), R (colors),
    # X (no termcap init) are always active.
    def compute_less_flags(user_less : String?) : String
      base = user_less || ""
      if base.empty?
        " -FRX"
      else
        "#{base} -FRX"
      end
    end
  end
end
