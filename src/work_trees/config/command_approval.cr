# Command approval — Crystal port of worktrunk/src/commands/command_approval.rs
#
# "Approve at the Gate" pattern: approves project commands upfront
# before any execution. The security gate between git clone and
# arbitrary command execution.

require "./approvals"

module WorkTrees
  module Config
    # Phase of an approvable command: hook, alias, or commit template fragment.
    abstract struct Phase
      def self.alias : Phase
        AliasPhase.new
      end

      def self.commit_template_append : Phase
        CommitTemplateAppendPhase.new
      end

      def self.hook(hook_type : String) : Phase
        HookPhase.new(hook_type)
      end

      def hook_type? : String?
        nil
      end

      def display : String
        "unknown"
      end

      struct AliasPhase < Phase
        def display : String
          "alias"
        end
      end

      struct CommitTemplateAppendPhase < Phase
        def display : String
          "commit-template-append"
        end
      end

      struct HookPhase < Phase
        getter hook_type : String

        def initialize(@hook_type : String)
        end

        def display : String
          @hook_type
        end

        def hook_type? : String?
          @hook_type
        end
      end
    end

    # A command that can be approved for execution.
    struct ApprovableCommand
      getter phase : Phase
      getter command_name : String?
      getter command_template : String

      def initialize(
        @phase : Phase,
        @command_name : String?,
        @command_template : String,
      )
      end

      # Build an approvable for the project-level commit append fragment.
      def self.commit_template_append(text : String) : ApprovableCommand
        new(Phase.commit_template_append, nil, text)
      end
    end

    module CommandApproval
      extend self

      # Batch approval helper when multiple commands need gate checking.
      # Returns true when execution may continue, false when user declined.
      #
      # When already_filtered is false, filters out already-approved commands.
      # When yes is true, auto-approves without saving to disk.
      # Block is called for interactive approval (returns bool).
      def approve_command_batch(
        commands : Array(ApprovableCommand),
        project_id : String,
        approvals : Approvals,
        yes : Bool,
        already_filtered : Bool,
        &prompt : -> Bool
      ) : Bool
        needs_approval = if already_filtered
                           commands
                         else
                           commands.reject { |cmd|
                             approvals.command_approved?(project_id, cmd.command_template)
                           }
                         end

        return true if needs_approval.empty?

        if yes
          return true
        end

        unless prompt.call
          return false
        end

        # Persist newly approved commands
        needs_approval.each do |cmd|
          approvals.approve_command(project_id, cmd.command_template)
        end

        true
      end

      # Approve project hooks for the given hook types.
      # Returns true when hooks may run, false when user declined.
      def approve_hooks(
        project_id : String,
        project_config : ProjectConfig?,
        hook_types : Array(String),
        approvals : Approvals,
        yes : Bool,
        &prompt : -> Bool
      ) : Bool
        return true unless project_config
        return true if hook_types.empty?

        commands = collect_hook_commands(project_config, hook_types)
        return true if commands.empty?

        # For non-interactive (tests), use block
        approve_command_batch(commands, project_id, approvals, yes, false) { prompt.call }
      end

      # Collect approved commands for the given hook types from config.
      private def collect_hook_commands(
        config : ProjectConfig,
        hook_types : Array(String),
      ) : Array(ApprovableCommand)
        cmds = [] of ApprovableCommand

        hook_types.each do |hook_type|
          hooks = config.hooks[hook_type]?
          next unless hooks

          hooks.each do |name, hook_command|
            phase = Phase.hook(hook_type)
            cmd_name = name.empty? ? nil : name
            cmds << ApprovableCommand.new(phase, cmd_name, hook_command)
          end
        end

        cmds
      end
    end
  end
end
