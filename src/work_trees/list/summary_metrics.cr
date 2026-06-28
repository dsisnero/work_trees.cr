# Summary metrics — Crystal port of worktrunk/src/commands/list/mod.rs SummaryMetrics
#
# Tracks worktree/branch/dirty/ahead counts and formats summary lines
# for the wt list footer.

require "./item"

module WorkTrees
  module List
    struct SummaryMetrics
      property worktrees : Int32 = 0
      property local_branches : Int32 = 0
      property remote_branches : Int32 = 0
      property dirty_worktrees : Int32 = 0
      property ahead_items : Int32 = 0

      def initialize(
        @worktrees : Int32 = 0,
        @local_branches : Int32 = 0,
        @remote_branches : Int32 = 0,
        @dirty_worktrees : Int32 = 0,
        @ahead_items : Int32 = 0,
      )
      end

      # Build from a list of ListItems.
      def self.from_items(items : Array(ListItem)) : SummaryMetrics
        metrics = SummaryMetrics.new
        items.each { |item| metrics.update(item) }
        metrics
      end

      # Update counts from a single ListItem.
      def update(item : ListItem) : Nil
        if item.worktree_data
          @worktrees += 1

          if status = item.status_symbols.working_tree
            dirty = status.staged? || status.modified? || status.untracked?
            @dirty_worktrees += 1 if dirty
          end

          if counts = item.counts
            @ahead_items += 1 if counts.ahead > 0
          end
        else
          @local_branches += 1
        end
      end

      # Format summary parts for the list footer.
      # include_branches: show branch counts (for --branches mode)
      # hidden_columns: count of hidden columns (for narrow terminal hint)
      def summary_parts(include_branches : Bool = false, hidden_columns : Int32 = 0) : Array(String)
        parts = [] of String

        if include_branches
          parts << "#{@worktrees} worktrees"
          if @local_branches > 0
            parts << "#{@local_branches} branches"
          end
          if @remote_branches > 0
            parts << "#{@remote_branches} remote branches"
          end
        else
          plural = @worktrees == 1 ? "" : "s"
          parts << "#{@worktrees} worktree#{plural}"
        end

        if @dirty_worktrees > 0
          parts << "#{@dirty_worktrees} dirty"
        end

        if @ahead_items > 0
          parts << "#{@ahead_items} ahead"
        end

        if hidden_columns > 0 && hidden_columns >= 2
          parts << "#{hidden_columns} columns hidden"
        end

        parts
      end
    end
  end
end
