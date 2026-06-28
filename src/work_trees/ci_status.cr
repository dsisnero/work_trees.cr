# CI status detection — Crystal port of worktrunk/src/commands/list/ci_status/
#
# Detects CI platform from git remote URLs and fetches CI status
# via CLI tools (gh, glab, az, tea). Supports GitHub, GitLab, Azure, Gitea.
#
# Status symbols: ✓ (success), ✗ (failure), ○ (pending), ? (unknown)

require "json"

module WorkTrees
  # A parsed branch name for CI status detection.
  # Splits remote-prefixed refs into remote + bare branch name.
  struct CiBranchName
    getter full_name : String
    getter remote : String?
    getter name : String

    def initialize(@full_name : String, @remote : String?, @name : String)
    end

    def remote? : Bool
      !@remote.nil?
    end

    # Create from a branch ref string.
    # Remote branches (origin/feature) split at first `/`.
    # Returns nil for empty input.
    def self.from_ref(ref : String) : CiBranchName?
      return nil if ref.empty?
      if ref.includes?('/')
        parts = ref.split('/', limit: 2)
        new(ref, parts[0], parts[1])
      else
        new(ref, nil, ref)
      end
    end
  end

  # Source of CI status (PR/MR vs branch workflow).
  enum CiSource
    PullRequest
    Branch
  end

  # CI status from PR/MR or branch workflow.
  struct PrStatus
    property ci_status : CiStatus
    property source : CiSource
    property? is_stale : Bool
    property url : String?

    def initialize(
      @ci_status : CiStatus,
      @source : CiSource,
      @is_stale : Bool = false,
      @url : String? = nil,
    )
    end

    # Get the indicator symbol for this status.
    def indicator : String
      "●"
    end
  end

  enum CiPlatform
    GitHub
    GitLab
    Azure
    Gitea
    Unknown

    # Detect CI platform from a parsed git remote URL.
    def self.detect(url : Git::GitRemoteUrl) : CiPlatform
      case
      when url.github? then GitHub
      when url.gitlab? then GitLab
      when url.azure?  then Azure
      when url.gitea?  then Gitea
      else                  Unknown
      end
    end

    # Identify the CI platform from a remote URL string.
    # Ported from vendor/worktrunk/src/git/ci_platform.rs
    def self.platform_from_url(url : String) : CiPlatform?
      u = Git::GitRemoteUrl.parse(url)
      return nil unless u
      case
      when u.github? then GitHub
      when u.gitlab? then GitLab
      when u.gitea?  then Gitea
      when u.azure?  then Azure
      end
    end

    # Parse a platform string from config (github/gitlab/gitea/azure-devops).
    def self.parse(platform : String) : CiPlatform?
      case platform
      when "github"       then GitHub
      when "gitlab"       then GitLab
      when "gitea"        then Gitea
      when "azure-devops" then Azure
      when "azuredevops"  then Azure
      end
    end
  end

  # A GitHub check run or status context (from gh pr view --json).
  struct GitHubCheck
    property status : String?
    property conclusion : String?
    property state : String?

    def initialize(@status : String? = nil, @conclusion : String? = nil, @state : String? = nil)
    end
  end

  enum CiStatus
    Success
    Failure
    Pending
    Unknown

    # Aggregate a list of GitHub checks into a single CI status.
    # ameba:disable Metrics/CyclomaticComplexity
    def self.aggregate_github_checks(checks : Array(GitHubCheck)) : CiStatus
      return Unknown if checks.empty?

      has_running = false
      has_failure = false
      has_success = false

      checks.each do |check|
        if status = check.status
          case status.downcase
          when "in_progress", "queued", "pending", "expected"
            has_running = true
          end
        end

        if state = check.state
          case state.downcase
          when "pending"
            has_running = true
          when "failure", "error"
            has_failure = true
          when "success"
            has_success = true
          end
        end

        if conclusion = check.conclusion
          case conclusion.downcase
          when "failure", "timed_out", "cancelled", "action_required"
            has_failure = true
          when "success", "neutral"
            has_success = true
          when "skipped"
            # skipped doesn't count as success or failure
          end
        end
      end

      if has_failure
        Failure
      elsif has_running
        Pending
      elsif has_success
        Success
      else
        Unknown
      end
    end

    # Check if an error message indicates a retriable failure.
    def self.retriable_error?(message : String) : Bool
      lower = message.downcase
      {
        "rate limit",
        "api rate",
        "403",
        "429",
        "timeout",
        "connection",
        "network",
      }.any? { |pattern| lower.includes?(pattern) }
    end

    # ANSI-styled status symbol for display.
    def symbol : String
      case self
      in .success? then Styling.green("✓")
      in .failure? then Styling.red("✗")
      in .pending? then Styling.dim("○")
      in .unknown? then Styling.dim("?")
      end
    end

    # True if the status is a terminal (final) state.
    def terminal? : Bool
      success? || failure?
    end

    # Fetch CI status for a branch from a specific platform.
    #
    # Returns nil when the CLI tool is unavailable or the query fails.
    def self.fetch_ci_status(branch : String, platform : CiPlatform) : CiStatus?
      case platform
      when .git_hub? then fetch_github_status(branch)
      when .git_lab? then fetch_gitlab_status(branch)
      when .azure?   then fetch_azure_status(branch)
      when .gitea?   then fetch_gitea_status(branch)
      else                nil
      end
    end

    # Fetch GitHub CI status via `gh run list`.
    private def self.fetch_github_status(branch : String) : CiStatus?
      result = Cmd.new("gh")
        .args(["run", "list", "--branch", branch, "--limit", "1", "--json", "status,conclusion", "--jq", ".[0].conclusion // .[0].status"])
        .run
      return nil if !result.success? || result.stdout.strip.empty?

      parse_github_conclusion(result.stdout.strip)
    end

    # Parse GitHub conclusion/status into CiStatus.
    private def self.parse_github_conclusion(status : String) : CiStatus
      case status
      when "success"         then Success
      when "failure"         then Failure
      when "cancelled"       then Failure
      when "skipped"         then Pending
      when "timed_out"       then Failure
      when "action_required" then Pending
      when "neutral"         then Success
      else                        Pending
      end
    end

    # Fetch GitLab CI status via `glab ci list`.
    private def self.fetch_gitlab_status(branch : String) : CiStatus?
      result = Cmd.new("glab")
        .args(["ci", "list", "--branch", branch, "--limit", "1", "--output", "json"])
        .run
      return nil if !result.success? || result.stdout.strip.empty?

      begin
        json = JSON.parse(result.stdout)
        if json.as_a? && !json.as_a.empty?
          status = json[0]["status"]?.try(&.as_s)
          return parse_gitlab_status(status) if status
        end
      rescue JSON::ParseException
      end
      nil
    end

    private def self.parse_gitlab_status(status : String) : CiStatus
      case status
      when "success"  then Success
      when "failed"   then Failure
      when "canceled" then Failure
      when "skipped"  then Pending
      when "running", "pending", "created", "waiting_for_resource", "preparing", "manual", "scheduled"
        Pending
      else
        Unknown
      end
    end

    # Fetch Azure DevOps CI status via `az pipelines runs list`.
    private def self.fetch_azure_status(branch : String) : CiStatus?
      result = Cmd.new("az")
        .args(["pipelines", "runs", "list", "--branch", branch, "--top", "1", "--query", "[0].result", "-o", "tsv"])
        .run
      return nil if !result.success? || result.stdout.strip.empty?

      parse_azure_result(result.stdout.strip)
    end

    private def self.parse_azure_result(result : String) : CiStatus
      case result
      when "succeeded"          then Success
      when "failed"             then Failure
      when "canceled"           then Failure
      when "partiallySucceeded" then Success
      when .empty?              then Pending
      else                           Pending
      end
    end

    # Fetch Gitea CI status via `tea pulls list` or commit status API.
    private def self.fetch_gitea_status(branch : String) : CiStatus?
      # Gitea CLI is less standardized; try tea CLI if available
      result = Cmd.new("tea")
        .args(["pulls", "list", "--state", "open", "--limit", "1"])
        .run
      return nil unless result.success?
      # For now, return pending as Gitea CI integration is best-effort
      Pending
    end

    # Auto-detect platform from a git remote URL and fetch status.
    def self.fetch_for_branch(branch : String, remote_url : String) : CiStatus?
      url = Git::GitRemoteUrl.parse(remote_url)
      return nil unless url
      platform = CiPlatform.detect(url)
      fetch_ci_status(branch, platform)
    end
  end
end
