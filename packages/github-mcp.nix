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
