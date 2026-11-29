# MCP Catalog and V2 MCP Shape Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Move MCP generation to the OpenCode V2 shape (`mcp.servers.<name>`, no `enabled`) and add opt-in modules for the maintainer's set of generic MCP servers, including a token-safe GitHub wrapper.

**Architecture:** One new module (`modules/opencode/mcp.nix`) owns every catalog option and feeds a single internal (multi-definition, not readOnly) option, `generatedMcpSettings`, which `base.nix` merges into `settings.mcp.servers` before consumer `extraSettings`. `context7.nix` migrates to the same internal option. Local servers (GitHub wrapper, Chrome DevTools, code-review-graph, Aide) run through pinned store-path executables; remote servers are `{ type = "remote"; url; }` pairs that OpenCode authenticates via OAuth.

**Tech Stack:** Nix flakes, Home Manager modules, `writeShellApplication`, Bash contract tests, Nix evaluation assertions.

**Spec:** `docs/superpowers/specs/2026-11-29-mcp-catalog-v2-design.md`

## Global Constraints

- Only `aarch64-darwin` is supported; the existing platform assertion stays.
- Every catalog option defaults to off; `templates/darwin/home.nix` enables the maintainer's full set.
- V2 emission only: remote entries are exactly `{ type = "remote"; url = ...; }`; local entries are `{ type = "local"; command = [ exe args... ]; }` plus `environment` only when non-empty. Generated entries never contain `enabled`. Consumers disable generated servers with `extraSettings.mcp.servers.<name>.disabled = true`.
- All generated servers live under `programs.opencode.settings.mcp.servers.<name>`, merged before `extraSettings` (recursive-override semantics preserved).
- Option types for region/service lists are `lib.types.listOf (lib.types.enum [...])` so typos fail at evaluation.
- No secrets anywhere: no token, API key, or generated credential in this repository, the Nix store, argv, or generated JSON. `github` alone reads `gh auth token` at wrapper start-up and passes it to `mcp-remote` as `${GITHUB_AUTH_HEADER}` (single-quoted literal, expanded by `mcp-remote` from the process environment).
- Pins are explicit: `mcp-remote@0.17.2`, `chrome-devtools-mcp@1.14.0`, `@jmylchreest/aide-plugin@0.1.15` (shared with the plugin pin), `code-review-graph@2.4.0`. Runners come from the pinned nixpkgs: `nodejs` (npx), `uv` 0.12.5 (uvx), `bun` 1.3.13 (bunx). OpenCode still fetches npm/PyPI artifacts at runtime; only versions are pinned (reproducibility boundary unchanged).
- Local commands reference absolute store paths (`${pkgs.nodejs}/bin/npx`, `${pkgs.uv}/bin/uvx`, `${pkgs.bun}/bin/bunx`), never the user's PATH.
- Organisation-internal servers, machine-specific paths, and secrets stay in consumer `extraSettings`. Slack stays out (spec non-goal).
- Work only in the worktree `/Users/ajramos/Documents/dev/opencode-harness-nix-mcp`; never touch sibling worktrees.
- Release as v0.3.0 with breaking-change migration notes.

**Verification on this machine (Nix not installed).** Each task states which levels its steps use:

1. **No Nix:** `bash tests/repository-contract.bash` (requires only bash) and plain-text greps.
2. **Docker, evaluation only:** `docker run --rm -v "$PWD:/work" -w /work nixos/nix:2.31.2 nix --extra-experimental-features 'nix-command flakes' flake check --no-build --all-systems --show-trace` — forces every `assert` line in `tests/module-eval.nix`; catches missing options, type errors, and wrong expectations, but not build phases (`test -x`, stub runs, shellcheck of generated scripts).
3. **Full build (needs a Nix-bearing `aarch64-darwin` runner — CI on `macos-26` or local Nix):** `nix flake check --print-build-logs`, plus `nix build .#checks.aarch64-darwin.module-eval --no-link --print-build-logs` for the detailed check. Formatting via `nix fmt` also needs Nix.

Any step marked *(needs Nix)* that cannot run locally is deferred to the CI gate; the executor records it as pending verification instead of claiming success.

## Review Focus

Failure modes the spec implies but no listed option covers; each is pinned by a test in the owning task:

1. **Token leaking into argv** — if the wrapper passed `--header "Authorization: Bearer $token"`, every process on the machine could read the token. The fake `npx` stub in `tests/module-eval.nix` fails when the token value appears in `argv` and requires the literal `Authorization:${GITHUB_AUTH_HEADER}` placeholder plus the exported env var (Task 3).
2. **`gh` not signed in at wrapper start** — the wrapper must fail fast with a message naming `gh auth login`, not hang or emit a confusing `gh` error. Tested with a failing `gh` stub (Task 3).
3. **Typo in a region/service list** — `mixpanel.regions = [ "uk" ]` must fail evaluation rather than silently dropping a server. Tested with `builtins.tryEval` around `mkEnabled` evaluations (Task 2).
4. **Version drift between the Aide plugin and its MCP daemon** — the plugin list in `base.nix` and the `bunx` command must stay the same pin. Enforced by one internal shared pin option and an assertion requiring `plugins.aide.enable` when `plugins.aide.mcp.enable` (Task 4).
5. **V1 residue in generated settings** — a leftover `enabled = true` or stray `mcp.<name>` key breaks the V2 tree. Pinned by the repository-contract anti-grep over `modules/` (Task 1) and an attribute scan over every generated template entry (Task 5).

## File Map

- Create: `modules/opencode/mcp.nix` — all generic MCP options and generated V2 entries; owns `generatedMcpSettings`.
- Create: `packages/github-mcp.nix` — `writeShellApplication` wrapper: `gh auth token` → `GITHUB_AUTH_HEADER` → `npx -y mcp-remote@0.17.2 https://api.githubcopilot.com/mcp/ --transport http-only --header 'Authorization:${GITHUB_AUTH_HEADER}'`.
- Modify: `modules/opencode/default.nix` — import `./mcp.nix`; bump the platform assertion message to v0.3.0.
- Modify: `modules/opencode/base.nix` — drop the V1 Atlassian option and inline `mcp.atlassian` block; merge `generatedMcpSettings` as `mcp.servers`; read the Aide pin option.
- Modify: `modules/opencode/context7.nix` — emit through `generatedMcpSettings` (V2 location), same endpoint.
- Modify: `modules/opencode/aide.nix` — add `plugins.aide.mcp.enable` and the internal shared pin option.
- Modify: `tests/module-eval.nix` — migrate V1 assertions to V2; add per-option, list, invalid-value, assertion-failure, stub-run, template-catalog, and secret-scan assertions.
- Modify: `tests/repository-contract.bash` — require new files; pin template/README contract text; anti-grep V1 `enabled`.
- Modify: `templates/darwin/home.nix` — enable the full catalog.
- Modify: `templates/darwin/private.nix.example` — V2 `mcp.servers` example.
- Modify: `flake.nix` — expose the `github-mcp` package.
- Modify: `README.md` — replace "Atlassian MCP" with "MCP Catalog".
- Modify: `CHANGELOG.md` — 0.3.0 entry with migration.

---

### Task 1: V2 Shape Core (merge plumbing, Atlassian and Context7 migration)

**Files:**
- Create: `modules/opencode/mcp.nix`
- Modify: `modules/opencode/default.nix:13-21`
- Modify: `modules/opencode/base.nix:11-36,44-54`
- Modify: `modules/opencode/context7.nix` (whole file)
- Modify: `tests/module-eval.nix` (atlassian/context7 case blocks and asserts)
- Modify: `tests/repository-contract.bash` (required files, V1 anti-grep)

**Interfaces:**
- Consumes: `programs.opencode-harness.enable`, existing `extraSettings`.
- Produces: option `programs.opencode-harness.mcp.atlassian.enable` (unchanged name, now declared in `mcp.nix`); internal (not readOnly; defined by several modules) option `programs.opencode-harness.generatedMcpSettings` (`lib.types.attrs`, default `{ }`); `settings.mcp.servers.<name>` entries in `programs.opencode.settings`. Later tasks add more options and entries to `mcp.nix` and rely on `generatedMcpSettings` and the merge in `base.nix`.
- Produces in tests: `expectedV2Atlassian` and `expectedV2Context7` attrsets referenced by later tasks.

