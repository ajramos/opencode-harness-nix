{
  pkgs,
  inputs,
  module,
}:

let
  inherit (inputs) home-manager;

  baseHome = {
    home.username = "test-user";
    home.homeDirectory = "/Users/test-user";
    home.stateVersion = "25.05";
  };

  homeEvaluation = home-manager.lib.homeManagerConfiguration {
    inherit pkgs;
    modules = [
      module
      baseHome
    ];
  };

  # Retain only tested values, not a full Home Manager module graph per case.
  mkHome =
    modules:
    let
      evaluated = homeEvaluation.extendModules { inherit modules; };
      result.config = {
        programs.opencode-harness.context7 = {
          inherit (evaluated.config.programs.opencode-harness.context7) enable;
        };
        programs.opencode = {
          inherit (evaluated.config.programs.opencode) enable settings;
        };
        home = {
          packages = map toString evaluated.config.home.packages;
          inherit (evaluated.config.home) sessionVariables;
        };
      };
    in
    builtins.deepSeq result result;

  mkEnabled =
    harnessConfig:
    mkHome [
      baseHome
      {
        programs.opencode-harness = {
          enable = true;
        }
        // harnessConfig;
      }
    ];

  disabled = mkHome [
    baseHome
  ];

  baseOnly = mkEnabled { };
  worktreePlugin = "file://${
    pkgs.callPackage ../packages/worktree-session.nix { }
  }/opencode-worktree-session.mjs";
  contextModeOnly = mkEnabled { plugins.contextMode.enable = true; };
  aideOnly = mkEnabled { plugins.aide.enable = true; };
  superpowersOnly = mkEnabled { plugins.superpowers.enable = true; };
  herdrWorktreesOnly = mkEnabled { herdrWorktrees.enable = true; };
  context7Only = mkEnabled { context7.enable = true; };
  context7WithExtraSettings = mkEnabled {
    context7.enable = true;
    extraSettings.mcp.servers.private = {
      type = "remote";
      url = "https://mcp.example.invalid/mcp";
    };
  };

  expectedV2Atlassian = {
    type = "remote";
    url = "https://mcp.atlassian.com/v2/mcp";
  };
  expectedV2Context7 = {
    type = "remote";
    url = "https://mcp.context7.com/mcp/oauth";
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
  # Hygiene-scan union case (name is historical): enables every MCP catalog
  # option at once, so entriesAreClean below scans one server set containing
  # every generated entry shape (remote and local).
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
  # Parenthesise the whole tryEval: `.success` binds tighter than application,
  # and deepSeq forces the settings so the enum type check actually runs.
  invalidRegion =
    (builtins.tryEval (
      builtins.deepSeq (mkEnabled { mcp.mixpanel.regions = [ "uk" ]; }).config.programs.opencode.settings
        true
    )).success;
  invalidService =
    (builtins.tryEval (
      builtins.deepSeq
        (mkEnabled {
          mcp.googleWorkspace.services = [ "maps" ];
        }).config.programs.opencode.settings
        true
    )).success;

  expectedLsps = {
    nix = {
      package = pkgs.nixd;
      id = "nixd";
      settings.command = [ "${pkgs.nixd}/bin/nixd" ];
    };
    typescript = {
      package = pkgs.typescript-language-server;
      id = "typescript";
      settings.command = [
        "${pkgs.typescript-language-server}/bin/typescript-language-server"
        "--stdio"
      ];
    };
    python = {
      package = pkgs.pyright;
      id = "pyright";
      settings.command = [
        "${pkgs.pyright}/bin/pyright-langserver"
        "--stdio"
      ];
    };
    bash = {
      package = pkgs.bash-language-server;
      id = "bash";
      settings.command = [
        "${pkgs.bash-language-server}/bin/bash-language-server"
        "start"
      ];
    };
    yaml = {
      package = pkgs.yaml-language-server;
      id = "yaml-ls";
      settings.command = [
        "${pkgs.yaml-language-server}/bin/yaml-language-server"
        "--stdio"
      ];
    };
    json = {
      package = pkgs.vscode-langservers-extracted;
      id = "json-ls";
      settings = {
        command = [
          "${pkgs.vscode-langservers-extracted}/bin/vscode-json-language-server"
          "--stdio"
        ];
        extensions = [
          ".json"
          ".jsonc"
        ];
      };
    };
    go = {
      package = pkgs.gopls;
      id = "gopls";
      settings.command = [ "${pkgs.gopls}/bin/gopls" ];
    };
  };
  allLspOptions = pkgs.lib.mapAttrs (_: _: { enable = true; }) expectedLsps;
  expectedLspSettings = pkgs.lib.mapAttrs' (
    _: server: pkgs.lib.nameValuePair server.id server.settings
  ) expectedLsps;
  expectedLspPackages = pkgs.lib.mapAttrsToList (_: server: toString server.package) expectedLsps;
  noLsps = mkEnabled { };
  allLsps = mkEnabled { lsp = allLspOptions; };
  masterDisabled = mkEnabled {
    enable = false;
    lsp = allLspOptions;
  };
  overriddenLsps = mkEnabled {
    lsp = allLspOptions;
    extraSettings.lsp = {
      pyright = {
        command = [
          "/custom/pyright"
          "--stdio"
        ];
        initialization.python.analysis.typeCheckingMode = "strict";
        env.PYRIGHT_PYTHON_FORCE_VERSION = "latest";
      };
      nixd.disabled = true;
      json-ls.extensions = [ ".json" ];
    };
  };
  disabledLsps = mkEnabled {
    lsp = allLspOptions;
    extraSettings.lsp = false;
  };
  customLsp = mkEnabled {
    extraSettings.lsp.custom = {
      command = [ "/custom/server" ];
      extensions = [ ".custom" ];
    };
  };
  template = home-manager.lib.homeManagerConfiguration {
    inherit pkgs;
    modules = [
      module
      ../templates/darwin/home.nix
    ];
  };

  # The exact wrapper derivation mcp.nix builds with the same callPackage
  # against the same pkgs, so interpolating this store path yields the same
  # string the generated github command carries.
  templateGithubWrapper = pkgs.callPackage ../packages/github-mcp.nix { };

  # Maintainer template expectation (spec Section 4): the full catalog —
  # 19 servers (8 remote + 7 Google + 4 local), one attribute each. Local
  # entries embed Nix store paths, so their commands are rebuilt from the
  # same expressions the module uses rather than literal strings.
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

  expectedVersionPins = {
    chromeDevtools = "chrome-devtools-mcp@1.14.0";
    codeReviewGraph = "code-review-graph@2.4.0";
    aide = "@jmylchreest/aide-plugin@0.1.15";
  };

  # GitHub wrapper stubs (Task 3): token must reach npx via exported
  # environment, never argv. writeShellApplication prepends its runtimeInputs'
  # bin dirs inside the generated wrapper, so the fakes are injected through
  # the package parameters (they land in runtimeInputs and win over PATH).
  # writeShellScriptBin, not writeShellScript: the wrapper's PATH entry is
  # "<input>/bin", so a fake must expose $out/bin/gh to be found at all.
  fakeGh = pkgs.writeShellScriptBin "gh" ''
    if [ "$1" = "auth" ] && [ "$2" = "token" ]; then
      echo "$FAKE_GH_TOKEN"
      exit 0
    fi
    exit 1
  '';
  fakeGhFailing = pkgs.writeShellScriptBin "gh" ''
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

  enabled = mkEnabled {
    plugins = {
      contextMode.enable = true;
      aide.enable = true;
      superpowers.enable = true;
    };
    herdrWorktrees.enable = true;
    extraSettings = {
      autoupdate = true;
      share = "disabled";
      plugin = [ "custom-plugin@2.0.0" ];
    };
  };

  expectedPlugins = [
    "context-mode@1.0.169"
    "@jmylchreest/aide-plugin@0.1.15"
    "superpowers@git+https://github.com/obra/superpowers.git#b36e0829c6d0140e93cfef2ca599b1b07d4a7797"
    worktreePlugin
    "custom-plugin@2.0.0"
  ];

  linuxPkgs = import inputs.nixpkgs { system = "x86_64-linux"; };
  unsupportedModules = [
    module
    {
      home.username = "test-user";
      home.homeDirectory = "/home/test-user";
      home.stateVersion = "25.05";
      programs.opencode-harness.enable = true;
    }
  ];
  unsupportedModule = module {
    config.programs.opencode-harness.enable = true;
    lib = linuxPkgs.lib;
    pkgs = linuxPkgs;
  };
  failedUnsupportedAssertions = builtins.filter (
    assertion: !assertion.assertion
  ) unsupportedModule.assertions;
  unsupported = builtins.tryEval (
    (home-manager.lib.homeManagerConfiguration {
      pkgs = linuxPkgs;
      modules = unsupportedModules;
    }).activationPackage.drvPath
  );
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
  # Mirror of aideMcpWithoutPluginEval with the master switch off: importing
  # the module without using the harness must never block activation, so the
  # drift assertion has to sleep when cfg.enable is false.
  aideMcpDriftMasterDisabledEval = builtins.tryEval (
    (home-manager.lib.homeManagerConfiguration {
      inherit pkgs;
      modules = [
        module
        baseHome
        {
          programs.opencode-harness = {
            enable = false;
            plugins.aide.enable = false;
            plugins.aide.mcp.enable = true;
          };
        }
      ];
    }).activationPackage.drvPath
  );

  # Spec Section 4 hygiene: no generated entry may carry `enabled`, `headers`,
  # or anything token/secret/apiKey-like. The allow-list is stricter than the
  # forbidden list, so one scan covers it: any generated key outside these five
  # fails. `disabled` is legal only when a consumer adds it via extraSettings
  # (per-entry exact-equality asserts prove the generator never emits it), and
  # generated entries never set `environment` at all.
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

  launcherPath = enabled.config.home.sessionVariables.OPENCODE_TERMINAL;
