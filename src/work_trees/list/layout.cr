# Column layout and priority allocation for the list command.
#
# Ported from vendor/worktrunk/src/commands/list/layout.rs
#
# Handles responsive column width calculation with priority-based allocation
# so critical data stays visible at any terminal width.

require "./columns"
require "../styling"

module WorkTrees
  module List
    # Width information for two-part columns: diffs ("+128 -147") and arrows ("↑6 ↓1")
    struct DiffWidths
      property total : Int32 = 0
      property positive_digits : Int32 = 0
      property negative_digits : Int32 = 0

      def initialize(@total : Int32 = 0, @positive_digits : Int32 = 0, @negative_digits : Int32 = 0)
      end
    end

    # Widths for all display columns
    struct ColumnWidths
      property branch : Int32 = 0
      property status : Int32 = 0
      property time : Int32 = 0
      property url : Int32 = 0
      property ci_status : Int32 = 0
      property ahead_behind : DiffWidths = DiffWidths.new
      property working_diff : DiffWidths = DiffWidths.new
      property branch_diff : DiffWidths = DiffWidths.new
      property upstream : DiffWidths = DiffWidths.new
    end

    # Tracks which columns have actual data (vs just headers)
    struct ColumnDataFlags
      property? status : Bool = false
      property? working_diff : Bool = false
      property? ahead_behind : Bool = false
      property? branch_diff : Bool = false
      property? upstream : Bool = false
      property? url : Bool = false
      property? ci_status : Bool = false
      property? path : Bool = false
    end

    # Diff display configuration: variant, colors, zero-display policy
    struct DiffDisplayConfig
      property variant : DiffVariant
      property positive_style : Lipgloss::Style
      property negative_style : Lipgloss::Style
      property? always_show_zeros : Bool

      def initialize(
        @variant : DiffVariant,
        @positive_style : Lipgloss::Style = Styling::ADDITION,
        @negative_style : Lipgloss::Style = Styling::DELETION,
        @always_show_zeros : Bool = false,
      )
      end

      # Format diff values as plain text with ANSI colors (no fixed-width alignment).
      #
      # Returns nil if both values are zero (unless always_show_zeros is set).
      def format_plain(positive : Int32, negative : Int32) : String?
        return nil if !@always_show_zeros && positive == 0 && negative == 0

        sym = @variant.symbols
        parts = [] of String

        if positive > 0 || @always_show_zeros
          parts << "#{@positive_style.render(sym[:positive] + positive.to_s)}"
        end

        if negative > 0 || @always_show_zeros
          parts << "#{@negative_style.render(sym[:negative] + negative.to_s)}"
        end

        parts.empty? ? nil : parts.join(" ")
      end
    end

    # Column format: either plain text or a diff with digits+config
    abstract struct ColumnFormat
      def self.text : TextFormat
        TextFormat.new
      end

      def self.diff(config : DiffColumnConfig) : DiffFormat
        DiffFormat.new(config)
      end
    end

    struct TextFormat < ColumnFormat
    end

    struct DiffFormat < ColumnFormat
      getter config : DiffColumnConfig

      def initialize(@config : DiffColumnConfig)
      end
    end

    struct DiffColumnConfig
      getter positive_digits : Int32
      getter negative_digits : Int32
      getter total_width : Int32
      getter display : DiffDisplayConfig

      def initialize(
        @positive_digits : Int32,
        @negative_digits : Int32,
        @total_width : Int32,
        @display : DiffDisplayConfig,
      )
      end
    end

    # Final column layout after allocation
    struct ColumnLayout
      getter kind : ColumnKind
      getter header : String
      getter start : Int32
      getter width : Int32
      getter format : ColumnFormat

      def initialize(
        @kind : ColumnKind,
        @header : String,
        @start : Int32,
        @width : Int32,
        @format : ColumnFormat,
      )
      end
    end

    # Layout metadata including position mask for Status column
    struct LayoutMetadata
      getter widths : ColumnWidths
      getter data_flags : ColumnDataFlags

      def initialize(
        @widths : ColumnWidths = ColumnWidths.new,
        @data_flags : ColumnDataFlags = ColumnDataFlags.new,
      )
      end
    end

    # Complete layout configuration
    struct LayoutConfig
      getter columns : Array(ColumnLayout)
      getter max_message_len : Int32
      getter max_summary_len : Int32
      getter hidden_column_count : Int32

      def initialize(
        @columns : Array(ColumnLayout) = [] of ColumnLayout,
        @max_message_len : Int32 = 0,
        @max_summary_len : Int32 = 0,
        @hidden_column_count : Int32 = 0,
      )
      end
    end

    # -- Width constant ---------------------------------------------------------

    EMPTY_PENALTY     = 10_u8
    MIN_SUMMARY       =    10
    MAX_SUMMARY       =    70
    MIN_MESSAGE       =    10
    MAX_MESSAGE       =   100
    SUMMARY_THRESHOLD =    50
    COMMIT_HASH_WIDTH =     8

    # -- Layout module functions ------------------------------------------------

    module Layout
      extend self

      # -- ColumnKind helpers ---------------------------------------------------

      # Returns the diff display config for diff-style columns, nil for others.
      def diff_display_config(kind : ColumnKind) : DiffDisplayConfig?
        case kind
        when .working_diff?, .branch_diff?
          DiffDisplayConfig.new(DiffVariant::Signs, Styling::ADDITION, Styling::DELETION)
        when .ahead_behind?
          DiffDisplayConfig.new(DiffVariant::Arrows, Styling::ADDITION, Styling::DELETION.faint)
        when .upstream?
          DiffDisplayConfig.new(DiffVariant::UpstreamArrows, Styling::ADDITION, Styling::DELETION.faint)
        else
          nil
        end
      end

      # Format diff-style values as plain text with ANSI colors.
      def format_diff_plain(kind : ColumnKind, positive : Int32, negative : Int32) : String?
        config = diff_display_config(kind)
        config.try &.format_plain(positive, negative)
      end

      # Returns true if this column has actual data to show (not just header).
      def has_data?(kind : ColumnKind, flags : ColumnDataFlags) : Bool
        case kind
        in .gutter?, .branch?, .time?, .commit?, .summary?, .message?
          true
        in .status?
          flags.status?
        in .working_diff?
          flags.working_diff?
        in .ahead_behind?
          flags.ahead_behind?
        in .branch_diff?
          flags.branch_diff?
        in .upstream?
          flags.upstream?
        in .url?
          flags.url?
        in .ci_status?
          flags.ci_status?
        in .path?
          flags.path?
        end
      end

      # Returns the ideal (width, format) for a column based on precomputed widths.
      def ideal(
        kind : ColumnKind,
        widths : ColumnWidths,
        max_path_width : Int32,
        commit_width : Int32,
      ) : Tuple(Int32, ColumnFormat)?
        case kind
        in .gutter?
          {2, ColumnFormat.text}
        in .branch?
          {widths.branch, ColumnFormat.text} if widths.branch > 0
        in .status?
          {widths.status, ColumnFormat.text} if widths.status > 0
        in .path?
          {max_path_width, ColumnFormat.text} if max_path_width > 0
        in .time?
          {widths.time, ColumnFormat.text} if widths.time > 0
        in .url?
          {widths.url, ColumnFormat.text} if widths.url > 0
        in .ci_status?
          {widths.ci_status, ColumnFormat.text} if widths.ci_status > 0
        in .commit?
          {commit_width, ColumnFormat.text} if commit_width > 0
        in .summary?, .message?
          nil
        in .working_diff?
          diff_ideal(kind, widths.working_diff)
        in .ahead_behind?
          diff_ideal(kind, widths.ahead_behind)
        in .branch_diff?
          diff_ideal(kind, widths.branch_diff)
        in .upstream?
          diff_ideal(kind, widths.upstream)
        end
      end

      private def diff_ideal(kind : ColumnKind, dw : DiffWidths) : Tuple(Int32, ColumnFormat)?
        return nil if dw.total == 0
        display = diff_display_config(kind)
        return nil unless display
        config = DiffColumnConfig.new(
          positive_digits: dw.positive_digits,
          negative_digits: dw.negative_digits,
          total_width: dw.total,
          display: display,
        )
        {dw.total, ColumnFormat.diff(config)}
      end

      # -- Width helpers --------------------------------------------------------

      # Ensures a column width is at least as wide as its header.
      def fit_header(header : String, data_width : Int32) : Int32
        header_width = Styling.visual_width(header)
        data_width > header_width ? data_width : header_width
      end

      # Try to allocate space for a column. Returns the allocated width.
      # Updates `remaining` by subtracting the allocated width + spacing.
      #
      # When min_width is provided, the column can shrink below its ideal
      # width (down to min_width) instead of being dropped entirely.
      def try_allocate(
        remaining : Int32*,
        ideal_width : Int32,
        min_width : Int32?,
        spacing : Int32,
        is_first : Bool,
      ) : Int32
        return 0 if ideal_width == 0

        spacing_cost = is_first ? 0 : spacing

        # Try ideal width first
        if remaining.value >= ideal_width + spacing_cost
          remaining.value -= ideal_width + spacing_cost
          return ideal_width
        end

        # Fall back to whatever fits above min_width
        if (min = min_width) && remaining.value >= min + spacing_cost
          width = remaining.value - spacing_cost
          remaining.value = 0
          return width
        end

        0
      end

      # Build pre-allocated column width estimates.
      #
      # Uses generous fixed allocations for expensive-to-compute columns (status, diffs, time, CI)
      # that handle overflow with compact notation (K suffix).
      def build_estimated_widths(
        max_branch : Int32,
        skip_tasks : Set(String),
        has_branch_worktree_mismatch : Bool,
        url_width : Int32,
      ) : LayoutMetadata
        status_fixed = fit_header(ColumnKind::Status.header, 8)
        working_diff_fixed = fit_header(ColumnKind::WorkingDiff.header, 9)
        ahead_behind_fixed = fit_header(ColumnKind::AheadBehind.header, 7)
        branch_diff_fixed = fit_header(ColumnKind::BranchDiff.header, 9)
        upstream_fixed = fit_header(ColumnKind::Upstream.header, 7)
        age_estimate = 4
        ci_estimate = fit_header(ColumnKind::CiStatus.header, 1)

        data_flags = ColumnDataFlags.new
        data_flags.status = true
        data_flags.working_diff = true
        data_flags.ahead_behind = true
        data_flags.branch_diff = !skip_tasks.includes?("branch-diff")
        data_flags.upstream = true
        data_flags.url = !skip_tasks.includes?("url-status")
        data_flags.ci_status = !skip_tasks.includes?("ci-status")
        data_flags.path = has_branch_worktree_mismatch

        url_estimate = if url_width > 0
                         fit_header(ColumnKind::Url.header, url_width)
                       else
                         0
                       end

        widths = ColumnWidths.new
        widths.branch = max_branch
        widths.status = status_fixed
        widths.time = age_estimate
        widths.url = url_estimate
        widths.ci_status = ci_estimate
        widths.ahead_behind = DiffWidths.new(
          total: ahead_behind_fixed,
          positive_digits: 2,
          negative_digits: 2,
        )
        widths.working_diff = DiffWidths.new(
          total: working_diff_fixed,
          positive_digits: 3,
          negative_digits: 3,
        )
        widths.branch_diff = DiffWidths.new(
          total: branch_diff_fixed,
          positive_digits: 3,
          negative_digits: 3,
        )
        widths.upstream = DiffWidths.new(
          total: upstream_fixed,
          positive_digits: 2,
          negative_digits: 2,
        )

        LayoutMetadata.new(widths: widths, data_flags: data_flags)
      end

      # Allocate columns using priority-based allocation logic.
      #
      # This is the core allocation algorithm used by calculate_layout_from_basics.
      # ameba:disable Metrics/CyclomaticComplexity
      def allocate_columns_with_priority(
        metadata : LayoutMetadata,
        skip_tasks : Set(String),
        max_path_width : Int32,
        commit_width : Int32,
        terminal_width : Int32,
        main_worktree_path : String,
      ) : LayoutConfig
        spacing = 2
        remaining = terminal_width

        candidates = COLUMN_SPECS
          .select { |spec|
            if req = spec.requires_task
              !skip_tasks.includes?(req)
            else
              true
            end
          }
          .map { |spec|
            priority = if has_data?(spec.kind, metadata.data_flags)
                         spec.base_priority.to_i32
                       else
                         spec.base_priority.to_i32 + EMPTY_PENALTY.to_i32
                       end
            {spec, priority}
          }
          .sort_by! { |(_, p)| p }

        candidate_kinds = candidates.map { |(spec, _)| spec.kind }

        pending = [] of {ColumnSpec, Int32, Int32, ColumnFormat}
        summary_priority = ColumnKind::Summary.priority

        candidates.each do |(spec, priority)|
          case spec.kind
          when .summary?, .message?
            min_width = spec.kind.summary? ? MIN_SUMMARY : MIN_MESSAGE
            needs_space = pending.empty? || pending.last[0].kind.gutter? ? 0 : spacing
            if remaining > needs_space
              available = remaining - needs_space
              if available >= min_width
                remaining = (remaining - min_width - needs_space).clamp(0..)
                pending << {spec, priority, min_width, ColumnFormat.text}
              end
            end
          else
            ideal_result = ideal(spec.kind, metadata.widths, max_path_width, commit_width)
            next unless ideal_result
            ideal_width, format = ideal_result

            is_first = pending.empty? || pending.last[0].kind.gutter?
            min_w = spec.shrinkable? ? spec.kind.header.size.clamp(1..) : nil
            allocated = try_allocate(pointerof(remaining), ideal_width, min_w, spacing, is_first)
            if allocated > 0
              pending << {spec, priority, allocated, format}
            end
          end
        end

        # Post-allocation expansion: Summary first, then Message with leftovers
        max_summary_len = 0
        if summary_idx = pending.index { |(spec, _, _, _)| spec.kind.summary? }
          _, _, width, _ = pending[summary_idx]
          if width < MAX_SUMMARY && remaining > 0
            expansion = {remaining, MAX_SUMMARY - width}.min
            pending[summary_idx] = {pending[summary_idx][0], pending[summary_idx][1], width + expansion, pending[summary_idx][3]}
            remaining -= expansion
          end
          max_summary_len = pending[summary_idx][2]
        end

        # Drop low-priority columns to give Summary more space
        while max_summary_len > 0 && max_summary_len < MAX_SUMMARY
          drop_pos = pending.each_with_index
            .select { |(col, _)|
              _, pri, _, _ = col
              next false if col[0].kind.summary?
              next false if pri <= summary_priority
              gap = pri - summary_priority
              threshold = gap <= 4 ? SUMMARY_THRESHOLD : MAX_SUMMARY
              max_summary_len < threshold
            }
            .max_by? { |(col, _)| col[1] }
            .try &.[1]

          break unless drop_pos
          reclaimed = pending[drop_pos][2] + spacing
          pending.delete_at(drop_pos)
          remaining += reclaimed

          if summary_idx = pending.index { |(spec, _, _, _)| spec.kind.summary? }
            _, _, width, _ = pending[summary_idx]
            if width < MAX_SUMMARY && remaining > 0
              expansion = {remaining, MAX_SUMMARY - width}.min
              pending[summary_idx] = {pending[summary_idx][0], pending[summary_idx][1], width + expansion, pending[summary_idx][3]}
              remaining -= expansion
            end
            max_summary_len = pending[summary_idx][2]
          end
        end

        max_message_len = 0
        if msg_idx = pending.index { |(spec, _, _, _)| spec.kind.message? }
          _, _, width, _ = pending[msg_idx]
          if width < MAX_MESSAGE && remaining > 0
            expansion = {remaining, MAX_MESSAGE - width}.min
            pending[msg_idx] = {pending[msg_idx][0], pending[msg_idx][1], width + expansion, pending[msg_idx][3]}
          end
          max_message_len = pending[msg_idx][2]
        end

        # Sort by display order
        pending.sort_by! { |(spec, _, _, _)| List.column_display_index(spec.kind) }

        # Build final column layouts with positions
        gap = 2
        position = 0
        columns = [] of ColumnLayout

        pending.each do |(spec, _, width, format)|
          start = if columns.empty?
                    0
                  else
                    prev_was_gutter = columns.last.kind.gutter?
                    if prev_was_gutter
                      position
                    else
                      position + gap
                    end
                  end
          position = start + width

          columns << ColumnLayout.new(
            kind: spec.kind,
            header: spec.kind.header,
            start: start,
            width: width,
            format: format,
          )
        end

        allocated_kinds = columns.map(&.kind).to_set
        hidden_column_count = candidate_kinds.count { |k| !allocated_kinds.includes?(k) }

        LayoutConfig.new(
          columns: columns,
          max_message_len: max_message_len,
          max_summary_len: max_summary_len,
          hidden_column_count: hidden_column_count,
        )
      end

      # Calculate responsive layout from basic worktree info.
      #
      # Fast to compute from actual data:
      # - Branch names (from worktrees and standalone branches)
      # - Paths (relative to main worktree)
      def calculate_layout_from_basics(
        items : Array(NamedTuple(branch: String?, worktree_path: String?, worktree_data: NamedTuple(branch_worktree_mismatch: Bool)?)),
        skip_tasks : Set(String),
        main_worktree_path : String,
        url_template : String?,
      ) : LayoutConfig
        calculate_layout_with_width(
          items, skip_tasks, Styling.terminal_width,
          main_worktree_path, url_template,
        )
      end

      # Calculate layout with explicit width.
      def calculate_layout_with_width(
        items : Array(NamedTuple(branch: String?, worktree_path: String?, worktree_data: NamedTuple(branch_worktree_mismatch: Bool)?)),
        skip_tasks : Set(String),
        terminal_width : Int32,
        main_worktree_path : String,
        url_template : String?,
      ) : LayoutConfig
        longest_branch = items
          .compact_map(&.[:branch])
          .max_by? { |b| Styling.visual_width(b) }

        max_branch = longest_branch.try { |b| Styling.visual_width(b) } || 0
        max_branch = fit_header(ColumnKind::Branch.header, max_branch)

        path_data_width = items
          .compact_map(&.[:worktree_path])
          .compact_map { |path| shorten_path(path, main_worktree_path) }
          .max_by? { |path| Styling.visual_width(path) }
          .try { |path| Styling.visual_width(path) } || 0
        max_path_width = fit_header(ColumnKind::Path.header, path_data_width)

        has_branch_worktree_mismatch = items
          .compact_map(&.[:worktree_data])
          .any? { |data| data[:branch_worktree_mismatch] }

        url_width = estimate_url_width(url_template, false)

        metadata = build_estimated_widths(
          max_branch, skip_tasks, has_branch_worktree_mismatch, url_width,
        )

        commit_width = fit_header(ColumnKind::Commit.header, COMMIT_HASH_WIDTH)

        allocate_columns_with_priority(
          metadata, skip_tasks, max_path_width, commit_width,
          terminal_width, main_worktree_path,
        )
      end

      # Shorten a worktree path relative to main worktree path.
      private def shorten_path(path : String, main_path : String) : String
        return path unless path.starts_with?(main_path)
        if path == main_path
          "."
        else
          path[main_path.size + 1..]? || path
        end
      end

      # Estimate URL column width using heuristics.
      #
      # When hyperlinks are supported, URLs with ports display as ":PORT" (6 chars).
      # Otherwise, estimates full URL width from template structure.
      def estimate_url_width(url_template : String?, hyperlinks_supported : Bool) : Int32
        return 0 unless url_template

        template = url_template

        if hyperlinks_supported
          if template.includes?("hash_port") ||
             template.includes?(":{{") ||
             parse_port_from_url(template)
            return 6
          end
        end

        # Fallback: estimate full URL width from template structure
        template
          .gsub("{{ branch | hash_port }}", "12345")
          .gsub("{{ branch }}", "feature-xx")
          .size
      end

      # Check if a URL template contains a static port number.
      private def parse_port_from_url(url : String) : Bool
        # Matches a colon followed by digits at the end or before a path
        url =~ /:\d{2,5}(?:\/|$)/ ? true : false
      end
    end
  end
end