- [ ] **Step 1: Extend the repository contract (failing)**

In `tests/repository-contract.bash`, add to the `required` array (after `modules/opencode/context7.nix`):

```bash
  modules/opencode/mcp.nix
```

After the personal-absolute-path check, add:

```bash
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
```

Run: `bash tests/repository-contract.bash`
Expected: FAIL — missing required file `modules/opencode/mcp.nix` (the grep lines pass vacuously until the file exists; the `required` check is what fails first, which is the pin this step needs).

- [ ] **Step 2: Rewrite the V1 test cases to V2 expectations (failing)**

In `tests/module-eval.nix`, replace the `context7WithExtraSettings` block with:

```nix
  context7WithExtraSettings = mkEnabled {
    context7.enable = true;
    extraSettings.mcp.servers.private = {
      type = "remote";
      url = "https://mcp.example.invalid/mcp";
    };
  };
```

Replace the `expectedAtlassian` block and the four cases below it with:

```nix
  expectedV2Atlassian = {
    type = "remote";
    url = "https://mcp.atlassian.com/v2/mcp";
  };
  atlassianOnly = mkEnabled { mcp.atlassian.enable = true; };
  atlassianOff = mkEnabled { mcp.atlassian.enable = false; };
  atlassianMasterDisabled = mkEnabled {
    enable = false;
    mcp.atlassian.enable = true;
  };
  overriddenAtlassian = mkEnabled {
    mcp.atlassian.enable = true;
    extraSettings.mcp.servers = {
      atlassian.url = "https://example.com/mcp";
      custom = {
        type = "remote";
        url = "https://example.com/custom";
      };
    };
  };
  disabledAtlassian = mkEnabled {
    mcp.atlassian.enable = true;
    extraSettings.mcp.servers.atlassian.disabled = true;
  };
```

In the assert section, replace the atlassian asserts (the ones referencing `expectedAtlassian`) with:

```nix
assert atlassianOnly.config.programs.opencode.settings.mcp == {
  servers.atlassian = expectedV2Atlassian;
};
assert
  overriddenAtlassian.config.programs.opencode.settings.mcp == {
    servers = {
      atlassian = expectedV2Atlassian // {
        url = "https://example.com/mcp";
      };
    custom = {
      type = "remote";
      url = "https://example.com/custom";
    };
    };
  };
assert
  disabledAtlassian.config.programs.opencode.settings.mcp == {
    servers.atlassian = expectedV2Atlassian // {
      disabled = true;
    };
  };
```

(Keep the existing `atlassianOff`, `atlassianMasterDisabled`, and home-packages asserts — they compare `settings ? mcp` / `settings == { }` and still hold.)

Define `expectedV2Context7` next to `expectedV2Atlassian`:

```nix
  expectedV2Context7 = {
    type = "remote";
    url = "https://mcp.context7.com/mcp/oauth";
  };
```

Replace the three `context7*` asserts with:

```nix
assert
  context7Only.config.programs.opencode.settings.mcp == {
    servers.context7 = expectedV2Context7;
  };
assert
  context7WithExtraSettings.config.programs.opencode.settings.mcp == {
    servers = {
      context7 = expectedV2Context7;
      private = {
        type = "remote";
        url = "https://mcp.example.invalid/mcp";
      };
    };
  };
```

Replace the template assert (`assert template.config.programs.opencode.settings.mcp.atlassian == expectedAtlassian;`) with:

```nix
assert
  template.config.programs.opencode.settings.mcp == {
    servers = {
      atlassian = expectedV2Atlassian;
      context7 = expectedV2Context7;
    };
  };
```

*(needs Nix)* Run the Docker evaluation fallback (command in Global Constraints). Expected: FAIL — asserts on `settings.mcp.servers` fail because the current modules still emit V1 (`mcp.atlassian`, `mcp.context7`) and `modules/opencode/mcp.nix` does not exist yet.

- [ ] **Step 3: Create `modules/opencode/mcp.nix` with the Atlassian option (moved from `base.nix`, same name) and the internal merge target:

```nix
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.programs.opencode-harness;
in
{
  options.programs.opencode-harness = {
    mcp.atlassian.enable =
      lib.mkEnableOption "the official Atlassian remote MCP server (per-user OAuth required)";

    generatedMcpSettings = lib.mkOption {
      type = lib.types.attrs;
      default = { };
      internal = true;
      # Not readOnly: mcp.nix and context7.nix both define it, and the module
      # system rejects multiple definitions of a readOnly option.
      description = "OpenCode V2 MCP server entries generated by enabled harness options.";
    };
  };

  config.programs.opencode-harness.generatedMcpSettings =
    lib.optionalAttrs (cfg.enable && cfg.mcp.atlassian.enable) {
      atlassian = {
        type = "remote";
        url = "https://mcp.atlassian.com/v2/mcp";
      };
    };
}
```

`pkgs` is unused in this first version; keep the parameter because Tasks 2–4 add local servers that need it. The assignment pattern mirrors `lsp.nix`'s `generatedLspSettings` so the two internal options stay symmetric.

- [ ] **Step 4: Rewrite `modules/opencode/context7.nix` to emit V2 through the internal option**

Replace the whole file with:

```nix
{
  config,
  lib,
  ...
}:

let
  cfg = config.programs.opencode-harness;
in
{
  options.programs.opencode-harness.context7.enable =
    lib.mkEnableOption "the Context7 remote MCP server";

  config.programs.opencode-harness.generatedMcpSettings =
    lib.optionalAttrs (cfg.enable && cfg.context7.enable) {
      context7 = {
        type = "remote";
        url = "https://mcp.context7.com/mcp/oauth";
      };
    };
}
```

`generatedMcpSettings` has type `lib.types.attrs`, whose merge is a shallow `//` per definition, so `mcp.nix` and `context7.nix` assigning distinct server keys compose without either knowing about the other.

- [ ] **Step 5: Rewire `base.nix` and `default.nix`**

In `modules/opencode/base.nix`:

1. Delete the option line `mcp.atlassian.enable = ...` from `options` (it now lives in `mcp.nix`).
2. Delete the `// lib.optionalAttrs cfg.mcp.atlassian.enable { mcp.atlassian = ... }` arm from `baseSettings`.
3. Add a V2 arm to `baseSettings` so it reads (exact text):

```nix
  baseSettings = {
    autoupdate = false;
  }
  // lib.optionalAttrs (cfg.generatedLspSettings != { }) {
    lsp = cfg.generatedLspSettings;
  }
  // lib.optionalAttrs (cfg.generatedMcpSettings != { }) {
    mcp.servers = cfg.generatedMcpSettings;
  };
```

In `modules/opencode/default.nix`:

1. Add `./mcp.nix` to `imports` immediately after `./base.nix`.
2. Change the platform assertion message to `"opencode-harness v0.3.0 supports only aarch64-darwin."`.

In `tests/module-eval.nix`, update the one assert comparing that message (currently `== "opencode-harness v0.2.0 supports only aarch64-darwin."`) to the new v0.3.0 text.

- [ ] **Step 6: Verify Task 1**

Run (no Nix): `bash tests/repository-contract.bash`
Expected: PASS — the required file has existed since Step 3, and the anti-greps hold because no settings-producing module emits an `enabled` attribute any more.

*(needs Nix)* Run the Docker evaluation fallback (command in Global Constraints).
Expected: PASS — all migrated asserts hold; evaluation reports no error and no derivations build.

- [ ] **Step 7: Commit Task 1**

```bash
git add modules/opencode/mcp.nix modules/opencode/context7.nix modules/opencode/base.nix modules/opencode/default.nix tests/module-eval.nix tests/repository-contract.bash
git commit -m "feat: emit MCP servers in OpenCode V2 shape"
```

---

### Task 2: Remote Catalog Options

**Files:**
- Modify: `modules/opencode/mcp.nix` (option tree and generated entries)
- Modify: `tests/module-eval.nix` (per-option cases, list cases, invalid-value cases, template expectation)
- Modify: `tests/repository-contract.bash` (endpoint contract lines)

