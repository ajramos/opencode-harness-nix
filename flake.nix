{
  description = "Composable Home Manager modules for an OpenCode development harness";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    herdr = {
      url = "github:herdrdev/herdr/v0.7.3";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    inputs@{
      nixpkgs,
      home-manager,
      herdr,
      ...
    }:
    let
      system = "aarch64-darwin";
      pkgs = import nixpkgs { inherit system; };
      launcher = pkgs.callPackage ./packages/herdr-worktree-terminal.nix {
        herdrPackage = herdr.packages.${system}.default;
      };
      worktreePlugin = pkgs.callPackage ./packages/worktree-session.nix { };
      repositoryContract = pkgs.runCommand "opencode-harness-repository-contract" { } ''
        cp -R ${./.} source
        chmod -R u+w source
        cd source
        ${pkgs.bash}/bin/bash tests/repository-contract.bash
        touch $out
      '';
      module = import ./modules/opencode { inherit inputs; };
      templateHome = home-manager.lib.homeManagerConfiguration {
        inherit pkgs;
        modules = [
          module
          ./templates/darwin/home.nix
        ];
      };
    in
    {
      packages.${system} = {
        default = launcher;
        herdr-worktree-terminal = launcher;
        worktree-session = worktreePlugin;
        github-mcp = pkgs.callPackage ./packages/github-mcp.nix { };
      };

      homeModules = {
        default = module;
        opencode = module;
      };

      templates.darwin = {
        path = ./templates/darwin;
        description = "Standalone Home Manager configuration for Apple Silicon macOS";
      };

      checks.${system} = {
        darwin-template-activation = templateHome.activationPackage;
        repository-contract = repositoryContract;

        worktree-session =
          pkgs.runCommand "worktree-session-check"
            {
              nativeBuildInputs = [
                pkgs.nodejs
                pkgs.git
              ];
            }
            ''
              export HOME="$TMPDIR/home"
              mkdir -p "$HOME"
              export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
              export WORKTREE_PLUGIN=${worktreePlugin}/opencode-worktree-session.mjs
              node --test ${./tests/worktree-session.test.mjs}
              touch $out
            '';

        lsp-functional =
          pkgs.runCommand "opencode-harness-lsp-functional"
            {
              nativeBuildInputs = [
                pkgs.python3
                pkgs.go
                pkgs.shellcheck
                pkgs.nix
              ];
            }
            ''
              export PYTHONDONTWRITEBYTECODE=1
              ${pkgs.python3}/bin/python -m unittest discover -s ${./tests} -p 'test_lsp_functional.py' -v
              ${pkgs.python3}/bin/python ${./tests/lsp-functional.py} ${pkgs.writeText "template-lsp.json" (builtins.toJSON templateHome.config.programs.opencode.settings.lsp)}
              touch $out
            '';

        herdr-worktree-terminal = pkgs.runCommand "herdr-worktree-terminal-check" { } ''
          ${pkgs.bash}/bin/bash ${./tests/herdr-worktree-terminal.bash} \
            ${pkgs.lib.getExe launcher} ${pkgs.lib.getExe pkgs.jq}
          touch $out
        '';

        module-eval = pkgs.callPackage ./tests/module-eval.nix {
          inherit inputs module;
        };
      };

      devShells.${system}.default = pkgs.mkShell {
        packages = [
          pkgs.gitleaks
          pkgs.nixfmt
          pkgs.shellcheck
        ];
      };

      formatter.${system} = pkgs.nixfmt;
    };
}
