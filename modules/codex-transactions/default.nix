{ config, lib, pkgs, ... }:
let
  cfg = config.programs.codexTransactions;
  environmentFile = config.services.onepassword-secrets.secretPaths.transactionsMcpEnvironment
    or "/run/onepassword-secrets/transactionsMcpEnvironment";
in
{
  options.programs.codexTransactions = {
    enable = lib.mkEnableOption "read-only transactions MCP access in local Codex sessions";
    image = lib.mkOption {
      type = lib.types.strMatching ".+@sha256:[0-9a-f]{64}";
      default = "crystaldba/postgres-mcp@sha256:dbbd346860d29f1543e991f30f3284bf4ab5f096d049ecc3426528f20b1b6e6b";
      description = "Postgres MCP image, verified by an actual pull and pinned by digest.";
    };
    network = lib.mkOption {
      type = lib.types.str;
      default = "none";
      description = "Private Docker network containing the database; configure in the private repository.";
    };
    databaseUri = lib.mkOption {
      type = lib.types.str;
      default = "postgresql://reader@database.invalid/database?connect_timeout=10";
      description = "Password-free libpq URI. Supply PGPASSWORD through the runtime environment secret.";
    };
  };

  config.home-manager.users.junr03.programs.codex = {
    enable = true;
    # The CLI is installed centrally by modules/packages.nix.
    package = null;
    # Preserve app preferences and authentication while Nix owns these settings.
    mutableSettings = true;
    settings.mcp_servers.transactions = {
      enabled = cfg.enable;
      command = "${pkgs.docker}/bin/docker";
      args = [
        "run" "--rm" "-i" "--pull=missing"
        "--network" cfg.network
        "--user" "65534:65534" "--read-only"
        "--tmpfs" "/tmp:rw,noexec,nosuid,size=64m"
        "--cap-drop" "ALL" "--security-opt" "no-new-privileges:true"
        "--env-file" environmentFile
        "--env" "HOME=/tmp"
        "--env" "DATABASE_URI=${cfg.databaseUri}"
        # Bypass the image's shell wrapper so stdout contains only MCP messages.
        "--entrypoint" "postgres-mcp" cfg.image "--access-mode=restricted"
      ];
      startup_timeout_sec = 120;
      tool_timeout_sec = 45;
      enabled_tools = [ "list_schemas" "list_objects" "get_object_details" "execute_sql" ];
    };
  };
}