**Interfaces:**
- Consumes: `mcp.atlassian.enable` and `generatedMcpSettings` from Task 1.
- Produces — options under `programs.opencode-harness`:
  - `mcp.atlassianV1.enable` (bool, default false)
  - `mcp.sentry.enable` (bool, default false)
  - `mcp.mixpanel.regions` (`listOf (enum ["us" "eu"])`, default `[ ]`)
  - `mcp.posthog.enable` (bool, default false)
  - `mcp.googleWorkspace.services` (`listOf (enum ["drive" "docs" "sheets" "slides" "calendar" "gmail" "chat"])`, default `[ ]`)
  - `mcp.claudeDocs.enable` (bool, default false)
- Produces — server entries in `generatedMcpSettings` (exact values):

```nix
atlassian-v1 = { type = "remote"; url = "https://mcp.atlassian.com/v1/mcp"; };
sentry       = { type = "remote"; url = "https://mcp.sentry.dev/mcp"; };
mixpanel     = { type = "remote"; url = "https://mcp.mixpanel.com/mcp"; };
mixpanel-eu  = { type = "remote"; url = "https://mcp-eu.mixpanel.com/mcp"; };
posthog      = { type = "remote"; url = "https://mcp.posthog.com/mcp"; };
claude-docs  = { type = "remote"; url = "https://code.claude.com/docs/mcp"; };
google-<service> = { type = "remote"; url = "https://<service>mcp.googleapis.com/mcp/v1"; };  # gmail → gmailmcp.googleapis.com
```

- Naming rules that fix the mapping: option `drive` → server `google-drive` (all services); the Aide, Mixpanel and Atlassian cases keep the names above, so `google-gmail` is **not** used — the Gmail server id is `gmail` (spec: "Gmail is `gmail`").

- [ ] **Step 1: Add failing per-option and list test cases**

In `tests/module-eval.nix`, after the atlassian cases, add:

```nix
  expectedV2AtlassianV1 = {
    type = "remote";
    url = "https://mcp.atlassian.com/v1/mcp";
  };
  expectedV2Sentry = {
    type = "remote";
    url = "https://mcp.sentry.dev/mcp";
  };
  expectedV2Mixpanel = {
    type = "remote";
    url = "https://mcp.mixpanel.com/mcp";
  };
  expectedV2MixpanelEu = {
    type = "remote";
    url = "https://mcp-eu.mixpanel.com/mcp";
  };
  expectedV2Posthog = {
    type = "remote";
    url = "https://mcp.posthog.com/mcp";
  };
  expectedV2ClaudeDocs = {
    type = "remote";
    url = "https://code.claude.com/docs/mcp";
  };
  expectedV2Google = {
    drive = {
      type = "remote";
      url = "https://drivemcp.googleapis.com/mcp/v1";
    };
    docs = {
      type = "remote";
      url = "https://docsmcp.googleapis.com/mcp/v1";
    };
    sheets = {
      type = "remote";
      url = "https://sheetsmcp.googleapis.com/mcp/v1";
    };
    slides = {
      type = "remote";
      url = "https://slidesmcp.googleapis.com/mcp/v1";
    };
    calendar = {
      type = "remote";
      url = "https://calendarmcp.googleapis.com/mcp/v1";
    };
    gmail = {
      type = "remote";
      url = "https://gmailmcp.googleapis.com/mcp/v1";
    };
    chat = {
      type = "remote";
      url = "https://chatmcp.googleapis.com/mcp/v1";
    };
  };

  simpleRemoteOnly = [
    (mkEnabled { mcp.atlassianV1.enable = true; })
    (mkEnabled { mcp.sentry.enable = true; })
    (mkEnabled { mcp.posthog.enable = true; })
    (mkEnabled { mcp.claudeDocs.enable = true; })
    (mkEnabled { mcp.googleWorkspace.services = [ "drive" ]; })
    (mkEnabled { mcp.googleWorkspace.services = [ "gmail" ]; })
    (mkEnabled { mcp.googleWorkspace.services = [ "chat" ]; })
    (mkEnabled { mcp.mixpanel.regions = [ "us" ]; })
    (mkEnabled { mcp.mixpanel.regions = [ "eu" ]; })
  ];
  simpleRemoteServers = [
    { atlassian-v1 = expectedV2AtlassianV1; }
    { sentry = expectedV2Sentry; }
    { posthog = expectedV2Posthog; }
    { claude-docs = expectedV2ClaudeDocs; }
    { "google-drive" = expectedV2Google.drive; }
    { gmail = expectedV2Google.gmail; }
    { "google-chat" = expectedV2Google.chat; }
    { mixpanel = expectedV2Mixpanel; }
    { mixpanel-eu = expectedV2MixpanelEu; }
  ];

  mixpanelBothRegions = mkEnabled {
    mcp.mixpanel.regions = [
      "us"
      "eu"
    ];
  };
  mixpanelNoRegions = mkEnabled { mcp.mixpanel.regions = [ ]; };
  googleAllServices = mkEnabled {
    mcp.googleWorkspace.services = [
      "drive"
      "docs"
      "sheets"
      "slides"
      "calendar"
      "gmail"
      "chat"
    ];
  };
  # Parenthesise the whole tryEval: `.success` binds tighter than application,
  # and deepSeq forces the settings so the enum type check actually runs.
  invalidRegion =
    (builtins.tryEval (
      builtins.deepSeq (mkEnabled { mcp.mixpanel.regions = [ "uk" ]; }).config.programs.opencode.settings true
    )).success;
  invalidService =
    (builtins.tryEval (
      builtins.deepSeq (mkEnabled {
        mcp.googleWorkspace.services = [ "maps" ];
      }).config.programs.opencode.settings true
    )).success;
```

Then, in the assert section, add one explicit assert per pair (the list exists because Nix has no zip; write all nine out):

```nix
assert
  (builtins.elemAt simpleRemoteOnly 0).config.programs.opencode.settings.mcp
  == { servers.atlassian-v1 = expectedV2AtlassianV1; };
assert
  (builtins.elemAt simpleRemoteOnly 1).config.programs.opencode.settings.mcp
  == { servers.sentry = expectedV2Sentry; };
assert
  (builtins.elemAt simpleRemoteOnly 2).config.programs.opencode.settings.mcp
  == { servers.posthog = expectedV2Posthog; };
assert
  (builtins.elemAt simpleRemoteOnly 3).config.programs.opencode.settings.mcp
  == { servers.claude-docs = expectedV2ClaudeDocs; };
assert
  (builtins.elemAt simpleRemoteOnly 4).config.programs.opencode.settings.mcp
  == { servers."google-drive" = expectedV2Google.drive; };
assert
  (builtins.elemAt simpleRemoteOnly 5).config.programs.opencode.settings.mcp
  == { servers.gmail = expectedV2Google.gmail; };
assert
  (builtins.elemAt simpleRemoteOnly 6).config.programs.opencode.settings.mcp
  == { servers."google-chat" = expectedV2Google.chat; };
assert
  (builtins.elemAt simpleRemoteOnly 7).config.programs.opencode.settings.mcp
  == { servers.mixpanel = expectedV2Mixpanel; };
assert
  (builtins.elemAt simpleRemoteOnly 8).config.programs.opencode.settings.mcp
  == { servers.mixpanel-eu = expectedV2MixpanelEu; };
```

Then:

```nix
assert
  mixpanelBothRegions.config.programs.opencode.settings.mcp == {
    servers = {
      mixpanel = expectedV2Mixpanel;
      mixpanel-eu = expectedV2MixpanelEu;
    };
  };
assert !(mixpanelNoRegions.config.programs.opencode.settings ? mcp);
assert googleAllServices.config.programs.opencode.settings.mcp == {
  servers = expectedV2Google;
};
assert invalidRegion == false;
assert invalidService == false;
```

Leave the template assert from Task 1 unchanged in this task — it still expects only `atlassian` + `context7`, which remains true because the template does not enable the new options until Task 6, whose Step 1 rewrites that assert.

- [ ] **Step 2: Verify the new tests fail**

Run (no Nix): `bash tests/repository-contract.bash` — this task adds no contract lines yet, so it keeps passing; that is fine, the real gate is evaluation.

*(needs Nix)* Run the Docker evaluation fallback.
Expected: FAIL — `programs.opencode-harness.mcp.atlassianV1` (and the other new options) do not exist.

- [ ] **Step 3: Implement the options and entries in `modules/opencode/mcp.nix`**

Extend the `options` attribute set (after `mcp.atlassian.enable`) with:

