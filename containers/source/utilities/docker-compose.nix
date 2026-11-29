# Auto-generated using compose2nix v0.3.2.
{ pkgs, lib, ... }:

{
  # Runtime
  virtualisation.docker = {
    enable = true;
    autoPrune.enable = true;
  };
  virtualisation.oci-containers.backend = "docker";

  # Containers
  virtualisation.oci-containers.containers."contact-sync" = {
    image = "bleala/vdirsyncer:2.6.1@sha256:cbe4a492453b597fdeef996a7e1555c8da9208307efb2ec1e4a059cda6123b3d";
    environment = {
      "AUTODISCOVER" = "false";
      "AUTOSYNC" = "true";
      "AUTOUPDATE" = "false";
      "CRON_TIME" = "*/15 * * * *";
      "PRE_SYNC_SCRIPT_FILE" = "/vdirsyncer/require-enabled.sh";
      "TZ" = "America/Los_Angeles";
    };
    volumes = [
      "/run/onepassword-secrets/vdirsyncerGoogleClientId:/vdirsyncer/secrets/google-client-id:ro"
      "/run/onepassword-secrets/vdirsyncerGoogleClientSecret:/vdirsyncer/secrets/google-client-secret:ro"
      "/run/onepassword-secrets/vdirsyncerIcloudAppPassword:/vdirsyncer/secrets/icloud-app-password:ro"
      "/run/onepassword-secrets/vdirsyncerIcloudUsername:/vdirsyncer/secrets/icloud-username:ro"
      "/var/lib/electricpeak/appdata/vdirsyncer:/vdirsyncer:rw"
    ];
    log-driver = "journald";
    extraOptions = [
      "--network-alias=contact-sync"
      "--network=electricpeak"
    ];
  };
  systemd.services."docker-contact-sync" = {
    serviceConfig = {
      Restart = lib.mkOverride 90 "always";
      RestartMaxDelaySec = lib.mkOverride 90 "1m";
      RestartSec = lib.mkOverride 90 "100ms";
      RestartSteps = lib.mkOverride 90 9;
    };
    partOf = [
      "docker-compose-electricpeak-root.target"
    ];
    wantedBy = [
      "docker-compose-electricpeak-root.target"
    ];
  };
  virtualisation.oci-containers.containers."foodlog-sync" = {
    image = "ghcr.io/junr03/foodlog-sync:latest";
    environment = {
      "CRONOMETER_ACCOUNT_TZ" = "America/Los_Angeles";
      "CRONOMETER_PASSWORD_FILE" = "/run/secrets/cronometer-password";
      "CRONOMETER_SESSION_PATH" = "/data/cronometer-session.json";
      "CRONOMETER_USERNAME_FILE" = "/run/secrets/cronometer-username";
      "FOODLOG_DATABASE_PATH" = "/data/ledger.sqlite3";
      "FOODLOG_ENABLE_WRITES" = "true";
      "FOODLOG_RAW_DIR" = "/data/raw";
      "GOOGLE_DRIVE_FOLDER_ID_FILE" = "/run/secrets/google-drive-folder-id";
      "GOOGLE_DRIVE_TOKEN_FILE" = "/run/secrets/google-drive-token.json";
    };
    volumes = [
      "/run/onepassword-secrets/foodlogCronometerPassword:/run/secrets/cronometer-password:ro"
      "/run/onepassword-secrets/foodlogCronometerUsername:/run/secrets/cronometer-username:ro"
      "/run/onepassword-secrets/foodlogGoogleDriveFolderId:/run/secrets/google-drive-folder-id:ro"
      "/run/onepassword-secrets/foodlogGoogleDriveToken:/run/secrets/google-drive-token.json:ro"
      "/var/lib/electricpeak/appdata/foodlog-sync:/data:rw"
    ];
    cmd = [ "--write" "--poll-interval" "900" ];
    user = "1000:100";
    log-driver = "journald";
    extraOptions = [
      "--network-alias=foodlog-sync"
      "--network=electricpeak"
    ];
  };
  systemd.services."docker-foodlog-sync" = {
    serviceConfig = {
      Restart = lib.mkOverride 90 "always";
      RestartMaxDelaySec = lib.mkOverride 90 "1m";
      RestartSec = lib.mkOverride 90 "100ms";
      RestartSteps = lib.mkOverride 90 9;
    };
    partOf = [
      "docker-compose-electricpeak-root.target"
    ];
    wantedBy = [
      "docker-compose-electricpeak-root.target"
    ];
  };
  virtualisation.oci-containers.containers."opendashboards" = {
    image = "ghcr.io/junr03/electricpeak-services/opendashboards@sha256:5c2afd60377a3c9b90dbf3808b34a27d77b57c7104047c42c4ce9a6939b3de9f";
    environment = {
      "APP_ORIGIN" = "https://dashboards.example.invalid";
      "CHATGPT_AUTH_DIR" = "/chatgpt";
      "CLAUDE_CONFIG_DIR" = "/claude";
      "LLM_BACKEND" = "claude-code";
      "LLM_BASE_URL" = "http://opendashboards-ollama:11434/v1";
      "LLM_MODEL" = "sonnet";
      "LLM_MODELS" = "[{\"id\":\"claude-opus\",\"label\":\"Claude Opus\",\"backend\":\"claude-code\",\"model\":\"opus\"},
   {\"id\":\"claude-haiku\",\"label\":\"Claude Haiku\",\"backend\":\"claude-code\",\"model\":\"haiku\"},
   {\"id\":\"local-qwen\",\"label\":\"Local Qwen 8B\",\"backend\":\"openai-compatible\",\"model\":\"qwen3:8b\"}]";
      "LLM_PERFORMANCE_METRICS" = "true";
      "LLM_WAIT_FOR_MODELS" = "true";
      "OPENDASHBOARDS_PRIVATE_DESTINATIONS_FILE" = "/run/secrets/private-destinations.json";
    };
    volumes = [
      "/run/onepassword-secrets/opendashboardsPrivateDestinations:/run/secrets/private-destinations.json:ro"
      "/var/lib/opendashboards/state:/data:ro"
      "/var/lib/opendashboards/state/chatgpt:/chatgpt:rw"
      "/var/lib/opendashboards/state/claude:/claude:rw"
    ];
    dependsOn = [
      "opendashboards-db"
      "opendashboards-init"
    ];
    user = "1000:100";
    log-driver = "journald";
    extraOptions = [
      "--cap-drop=ALL"
      "--network-alias=opendashboards"
      "--network=electricpeak"
      "--network=opendashboards-db"
      "--network=opendashboards-inference"
      "--security-opt=no-new-privileges:true"
    ];
  };
  systemd.services."docker-opendashboards" = {
    serviceConfig = {
      Restart = lib.mkOverride 90 "always";
      RestartMaxDelaySec = lib.mkOverride 90 "1m";
      RestartSec = lib.mkOverride 90 "100ms";
      RestartSteps = lib.mkOverride 90 9;
    };
    after = [
      "docker-network-opendashboards-db.service"
      "docker-network-opendashboards-inference.service"
    ];
    requires = [
      "docker-network-opendashboards-db.service"
      "docker-network-opendashboards-inference.service"
    ];
    partOf = [
      "docker-compose-electricpeak-root.target"
    ];
    wantedBy = [
      "docker-compose-electricpeak-root.target"
    ];
  };
  virtualisation.oci-containers.containers."opendashboards-db" = {
    image = "postgres:17-alpine@sha256:f9cf3e1f0066f0eb0c48707d864f0ac5941e9ff454a072077d97a4d278d07d73";
    environment = {
      "POSTGRES_DB" = "opendashboards";
      "POSTGRES_PASSWORD_FILE" = "/run/secrets/database-password";
      "POSTGRES_USER" = "opendashboards";
    };
    volumes = [
      "/var/lib/opendashboards/state/database-password:/run/secrets/database-password:ro"
      "opendashboards-postgres:/var/lib/postgresql/data:rw"
    ];
    dependsOn = [
      "opendashboards-init"
    ];
    log-driver = "journald";
    extraOptions = [
      "--health-cmd=pg_isready -h 127.0.0.1 -U opendashboards -d opendashboards"
      "--health-interval=5s"
      "--health-retries=12"
      "--health-timeout=5s"
      "--network-alias=opendashboards-db"
      "--network=opendashboards-db"
      "--security-opt=no-new-privileges:true"
    ];
  };
  systemd.services."docker-opendashboards-db" = {
    serviceConfig = {
      Restart = lib.mkOverride 90 "always";
      RestartMaxDelaySec = lib.mkOverride 90 "1m";
      RestartSec = lib.mkOverride 90 "100ms";
      RestartSteps = lib.mkOverride 90 9;
    };
    after = [
      "docker-network-opendashboards-db.service"
      "docker-volume-opendashboards-postgres.service"
    ];
    requires = [
      "docker-network-opendashboards-db.service"
      "docker-volume-opendashboards-postgres.service"
    ];
    partOf = [
      "docker-compose-electricpeak-root.target"
    ];
    wantedBy = [
      "docker-compose-electricpeak-root.target"
    ];
  };
  virtualisation.oci-containers.containers."opendashboards-init" = {
    image = "ghcr.io/junr03/electricpeak-services/opendashboards@sha256:5c2afd60377a3c9b90dbf3808b34a27d77b57c7104047c42c4ce9a6939b3de9f";
    environment = {
      "CHATGPT_AUTH_DIR" = "/data/chatgpt";
      "CLAUDE_CONFIG_DIR" = "/data/claude";
    };
    volumes = [
      "/var/lib/opendashboards/state:/data:rw"
    ];
    cmd = [ "init" ];
    labels = {
      "compose2nix.systemd.service.RemainAfterExit" = "true";
      "compose2nix.systemd.service.TimeoutStartSec" = "5min";
      "compose2nix.systemd.service.Type" = "oneshot";
    };
    user = "1000:100";
    log-driver = "journald";
    extraOptions = [
      "--cap-drop=ALL"
      "--network=none"
      "--security-opt=no-new-privileges:true"
    ];
  };
  systemd.services."docker-opendashboards-init" = {
    serviceConfig = {
      RemainAfterExit = lib.mkOverride 90 true;
      Restart = lib.mkOverride 90 "no";
      TimeoutStartSec = lib.mkOverride 90 "5min";
      Type = lib.mkOverride 90 "oneshot";
    };
    partOf = [
      "docker-compose-electricpeak-root.target"
    ];
    wantedBy = [
      "docker-compose-electricpeak-root.target"
    ];
  };
  virtualisation.oci-containers.containers."opendashboards-ollama" = {
    image = "ghcr.io/junr03/electricpeak-services/opendashboards@sha256:99d9ecf5e039b736e0a13f650d215b969de3b11ee3eed672249029772f38c1c1";
    environment = {
      "OLLAMA_CONTEXT_LENGTH" = "32768";
      "OLLAMA_HOST" = "0.0.0.0:11434";
      "OLLAMA_INITIAL_MODELS" = "qwen3:8b";
      "OLLAMA_NUM_PARALLEL" = "1";
    };
    volumes = [
      "opendashboards-models:/root/.ollama:rw"
    ];
    log-driver = "journald";
    extraOptions = [
      "--cap-drop=ALL"
      "--health-cmd=test -f /tmp/ollama-ready && ollama list >/dev/null"
      "--health-interval=5s"
      "--health-retries=20"
      "--health-start-period=1h0m0s"
      "--health-timeout=5s"
      "--network-alias=opendashboards-ollama"
      "--network=opendashboards-inference"
      "--security-opt=no-new-privileges:true"
    ];
  };
  systemd.services."docker-opendashboards-ollama" = {
    serviceConfig = {
      Restart = lib.mkOverride 90 "always";
      RestartMaxDelaySec = lib.mkOverride 90 "1m";
      RestartSec = lib.mkOverride 90 "100ms";
      RestartSteps = lib.mkOverride 90 9;
    };
    after = [
      "docker-network-opendashboards-inference.service"
      "docker-volume-opendashboards-models.service"
    ];
    requires = [
      "docker-network-opendashboards-inference.service"
      "docker-volume-opendashboards-models.service"
    ];
    partOf = [
      "docker-compose-electricpeak-root.target"
    ];
    wantedBy = [
      "docker-compose-electricpeak-root.target"
    ];
  };
  virtualisation.oci-containers.containers."rawbackup" = {
    image = "ghcr.io/junr03/electricpeak-services/rawbackup@sha256:e680d539646731c1f4868980eae4df2b541dbb9052e760a8096aed9324b6f0e8";
    volumes = [
      "/var/lib/rawbackup:/data:ro"
      "/var/lib/rawbackup/reconcile:/reconcile:rw"
    ];
    log-driver = "journald";
    extraOptions = [
      "--network-alias=rawbackup"
      "--network=electricpeak"
    ];
  };
  systemd.services."docker-rawbackup" = {
    serviceConfig = {
      Restart = lib.mkOverride 90 "always";
      RestartMaxDelaySec = lib.mkOverride 90 "1m";
      RestartSec = lib.mkOverride 90 "100ms";
      RestartSteps = lib.mkOverride 90 9;
    };
    partOf = [
      "docker-compose-electricpeak-root.target"
    ];
    wantedBy = [
      "docker-compose-electricpeak-root.target"
    ];
  };
  virtualisation.oci-containers.containers."status" = {
    image = "ghcr.io/junr03/electricpeak-services/status@sha256:e3c153f97d642b01890e3ed0fbbc0b9e56a2a5a8534613ca99758b112cce81b5";
    volumes = [
      "/var/lib/electricpeak-status:/srv/status-data:ro"
    ];
    log-driver = "journald";
    extraOptions = [
      "--cap-drop=ALL"
      "--network-alias=status"
      "--network=electricpeak"
      "--security-opt=no-new-privileges:true"
    ];
  };
  systemd.services."docker-status" = {
    serviceConfig = {
      Restart = lib.mkOverride 90 "always";
      RestartMaxDelaySec = lib.mkOverride 90 "1m";
      RestartSec = lib.mkOverride 90 "100ms";
      RestartSteps = lib.mkOverride 90 9;
    };
    partOf = [
      "docker-compose-electricpeak-root.target"
    ];
    wantedBy = [
      "docker-compose-electricpeak-root.target"
    ];
  };
  virtualisation.oci-containers.containers."substack-digest" = {
    image = "ghcr.io/junr03/electricpeak-services/substack-digest@sha256:3ca8e5ad50eb0c6e2d9ecebc0f5d4b908ba7236d9fb9798b12a1c099255bfb02";
    environment = {
      "RMAPI_CONFIG_DIR" = "/data/rmapi";
    };
    volumes = [
      "/run/onepassword-secrets/substackDigestCookies:/run/secrets/substack-cookies.json:ro"
      "/run/onepassword-secrets/substackDigestRemarkableToken:/run/secrets/remarkable-token:ro"
      "/var/lib/electricpeak/appdata/substack-digest:/config:ro"
      "/var/lib/substack-digest:/data:rw"
    ];
    labels = {
      "compose2nix.settings.autoStart" = "false";
    };
    user = "1000:100";
    log-driver = "journald";
    autoStart = false;
    extraOptions = [
      "--cap-drop=ALL"
      "--network-alias=substack-digest"
      "--network=electricpeak"
      "--security-opt=no-new-privileges:true"
      "--shm-size=268435456"
    ];
  };
  systemd.services."docker-substack-digest" = {
    serviceConfig = {
      Restart = lib.mkOverride 90 "no";
    };
  };

  # Networks
  systemd.services."docker-network-opendashboards-db" = {
    path = [ pkgs.docker ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStop = "docker network rm -f opendashboards-db";
    };
    script = ''
      docker network inspect opendashboards-db || docker network create opendashboards-db --internal
    '';
    partOf = [ "docker-compose-electricpeak-root.target" ];
    wantedBy = [ "docker-compose-electricpeak-root.target" ];
  };
  systemd.services."docker-network-opendashboards-inference" = {
    path = [ pkgs.docker ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStop = "docker network rm -f opendashboards-inference";
    };
    script = ''
      docker network inspect opendashboards-inference || docker network create opendashboards-inference
    '';
    partOf = [ "docker-compose-electricpeak-root.target" ];
    wantedBy = [ "docker-compose-electricpeak-root.target" ];
  };

  # Volumes
  systemd.services."docker-volume-opendashboards-models" = {
    path = [ pkgs.docker ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    script = ''
      docker volume inspect opendashboards-models || docker volume create opendashboards-models
    '';
    partOf = [ "docker-compose-electricpeak-root.target" ];
    wantedBy = [ "docker-compose-electricpeak-root.target" ];
  };
  systemd.services."docker-volume-opendashboards-postgres" = {
    path = [ pkgs.docker ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    script = ''
      docker volume inspect opendashboards-postgres || docker volume create opendashboards-postgres
    '';
    partOf = [ "docker-compose-electricpeak-root.target" ];
    wantedBy = [ "docker-compose-electricpeak-root.target" ];
  };

  # Root service
  # When started, this will automatically create all resources and start
  # the containers. When stopped, this will teardown all resources.
  systemd.targets."docker-compose-electricpeak-root" = {
    unitConfig = {
      Description = "Root target generated by compose2nix.";
    };
    wantedBy = [ "multi-user.target" ];
  };
}
