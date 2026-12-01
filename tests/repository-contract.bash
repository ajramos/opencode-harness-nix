#!/usr/bin/env bash
set -euo pipefail

required=(
  README.md
  CHANGELOG.md
  LICENSE
  modules/opencode/lsp.nix
  templates/darwin/flake.nix
  templates/darwin/home.nix
  templates/darwin/private.nix.example
  templates/darwin/.gitignore
  modules/opencode/context7.nix
  modules/opencode/mcp.nix
  packages/github-mcp.nix
  packages/worktree-session.nix
  packages/patch-worktree-session.mjs
  packages/worktree-safety.mjs
  packages/worktree-state.mjs
  tests/worktree-session.test.mjs
  .github/workflows/checks.yml
)

for path in "${required[@]}"; do
  test -f "$path" || {
    printf 'missing required file: %s\n' "$path" >&2
    exit 1
  }
done

grep -Fq 'github:ajramos/opencode-harness-nix#darwin' README.md
grep -Fq 'https://nixos.org/download/#nix-install-macos' README.md
grep -Fq 'https://nix-community.github.io/home-manager/index.xhtml#sec-install-standalone' README.md
# shellcheck disable=SC2016 # Markdown backticks are literal contract text.
grep -Fq '`home.stateVersion` preserves Home Manager compatibility behavior' README.md
grep -Fq 'Do not change it casually after activation' README.md
grep -Fq 'home-manager switch -b pre-opencode-harness --flake path:.' README.md
grep -Fq 'https://mcp.context7.com/mcp/oauth' README.md
grep -Fq 'no OAuth token, API key, or generated credential enters the Nix store or this repository' README.md
# MCP Catalog documentation (Task 6): the section, its required sentences, and
# the V2 override example are pinned so the catalog cannot silently disappear
# from the docs; the template/private example greps pin the shipped config.
# (The atlassianV1 grep is corrected from the brief's literal
# 'mcp.servers.atlassianV1.enable = true;': mcp.servers.* is the generated
# settings path, not a module option — the real option path is mcp.atlassianV1,
# consistent with the googleWorkspace/mixpanel option-path greps below.)
grep -Fq '## MCP Catalog' README.md
grep -Fq 'mcp.servers.atlassian.disabled = true;' README.md
grep -Fq 'opencode mcp auth' README.md
grep -Fq 'gh auth login' README.md
grep -Fq 'Slack' README.md
grep -Fq 'mcp.atlassianV1.enable = true;' templates/darwin/home.nix
grep -Fq 'mcp.googleWorkspace.services' templates/darwin/home.nix
grep -Fq 'mcp.mixpanel.regions' templates/darwin/home.nix
grep -Fq 'chromeDevtools.enable = true;' templates/darwin/home.nix
grep -Fq 'codeReviewGraph.enable = true;' templates/darwin/home.nix
grep -Fq 'github.enable = true;' templates/darwin/home.nix
grep -Fq 'mcp.servers.private-service = {' templates/darwin/private.nix.example
grep -Fq 'disabled = true' README.md
grep -Fq 'context7.enable = true;' templates/darwin/home.nix
# MCP catalog endpoints pinned by the repository contract (Task 2):
grep -Fq 'https://mcp.atlassian.com/v1/mcp' modules/opencode/mcp.nix
grep -Fq 'https://mcp.sentry.dev/mcp' modules/opencode/mcp.nix
grep -Fq 'https://mcp-eu.mixpanel.com/mcp' modules/opencode/mcp.nix
grep -Fq 'https://mcp.posthog.com/mcp' modules/opencode/mcp.nix
grep -Fq 'https://code.claude.com/docs/mcp' modules/opencode/mcp.nix
grep -Fq 'gmailmcp.googleapis.com/mcp/v1' modules/opencode/mcp.nix
# GitHub wrapper pins (Task 3): the token reaches npx via exported environment
# only — never in argv, so the pinned argv strings are one line of the wrapper.
grep -Fq 'npx -y mcp-remote@0.17.2' packages/github-mcp.nix
grep -Fq 'https://api.githubcopilot.com/mcp/' packages/github-mcp.nix
# The pattern starts with '-', so terminate grep's option parsing first.
grep -Fq -- '--transport http-only' packages/github-mcp.nix
# The doubled '' quote is Nix-source text: in a Nix '' string, ''${ is an
# escaped literal ${, so the generated script contains the single-quoted shell
# word 'Authorization:${GITHUB_AUTH_HEADER}' — expanded by mcp-remote from the
# exported env var, never by this shell (hence the escaped dollar below).
grep -Fq "'Authorization:''\${GITHUB_AUTH_HEADER}'" packages/github-mcp.nix
# Local-runner MCP pins (Task 4): store-path bin with pinned package tags,
# so a tag bump is a contract change, not a silent drift. The Aide tag lives
# only in plugins.aide.pin (aide.nix) — the single source shared by the
# plugin list and the bunx MCP command — so that is the file pinned here.
grep -Fq 'chrome-devtools-mcp@1.14.0' modules/opencode/mcp.nix
grep -Fq 'code-review-graph@2.4.0' modules/opencode/mcp.nix
grep -Fq '@jmylchreest/aide-plugin@0.1.15' modules/opencode/aide.nix
# shellcheck disable=SC2016 # Markdown backticks are literal contract text.
grep -Fq 'The original tab intentionally runs `session_new`, leaving a blank OpenCode session ready for another task; the conversation and history moved to the worktree tab rather than being deleted or reset.' README.md
grep -Fq 'macos-26' .github/workflows/checks.yml
grep -Fq 'uses: actions/checkout@d23441a48e516b6c34aea4fa41551a30e30af803 # v6' .github/workflows/checks.yml
grep -Fq 'uses: cachix/install-nix-action@13d8dd58da0234aa297dedd986986ccb8e7f3e24 # v31' .github/workflows/checks.yml
# shellcheck disable=SC2016 # $PWD is literal workflow text.
grep -Fq 'nix build ./templates/darwin#homeConfigurations.your-username.activationPackage --override-input opencode-harness path:$PWD --no-link --print-build-logs' .github/workflows/checks.yml
grep -Fq 'gitleaks git --redact --no-banner .' .github/workflows/checks.yml
grep -Fq 'templates.darwin' flake.nix
grep -Fq 'darwin-template-activation' flake.nix
grep -Fq 'pkgs.nixfmt' flake.nix
if grep -Fq 'nixfmt-rfc-style' flake.nix; then
  printf 'deprecated nixfmt-rfc-style reference found in flake.nix\n' >&2
  exit 1