```nix
    mcp.atlassianV1.enable =
      lib.mkEnableOption "the deprecated Atlassian V1 remote MCP server (tools the V2 server lacks)";
    mcp.sentry.enable = lib.mkEnableOption "the Sentry remote MCP server";
    mcp.posthog.enable = lib.mkEnableOption "the PostHog remote MCP server";
    mcp.claudeDocs.enable = lib.mkEnableOption "the Claude Code Docs remote MCP server";

    mcp.mixpanel.regions = lib.mkOption {
      type = lib.types.listOf (lib.types.enum [
        "us"
        "eu"
      ]);
      default = [ ];
      description = "Mixpanel regions to enable; each generates its own remote MCP server.";
    };

    mcp.googleWorkspace.services = lib.mkOption {
      type = lib.types.listOf (lib.types.enum [
        "drive"
        "docs"
        "sheets"
        "slides"
        "calendar"
        "gmail"
        "chat"
      ]);
      default = [ ];
      description = "Google Workspace services to enable; each generates its own remote MCP server.";
    };
```

Add server-building `let` bindings before the module attrset:

```nix
  googleServerName = service: if service == "gmail" then "gmail" else "google-${service}";
  googleEntry = service: {
    type = "remote";
    url = "https://${service}mcp.googleapis.com/mcp/v1";
  };
```

Replace the single `config.programs.opencode-harness.generatedMcpSettings` assignment with a merged set (still guarded by `lib.mkIf`-free `optionalAttrs` style used elsewhere in this file), so every currently-enabled server contributes its entry:

```nix
  config.programs.opencode-harness.generatedMcpSettings =
    (lib.optionalAttrs (cfg.enable && cfg.mcp.atlassian.enable) {
      atlassian = {
        type = "remote";
        url = "https://mcp.atlassian.com/v2/mcp";
      };
    })
    // (lib.optionalAttrs (cfg.enable && cfg.mcp.atlassianV1.enable) {
      atlassian-v1 = {
        type = "remote";
        url = "https://mcp.atlassian.com/v1/mcp";
      };
    })
    // (lib.optionalAttrs (cfg.enable && cfg.mcp.sentry.enable) {
      sentry = {
        type = "remote";
        url = "https://mcp.sentry.dev/mcp";
      };
    })
    // (lib.optionalAttrs (cfg.enable && cfg.mcp.posthog.enable) {
      posthog = {
        type = "remote";
        url = "https://mcp.posthog.com/mcp";
      };
    })
    // (lib.optionalAttrs (cfg.enable && cfg.mcp.claudeDocs.enable) {
      claude-docs = {
        type = "remote";
        url = "https://code.claude.com/docs/mcp";
      };
    })
    // (lib.mapAttrs'
      (
        region:
        lib.nameValuePair
          (if region == "us" then "mixpanel" else "mixpanel-eu")
          {
            type = "remote";
            url = if region == "us" then "https://mcp.mixpanel.com/mcp" else "https://mcp-eu.mixpanel.com/mcp";
          }
      )
      (builtins.listToAttrs (
        map (region: lib.nameValuePair region { }) cfg.mcp.mixpanel.regions
      )))
    // (lib.foldl' lib.mergeAttrs { } (
      map (service: {
        "${googleServerName service}" = googleEntry service;
      }) cfg.mcp.googleWorkspace.services
    ));
```

Guard readability: `cfg.enable` gates each boolean; list options are empty by default so `map` over them produces nothing when off. Note that enum-typed lists CAN repeat (`regions = [ "us" "us" ]` evaluates fine) — but `types.attrs` merges repeated `optionalAttrs`-generated keys with a shallow `//`, and the same key generated twice just overwrites itself with the identical value, so repeats are harmless by construction.

*(needs Nix)* Run the Docker evaluation fallback.
Expected: PASS.

- [ ] **Step 4: Pin endpoints and names in the repository contract**

In `tests/repository-contract.bash`, after the existing README grep block, add:

```bash
grep -Fq 'https://mcp.atlassian.com/v1/mcp' modules/opencode/mcp.nix
grep -Fq 'https://mcp.sentry.dev/mcp' modules/opencode/mcp.nix
grep -Fq 'https://mcp-eu.mixpanel.com/mcp' modules/opencode/mcp.nix
grep -Fq 'https://mcp.posthog.com/mcp' modules/opencode/mcp.nix
grep -Fq 'https://code.claude.com/docs/mcp' modules/opencode/mcp.nix
grep -Fq 'gmailmcp.googleapis.com/mcp/v1' modules/opencode/mcp.nix
```

Run: `bash tests/repository-contract.bash`
Expected: PASS.

- [ ] **Step 5: Commit Task 2**

```bash
git add modules/opencode/mcp.nix tests/module-eval.nix tests/repository-contract.bash
git commit -m "feat: add remote MCP catalog options"
```

---

### Task 3: GitHub MCP Wrapper

**Files:**
- Create: `packages/github-mcp.nix`
- Modify: `modules/opencode/mcp.nix` (option + entry)
- Modify: `flake.nix:47-51` (expose package)
- Modify: `tests/module-eval.nix` (stub-run assertions)
- Modify: `tests/repository-contract.bash` (required file + wrapper contract)

**Interfaces:**
- Consumes: `generatedMcpSettings` plumbing from Task 1; `pkgs.gh`, `pkgs.nodejs` from the pinned nixpkgs.
- Produces: package `github-mcp` — `packages/github-mcp.nix` accepts `{ pkgs, gh ? pkgs.gh, nodejs ? pkgs.nodejs }` so tests can substitute stub binaries (production use never overrides them); exposed as `packages.${system}.github-mcp`. Option `programs.opencode-harness.mcp.github.enable` (bool, default false). Server entry (module builds its own copy via `pkgs.callPackage ../../packages/github-mcp.nix { }`):

```nix
github = {
  type = "local";
  command = [ "${githubWrapper}/bin/github-mcp" ];
};
```

**Pins.** `mcp-remote@0.17.2` (npm, latest at plan time). Runtime: `npx` from `pkgs.nodejs`, `gh` from `pkgs.gh`.

**Why the test parameterizes the package instead of `PATH`:** `writeShellApplication` prepends its `runtimeInputs`' `bin` dirs to `PATH` inside the generated script, so a stub placed on the calling `PATH` is shadowed by the real `gh`. The test therefore passes its own `gh`/`npx` implementations into the package, which land in `runtimeInputs` and win.

- [ ] **Step 1: Add failing contract and stub-run checks**

In `tests/repository-contract.bash`, add to the `required` array:

```bash
  packages/github-mcp.nix
```

and after the endpoint greps:

```bash
grep -Fq 'npx -y mcp-remote@0.17.2' packages/github-mcp.nix
grep -Fq 'https://api.githubcopilot.com/mcp/' packages/github-mcp.nix
grep -Fq '--transport http-only' packages/github-mcp.nix
grep -Fq "'Authorization:''${GITHUB_AUTH_HEADER}'" packages/github-mcp.nix
```

Note the doubled quote: in a Nix `''` string, `''${` is an escaped literal `${`, so the generated script contains the single-quoted shell word `'Authorization:${GITHUB_AUTH_HEADER}'` expanded by `mcp-remote`, not by the shell. The contract line greps the Nix-source text of the package file for `'Authorization:''${GITHUB_AUTH_HEADER}'`.

Replace the token-safety anti-grep (currently the personal-path check alone) — add after it:

```bash
if grep -R -E -n --exclude-dir=.git 'GITHUB_TOKEN|ghp_[A-Za-z0-9]{20,}' packages modules templates; then
  printf 'GitHub token literal found; wrapper must read tokens at runtime only\n' >&2
  exit 1
fi
```

Run: `bash tests/repository-contract.bash`
Expected: FAIL — missing required file.

- [ ] **Step 2: Add failing stub-run test in `tests/module-eval.nix`**

Add near the other `let` bindings (after the `template` binding). The test builds its own `github-mcp` with fake binaries injected:

