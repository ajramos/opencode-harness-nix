{ lib, ... }:
{
  options.programs.opencode-harness.plugins.aide = {
    enable = lib.mkEnableOption "the pinned Aide OpenCode plugin";

    mcp.enable = lib.mkEnableOption "the Aide MCP daemon using the same pin as the plugin";

    pin = lib.mkOption {
      type = lib.types.str;
      internal = true;
      readOnly = true;
      description = "Shared Aide npm pin so plugin and MCP daemon versions cannot drift.";
    };
  };

  config.programs.opencode-harness.plugins.aide.pin = "@jmylchreest/aide-plugin@0.1.15";
}
