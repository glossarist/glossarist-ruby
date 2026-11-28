# frozen_string_literal: true

require "spec_helper"

RSpec.describe Glossarist::Proposals::GithubBridge do
  describe ".pr_request" do
    it "builds the GitHub pull-request call" do
      method, path, body = described_class.pr_request(
        repo: "glossarist/vocab-scratch",
        branch: "proposal/prop-001",
        base: "main",
        title: "proposal prop-001: Refine the definition",
        body: "## FERIN process metadata",
      )

      expect(method).to eq("POST")
      expect(path).to eq("/repos/glossarist/vocab-scratch/pulls")
      expect(body).to include("head" => "proposal/prop-001", "base" => "main")
    end
  end

  describe ".repo_from_remote" do
    it "parses an SSH remote" do
      expect(described_class.repo_from_remote("git@github.com:glossarist/vocab-scratch.git"))
        .to eq("glossarist/vocab-scratch")
    end

    it "parses an HTTPS remote" do
      expect(described_class.repo_from_remote("https://github.com/glossarist/vocab-scratch.git"))
        .to eq("glossarist/vocab-scratch")
    end

    it "raises honestly on a non-GitHub remote" do
      expect { described_class.repo_from_remote("https://gitlab.com/other/repo.git") }
        .to raise_error(Glossarist::Errors::CliError, /cannot derive a GitHub repository/)
    end
  end

  describe "#open_pr" do
    it "refuses honestly when no token is available" do
      bridge = described_class.new("glossarist/vocab-scratch", token: nil)
      expect { bridge.open_pr(branch: "proposal/p", base: "main", title: "t", body: "b") }
        .to raise_error(Glossarist::Errors::CliError, /GITHUB_TOKEN is not set/)
    end
  end
end
