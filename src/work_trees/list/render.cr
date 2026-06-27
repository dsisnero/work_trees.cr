# List rendering helpers — Crystal port of worktrunk/src/commands/list/render.rs
#
# Provides compact number formatting, diff display, placeholder symbols,
# skeleton row rendering, and DiffColumnConfig cell rendering for wt list output.

require "./layout"
require "../styling"

module WorkTrees
  module List
    module Render
      PLACEHOLDER       = "·"
      PLACEHOLDER_BLANK = " "

      # Format a number in compact notation.
      #
      # Under 100: raw number
      # 100-999: raw number (:signs variant) or NC (:arrows variant)
      # 1000-9999: NK (e.g., 2500 → 2K)
      # 10K+: ∞
      def self.compact_number(value : Int32, variant : Symbol = :signs) : String
        return "0" if value == 0

        if value >= 10_000
          "∞"
        elsif value >= 1_000
          "#{value // 1_000}K"
        elsif value >= 100 && variant == :arrows
          "#{value // 100}C"
        else
          value.to_s
        end
      end

      # Format added/deleted counts as styled diff string.
      #
      # Returns empty string when both are zero.
      def self.format_diff(added : Int32, deleted : Int32) : String
        parts = [] of String
        parts << Styling.green("+#{compact_number(added)}") if added > 0
        parts << Styling.red("-#{compact_number(deleted)}") if deleted > 0
        parts.join(" ")
      end

      # Render a skeleton row with placeholder symbols for all columns.
      #
      # Used during progressive rendering before data loads.
      def self.skeleton_row(column_count : Int32) : String
        columns = (1..column_count).map { PLACEHOLDER_BLANK }.join("  ")
        Styling.dim(columns)
      end

      # Render a header line with column names.
      def self.header_line(columns : Array(String)) : String
        columns.map { |col| Styling.bold(col) }.join("  ")
      end

      # -- DiffColumnConfig rendering helpers (ported from render.rs) -------------

      # Check if a value exceeds the allocated digit width.
      def self.exceeds_width(value : Int32, digits : Int32) : Bool
        if digits == 0
          return value > 0
        end
        max_value = 10_i32 ** digits - 1
        value > max_value
      end

      # Check if a subcolumn value should be rendered.
      def self.should_render(value : Int32, always_show_zeros : Bool) : Bool
        value > 0 || (value == 0 && always_show_zeros)
      end

      # Format a value using compact notation.
      #
      # Returns {formatted_string, is_compact}.
      #
      # Signs variant: shows full numbers in 100-999 range, uses K for thousands.
      # Arrows/UpstreamArrows variant: uses C for 100-999, K for thousands.
      def self.format_overflow(value : Int32, variant : DiffVariant) : Tuple(String, Bool)
        if value >= 10_000
          {"∞", true}
        elsif value >= 1_000
          {"#{value // 1_000}K", true}
        elsif value >= 100
          if variant.signs?
            {value.to_s, false}
          else
            {"#{value // 100}C", true}
          end
        else
          {value.to_s, false}
        end
      end
    end

    # -- Reopen DiffColumnConfig to add rendering methods ------------------------

    struct DiffColumnConfig
      # Render diff values as a StyledLine with fixed-width alignment.
      #
      # Numbers are right-aligned within their allocated digit width.
      def render_segment(positive : Int32, negative : Int32) : Styling::StyledLine
        symbols = @display.variant.symbols
        segment = Styling::StyledLine.new

        positive_overflow = Render.exceeds_width(positive, @positive_digits)
        negative_overflow = Render.exceeds_width(negative, @negative_digits)

        if positive == 0 && negative == 0 && !@display.always_show_zeros?
          segment.push_raw(" " * @total_width)
          return segment
        end

        positive_width = 1 + @positive_digits
        negative_width = 1 + @negative_digits

        content_width = positive_width + 1 + negative_width
        total_padding = {@total_width - content_width, 0}.max

        if total_padding > 0
          segment.push_raw(" " * total_padding)
        end

        # Render positive subcolumn
        if Render.should_render(positive, @display.always_show_zeros?)
          value_str, is_compact = if positive_overflow
                                    Render.format_overflow(positive, @display.variant)
                                  else
                                    {positive.to_s, false}
                                  end
          content_len = 1 + Styling.visual_width(value_str)
          pad = {positive_width - content_len, 0}.max
          segment.push_raw(" " * pad) if pad > 0
          style = is_compact ? @display.positive_style.bold : @display.positive_style
          segment.push_styled("#{symbols[:positive]}#{value_str}", style)
        else
          segment.push_raw(" " * positive_width)
        end

        segment.push_raw(" ")

        # Render negative subcolumn
        if Render.should_render(negative, @display.always_show_zeros?)
          value_str, is_compact = if negative_overflow
                                    Render.format_overflow(negative, @display.variant)
                                  else
                                    {negative.to_s, false}
                                  end
          content_len = 1 + Styling.visual_width(value_str)
          pad = {negative_width - content_len, 0}.max
          segment.push_raw(" " * pad) if pad > 0
          style = is_compact ? @display.negative_style.bold : @display.negative_style
          segment.push_styled("#{symbols[:negative]}#{value_str}", style)
        else
          segment.push_raw(" " * negative_width)
        end

        segment
      end

      # Format diff values with fixed-width alignment for tabular display.
      def format_aligned(positive : Int32, negative : Int32) : String
        digits = 3
        positive_width = 1 + digits
        negative_width = 1 + digits
        total_width = positive_width + 1 + negative_width

        aligned_config = DiffColumnConfig.new(
          positive_digits: digits,
          negative_digits: digits,
          total_width: total_width,
          display: @display,
        )
        aligned_config.render_segment(positive, negative).to_s
      end
    end
  end
end