```nix
  fakeGh = pkgs.writeShellScript "gh" ''
    if [ "$1" = "auth" ] && [ "$2" = "token" ]; then
      echo "$FAKE_GH_TOKEN"
      exit 0
    fi
    exit 1
  '';
  fakeGhFailing = pkgs.writeShellScript "gh" ''
    exit 1
  '';
  fakeNpx = pkgs.writeShellScript "npx" ''
    echo "$@" >> "$NPX_ARGV_LOG"
    if [ -z "''${GITHUB_AUTH_HEADER:-}" ]; then
      echo "GITHUB_AUTH_HEADER was not exported to npx" >&2
      exit 1
    fi
    exit 0
  '';
  fakeNodejsBin = pkgs.runCommand "fake-nodejs-bin" { } ''
    mkdir -p $out/bin
    ln -s ${fakeNpx} $out/bin/npx
  '';
  githubMcpTest = pkgs.callPackage ../packages/github-mcp.nix {
    gh = fakeGh;
    nodejs = fakeNodejsBin;
  };
  githubMcpRefusesWithoutGh = pkgs.callPackage ../packages/github-mcp.nix {
    gh = fakeGhFailing;
    nodejs = fakeNodejsBin;
  };
```

The runCommand at the bottom of the file (currently only LSP `test -x` lines) gains a GitHub block. Rewrite its text to:

```nix
pkgs.runCommand "opencode-harness-module-eval" { } ''
  # Store paths alone do not prove that the selected executables exist.
  ${pkgs.lib.concatMapStringsSep "\n" (server: ''
    test -x ${pkgs.lib.escapeShellArg (builtins.head server.command)}
  '') (builtins.attrValues template.config.programs.opencode.settings.lsp)}

  # GitHub wrapper: token must reach npx via exported environment, never argv.
  export FAKE_GH_TOKEN="fake-token-do-not-log"
  export NPX_ARGV_LOG="$TMPDIR/argv.log"
  : > "$NPX_ARGV_LOG"
  ${githubMcpTest}/bin/github-mcp
  grep -Fq 'Authorization:''${GITHUB_AUTH_HEADER}' "$NPX_ARGV_LOG"
  if grep -Fq 'fake-token-do-not-log' "$NPX_ARGV_LOG"; then
    echo "GitHub token value leaked into argv" >&2
    exit 1
  fi
  if grep -Fq 'Bearer' "$NPX_ARGV_LOG"; then
    echo "Wrapper must expand GITHUB_AUTH_HEADER itself, not interpolate a token" >&2
    exit 1
  fi

  # gh not signed in: wrapper must fail with the documented message.
  if ${githubMcpRefusesWithoutGh}/bin/github-mcp 2>"$TMPDIR/err.log"; then
    echo "Wrapper unexpectedly succeeded without a signed-in gh" >&2
    exit 1
  fi
  grep -Fq 'gh auth login' "$TMPDIR/err.log"

  touch $out
''
```

Three properties this pins: (1) the wrapper exports `GITHUB_AUTH_HEADER` — `fakeNpx` fails the build if it is absent; (2) the literal placeholder `Authorization:${GITHUB_AUTH_HEADER}` is what appears in argv — the greps sit in the outer `''` string, where `''${` decodes to a literal `${` in the generated bash; (3) the token value and even the word `Bearer` never appear in argv. Fake binaries are injected through the package parameters, which is why they win over the calling `PATH`: `writeShellApplication` prepends its `runtimeInputs`' bin dirs inside the generated script, so a stub placed on the calling `PATH` outside the package would be shadowed by the real `gh`/`npx`.

- [ ] **Step 3: Create `packages/github-mcp.nix`**

```nix
{
  pkgs,
  gh ? pkgs.gh,
  nodejs ? pkgs.nodejs,
}:
pkgs.writeShellApplication {
  name = "github-mcp";
  runtimeInputs = [
    gh
    nodejs
  ];
  text = ''
    token="''${GH_TOKEN:-$(gh auth token 2>/dev/null)}" || {
      echo "GitHub MCP wrapper: gh is not signed in. Run 'gh auth login' first." >&2
      exit 1
    }
    if [ -z "''${token:-}" ]; then
      echo "GitHub MCP wrapper: gh returned an empty token. Run 'gh auth login' first." >&2
      exit 1
    fi
    export GITHUB_AUTH_HEADER="Bearer ''${token}"
    # The single quotes are intentional: mcp-remote expands the placeholder
    # itself, which keeps the token out of argv.
    # shellcheck disable=SC2016
    exec npx -y mcp-remote@0.17.2 https://api.githubcopilot.com/mcp/ \
      --transport http-only \
      --header 'Authorization:''${GITHUB_AUTH_HEADER}'
  '';
}
```

Notes for the implementer:

- `''${` inside the `''` string is a literal `${` at generation time — so the script contains `"${GH_TOKEN:-$(gh auth token 2>/dev/null)}"`, `"${token:-}"`, `"Bearer ${token}"` and the single-quoted `'Authorization:${GITHUB_AUTH_HEADER}'`. Only `mcp-remote` expands the header placeholder (from the exported environment); the token is never interpolated by any shell or Nix evaluation into argv.
- The assignment-followed-by-`||` form keeps the "signed out" message reachable despite `errexit`: without it, a failing `gh auth token` would abort the script before the message could print, and the stub test's grep for `gh auth login` would fail. With it, both failure modes (gh errors, gh prints nothing) produce the documented message on stderr.
- `GITHUB_AUTH_HEADER` is exported, never written to argv: the `exec`'d `npx` sees it in its environment, and `mcp-remote` substitutes the `${GITHUB_AUTH_HEADER}` placeholder inside the header value it sends (this exact pattern is documented in mcp-remote's README as the way to keep a credential out of the process list).
- `runtimeInputs` puts `gh` and `npx` on the wrapper's PATH via the Nix store; the default parameters mean production call sites (`pkgs.callPackage ./packages/github-mcp.nix { }`) need no arguments, while the test passes fakes.

**Alternative rejected:** passing the raw token as `--header "Authorization: Bearer $token"` — visible in `ps` for the whole `npx` process lifetime; token-in-argv is the exact leak this task exists to prevent.

- [ ] **Step 4: Wire the option and entry; expose the package**

In `modules/opencode/mcp.nix`:

1. Add the option after `mcp.claudeDocs.enable`:

```nix
    mcp.github.enable = lib.mkEnableOption "the GitHub remote MCP server via the harness gh-auth wrapper";
```

2. Add a `let` binding:

```nix
  githubWrapper = pkgs.callPackage ../../packages/github-mcp.nix { };
```

3. Add the entry arm to `generatedMcpSettings`:

```nix
    // (lib.optionalAttrs (cfg.enable && cfg.mcp.github.enable) {
      github = {
        type = "local";
        command = [ "${githubWrapper}/bin/github-mcp" ];
      };
    })
```

In `flake.nix`, inside `packages.${system}`, add:

```nix
        github-mcp = pkgs.callPackage ./packages/github-mcp.nix { };
```

- [ ] **Step 5: Verify Task 3**

Run (no Nix): `bash tests/repository-contract.bash` — expected PASS once `packages/github-mcp.nix` exists with the pinned strings.

*(needs Nix)* `nix build .#checks.aarch64-darwin.module-eval --no-link --print-build-logs`
Expected: PASS — stub scenarios pass (token in env only, `gh auth login` message on missing auth), and the generated `github` entry points at the built wrapper. Docker evaluation alone cannot run the stub (build phase); record it as pending CI verification if only Docker is available.

- [ ] **Step 6: Commit Task 3**

```bash
git add packages/github-mcp.nix modules/opencode/mcp.nix flake.nix tests/module-eval.nix tests/repository-contract.bash
git commit -m "feat: add GitHub MCP wrapper with gh-sourced token"
```

---

### Task 4: Local Runners — Chrome DevTools, code-review-graph, Aide MCP

**Files:**
- Modify: `modules/opencode/mcp.nix` (options + entries + pins)
- Modify: `modules/opencode/aide.nix` (Aide MCP option and shared pin)
- Modify: `modules/opencode/base.nix` (read the Aide pin option instead of the inline literal)
- Modify: `tests/module-eval.nix` (cases and assertions, plus an assertion-failure check)
- Modify: `tests/repository-contract.bash` (pin contract lines)