in
assert disabled.config.programs.opencode.enable == false;
assert disabled.config.programs.opencode.settings == { };
assert !(disabled.config.home.sessionVariables ? OPENCODE_TERMINAL);
assert !(noLsps.config.programs.opencode.settings ? mcp);
assert !(atlassianOff.config.programs.opencode.settings ? mcp);
assert
  atlassianOnly.config.programs.opencode.settings.mcp == {
    servers.atlassian = expectedV2Atlassian;
  };
assert atlassianOnly.config.home.packages == noLsps.config.home.packages;
assert atlassianMasterDisabled.config.programs.opencode.enable == false;
assert atlassianMasterDisabled.config.programs.opencode.settings == { };
assert atlassianMasterDisabled.config.home.packages == disabled.config.home.packages;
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
assert
  (builtins.elemAt simpleRemoteOnly 0).config.programs.opencode.settings.mcp == {
    servers.atlassian-v1 = expectedV2AtlassianV1;
  };
assert
  (builtins.elemAt simpleRemoteOnly 1).config.programs.opencode.settings.mcp == {
    servers.sentry = expectedV2Sentry;
  };
assert
  (builtins.elemAt simpleRemoteOnly 2).config.programs.opencode.settings.mcp == {
    servers.posthog = expectedV2Posthog;
  };
