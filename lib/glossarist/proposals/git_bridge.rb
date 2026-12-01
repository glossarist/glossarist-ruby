# frozen_string_literal: true

require "open3"

module Glossarist
  module Proposals
    # Opens a proposal payload as a commit on a proposal branch of a local
    # dataset repository (the git SSOT), and merges it back — the local
    # contract twin of GithubBridge. Used by the CLI `proposal open` and
    # `proposal merge`; the production path pushes the same branch and
    # opens a pull request instead.
    class GitBridge
      def initialize(repo_path)
        @repo_path = repo_path
      end

      # Applies the payload to a proposal branch off the default branch,
      # commits with FERIN trailers, and returns to the default branch.
      def open(payload, branch: nil)
        payload.validate!
        branch ||= "proposal/#{payload.id}"
        base = default_branch
        git("checkout", "-b", branch, base)
        payload.changes.each do |change|
          write_change(change)
          git("add", change.resolve_path)
        end
        git("commit", "-m", PrDescription.commit_message(payload))
        git("checkout", base)
        { branch: branch, base: base, commit: rev_parse(branch) }
      end

      # Merges the proposal branch into the default branch (the local
      # deliberation→published transition) and returns the published sha.
      def merge(branch)
        base = default_branch
        git("checkout", base)
        git("merge", "--no-edit", branch)
        { base: base, commit: rev_parse("HEAD") }
      end

      def push(branch, remote: "origin")
        git("push", "-u", remote, branch)
      end

      def remote_url(name = "origin")
        git("remote", "get-url", name)
      end

      def default_branch
        %w[main master].each do |candidate|
          return candidate if rev_parse(candidate)
        end
        raise Errors::CliError, "no main or master branch found in #{@repo_path}"
      end

      private

      def write_change(change)
        file = File.join(@repo_path, change.resolve_path)
        FileUtils.mkdir_p(File.dirname(file))
        File.write(file, change.content)
      end

      def rev_parse(rev)
        out, _err, status = Open3.capture3("git", "rev-parse", "--verify", rev, chdir: @repo_path)
        status.success? ? out.strip : nil
      end

      def git(*args)
        out, err, status = Open3.capture3("git", *args, chdir: @repo_path)
        raise Errors::CliError, "git #{args.first} failed: #{err.strip}" unless status.success?

        out.strip
      end
    end
  end
end
