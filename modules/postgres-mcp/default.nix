{ config, lib, pkgs, ... }:
let
  cfg = config.services.postgresMcp;
  enabled = lib.filterAttrs (_: instance: instance.enable) cfg.instances;
  inherit (import ./lib.nix { inherit lib; }) secretName roleService;
  environmentFile = name: config.services.onepassword-secrets.secretPaths.${secretName name}
    or "/run/onepassword-secrets/${secretName name}";
  identifier = value: "\"${lib.replaceStrings [ "\"" ] [ "\"\"" ] value}\"";
  literal = value: "'${lib.replaceStrings [ "'" ] [ "''" ] value}'";
  connValue = value: "'${lib.replaceStrings [ "\\" "'" ] [ "\\\\" "\\'" ] value}'";
  connection = instance: lib.concatStringsSep " " [
    "host=${connValue instance.host}" "port=${toString instance.port}" "dbname=${connValue instance.database}"
    "user=${connValue instance.role}" "connect_timeout=10"
  ];
  roleSql = instance: import ./role-sql.nix { inherit lib identifier literal instance; };
  server = name: instance: {
    enabled = instance.enable;
    command = "${pkgs.docker}/bin/docker";
    args = [
      "run" "--rm" "-i" "--pull=missing"
      "--network" instance.network "--user" "65534:65534" "--read-only"
      "--tmpfs" "/tmp:rw,noexec,nosuid,size=64m"
      "--cap-drop" "ALL" "--security-opt" "no-new-privileges:true"
      "--env-file" (environmentFile name)
      "--env" "HOME=/tmp" "--env" "DATABASE_URI=${connection instance}"
      "--entrypoint" "postgres-mcp" cfg.image "--access-mode=restricted"
    ];
    startup_timeout_sec = 120;
    tool_timeout_sec = 45;
    enabled_tools = [ "list_schemas" "list_objects" "get_object_details" "execute_sql" ];
  };
  localUsers = lib.unique (map (instance: instance.user) (lib.attrValues cfg.instances));
in
{
  options.services.postgresMcp = {
    image = lib.mkOption {
      type = lib.types.strMatching ".+@sha256:[0-9a-f]{64}";
      default = "crystaldba/postgres-mcp@sha256:dbbd346860d29f1543e991f30f3284bf4ab5f096d049ecc3426528f20b1b6e6b";
      description = "Digest-pinned Postgres MCP image shared by the local connections.";
    };
    instances = lib.mkOption {
      default = { };
      description = "Named read-only MCP connections to local PostgreSQL containers. Define deployment details privately.";
      type = lib.types.attrsOf (lib.types.submodule ({ config, ... }: {
        options = {
          enable = lib.mkEnableOption "this local read-only PostgreSQL MCP connection";
          user = lib.mkOption {
            type = lib.types.str;
            description = "Existing local account whose Home Manager Codex settings receive this connection.";
          };
          container = lib.mkOption {
            type = lib.types.str;
            description = "Existing PostgreSQL container, including psql and local administrator authentication.";
          };
          databaseService = lib.mkOption {
            type = lib.types.str;
            default = "docker-${config.container}";
            description = "Database systemd service name without the .service suffix; must include database readiness.";
          };
          network = lib.mkOption {
            type = lib.types.str;
            description = "Private Docker network containing this database.";
          };
          host = lib.mkOption {
            type = lib.types.str;
            default = config.container;
            description = "Database hostname within the private Docker network.";
          };
          port = lib.mkOption { type = lib.types.port; default = 5432; description = "PostgreSQL port inside its private network."; };
          database = lib.mkOption { type = lib.types.str; description = "Database to expose."; };
          adminUser = lib.mkOption { type = lib.types.str; description = "Existing administrator used only to reconcile reader grants."; };
          role = lib.mkOption { type = lib.types.str; description = "Dedicated, unprivileged database login for this instance."; };
          tables = lib.mkOption {
            type = lib.types.attrsOf (lib.types.listOf lib.types.str);
            default = { };
            example = { reporting = [ "events" "daily_totals" ]; };
            description = "Explicit SELECT allowlist: schema names mapped to existing tables or views. No future-table grants.";
          };
          credentialReference = lib.mkOption {
            type = lib.types.nullOr (lib.types.strMatching "op://.+");
            default = null;
            description = "Provisioned 1Password environment-file reference containing PGPASSWORD. Set before enabling.";
          };
        };
      }));
    };
  };

  config = {
    assertions = (lib.mapAttrsToList (name: instance: {
      assertion = builtins.match "[a-z][a-z0-9-]*" name != null
        && instance.credentialReference != null
        && builtins.hasAttr instance.user config.users.users
        && instance.role != instance.adminUser
        && instance.tables != { }
        && lib.all (tables: tables != [ ] && lib.all (table: table != "") tables) (lib.attrValues instance.tables)
        && lib.all (schema: schema != "") (lib.attrNames instance.tables);
      message = "services.postgresMcp.instances.${name}: use a safe instance name, an existing local user, a provisioned credential reference, a dedicated role, and a nonempty table allowlist.";
    }) enabled) ++ [{
      assertion = let
        identities = map (instance: [ instance.container instance.role ]) (lib.attrValues enabled);
      in builtins.length identities == builtins.length (lib.unique identities);
      message = "Each enabled PostgreSQL MCP instance must have a distinct reader role in its container.";
    } {
      assertion = let names = map secretName (lib.attrNames enabled);
        in builtins.length names == builtins.length (lib.unique names);
      message = "PostgreSQL MCP instance names must produce distinct camelCase OpNix secret names.";
    }];

    home-manager.users = lib.genAttrs localUsers (user: {
      programs.codex = {
        enable = true;
        # Installed centrally by modules/packages.nix; retain unrelated app settings.
        package = null;
        mutableSettings = true;
        settings.mcp_servers = lib.mapAttrs server (lib.filterAttrs (_: instance: instance.user == user) cfg.instances);
      };
    });

    systemd.services = lib.mapAttrs' (name: instance: lib.nameValuePair (roleService name) {
      description = "Reconcile the read-only PostgreSQL MCP login for ${name}";
      wantedBy = [ "multi-user.target" ];
      after = [ "${instance.databaseService}.service" "opnix-secrets.service" ];
      requires = [ "${instance.databaseService}.service" ];
      partOf = [ "${instance.databaseService}.service" ];
      unitConfig.ConditionPathExists = environmentFile name;
      serviceConfig = { Type = "oneshot"; RemainAfterExit = true; UMask = "0077"; };
      script = ''
        ${pkgs.docker}/bin/docker exec --env-file ${lib.escapeShellArg (environmentFile name)} -i \
          ${lib.escapeShellArg instance.container} psql -X -q -v ON_ERROR_STOP=1 \
          -U ${lib.escapeShellArg instance.adminUser} -d ${lib.escapeShellArg instance.database} -p ${toString instance.port} <<'SQL'
        ${roleSql instance}
        SQL
      '';
    }) enabled;
  };
}
