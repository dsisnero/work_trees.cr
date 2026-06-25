# Worktree removal and branch deletion operations.
# Ported from vendor/worktrunk/src/git/remove.rs

require "./repository"
require "./integration"
require "./ref_snapshot"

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

    # Result of `delete_branch_if_safe`.
    # Ported from remove.rs `BranchDeletionResult`.
    struct BranchDeletionResult
      getter outcome : BranchDeletionOutcome
      # The ref actually checked against.
      getter integration_target : String

      def initialize(@outcome : BranchDeletionOutcome, @integration_target : String)
      end
    end

    # Result of `remove_worktree_with_cleanup`.
    # Ported from remove.rs `RemovalOutput`.
    struct RemovalOutput
      # Outcome of branch handling, faithful to upstream's
      # `Option<anyhow::Result<BranchDeletionResult>>`:
      # - `nil` when branch deletion was skipped (no branch, or Keep mode).
      # - a `BranchDeletionResult` when deletion was attempted and succeeded.
      # - an `Exception` when the `git branch -D` step failed (callers decide
      #   how to surface it — the foreground path reports it, the picker ignores
      #   it best-effort).
      getter branch_result : (BranchDeletionResult | Exception)?

      # Path to the staged trash directory on the fast path; `nil` when the
      # fast-path rename failed and the fallback `git worktree remove` was used.
      getter staged_path : String?

      def initialize(
        @branch_result : (BranchDeletionResult | Exception)? = nil,
        @staged_path : String? = nil,
      )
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

      # Remove a worktree with fsmonitor cleanup, fast-path trash staging, and
      # optional safe branch deletion. Ported from remove.rs
      # `remove_worktree_with_cleanup`.
      #
      # Flow: (1) stop the fsmonitor daemon for the target worktree (best
      # effort, while the path still exists); (2) fast-path stage the worktree
      # into `<git-common-dir>/wt/trash/`, falling back to `git worktree remove`
      # when the rename fails; (3) when a branch is supplied and the deletion
      # mode is not Keep, delete it via `delete_branch_if_safe`.
      #
      # The caller owns cleanup of `RemovalOutput#staged_path` (typically a
      # background `spawn { cleanup_staged(...) }`) and decides how to surface a
      # captured branch-deletion error in `RemovalOutput#branch_result` —
      # worktree removal is the primary operation, so branch-deletion failures
      # are captured rather than raised.
      def remove_worktree_with_cleanup(
        worktree_path : String,
        options : RemoveOptions,
        snapshot : RefSnapshot? = nil,
      ) : RemovalOutput
        # Stop fsmonitor daemon (best effort — prevents zombie daemons with
        # builtin fsmonitor). Must happen while the worktree path still exists.
        begin
          worktree_at(worktree_path).run_command(["fsmonitor--daemon", "stop"])
        rescue
          # Best effort: daemon not running / subcommand unavailable is fine.
        end

        # Fast path: rename into the trash dir (instant on same filesystem),
        # then prune. Fall back to `git worktree remove` if the rename fails.
        staged_path = stage_worktree_removal(worktree_path)
        remove_worktree(worktree_path, options.force_worktree?) if staged_path.nil?

        branch_result : (BranchDeletionResult | Exception)? = nil
        if (branch = options.branch) && !options.deletion_mode.should_keep?
          target = options.target_branch || "HEAD"
          branch_result =
            begin
              delete_branch_if_safe(branch, target, options.deletion_mode.force?, snapshot)
            rescue ex
              ex
            end
        end

        RemovalOutput.new(branch_result, staged_path)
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

      # Delete a branch if its content is integrated into the target, or if
      # `force_delete` is set. Ported from remove.rs `delete_branch_if_safe`.
      #
      # Returns a `BranchDeletionResult` rather than raising for the
      # "not integrated" case — that is a normal outcome the caller decides how
      # to surface. Only `git branch -D` failures propagate (as `CmdError`).
      #
      # `integration_target` reflects the ref actually checked: when the local
      # target is strictly behind its upstream, `integration_reason` substitutes
      # the upstream ref so users don't get false negatives. `snapshot` is an
      # optional point-in-time `RefSnapshot` threaded into `integration_reason`.
      def delete_branch_if_safe(
        branch_name : String,
        target : String,
        force_delete : Bool,
        snapshot : RefSnapshot? = nil,
      ) : BranchDeletionResult
        if force_delete
          run_command(["branch", "-D", branch_name])
          return BranchDeletionResult.new(BranchDeletionOutcome::ForceDeleted.new, target)
        end

        effective_target, reason = integration_reason(branch_name, target, snapshot)
        outcome = if reason
                    run_command(["branch", "-D", branch_name])
                    BranchDeletionOutcome::Integrated.new(reason)
                  else
                    BranchDeletionOutcome::NotDeleted.new
                  end
        BranchDeletionResult.new(outcome, effective_target)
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