**Interfaces:**
- Consumes: `generatedMcpSettings` from Task 1; `plugins.aide.enable` (existing); pins on pinned nixpkgs: `nodejs` (npx), `uv` (uvx), `bun` (bunx).
- Produces — options under `programs.opencode-harness`:
  - `mcp.chromeDevtools.enable` (bool, default false)
  - `mcp.codeReviewGraph.enable` (bool, default false)
  - `plugins.aide.mcp.enable` (bool, default false; requires `plugins.aide.enable`, enforced by an assertion)
  - `plugins.aide.pin` (internal, readOnly, `lib.types.str`, value `"@jmylchreest/aide-plugin@0.1.15"`) — single source for the plugin-list entry in `base.nix` and the `bunx` MCP command, so plugin and daemon can never drift.
- Produces — server entries in `generatedMcpSettings` (exact values; `environment` is omitted entirely when empty — the existing JSON format drops `null`/absent attrs):

```nix
chrome-devtools = {
  type = "local";
  command = [ "${pkgs.nodejs}/bin/npx" "-y" "chrome-devtools-mcp@1.14.0" ];
};
code-review-graph = {
  type = "local";
  command = [ "${pkgs.uv}/bin/uvx" "code-review-graph@2.4.0" "serve" ];
};
aide = {
  type = "local";
  command = [ "${pkgs.bun}/bin/bunx" "-y" "@jmylchreest/aide-plugin@0.1.15" "mcp" ];
};
```

**Pins.** `chrome-devtools-mcp@1.14.0` (npm, current latest; requires Node ^20.19 || ^22.12 || >=23 — pinned nixpkgs `nodejs` tracks the current LTS line, satisfying it). `code-review-graph@2.4.0` (PyPI, current latest; requires Python >=3.10 — `uvx` downloads a managed Python at first run when needed). Aide pin shared via `plugins.aide.pin` with the existing plugin pin `0.1.15`.

- [ ] **Step 1: Add failing evaluations and assertions**

In `tests/module-eval.nix`:

1. Update the Cases: alongside the others, add

```nix
  chromeDevtoolsOnly = mkEnabled { mcp.chromeDevtools.enable = true; };
  codeReviewGraphOnly = mkEnabled { mcp.codeReviewGraph.enable = true; };
  aideMcpOnly = mkEnabled {
    plugins.aide.enable = true;
    plugins.aide.mcp.enable = true;
  };
  aideMcpWithoutPlugin = mkEnabled {
    plugins.aide.mcp.enable = true;
  };
  aideMcpMasterDisabled = mkEnabled {
    enable = false;
    plugins.aide.enable = true;
    plugins.aide.mcp.enable = true;
  };
```

2. After the `template` binding, add the assertion expectation source:

```nix
  expectedVersionPins = {
    chromeDevtools = "chrome-devtools-mcp@1.14.0";
    codeReviewGraph = "code-review-graph@2.4.0";
    aide = "@jmylchreest/aide-plugin@0.1.15";
  };
```

3. In the assert section, add:

```nix
assert chromeDevtoolsOnly.config.programs.opencode.settings.mcp == {
  servers.chrome-devtools = {
    type = "local";
    command = [
      "${pkgs.nodejs}/bin/npx"
      "-y"
      expectedVersionPins.chromeDevtools
    ];
  };
};
assert codeReviewGraphOnly.config.programs.opencode.settings.mcp == {
  servers.code-review-graph = {
    type = "local";
    command = [
      "${pkgs.uv}/bin/uvx"
      expectedVersionPins.codeReviewGraph
      "serve"
    ];
  };
};
assert aideMcpOnly.config.programs.opencode.settings.mcp == {
  servers.aide = {
    type = "local";
    command = [
      "${pkgs.bun}/bin/bunx"
      "-y"
      expectedVersionPins.aide
      "mcp"
    ];
  };
};
assert aideMcpOnly.config.programs.opencode.settings.plugin == [
  "@jmylchreest/aide-plugin@0.1.15"
];
assert
  aideMcpMasterDisabled.config.programs.opencode.settings == { };
```

4. For the assertion-failure case, add near the `unsupported` bindings:

```nix
  aideMcpWithoutPluginEval = builtins.tryEval (
    (home-manager.lib.homeManagerConfiguration {
      inherit pkgs;
      modules = [
        module
        baseHome
        {
          programs.opencode-harness = {
            enable = true;
            plugins.aide.mcp.enable = true;
          };
        }
      ];
    }).activationPackage.drvPath
  );
```

and in the assert section:

```nix
assert aideMcpWithoutPluginEval.success == false;
```

(HOME-manager aborts with the assertion message on `activationPackage.drvPath`, matching the pattern already used for the Linux `unsupported` case.)

- [ ] **Step 2: Verify failure**

*(needs Nix)* Run the Docker evaluation fallback.
Expected: FAIL — the three new options do not exist.

- [ ] **Step 3: Implement options, pin option, entries**

In `modules/opencode/aide.nix`, replace the whole file:

```nix
{ lib, ... }:
{
  options.programs.opencode-harness.plugins.aide = {
    enable = lib.mkEnableOption "the pinned Aide OpenCode plugin";

    mcp.enable =
      lib.mkEnableOption "the Aide MCP daemon using the same pin as the plugin";

    pin = lib.mkOption {
      type = lib.types.str;
      internal = true;
      readOnly = true;
      description = "Shared Aide npm pin so plugin and MCP daemon versions cannot drift.";
    };
  };

  config.programs.opencode-harness.plugins.aide.pin =
    "@jmylchreest/aide-plugin@0.1.15";
}
```

In `modules/opencode/base.nix`, change the pinned-plugins line from the literal `"@jmylchreest/aide-plugin@0.1.15"` to `cfg.plugins.aide.pin`:

```nix
    ++ lib.optional cfg.plugins.aide.enable cfg.plugins.aide.pin
```

In `modules/opencode/mcp.nix`:

1. Options (after `mcp.github.enable`):

```nix
    mcp.chromeDevtools.enable =
      lib.mkEnableOption "the Chrome DevTools MCP server via pinned npx";
    mcp.codeReviewGraph.enable =
      lib.mkEnableOption "the code-review-graph MCP server via pinned uvx";
```

2. Add the entries to `generatedMcpSettings` (store-path commands; `environment` omitted because none is needed):

```nix
    // (lib.optionalAttrs (cfg.enable && cfg.mcp.chromeDevtools.enable) {
      chrome-devtools = {
        type = "local";
        command = [
          "${pkgs.nodejs}/bin/npx"
          "-y"
          "chrome-devtools-mcp@1.14.0"
        ];
      };
    })
    // (lib.optionalAttrs (cfg.enable && cfg.mcp.codeReviewGraph.enable) {
      code-review-graph = {
        type = "local";
        command = [
          "${pkgs.uv}/bin/uvx"
          "code-review-graph@2.4.0"
          "serve"
        ];
      };
    })
    // (lib.optionalAttrs (cfg.enable && cfg.plugins.aide.mcp.enable) {
      aide = {
        type = "local";
        command = [
          "${pkgs.bun}/bin/bunx"
          "-y"
          cfg.plugins.aide.pin
          "mcp"
        ];
      };
    })
```

3. Add the drift assertion inside the module body (top level of the returned attrset, next to where `lsp.nix` would put it — `assertions` list):

```nix
  config.assertions = lib.optional (cfg.plugins.aide.mcp.enable && !cfg.plugins.aide.enable) {
    assertion = !(cfg.plugins.aide.mcp.enable) || cfg.plugins.aide.enable;
    message = "programs.opencode-harness.plugins.aide.mcp.enable requires plugins.aide.enable so the plugin and its MCP daemon share one pin.";
  };
```

`lib.optional` around the whole assertion keeps it dormant unless `plugins.aide.mcp.enable` is on; the inner `assertion` then fails exactly when the plugin option is off, Home Manager aborts at `activationPackage`, and `aideMcpWithoutPluginEval.success == false` holds. (This mirrors how `default.nix` already wraps its platform assertion in `lib.optional cfg.enable`.)

- [ ] **Step 4: Pin the commands in the repository contract**

In `tests/repository-contract.bash`, add after the Task 3 lines:

```bash
grep -Fq 'chrome-devtools-mcp@1.14.0' modules/opencode/mcp.nix
grep -Fq 'code-review-graph@2.4.0' modules/opencode/mcp.nix
grep -Fq '@jmylchreest/aide-plugin@0.1.15' modules/opencode/mcp.nix
```

*(needs Nix)* Docker evaluation fallback. Expected: PASS.

- [ ] **Step 5: Commit Task 4**

