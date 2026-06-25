# Integration detection for safe branch operations.
# Ported from vendor/worktrunk/src/git/repository/integration.rs
#
# Checks whether a branch is fully integrated (merged) into a target branch.
# Used by 'remove' to safely delete branches and by 'merge' to detect completion.
#
# Detection levels (ordered by cost, cheapest first):
#   1. SameCommit — identical HEAD SHAs
#   2. Ancestor — merge-base --is-ancestor check
#   3. TreeMatch — identical tree SHAs
#   4. NoDiff — empty diff between branches

require "./repository"
require "./ref_snapshot"

module WorkTrees
  module Git
    module Integration
      # Reason why a branch is considered integrated.
      enum Reason
        SameCommit
        Ancestor
        TreeMatch
        NoDiff

        def to_s(io : IO) : Nil
          case self
          in .same_commit? then io << "same commit"
          in .ancestor?    then io << "ancestor"
          in .tree_match?  then io << "identical tree"
          in .no_diff?     then io << "no diff"
          end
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

        # Level 3: Tree match
        if trees_match?(repo, branch, target)
          return Reason::TreeMatch
        end

        # Level 4: Empty diff
        if no_diff?(repo, branch, target)
          return Reason::NoDiff
        end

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
      # DIVERGENCE: the per-target integration check still uses the simplified
      # four-level `Integration.reason` (same-commit / ancestor / tree-match /
      # no-diff). Upstream additionally probes merge-tree + patch-id to catch
      # squash merges; that detection is not yet ported. The local/upstream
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