assert
  (builtins.elemAt simpleRemoteOnly 3).config.programs.opencode.settings.mcp == {
    servers.claude-docs = expectedV2ClaudeDocs;
  };
assert
  (builtins.elemAt simpleRemoteOnly 4).config.programs.opencode.settings.mcp == {
    servers."google-drive" = expectedV2Google.drive;
  };
assert
  (builtins.elemAt simpleRemoteOnly 5).config.programs.opencode.settings.mcp == {
    servers.gmail = expectedV2Google.gmail;
  };
assert
  (builtins.elemAt simpleRemoteOnly 6).config.programs.opencode.settings.mcp == {
    servers."google-chat" = expectedV2Google.chat;
  };
assert
  (builtins.elemAt simpleRemoteOnly 7).config.programs.opencode.settings.mcp == {
    servers.mixpanel = expectedV2Mixpanel;
  };
assert
  (builtins.elemAt simpleRemoteOnly 8).config.programs.opencode.settings.mcp == {
    servers.mixpanel-eu = expectedV2MixpanelEu;
  };
assert
  mixpanelBothRegions.config.programs.opencode.settings.mcp == {
    servers = {
      mixpanel = expectedV2Mixpanel;
      mixpanel-eu = expectedV2MixpanelEu;
    };
  };
assert !(mixpanelNoRegions.config.programs.opencode.settings ? mcp);
assert
  googleAllServices.config.programs.opencode.settings.mcp == {
    servers = {
      "google-drive" = expectedV2Google.drive;
      "google-docs" = expectedV2Google.docs;
      "google-sheets" = expectedV2Google.sheets;
      "google-slides" = expectedV2Google.slides;
      "google-calendar" = expectedV2Google.calendar;
      gmail = expectedV2Google.gmail;
      "google-chat" = expectedV2Google.chat;
    };
  };
assert invalidRegion == false;
assert invalidService == false;
assert
  template.config.programs.opencode.settings.mcp == {
    servers = templateMcpServers;
  };
# Hygiene scans: the union case exercises every generated entry shape at once
# (github is otherwise only covered by the wrapper stubs), and the template is
# the shipped consumer configuration.
assert entriesAreClean allCatalogOff.config.programs.opencode.settings.mcp.servers;
assert entriesAreClean template.config.programs.opencode.settings.mcp.servers;
assert
  chromeDevtoolsOnly.config.programs.opencode.settings.mcp == {
    servers.chrome-devtools = {
      type = "local";
      command = [
        "${pkgs.nodejs}/bin/npx"
        "-y"
        expectedVersionPins.chromeDevtools
      ];
    };
  };
assert
  codeReviewGraphOnly.config.programs.opencode.settings.mcp == {
    servers.code-review-graph = {
      type = "local";
      command = [
        "${pkgs.uv}/bin/uvx"
        expectedVersionPins.codeReviewGraph
        "serve"
      ];
    };
  };
