# Drain timeout and stall messages — Crystal port
#
# Formats user-facing diagnostic messages for drain timeouts and stalled
# progress in wt list's progressive rendering. Pure string formatting —
# no git operations.

require "./types"

module WorkTrees
  module List
    module Collect
      # Result of draining task results - indicates whether all results were
      # received or if a timeout occurred.
      enum DrainOutcome
        Complete
        TimedOut
      end

      # Item with missing task results (for timeout diagnostics).
      struct MissingResult
        getter item_idx : Int32
        getter name : String
        getter missing_kinds : Array(TaskKind)

        def initialize(@item_idx : Int32, @name : String, @missing_kinds : Array(TaskKind))
        end
      end

      module DrainMessages
        extend self

        DRAIN_TIMEOUT_SECS = 120

        # Format TaskKind to kebab-case display string.
        private def kind_str(kind : TaskKind) : String
          case kind
          in .ahead_behind?           then "ahead-behind"
          in .committed_trees_match?  then "committed-trees-match"
          in .has_file_changes?       then "has-file-changes"
          in .would_merge_add?        then "would-merge-add"
          in .is_ancestor?            then "is-ancestor"
          in .branch_diff?            then "branch-diff"
          in .working_tree_diff?      then "working-tree-diff"
          in .merge_tree_conflicts?   then "merge-tree-conflicts"
          in .working_tree_conflicts? then "working-tree-conflicts"
          in .git_operation?          then "git-operation"
          in .user_marker?            then "user-marker"
          in .upstream?               then "upstream"
          in .ci_status?              then "ci-status"
          in .url_status?             then "url-status"
          in .summary_generate?       then "summary-generate"
          end
        end

        # Format a stall footer shown when progress stops during collection.
        #
        # Shows the number of completed/total tasks, a "no recent progress"
        # indicator, and the blocked task details.
        def format_stall_footer(
          footer_base : String,
          completed : Int32,
          total : Int32,
          pending_count : Int32,
          first_kind : TaskKind,
          first_name : String,
        ) : String
          kstr = kind_str(first_kind)
          waiting = if pending_count == 1
                      "waiting on #{kstr} for #{first_name}"
                    else
                      "waiting on #{pending_count} tasks, including #{kstr} for #{first_name}"
                    end
          Styling.info_message("#{footer_base} (#{completed}/#{total} loaded, no recent progress; #{waiting})")
        end

        # Build the drain-timeout diagnostic shown when the default 120s
        # DRAIN_TIMEOUT is hit.
        def format_drain_timeout_diag(
          received_count : Int32,
          items_with_missing : Array(MissingResult),
        ) : String
          diag = "Listing worktrees timed out after #{DRAIN_TIMEOUT_SECS}s (#{received_count} results received)"

          unless items_with_missing.empty?
            diag += "; blocked tasks:"
            missing_lines = items_with_missing
              .first(5)
              .map { |result|
                kinds = result.missing_kinds.map { |k| kind_str(k) }.join(", ")
                "  #{result.name}: #{kinds}"
              }
            diag += "\n" + missing_lines.join("\n")
            if items_with_missing.size > 5
              diag += "\n  ... and #{items_with_missing.size - 5} more"
            end
          end

          diag
        end

        # Emit the drain-timeout warning + hint when the default 120s was hit.
        # No-op when drain completed normally or when an explicit deadline was set.
        def handle_drain_timeout(
          received_count : Int32?,
          items_with_missing : Array(MissingResult)?,
          collect_deadline : Int32?,
          &emit : String ->
        ) : Nil
          return unless collect_deadline.nil?
          return unless received_count
          return unless items_with_missing
          diag = format_drain_timeout_diag(received_count, items_with_missing)
          emit.call(Styling.warning_message(diag))
          emit.call(Styling.hint_message(
            "A git command likely hung; for details, re-run with -v; for a diagnostic file, re-run with -vv"
          ))
        end
      end
    end
  end
end
