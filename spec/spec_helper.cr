require "spec"
require "file_utils"
require "../src/work_trees"

# Helpers for building isolated, throwaway git repositories so specs can
# exercise repo-context behavior without touching the host repo or relying on
# the process working directory.
module TestRepo
  extend self

  # Run a git command inside `dir`, returning trimmed stdout (raises on failure).
  def git(dir : String, *args : String) : String
    WorkTrees::Cmd.new("git")
      .args(args.to_a)
      .current_dir(dir)
      .run!
      .stdout.strip
  end

  # Initialize a repo on `main` with a deterministic identity and no signing.
  def init(dir : String) : Nil
    git(dir, "init", "-q", "-b", "main")
    # Neutralize host-level hooks (global core.hooksPath / init templateDir) so
    # commits in the throwaway repo are hermetic. The empty dir lives under
    # `.git` to keep the worktree pristine.
    no_hooks = File.join(dir, ".git", "nohooks")
    Dir.mkdir_p(no_hooks)
    git(dir, "config", "core.hooksPath", no_hooks)
    git(dir, "config", "user.email", "test@example.com")
    git(dir, "config", "user.name", "wktrees test")
    git(dir, "config", "commit.gpgsign", "false")
  end

  # Create an empty commit and return its SHA.
  def commit(dir : String, message : String = "commit") : String
    git(dir, "commit", "--allow-empty", "-q", "-m", message)
    git(dir, "rev-parse", "HEAD")
  end

  # Create an isolated repo with an initial commit on `main`, yield its path and
  # a `Repository`, then clean up.
  def with(&block : String, WorkTrees::Git::Repository -> _) : Nil
    base = File.tempname("wktrees-repo")
    Dir.mkdir_p(base)
    begin
      init(base)
      commit(base, "initial")
      repo = WorkTrees::Git::Repository.at(base)
      block.call(base, repo)
    ensure
      FileUtils.rm_rf(base) rescue nil
    end
  end
end