assert
  aideMcpOnly.config.programs.opencode.settings.mcp == {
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
assert
  aideMcpOnly.config.programs.opencode.settings.plugin == [
    "@jmylchreest/aide-plugin@0.1.15"
  ];
assert aideMcpMasterDisabled.config.programs.opencode.settings == { };
assert !(noLsps.config.programs.opencode.settings ? lsp);
assert pkgs.lib.intersectLists expectedLspPackages noLsps.config.home.packages == [ ];
assert masterDisabled.config.programs.opencode.enable == false;
assert masterDisabled.config.programs.opencode.settings == { };
assert masterDisabled.config.home.packages == disabled.config.home.packages;
assert pkgs.lib.all (
  name:
  let
    server = expectedLsps.${name};
    only = mkEnabled { lsp.${name}.enable = true; };
    without = mkEnabled {
      lsp = allLspOptions // {
        ${name}.enable = false;
      };
    };
  in
  only.config.programs.opencode.settings.lsp == {
    ${server.id} = server.settings;
  }
  &&
    pkgs.lib.subtractLists noLsps.config.home.packages only.config.home.packages
    == [ (toString server.package) ]
  && pkgs.lib.subtractLists only.config.home.packages noLsps.config.home.packages == [ ]
  &&
    without.config.programs.opencode.settings.lsp
    == builtins.removeAttrs expectedLspSettings [ server.id ]
  && !(builtins.elem (toString server.package) without.config.home.packages)
) (builtins.attrNames expectedLsps);
assert allLsps.config.programs.opencode.settings.lsp == expectedLspSettings;
assert pkgs.lib.all (
  package: builtins.elem package allLsps.config.home.packages
) expectedLspPackages;
assert
  pkgs.lib.subtractLists (
    noLsps.config.home.packages ++ expectedLspPackages
  ) allLsps.config.home.packages == [ ];
assert pkgs.lib.subtractLists allLsps.config.home.packages noLsps.config.home.packages == [ ];
assert
  overriddenLsps.config.programs.opencode.settings.lsp == expectedLspSettings
  // {
    pyright = {
      command = [
        "/custom/pyright"
        "--stdio"
      ];
      initialization.python.analysis.typeCheckingMode = "strict";
      env.PYRIGHT_PYTHON_FORCE_VERSION = "latest";
    };
    nixd = expectedLspSettings.nixd // {
      disabled = true;
    };
    json-ls = expectedLspSettings.json-ls // {
      extensions = [ ".json" ];
    };
  };
assert disabledLsps.config.programs.opencode.settings.lsp == false;
assert disabledLsps.config.home.packages == allLsps.config.home.packages;
assert overriddenLsps.config.home.packages == allLsps.config.home.packages;
assert
  customLsp.config.programs.opencode.settings.lsp == {
    custom = {
      command = [ "/custom/server" ];
      extensions = [ ".custom" ];
    };
  };
assert customLsp.config.home.packages == noLsps.config.home.packages;
assert template.config.programs.opencode.settings.lsp == expectedLspSettings;
assert pkgs.lib.all (
  package: builtins.elem package (map toString template.config.home.packages)
) expectedLspPackages;
assert !(disabled.config.programs.opencode-harness.context7.enable);
assert !(baseOnly.config.programs.opencode.settings ? mcp);
assert contextModeOnly.config.programs.opencode.settings.plugin == [ "context-mode@1.0.169" ];
assert aideOnly.config.programs.opencode.settings.plugin == [ "@jmylchreest/aide-plugin@0.1.15" ];
assert
  superpowersOnly.config.programs.opencode.settings.plugin == [
    "superpowers@git+https://github.com/obra/superpowers.git#b36e0829c6d0140e93cfef2ca599b1b07d4a7797"
  ];
assert
  herdrWorktreesOnly.config.programs.opencode.settings.plugin == [
    worktreePlugin
  ];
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
assert enabled.config.programs.opencode.enable;
assert enabled.config.programs.opencode.settings.autoupdate;
assert enabled.config.programs.opencode.settings.share == "disabled";
assert enabled.config.programs.opencode.settings.plugin == expectedPlugins;
assert
  builtins.match "/nix/store/.+-herdr-worktree-terminal/bin/herdr-worktree-terminal" launcherPath
  != null;
assert builtins.length failedUnsupportedAssertions == 1;
assert
  (builtins.head failedUnsupportedAssertions).message
  == "opencode-harness v0.3.0 supports only aarch64-darwin.";
assert unsupported.success == false;
assert aideMcpWithoutPluginEval.success == false;
assert aideMcpDriftMasterDisabledEval.success == true;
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
