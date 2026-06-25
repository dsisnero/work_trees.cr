# Integration detection for safe branch operations.
# Ported from vendor/worktrunk/src/git/repository/integration.rs
#
# Checks whether a branch is fully integrated (merged) into a target branch.
# Used by 'remove' to safely delete branches and by 'merge' to detect completion.
#
# Detection levels (ordered by cost, cheapest first), matching upstream
# `check_integration` priority:
#   1. SameCommit       — identical HEAD SHAs
#   2. Ancestor         — merge-base --is-ancestor check
#   3. NoAddedChanges   — empty three-dot diff (no files beyond merge-base)
#   4. TreesMatch       — identical tree SHAs
#   5. MergeAddsNothing — merging branch into target would not change its tree
#   6. PatchIdMatch     — branch's squashed diff matches a single target commit

require "./repository"
require "./ref_snapshot"

module WorkTrees
  module Git
    module Integration
      # How many commits the patch-id squash-merge fallback will walk on the
      # target side before giving up. Ported from integration.rs
      # `PATCH_ID_SCAN_MAX_COMMITS`. Conservative: a branch squash-merged but
      # now more than this many commits behind the tip is reported as not
      # integrated (the safe direction — kept, not wrongly deleted).
      PATCH_ID_SCAN_MAX_COMMITS = 500

      # Reason why a branch is considered integrated. Ported from
      # integration.rs `IntegrationReason` (priority order, cheapest first).
      enum Reason
        SameCommit       # Branch HEAD is literally the same commit as target.
        Ancestor         # Branch HEAD is an ancestor of target.
        NoAddedChanges   # Three-dot diff (target...branch) shows no files.
        TreesMatch       # Branch tree SHA equals target tree SHA.
        MergeAddsNothing # Merging branch into target would not change its tree.
        PatchIdMatch     # Branch's squashed diff matches a single target commit.

        # Human-readable phrase expecting the target name to follow
        # (e.g. "same commit as" + "main"). Ported from
        # integration.rs `IntegrationReason::description`.
        def to_s(io : IO) : Nil
          case self
          in .same_commit?        then io << "same commit as"
          in .ancestor?           then io << "ancestor of"
          in .no_added_changes?   then io << "no added changes on"
          in .trees_match?        then io << "tree matches"
          in .merge_adds_nothing? then io << "all changes in"
          in .patch_id_match?     then io << "all changes in"
          end
        end

        # Kebab-case identifier for JSON output. Ported from integration.rs
        # `IntegrationReason` strum kebab-case `into()`.
        def json_str : String
          case self
          in .same_commit?        then "same-commit"
          in .ancestor?           then "ancestor"
          in .no_added_changes?   then "no-added-changes"
          in .trees_match?        then "trees-match"
          in .merge_adds_nothing? then "merge-adds-nothing"
          in .patch_id_match?     then "patch-id-match"
          end
        end
      end

      # Result of the combined merge-tree + patch-id integration probe.
      # Ported from integration.rs `MergeProbeResult`.
      struct MergeProbeResult
        # Whether merging the branch into target would change target's tree.
        getter? would_merge_add : Bool
        # Whether patch-id matching found the branch's squashed diff in a
        # target commit (only meaningful when merge-tree conflicted).
        getter? patch_id_match : Bool

        def initialize(@would_merge_add : Bool, @patch_id_match : Bool)
        end
      end

      # Check if `branch` is fully integrated into `target`.
      # Returns true if the branch can be safely deleted.
      def self.check(repo : Repository, branch : String, target : String) : Bool
        !reason(repo, branch, target).nil?
      end

      # Return the reason why `branch` is integrated into `target`, or nil.
      def self.reason(repo : Repository, branch : String, target : String) : Reason?
        # Level 1: Same commit
        branch_sha = branch_sha(repo, branch)
        target_sha = branch_sha(repo, target)
        if branch_sha && target_sha && branch_sha == target_sha
          return Reason::SameCommit
        end

        # Level 2: Ancestor check
        if repo.run_command_check(["merge-base", "--is-ancestor", branch, target])
          return Reason::Ancestor
        end

        # Level 3: No added changes (empty three-dot diff)
        if no_diff?(repo, branch, target)
          return Reason::NoAddedChanges
        end

        # Level 4: Tree match
        if trees_match?(repo, branch, target)
          return Reason::TreesMatch
        end

        # Levels 5+6: merge-tree simulation, with patch-id squash fallback.
        probe = merge_probe(repo, branch, target)
        return Reason::MergeAddsNothing unless probe.would_merge_add?
        return Reason::PatchIdMatch if probe.patch_id_match?

        nil
      end

      # Get the SHA for a branch, returning nil if it doesn't exist.
      private def self.branch_sha(repo, branch) : String?
        result = Cmd.new("git")
          .args(["rev-parse", "--verify", "refs/heads/#{branch}"])
          .current_dir(repo.discovery_path)
          .run
        result.success? ? result.stdout.strip : nil
      end

      # Check if two branches have identical tree SHAs.
      private def self.trees_match?(repo, branch, target) : Bool
        b_tree = tree_sha(repo, branch)
        return false unless b_tree
        t_tree = tree_sha(repo, target)
        return false unless t_tree
        b_tree == t_tree
      end

      private def self.tree_sha(repo, ref) : String?
        result = Cmd.new("git")
          .args(["rev-parse", "#{ref}^{tree}"])
          .current_dir(repo.discovery_path)
          .run
        result.success? ? result.stdout.strip : nil
      end

      # Check if diff between branches is empty.
      private def self.no_diff?(repo, branch, target) : Bool
        repo.run_command_check(["diff", "--quiet", "#{target}...#{branch}"])
      end

      # Combined merge-tree + patch-id integration probe.
      # Ported from integration.rs `merge_integration_probe`.
      private def self.merge_probe(repo, branch, target) : MergeProbeResult
        # Orphan branches (no common ancestor) can't be merge-tree simulated
        # (git refuses to merge unrelated histories) and always have unique
        # changes.
        if merge_base(repo, target, branch).nil?
          return MergeProbeResult.new(would_merge_add: true, patch_id_match: false)
        end

        case would_merge_add_to_target(repo, branch, target)
        when false
          MergeProbeResult.new(would_merge_add: false, patch_id_match: false)
        when true
          MergeProbeResult.new(would_merge_add: true, patch_id_match: false)
        else
          # merge-tree conflicted (both sides modified the same files). Fall
          # back to patch-id matching to catch squash merges.
          matched = squash_merged_via_patch_id?(repo, branch, target)
          MergeProbeResult.new(would_merge_add: true, patch_id_match: matched)
        end
      end

      # Check whether merging `branch` into `target` would add anything (i.e.
      # change target's tree). Ported from integration.rs
      # `would_merge_add_to_target`.
      #
      # Returns `true`/`false` on a clean merge, or `nil` when merge-tree
      # conflicts (exit 1) or errors — the caller treats `nil` conservatively.
      private def self.would_merge_add_to_target(repo, branch, target) : Bool?
        result = Cmd.new("git")
          .args(["merge-tree", "--write-tree", target, branch])
          .current_dir(repo.discovery_path)
          .run
        # Exit codes: 0 = clean merge, 1 = conflicts, 128+ = error.
        return nil if result.exit_code == 1
        return nil unless result.success?

        merged_tree = result.stdout.lines.first?.try(&.strip)
        return nil if merged_tree.nil? || merged_tree.empty?

        target_tree = tree_sha(repo, target)
        return nil if target_tree.nil?

        merged_tree != target_tree
      end

      # Resolve the merge-base of two refs, or nil when there is no common
      # ancestor (or the lookup fails).
      private def self.merge_base(repo, ref1, ref2) : String?
        result = Cmd.new("git")
          .args(["merge-base", ref1, ref2])
          .current_dir(repo.discovery_path)
          .run
        return nil unless result.success?
        result.stdout.strip.presence
      end

      # Detect squash merges via patch-id matching. Ported from integration.rs
      # `is_squash_merged_via_patch_id`.
      #
      # Computes the combined diff of the whole branch (`diff-tree -p
      # merge-base branch`) and checks whether any single commit on `target`
      # has the same patch-id — i.e. a squash merge. Only meaningful when
      # merge-tree conflicts (the clean case is handled by MergeAddsNothing).
      # Cost scales with the number of target commits since the merge-base, so
      # it is capped at `PATCH_ID_SCAN_MAX_COMMITS` via a cheap `rev-list
      # --count` pre-flight.
      #
      # Returns false (conservative) when the target history is too deep to
      # scan, when there is no merge-base, or when a git step fails.
      def self.squash_merged_via_patch_id?(repo, branch, target) : Bool
        mb = merge_base(repo, target, branch)
        return false if mb.nil?

        # Bound the target-side history walk (graph-only, no diffs).
        count_result = Cmd.new("git")
          .args(["rev-list", "--count", "#{mb}..#{target}"])
          .current_dir(repo.discovery_path)
          .run
        return false unless count_result.success?
        count = count_result.stdout.strip.to_i? || 0
        return false if count > PATCH_ID_SCAN_MAX_COMMITS

        # Combined patch-id of all branch changes.
        branch_pid = patch_ids_from(repo, ["diff-tree", "-p", mb, branch]).split.first?
        return false if branch_pid.nil?

        # All target commits' patch-ids in one pass.
        target_pids = patch_ids_from(repo, ["log", "-p", "--reverse", "#{mb}..#{target}"])
        target_pids.each_line.any? { |line| line.split.first? == branch_pid }
      end

      # Pipe the output of `git <args>` into `git patch-id --verbatim` and
      # return the patch-id output. Ported from integration.rs `patch_ids_from`.
      #
      # Uses `--verbatim` (not `--stable`) to avoid whitespace-normalization
      # false positives. Returns "" when the source command fails (a truncated
      # stream would otherwise yield a bogus patch-id).
      #
      # DIVERGENCE: upstream streams the diff git-to-git over an OS pipe so the
      # raw diff never enters this process (keeping it out of the -vv debug
      # stream). We capture the diff and feed it to patch-id via stdin —
      # behaviourally identical for matching; the diff transits process memory.
      private def self.patch_ids_from(repo, args : Array(String)) : String
        source = Cmd.new("git")
          .args(args)
          .current_dir(repo.discovery_path)
          .run
        return "" unless source.success?

        Cmd.new("git")
          .args(["patch-id", "--verbatim"])
          .current_dir(repo.discovery_path)
          .stdin_data(source.stdout)
          .run
          .stdout
      end
    end

    # Integration targets for `wt list`'s status column. Ported from
    # integration.rs `IntegrationTargets`.
    #
    # In the diverged case (local and upstream both have unique commits) the
    # safety path ORs over both, so the column considers both too. Every other
    # case collapses to a single target.
    struct IntegrationTargets
      # Primary target — the only ref to check unless `secondary` is set.
      getter primary : String
      # Secondary target, only set in the diverged case.
      getter secondary : String?

      def initialize(@primary : String, @secondary : String? = nil)
      end
    end

    class Repository
      # Determine whether `branch` is integrated into `target`, considering both
      # the local target and its upstream so a branch counts as integrated
      # whether it was merged locally OR remotely. Ported from
      # integration.rs `Repository::integration_reason` /
      # `compute_integration_reason_uncached`.
      #
      # Returns `{effective_target, reason}` where `effective_target` is the ref
      # that was actually checked (the local target when local matches or the
      # branch is unmerged; the upstream ref when only upstream matters) and
      # `reason` is the integration reason, or nil when not integrated.
      #
      # The local/upstream resolution:
      #
      # - No upstream, or upstream at the same commit: check local only.
      # - Local strictly behind upstream: upstream is a superset, so check
      #   upstream only — anything in local is also in upstream.
      # - Upstream strictly behind local: local is a superset, check local only.
      # - Diverged (neither is an ancestor): check local first; if not
      #   integrated, also check upstream. Integrated if either matches.
      #
      # `snapshot` is an optional point-in-time `RefSnapshot`. When supplied, ref
      # → SHA resolution and upstream lookup go through it; otherwise (and for
      # refs the snapshot does not carry) they fall back to direct git calls.
      #
      # The per-target check uses `Integration.reason`, which matches upstream's
      # 6-level `check_integration` (same-commit / ancestor / no-added-changes /
      # trees-match / merge-adds-nothing / patch-id). The local/upstream
      # effective-target selection below is faithful to upstream.
      def integration_reason(
        branch : String,
        target : String,
        snapshot : RefSnapshot? = nil,
      ) : {String, Integration::Reason?}
        # Resolve upstream once. Errors and "no upstream" both collapse to nil.
        upstream = snapshot.try(&.upstream_of(target)) || branch_upstream(target)

        target_sha = snapshot_resolve(snapshot, target)

        fallback_upstream : String? = nil
        if u = upstream
          upstream_sha = snapshot_resolve(snapshot, u)
          if target_sha == upstream_sha
            # Same commit — check local only.
          elsif ancestor_by_sha?(target_sha, upstream_sha)
            # Local strictly behind upstream — upstream is the superset.
            return {u, Integration.reason(self, branch, u)}
          elsif ancestor_by_sha?(upstream_sha, target_sha)
            # Upstream strictly behind local — local is the superset.
          else
            # Diverged — check local first, fall back to upstream.
            fallback_upstream = u
          end
        end

        if reason = Integration.reason(self, branch, target)
          return {target, reason}
        end

        if u = fallback_upstream
          if reason = Integration.reason(self, branch, u)
            return {u, reason}
          end
        end

        {target, nil}
      end

      # Resolve the integration targets for `wt list`'s status column. Mirrors
      # the local/upstream branching in `integration_reason` so the column's
      # yes/no answer agrees with the safety path. Ported from integration.rs
      # `Repository::integration_targets` (stub — implemented in the GREEN step).
      #
      # - No upstream / local == upstream: primary = local, no secondary.
      # - Local strictly behind upstream: primary = upstream (superset).
      # - Upstream strictly behind local: primary = local (superset).
      # - Diverged: primary = local, secondary = upstream (both are checked).
      #
      # Returns nil when the default branch / refs cannot be resolved.
      def integration_targets(snapshot : RefSnapshot? = nil) : IntegrationTargets?
        target = default_branch
        upstream = snapshot.try(&.upstream_of(target)) || branch_upstream(target)
        target_sha = snapshot_resolve(snapshot, target)

        primary = target
        secondary : String? = nil
        if u = upstream
          upstream_sha = snapshot_resolve(snapshot, u)
          if target_sha == upstream_sha
            # Same commit — single target.
          elsif ancestor_by_sha?(target_sha, upstream_sha)
            # Local strictly behind upstream — upstream is the superset.
            primary = u
          elsif ancestor_by_sha?(upstream_sha, target_sha)
            # Upstream strictly behind local — local is the superset.
          else
            # Diverged — check both.
            secondary = u
          end
        end

        IntegrationTargets.new(primary, secondary)
      rescue CmdError
        # A ref failed to resolve (mirrors upstream's `.ok()?`).
        nil
      end

      # Check whether `base_sha` is an ancestor of `head_sha`.
      # Ported from integration.rs `is_ancestor_by_sha`.
      def ancestor_by_sha?(base_sha : String, head_sha : String) : Bool
        run_command_check(["merge-base", "--is-ancestor", base_sha, head_sha])
      end

      # Short name of `branch`'s upstream tracking ref, or nil when unset.
      private def branch_upstream(branch : String) : String?
        result = Cmd.new("git")
          .args(["for-each-ref", "--format=%(upstream:short)", "refs/heads/#{branch}"])
          .current_dir(@discovery_path)
          .run
        return nil unless result.success?
        short = result.stdout.strip
        short.empty? ? nil : short
      end

      # Resolve a ref name to its commit SHA, preferring `snapshot` when it
      # carries the ref and falling back to `git rev-parse`. Ported from
      # integration.rs `snapshot_resolve`. Raises on an unresolvable ref.
      private def snapshot_resolve(snapshot : RefSnapshot?, name : String) : String
        if snapshot && (sha = snapshot.resolve(name))
          return sha
        end
        run_command(["rev-parse", "--verify", "--end-of-options", name])
      end
    end
  end
end
