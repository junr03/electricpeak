{ configuration, lib, pkgs }:
let
  instance = role: tables: {
    enable = true;
    user = "junr03";
    container = "fixture-db";
    network = "fixture-network";
    database = "fixture";
    adminUser = "fixture_admin";
    inherit role tables;
    credentialReference = "op://fixture/${role}/environment.env";
  };
  fixture = (configuration.extendModules {
    modules = [{
      users.groups.mcp-fixture-users = { };
      users.users.junr03.group = "mcp-fixture-users";
      services.postgresMcp.instances = {
        alpha = instance "alpha_reader" { reports = [ "events" ]; };
        beta = instance "beta_reader" { metrics = [ "samples" ]; };
        inactive = (instance "inactive_reader" { }) // { enable = false; credentialReference = null; };
      };
      systemd.services.docker-fixture-db.serviceConfig.ExecStart = "/bin/true";
    }];
  }).config;
  codex = fixture.home-manager.users.junr03.programs.codex;
  secrets = fixture.services.onepassword-secrets.secrets;
  duplicate = (configuration.extendModules {
    modules = [{
      services.postgresMcp.instances = {
        alpha = instance "shared_reader" { reports = [ "events" ]; };
        beta = instance "shared_reader" { metrics = [ "samples" ]; };
      };
    }];
  }).config;
  missingCredential = (configuration.extendModules {
    modules = [{
      services.postgresMcp.instances.alpha = (instance "alpha_reader" { reports = [ "events" ]; })
        // { credentialReference = null; };
    }];
  }).config;
in
assert configuration.config.services.postgresMcp.instances == { };
assert lib.all (item: item.assertion) fixture.assertions;
assert lib.attrNames codex.settings.mcp_servers == [ "alpha" "beta" "inactive" ];
assert codex.settings.mcp_servers.alpha.enabled && codex.settings.mcp_servers.beta.enabled;
assert !codex.settings.mcp_servers.inactive.enabled;
assert !(secrets ? postgresMcpInactive);
assert !(fixture.systemd.services ? postgres-mcp-inactive-role);
assert secrets.postgresMcpAlpha.group == "mcp-fixture-users";
assert secrets.postgresMcpAlpha.reference != secrets.postgresMcpBeta.reference;
assert lib.any (assertion: !assertion.assertion && lib.hasInfix "distinct reader role" assertion.message) duplicate.assertions;
assert lib.any (assertion: !assertion.assertion && lib.hasInfix "provisioned credential" assertion.message) missingCredential.assertions;
pkgs.writeText "postgres-mcp-fixture.json" (builtins.toJSON {
  alpha = {
    server = codex.settings.mcp_servers.alpha;
    roleScript = fixture.systemd.services.postgres-mcp-alpha-role.script;
  };
  beta = {
    server = codex.settings.mcp_servers.beta;
    roleScript = fixture.systemd.services.postgres-mcp-beta-role.script;
  };
})
