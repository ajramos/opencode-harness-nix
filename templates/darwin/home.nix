{ ... }:
{
  home = {
    username = "your-username";
    homeDirectory = "/Users/your-username";
    stateVersion = "25.05";
  };

  programs.home-manager.enable = true;

  programs.opencode-harness = {
    enable = true;
    mcp.atlassian.enable = true;
    mcp.atlassianV1.enable = true;
    mcp.sentry.enable = true;
    mcp.posthog.enable = true;
    mcp.claudeDocs.enable = true;
    mcp.github.enable = true;
    mcp.chromeDevtools.enable = true;
    mcp.codeReviewGraph.enable = true;
    mcp.mixpanel.regions = [
      "us"
      "eu"
    ];
    mcp.googleWorkspace.services = [
      "drive"
      "docs"
      "sheets"
      "slides"
      "calendar"
      "gmail"
      "chat"
    ];
    context7.enable = true;
    plugins = {
      contextMode.enable = true;
      aide.enable = true;
      aide.mcp.enable = true;
      superpowers.enable = true;
    };
    lsp = {
      nix.enable = true;
      typescript.enable = true;
      python.enable = true;
      bash.enable = true;
      yaml.enable = true;
      json.enable = true;
      go.enable = true;
    };
    herdrWorktrees = {
      enable = true;
      focusNewTab = true;
      kittyFallback = true;
    };
  };
}
