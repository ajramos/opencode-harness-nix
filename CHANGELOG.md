# Changelog

All notable changes to this project are documented here.

## [Unreleased]

### Changed

- Upgrade the pinned Aide plugin and MCP daemon from 0.1.15 to 0.2.5, adding OpenCode V2 support (aide 0.2.3).

### Upgrade notes

- aide 0.1.18+ upgrades each project's `.aide/memory/memory.db` to schema 2 on first start; older binaries refuse it. Quit OpenCode, back up `.aide/memory/`, then switch.
- Claude Code's aide plugin at 0.1.15 cannot open a migrated project database; upgrade it too before using the same project from both tools.
- Optional: `aide blueprint migrate --dry-run` previews the aide 0.2.0 blueprint metadata migration.

## [0.3.0] - 2026-11-29

### Changed (BREAKING)

- MCP configuration now uses the OpenCode V2 shape: rename `extraSettings.mcp.<name>` to `extraSettings.mcp.servers.<name>`, and replace `enabled = false` with `disabled = true`. Generated entries no longer contain `enabled`.

### Added

- MCP catalog options under `programs.opencode-harness.mcp.*`: Atlassian (v2), Atlassian v1, Sentry, Mixpanel (us/eu), PostHog, Google Workspace (seven services), Claude Docs, GitHub (gh-token wrapper, token never in argv), Chrome DevTools (npx, pinned 1.14.0), code-review-graph (uvx, pinned 2.4.0), Aide MCP daemon (bunx, pinned 0.1.15, requires `plugins.aide.enable`).
- `packages/github-mcp.nix` wrapper and `packages.aarch64-darwin.github-mcp` flake output.

### Migration

1. Rename every `extraSettings.mcp.<server>` key to `extraSettings.mcp.servers.<server>`.
2. Replace `enabled = false` on a generated server with `disabled = true`.
3. Generated remote servers are `{ type = "remote"; url; }` — remove any `enabled = true` you copied from old config; V2 servers connect by default.
4. The harness `mcp.atlassian.enable` option is unchanged; Context7 keeps its endpoint and gains no new options.

## [0.2.0] - 2026-09-07

### Added

- Optional Context7 remote MCP module with OpenCode-managed OAuth and Darwin template integration.

### Fixed

- Repository contract checks now ignore the `.git` pointer file used by linked worktrees.

## [0.1.0] - 2026-09-06

### Added

- Composable Home Manager modules for OpenCode, context-mode, Aide, and Superpowers.
- Pinned Herdr worktree launcher with isolated pane targeting and Kitty fallback.
- Apple Silicon Darwin template, evaluation checks, behavior tests, and secret scanning.
