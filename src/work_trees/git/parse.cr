# Git output parsing functions.
# Ported from vendor/worktrunk/src/git/parse.rs

module WorkTrees
  module Git
    # Pure parsers for git porcelain output.
    module Parse
      # Parse `git status --porcelain -z` output into the list of affected
      # filenames. The `-z` format uses NUL separators and handles renames and
      # copies specially:
      #   - Normal entries:  `XY path\0`
      #   - Renames/copies:  `XY new_path\0old_path\0`
      # Both old and new paths are included for renames/copies (needed for
      # overlap detection). Ported from parse.rs `parse_porcelain_z`.
      def self.parse_porcelain_z(output : String) : Array(String)
        files = [] of String
        entries = output.split('\0').reject(&.empty?)
        i = 0
        while i < entries.size
          entry = entries[i]
          i += 1
          # Each entry is "XY path" where XY is exactly 2 status chars.
          next if entry.size < 3

          status = entry[0, 2]
          files << entry[3..]

          # For renames (R) and copies (C) the next field is the old path.
          if (status.starts_with?('R') || status.starts_with?('C')) && i < entries.size
            files << entries[i]
            i += 1
          end
        end
        files
      end

      # Parse untracked (`??`) files from `git status --porcelain -z` output.
      # The old path of a rename/copy is skipped. Ported from parse.rs
      # `parse_untracked_files`.
      def self.parse_untracked_files(output : String) : Array(String)
        files = [] of String
        entries = output.split('\0').reject(&.empty?)
        i = 0
        while i < entries.size
          entry = entries[i]
          i += 1
          next if entry.size < 3

          status = entry[0, 2]
          files << entry[3..] if status == "??"

          # Skip the old path for renames/copies (not collected here).
          i += 1 if status.starts_with?('R') || status.starts_with?('C')
        end
        files
      end
    end
  end
end
