# frozen_string_literal: true

# Editorial proposals (FERIN register procedure, glossarist-server#45):
# a proposal is a payload of concept changes against a dataset repository
# (the git SSOT). Bridges turn a payload into a proposal branch — locally
# via GitBridge or as a GitHub pull request via GithubBridge.
module Glossarist
  module Proposals
    autoload :Change,        "glossarist/proposals/change"
    autoload :Payload,       "glossarist/proposals/payload"
    autoload :GitBridge,     "glossarist/proposals/git_bridge"
    autoload :GithubBridge,  "glossarist/proposals/github_bridge"
    autoload :PrDescription, "glossarist/proposals/pr_description"
  end
end