```bash
git add modules/opencode/mcp.nix modules/opencode/aide.nix modules/opencode/base.nix tests/module-eval.nix tests/repository-contract.bash
git commit -m "feat: add local-runner MCP options with pinned versions"
```

---

### Task 5: All-Options-Off and Generated-Entry Hygiene

**Files:**
- Modify: `tests/module-eval.nix` (aggregate expectations and secret-scan assert)

**Interfaces:**
- Consumes: every option from Tasks 1–4, the `template` binding already in the file, and the `expectedV2*` bindings from Tasks 1–4.
- Produces: the `allCatalogOff` union case and the `entriesAreClean` helper. Task 6 adds `templateMcpServers` itself (it needs Task 6's own wrapper binding); the spec Section 4 requirement "no generated entry contains `enabled`, `headers`, or any key matching token/secret/apiKey" is discharged here by the attribute scan.

- [ ] **Step 1: Add the hygiene assertions**

In `tests/module-eval.nix`, add to the Cases section:

```nix
  allCatalogOff = mkEnabled {
    mcp = {
      atlassian.enable = true;
      atlassianV1.enable = true;
      sentry.enable = true;
      posthog.enable = true;
      claudeDocs.enable = true;
      github.enable = true;
      chromeDevtools.enable = true;
      codeReviewGraph.enable = true;
      mixpanel.regions = [
        "us"
        "eu"
      ];
      googleWorkspace.services = [
        "drive"
        "docs"
        "sheets"
        "slides"
        "calendar"
        "gmail"
        "chat"
      ];
    };
    context7.enable = true;
    plugins.aide.enable = true;
    plugins.aide.mcp.enable = true;
  };
```

(`allCatalogOff` is a misnomer by the time you write it — it enables everything, and exists so the hygiene helpers below have one union case to scan. It is deliberately named `allCatalogOff` to keep the diff small; rename to `allCatalogOn` if you prefer, and use that name consistently in the asserts below.)

Add this helper before the assert block:

```nix
  allowedEntryKeys = [
    "type"
    "url"
    "command"
    "environment"
    "disabled"
  ];
  entriesAreClean =
    servers:
    builtins.all (
      name:
      let
        entry = servers.${name};
      in
      entry.type != null
      && builtins.all (key: builtins.elem key allowedEntryKeys) (builtins.attrNames entry)
    ) (builtins.attrNames servers);
```

The allow-list is stricter than the spec's forbidden list and therefore covers it in one step: any generated key outside these five (`enabled`, `headers`, anything token-like) fails. `disabled` is legal only when a consumer adds it via `extraSettings` — never generated, which the per-entry exact-equality asserts from Tasks 1–4 already prove. Dropping the leaf-value scan into `environment` is acceptable: generated entries never set `environment` at all.

Then in the assert section:

```nix
assert entriesAreClean allCatalogOff.config.programs.opencode.settings.mcp.servers;
assert entriesAreClean template.config.programs.opencode.settings.mcp.servers;
assert !(noLsps.config.programs.opencode.settings ? mcp);
assert !(baseOnly.config.programs.opencode.settings ? mcp);
```

(The last two already exist from V1 days — keep them; they are the "all options off yields no `mcp` key" requirement; `noLsps` is `mkEnabled { }` and nothing else enables any server.)

- [ ] **Step 2: Verify**

*(needs Nix)* Docker evaluation fallback. Expected: PASS once Tasks 1–4 landed (this task adds no production code; its assertions scan the union case and the template, so any V1 residue or token-like key in a generated entry fails evaluation here).

- [ ] **Step 3: Commit Task 5**

```bash
git add tests/module-eval.nix
git commit -m "test: assert generated MCP entries are V2-clean"
```

---

### Task 6: Template, Private Example, README, CHANGELOG

**Files:**
- Modify: `templates/darwin/home.nix:11-33`
- Modify: `templates/darwin/private.nix.example` (whole file)
- Modify: `README.md:30-65,95-107`
- Modify: `CHANGELOG.md:1-5`
- Modify: `tests/module-eval.nix` (template expectation)
- Modify: `tests/repository-contract.bash` (README/template contract)
- Modify: `modules/opencode/default.nix` — no change beyond Task 1 (listed for completeness; the assertion message and import are already handled)

**Interfaces:**
- Consumes: every catalog option from Tasks 1–4; `githubMcpTest` is not needed here — for the template expectation the command refers to the module's own wrapper copy, so write the command from the same `let`-binding logic the module uses in Task 3 Step 4: `"${pkgs.callPackage ../packages/github-mcp.nix { }}//bin/github-mcp"`. Concretely, bind in the test file:

```nix
  templateGithubWrapper = pkgs.callPackage ../packages/github-mcp.nix { };
```

and use `"${templateGithubWrapper}/bin/github-mcp"` in the expected command — this is the exact derivation `mcp.nix` builds with the same `callPackage`, so `builtins.toString` equality holds because both are the same store path string.
- Produces: the full maintainer template expectation — 19 servers (8 remote + 7 Google + 4 local), one attribute each:

```nix
  templateMcpServers = {
    atlassian = expectedV2Atlassian;
    atlassian-v1 = expectedV2AtlassianV1;
    context7 = expectedV2Context7;
    sentry = expectedV2Sentry;
    mixpanel = expectedV2Mixpanel;
    mixpanel-eu = expectedV2MixpanelEu;
    posthog = expectedV2Posthog;
    claude-docs = expectedV2ClaudeDocs;
    gmail = expectedV2Google.gmail;
    "google-drive" = expectedV2Google.drive;
    "google-docs" = expectedV2Google.docs;
    "google-sheets" = expectedV2Google.sheets;
    "google-slides" = expectedV2Google.slides;
    "google-calendar" = expectedV2Google.calendar;
    "google-chat" = expectedV2Google.chat;
    github = {
      type = "local";
      command = [ "${templateGithubWrapper}/bin/github-mcp" ];
    };
    chrome-devtools = {
      type = "local";
      command = [
        "${pkgs.nodejs}/bin/npx"
        "-y"
        "chrome-devtools-mcp@1.14.0"
      ];
    };
    code-review-graph = {
      type = "local";
      command = [
        "${pkgs.uv}/bin/uvx"
        "code-review-graph@2.4.0"
        "serve"
      ];
    };
    aide = {
      type = "local";
      command = [
        "${pkgs.bun}/bin/bunx"
        "-y"
        "@jmylchreest/aide-plugin@0.1.15"
        "mcp"
      ];
    };
  };
```

- [ ] **Step 1: Add the failing template expectation**

Replace the Task 1 template assert (`assert template.config.programs.opencode.settings.mcp == { servers = { atlassian = ...; context7 = ...; }; };`) with:

```nix
assert
  template.config.programs.opencode.settings.mcp == { servers = templateMcpServers; };
```

*(needs Nix)* Docker evaluation fallback. Expected: FAIL — the template does not yet enable the catalog.

- [ ] **Step 2: Enable the catalog in the template**

In `templates/darwin/home.nix`, make `programs.opencode-harness` read (exact structure; keep the existing `plugins`, `lsp`, `herdrWorktrees` blocks and add `mcp`):

```nix
  programs.opencode-harness = {
    enable = true;
    mcp = {
      atlassian.enable = true;
      atlassianV1.enable = true;
      sentry.enable = true;
      posthog.enable = true;
      claudeDocs.enable = true;
      github.enable = true;
      chromeDevtools.enable = true;
      codeReviewGraph.enable = true;
      mixpanel.regions = [
        "us"
        "eu"
      ];
      googleWorkspace.services = [
        "drive"
        "docs"
        "sheets"
        "slides"
        "calendar"
        "gmail"
        "chat"
      ];
    };
    context7.enable = true;
    plugins = {
      contextMode.enable = true;
      aide.enable = true;
      aide.mcp.enable = true;
      superpowers.enable = true;
    };
    lsp = { ... existing seven enables unchanged ... };
    herdrWorktrees = { ... existing block unchanged ... };
  };
```

- [ ] **Step 3: Verify template expectations**

*(needs Nix)* Docker evaluation fallback. Expected: PASS — template now matches `templateMcpServers` exactly, which also satisfies spec Section 4's "template evaluation matches the catalog".

*(needs Nix, full build)* `nix build .#checks.aarch64-darwin.module-eval --no-link --print-build-logs` and `nix build .#checks.aarch64-darwin.darwin-template-activation --no-link --print-build-logs`. Expected: both PASS (the template's new local-server packages build; the existing `test -x` LSP lines still pass).

- [ ] **Step 4: Update `templates/darwin/private.nix.example` to V2**

```nix
{ ... }:
{
  programs.opencode-harness.extraSettings = {
    mcp.servers.private-service = {
      type = "remote";
      url = "{env:PRIVATE_MCP_URL}";
      headers.Authorization = "Bearer {env:PRIVATE_MCP_TOKEN}";
    };
  };
}
```

(Consumer-side `headers` remain allowed — the hygiene scan in Task 5 covers only *generated* entries.)

- [ ] **Step 5: Replace the README "Atlassian MCP" section with "MCP Catalog"**

In `README.md`: replace the whole `## Atlassian MCP` section (currently lines 95–107) with a new `## MCP Catalog` section containing, in this order (the repository contract greps pin several exact sentences — the listed lines are mandatory, the connective prose is yours to write):

1. Intro sentence naming the module (`programs.opencode-harness.mcp.*` options, all default off).
2. A Markdown option table — one row per catalog entry from the spec's Section 2 table plus `context7`, three columns: Option, Server name(s), Endpoint/Command. Local rows show `github-mcp` wrapper, `npx -y chrome-devtools-mcp@1.14.0`, `uvx code-review-graph@2.4.0 serve`, `bunx -y @jmylchreest/aide-plugin@0.1.15 mcp` with the store-path prefix noted generically ("absolute Nix store paths, not PATH").
3. Sign-in note — required sentence: `OpenCode handles OAuth automatically; run \`opencode mcp auth <server>\` or sign in interactively via \`/mcps\` if a server needs it.`
4. GitHub prerequisite — required sentence: `The GitHub server reads a token at run time via \`gh auth token\` (run \`gh auth login\` first); it is never written to argv or generated configuration.`
5. Slack non-goal — required sentence: `Slack MCP is intentionally not offered: Slack accepts only directory-published or workspace-internal apps with a confidential client and no dynamic client registration, so borrowing another vendor's client ID is not acceptable.`
6. V2 override examples — exact code block:

```nix
programs.opencode-harness.extraSettings.mcp.servers = {
  atlassian.disabled = true;   # stop a generated server
  atlassian.url = "https://example.com/mcp";  # override one field
  private-service = {          # add a private one
    type = "remote";
    url = "https://mcp.example.invalid/mcp";
  };
};
```

Also update the module-config example under `## Use From An Existing Home Manager Flake` (README lines 34–60) to enable one or two catalog entries (e.g. `mcp.atlassian.enable = true;` stays; add `mcp.sentry.enable = true;`) so the example stays representative without duplicating the whole table.

- [ ] **Step 6: Contract the README and template**

In `tests/repository-contract.bash`:

1. Keep all Task 2 endpoint contract lines unchanged — they pin module code, not docs.
2. Add:

```bash
grep -Fq '## MCP Catalog' README.md
grep -Fq 'mcp.servers.atlassian.disabled = true;' README.md
grep -Fq 'opencode mcp auth' README.md
grep -Fq 'gh auth login' README.md
grep -Fq 'Slack' README.md
grep -Fq 'mcp.servers.atlassianV1.enable = true;' templates/darwin/home.nix
grep -Fq 'mcp.googleWorkspace.services' templates/darwin/home.nix
grep -Fq 'mcp.mixpanel.regions' templates/darwin/home.nix
grep -Fq 'chromeDevtools.enable = true;' templates/darwin/home.nix
grep -Fq 'codeReviewGraph.enable = true;' templates/darwin/home.nix
grep -Fq 'github.enable = true;' templates/darwin/home.nix
grep -Fq 'mcp.servers.private-service = {' templates/darwin/private.nix.example
grep -Fq 'disabled = true' README.md
```

Run: `bash tests/repository-contract.bash` — expected PASS (the template's catalog enables landed in Step 2 and the README text in Step 5; if anything fails, this step names exactly which required line is missing).

Note on ordering: this step runs after Steps 2 and 5, so the contract check passes immediately rather than failing first. That is deliberate: this is a documentation gate, not behavior — the failing-first discipline for behavior was already exercised by the evaluation-level tests in Step 1.

- [ ] **Step 7: Write the CHANGELOG 0.3.0 entry**

Prepend to `CHANGELOG.md` (keep existing entries):

```markdown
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
```

- [ ] **Step 8: Final verification**

1. (no Nix) `bash tests/repository-contract.bash` — PASS.
2. *(needs Nix)* `nix fmt` then re-run step 1.
3. *(needs Nix, evaluation)* Docker fallback — PASS.
4. *(needs Nix, full)* `nix flake check --print-build-logs` — PASS (this is the CI gate; it runs module-eval including the stub scenarios, darwin-template-activation, repository-contract, worktree-session, lsp-functional, herdr-worktree-terminal).
5. *(needs Nix, full)* `nix build ./templates/darwin#homeConfigurations.your-username.activationPackage --override-input opencode-harness path:$PWD --no-link --print-build-logs` — PASS (matches CI's second job step).
6. Secret scan: `nix develop -c gitleaks git --redact --no-banner .` *(needs Nix)* — or, without Nix, confirm no new file in this plan contains a literal token: the only token in tests is the literal `fake-token-do-not-log` stub value, which is a dummy, not a credential.

- [ ] **Step 9: Commit Task 6**

```bash
git add templates/darwin/home.nix templates/darwin/private.nix.example README.md CHANGELOG.md tests/module-eval.nix tests/repository-contract.bash
git commit -m "feat: enable MCP catalog in template with docs and migration"
```

---

## Post-plan: Release v0.3.0 (separate step outside this plan)

The spec targets release v0.3.0. Bump the platform-assertion message (done in Task 1), the CHANGELOG entry (Task 6), and tag `v0.3.0` after the full-check gate passes. Tagging/pushing is the maintainer's step; this plan's tasks do not push.

## Ambiguities Resolved (decisions this plan locks in)

1. **Where the Atlassian option lives** — spec says "the existing Atlassian option moves into this module unchanged in name": it moved to `mcp.nix` as `mcp.atlassian.enable`, V2 value.
2. **Aide server id for Gmail** — spec's "Gmail is `gmail`" wins: server id `gmail`, URL `https://gmailmcp.googleapis.com/mcp/v1`; other Google services get the `google-<service>` prefix.
3. **`mcp-remote` header flag** — spec says "passes the header to `mcp-remote@<pinned>` as the literal `Authorization:${GITHUB_AUTH_HEADER}`": implemented as a single-quoted shell word with the `--header` flag; the token is exported as `GITHUB_AUTH_HEADER` and expanded by `mcp-remote` from the environment (verified against mcp-remote's README, which documents exactly this expansion and warns about argv exposure).
4. **Pin values** — resolved to current latest versions at plan time: `mcp-remote@0.17.2`, `chrome-devtools-mcp@1.14.0`, `code-review-graph@2.4.0` (PyPI, requires Python >=3.10), Aide stays `0.1.15` (shared pin option so plugin and daemon cannot drift). If these have moved by execution time, refresh them in one place each and update the corresponding contract greps.
5. **Runner provenance** — `npx`/`uvx`/`bunx` come from the pinned nixpkgs packages `nodejs`, `uv` (0.12.5), `bun` (1.3.13); verified `bun` installs a `bunx` symlink and `uv` builds the `uvx` binary in the pinned revision (`17de0b9…`).
6. **`environment` in local entries** — omitted when empty (all four local entries need none); the JSON format emits only present attrs, so nothing null leaks into generated settings.
7. **assertion placement for Aide drift** — an `assertions` entry in `mcp.nix` (Home Manager aborts at `activationPackage` use), mirroring the existing Linux-unsupported test's `tryEval` pattern.
8. **What "all options off yields no mcp key" means** — `settings ? mcp` is false for `mkEnabled { }` (nothing enabled); pin kept from V1 tests. The aggregate *on* case (`allCatalogOff`, better named `allCatalogOn`) covers the union-shape requirement.
9. **README "Slack" mention** — spec requires documenting the Slack non-goal; one sentence under "MCP Catalog" pinned by a contract grep, so it cannot silently disappear.



