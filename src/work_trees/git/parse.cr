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

      # Parse the default branch name from the short symbolic ref of
      # `<remote>/HEAD` (e.g. "origin/main"). Strips the leading "<remote>/" and
      # returns the branch, or nil when the trimmed result is empty. Ported from
      # parse.rs `DefaultBranchName::from_local` (upstream's empty-name error
      # maps to nil here — the caller falls back).
      def self.default_branch_from_local(remote : String, output : String) : String?
        trimmed = output.strip
        prefix = "#{remote}/"
        branch = trimmed.starts_with?(prefix) ? trimmed[prefix.size..] : trimmed
        branch.empty? ? nil : branch
      end

      # Parse the default branch from `git ls-remote --symref <remote> HEAD`
      # output: the first `ref: refs/heads/<branch>\tHEAD` line wins. Returns nil
      # when no symbolic ref is found. Ported from parse.rs
      # `DefaultBranchName::from_remote`.
      def self.default_branch_from_remote(output : String) : String?
        output.each_line do |line|
          symref = line.lchop?("ref: ")
          next unless symref

          tab = symref.index('\t')
          next unless tab

          ref_path = symref[0, tab]
          if branch = ref_path.lchop?("refs/heads/")
            return branch
          end
        end
        nil
      end
    end
  end
end