fi
grep -Fq 'private.nix' templates/darwin/.gitignore
grep -Fq 'herdr-worktree-terminal.bash' docs/superpowers/specs/2026-09-06-opencode-harness-nix-design.md
grep -Fq 'home-manager switch -b pre-opencode-harness --flake path:.#your-username' docs/superpowers/specs/2026-09-06-opencode-harness-nix-design.md
if grep -Fq 'herdr-worktree-terminal.zsh' docs/superpowers/specs/2026-09-06-opencode-harness-nix-design.md; then
  printf 'stale launcher test extension found in design spec\n' >&2
  exit 1
fi
if grep -Fq 'home-manager switch -b pre-opencode-harness --flake .' docs/superpowers/specs/2026-09-06-opencode-harness-nix-design.md; then
  printf 'Git-filtered Home Manager activation command found in design spec\n' >&2
  exit 1
fi

if grep -r -E -o --exclude=.git --exclude-dir=.git --exclude-dir=.superpowers \
  --exclude-dir=.aide --exclude-dir=.opencode --exclude-dir=.worktrees \
  '/Users/[[:alnum:]_.-]+' . \
  | grep -v -E ':/Users/(your-username|test-user)$'; then
  printf 'personal absolute path found in public implementation\n' >&2
  exit 1
fi

# GitHub token safety (Task 3): no token literal may live in the tree; the
# wrapper reads gh's token at runtime and hands it to npx via environment.
if grep -R -E -n --exclude-dir=.git 'GITHUB_TOKEN|ghp_[A-Za-z0-9]{20,}' packages modules templates; then
  printf 'GitHub token literal found; wrapper must read tokens at runtime only\n' >&2
  exit 1
fi

# V1 residue check: generated MCP config must never carry the V1 "enabled" flag.
# Scope is the settings-producing modules and the template only — NOT test files,
# whose option *names* legitimately contain "enable", and not README/CHANGELOG,
# which discuss both shapes. grep for ' enabled' (with space) so mkEnableOption's
# "enable" suffixes and '.enable' option paths do not match.
if grep -R -n -E ' enabled( =| =)' modules templates/darwin/home.nix; then
  printf 'V1 MCP "enabled" flag found in generated configuration\n' >&2
  exit 1
fi
if grep -R -n -E '\.enabled' modules/opencode/base.nix modules/opencode/mcp.nix modules/opencode/context7.nix; then
  printf 'V1 MCP "enabled" attribute found in generated configuration\n' >&2
  exit 1
fi
grep -Fq 'mcp.servers = cfg.generatedMcpSettings;' modules/opencode/base.nix

printf 'repository contract: PASS\n'
