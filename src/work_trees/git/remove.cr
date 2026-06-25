# Worktree removal and branch deletion operations.
# Ported from vendor/worktrunk/src/git/remove.rs

require "./repository"
require "./integration"

module WorkTrees
  module Git
    # How the branch should be handled after worktree removal.
    enum BranchDeletionMode
      Keep        # Never delete the branch
      SafeDelete  # Delete only if integrated (default)
      ForceDelete # Delete even if not merged (-D)

      # Construct from CLI-style flags. `keep_branch` takes precedence over
      # `force_delete`.
      def self.from_flags(keep_branch : Bool, force_delete : Bool) : self
        if keep_branch
          Keep
        elsif force_delete
          ForceDelete
        else
          SafeDelete
        end
      end

      # Whether the branch should be kept (never deleted).
      def should_keep? : Bool
        keep?
      end

      # Whether to force-delete even if unmerged.
      def force? : Bool
        force_delete?
      end
    end

    # Options for worktree removal with optional branch cleanup.
    # Ported from remove.rs `RemoveOptions`.
    struct RemoveOptions
      # Branch name to delete alongside the worktree (nil skips branch handling).
      property branch : String?
      # How to handle the branch (default: SafeDelete).
      property deletion_mode : BranchDeletionMode
      # Integration target for the safety check (nil falls back to HEAD).
      property target_branch : String?
      # Pass --force to the `git worktree remove` fallback.
      property? force_worktree : Bool

      def initialize(
        @branch : String? = nil,
        @deletion_mode : BranchDeletionMode = :safe_delete,
        @target_branch : String? = nil,
        @force_worktree : Bool = false,
      )
      end
    end

    # Outcome of a branch-deletion attempt.
    # Ported from remove.rs `BranchDeletionOutcome` (a Rust enum-with-data,
    # expressed here as a tagged struct sum type).
    abstract struct BranchDeletionOutcome
      # Branch was not deleted — not integrated, and deletion was not forced.
      struct NotDeleted < BranchDeletionOutcome
      end

      # Branch was force-deleted without an integration check.
      struct ForceDeleted < BranchDeletionOutcome
      end

      # Branch was deleted because it was integrated (reason attached).
      struct Integrated < BranchDeletionOutcome
        getter reason : Integration::Reason

        def initialize(@reason : Integration::Reason)
        end
      end

      # Whether the branch was actually deleted.
      def deleted? : Bool
        !is_a?(NotDeleted)
      end
    end

    class Repository
      # Remove a worktree at the given path.
      # When force is true, uses --force to bypass dirty checks.
      def remove_worktree(path : String, force : Bool = false) : Nil
        args = ["worktree", "remove"]
        args << "--force" if force
        args << path
        run_command(args)
      end

      # Rename a worktree into `<git-common-dir>/wt/trash/` and prune git metadata.
      # Ported from remove.rs `stage_worktree_removal`.
      #
      # Returns the staged path on success, or nil if the rename failed (e.g.
      # cross-filesystem, permissions). Callers that get nil should fall back to
      # a direct `git worktree remove`. The caller owns the staged directory and
      # removes it via `cleanup_staged` (typically from a background fiber).
      def stage_worktree_removal(path : String) : String?
        trash_dir = File.join(@git_common_dir, "wt", "trash")
        Dir.mkdir_p(trash_dir) unless Dir.exists?(trash_dir)

        staged = Repository.generate_removing_path(trash_dir, path)

        # Fast: rename to trash (same filesystem = instant metadata op).
        begin
          File.rename(path, staged)
        rescue File::Error
          # Cross-device or permission error — signal the caller to fall back.
          return nil
        end

        prune_worktrees
        staged
      end

      # Remove a previously staged trash directory.
      #
      # For non-force removals, tries `git worktree remove` first, then falls
      # back to a recursive delete. Runs synchronously; callers that want
      # background cleanup should `spawn` this.
      def cleanup_staged(staged : String, force : Bool = false) : Nil
        if force
          rm_rf(staged)
        else
          Cmd.new("git").args(["worktree", "remove", staged]).run
          rm_rf(staged) if Dir.exists?(staged)
        end
      end

      # Generate a staging path for worktree removal.
      #
      # Places the staging directory inside `<git-common-dir>/wt/trash/` so it
      # is hidden from the user's workspace.
      #
      # Format: `<trash-dir>/<name>-<timestamp>`
      def self.generate_removing_path(trash_dir : String, worktree_path : String) : String
        timestamp = Time.utc.to_unix
        name = File.basename(worktree_path)
        File.join(trash_dir, "#{name}-#{timestamp}")
      end

      # Recursively remove a directory tree.
      #
      # Mirrors Rust's `std::fs::remove_dir_all`: symlinks are unlinked rather
      # than followed. We inspect each entry with `follow_symlinks: false` so a
      # symlink loop (e.g. nested `lib/tree_sitter` self-links) cannot trigger
      # "Too many levels of symbolic links" or delete files outside the tree.
      private def rm_rf(path : String) : Nil
        info = File.info?(path, follow_symlinks: false)
        return if info.nil?

        if info.type.directory?
          Dir.children(path).each do |child|
            rm_rf(File.join(path, child))
          end
          Dir.delete(path) rescue nil
        else
          File.delete(path) rescue nil
        end
      end

      # Delete a branch, optionally with force.
      def delete_branch(branch : String, mode : BranchDeletionMode = :safe_delete) : Nil
        case mode
        in .keep?
          # Do nothing
          return
        in .safe_delete?
          args = ["branch", "-d", branch]
        in .force_delete?
          args = ["branch", "-D", branch]
        end
        run_command(args)
      rescue ex : CommandError
        raise ex
      end

      # Prune stale worktree entries.
      def prune_worktrees : Nil
        run_command(["worktree", "prune"])
      rescue CmdError | CommandError
        # Ignore prune errors (no stale entries is not an error). `run_command`
        # raises CmdError via `Cmd#run!`; CommandError is covered defensively.
      end
    end
  end
end
