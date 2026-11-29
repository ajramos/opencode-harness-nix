# MCP Catalog and V2 MCP Shape — Design

Date: 2026-11-29
Target release: v0.3.0 (breaking)

## Goal

Make the harness able to reproduce a full personal MCP setup after an OpenCode
reinstall, by (1) emitting MCP configuration in OpenCode V2 shape and (2)
offering opt-in modules for the generic, publicly reachable MCP servers the
maintainer uses daily. Organisation-internal servers, machine-specific paths and
secrets stay out of this public repository; consumers add those through
`extraSettings` from a private flake.

## Non-goals

- Slack MCP. Slack only accepts directory-published or workspace-internal apps
  with a confidential client (`client_id` + `client_secret`) and no dynamic
  client registration. Borrowing another vendor's client ID is not acceptable.
- Any server whose endpoint is organisation-internal (e.g. company proxies,
  catalog services, internal search tenants).
- Declarative OAuth. Remote sign-in stays in OpenCode (`/mcps`); no token,
  API key or generated credential enters the Nix store or this repository.
- Installing Nix or activating Home Manager on any machine.

## 1. V2 MCP shape (breaking)

Today the harness generates `mcp.<name> = { type; url; enabled = true; }`
(V1 shape). OpenCode V2 places servers under `mcp.servers.<name>` and uses
`disabled` instead of `enabled`.

- Every generated server is emitted under `programs.opencode.settings.mcp.servers.<name>`.
- Generated entries omit `enabled`/`disabled` (V2 servers connect by default).
- `extraSettings.mcp` keeps recursive-override semantics, now against the V2
  tree: `extraSettings.mcp.servers.atlassian.disabled = true;` disables the
  generated Atlassian server; `extraSettings.mcp.servers.<new> = { ... };`
  adds a private one.
- The Context7 module moves from writing `programs.opencode.settings.mcp.context7`
  directly to the same V2 location. It keeps the OAuth endpoint
  `https://mcp.context7.com/mcp/oauth`; no API key header is generated.
- `private.nix.example` is updated to the V2 shape.
- CHANGELOG documents the migration: rename `extraSettings.mcp.<name>` to
  `extraSettings.mcp.servers.<name>` and `enabled = false` to `disabled = true`.

## 2. MCP catalog module

A new `modules/opencode/mcp.nix` owns all generic MCP options and produces one
attribute set, merged by `base.nix` before `extraSettings`. The existing
Atlassian option moves into this module unchanged in name. Every option
defaults to off.

| Option | Server name(s) | Definition |
|---|---|---|
| `mcp.atlassian.enable` | `atlassian` | remote `https://mcp.atlassian.com/v2/mcp` |
| `mcp.atlassianV1.enable` | `atlassian-v1` | remote `https://mcp.atlassian.com/v1/mcp` (deprecated upstream; offered because it exposes tools v2 lacks) |
| `mcp.sentry.enable` | `sentry` | remote `https://mcp.sentry.dev/mcp` |
| `mcp.mixpanel.regions` (list of `"us"`, `"eu"`, default `[ ]`) | `mixpanel`, `mixpanel-eu` | remote `https://mcp.mixpanel.com/mcp`, `https://mcp-eu.mixpanel.com/mcp` |
| `mcp.posthog.enable` | `posthog` | remote `https://mcp.posthog.com/mcp` |
| `mcp.googleWorkspace.services` (list from `drive docs sheets slides calendar gmail chat`, default `[ ]`) | `google-<service>`; Gmail is `gmail` | remote `https://<service>mcp.googleapis.com/mcp/v1` |
| `mcp.claudeDocs.enable` | `claude-docs` | remote `https://code.claude.com/docs/mcp` |
| `mcp.github.enable` | `github` | local, harness-packaged wrapper (see below) |
| `mcp.chromeDevtools.enable` | `chrome-devtools` | local `npx -y chrome-devtools-mcp@<pinned>` with Nix `nodejs` |
| `mcp.codeReviewGraph.enable` | `code-review-graph` | local `uvx code-review-graph@<pinned> serve` with Nix `uv` |
| `plugins.aide.mcp.enable` | `aide` | local `bunx -y @jmylchreest/aide-plugin@0.1.15 mcp`; asserts `plugins.aide.enable` so plugin and MCP daemon versions match |

Option types use `lib.types.listOf (lib.types.enum [...])` for region/service
lists so typos fail at evaluation. Remote entries are `{ type = "remote"; url; }`
only; OAuth is OpenCode's default.

Local commands reference store paths (`${pkgs.nodejs}/bin/npx`,
`${pkgs.uv}/bin/uvx`, `${pkgs.bun}/bin/bunx`) so they do not depend on the
user's PATH. Package versions are pinned in the module next to the existing
plugin pins.

### GitHub wrapper

GitHub's remote MCP (`https://api.githubcopilot.com/mcp/`) does not support
dynamic client registration, so OpenCode cannot complete OAuth on its own. The
module packages `packages/github-mcp.nix` with `writeShellApplication`:

- runtime inputs: `gh`, `nodejs`;
- reads the token with `gh auth token` at start-up and fails with a clear
  message if `gh` is not signed in;
- exports it only in the process environment and passes the header to
  `mcp-remote@<pinned>` as the literal `Authorization:${GITHUB_AUTH_HEADER}`,
  which `mcp-remote` expands itself, so the token never appears in argv or in
  the generated configuration;
- uses `--transport http-only`.

## 3. Template

`templates/darwin/home.nix` enables the catalog as the maintainer uses it:
Atlassian v2 and v1, Sentry, Mixpanel `us` + `eu`, PostHog, all seven Google
Workspace services, Claude Docs, GitHub, Chrome DevTools, code-review-graph and
the Aide MCP, plus the existing Context7, plugins, LSPs and Herdr options.

## 4. Testing

Extend `tests/module-eval.nix`:

- every option on its own yields exactly its expected `mcp.servers` entry;
- all options off yields no `mcp` key;
- list options: empty list yields nothing, each element yields its server,
  invalid elements fail evaluation;
- `plugins.aide.mcp.enable` without `plugins.aide.enable` fails the assertion;
- `extraSettings.mcp.servers` overrides a generated field, disables a generated
  server and adds a private one while preserving the rest;
- no generated entry contains `enabled`, `headers`, or any key matching
  token/secret/apiKey;
- template evaluation matches the catalog above.

Build-phase checks assert the GitHub wrapper, `npx`, `uvx` and `bunx` paths
are executable. The existing secret scan runs over the new files. Starting the
servers is out of scope for CI (network and credentials).

## 5. Documentation

README gains an "MCP catalog" section replacing "Atlassian MCP": the option
table, the sign-in note (`/mcps`), the GitHub `gh auth login` prerequisite, the
Slack non-goal, and the V2 override examples. CHANGELOG gets a 0.3.0 entry with
the breaking-change migration.
