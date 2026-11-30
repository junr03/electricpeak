# Electricpeak agent guidance

This repository is the NixOS and Home Manager configuration for the
`electricpeak` home server. Keep changes small, reproducible, and consistent
with the existing Nix modules.

## Prefer existing solutions

- Before writing a custom service or script, search for a maintained existing
  project or built-in capability that meets the requirement. Prefer configuring
  an existing solution when it fits; document why a custom implementation is
  needed when none does.

## Service implementation

- Application implementations, contracts, tests, and packaging belong in
  `junr03/electricpeak-services`. Keep only deployment configuration here.
  Consume locked Nix inputs and digest-pinned images; validate real image pulls.

## Container definitions

- For custom services and packaged applications, make `docker-compose.yml` the runtime
  configuration surface: prefer environment variables, using command arguments and
  mounted config/secret files where needed.
- Keep startup validation, readiness checks and initialization inside the container.
- Limit Nix to host integration and deploying Compose; avoid duplicate application
  settings in Nix options.
- Edit the source Docker Compose YAML files under
  `containers/source/<group>/docker-compose.yml`.
- Do not hand-edit generated `docker-compose.nix` files. Run
  `./containers/generate-docker-modules.sh` locally when useful, but for PRs let
  the `compose2nix` GitHub Actions job generate and commit the Nix files.
- When adding a container group, add its generated module to the imports in
  `configuration.nix` after generation.
- Preserve existing networking, volume, restart, and security patterns. In
  particular, do not remove host networking from services that need local
  discovery or Bluetooth without understanding the impact.

## Nix and configuration changes

- Manage local developer-tool configuration, including Codex MCP connections,
  through NixOS/Home Manager in this repository and deployment settings in
  `electricpeak-sensitive`. Provision database access and credentials through
  that deployment rather than changing the live host imperatively.
- Install packages by adding an entry to `modules/packages.nix` (alphabetical; set `unfree = true` for unfree ones). A module that installs or enables its own unfree package adds its name to `electricpeak.unfreePackages` instead. That module feeds the shared config arm used by both the public and production targets. Never add `environment.systemPackages` inside the `!requirePrivateSystemConfiguration` arm of `configuration.nix`; production does not evaluate it.
- Keep flake inputs pinned. Change `flake.nix` and use `nix flake update` when
  updating dependencies; do not edit `flake.lock` by hand.
- This is a public repository. Put production hostnames, private IP addresses,
  hardware/filesystem identifiers, Home Assistant entity or device IDs, and
  other deployment-specific values in `junr03/electricpeak-sensitive`.
- Never commit a `private-config` tree or submodule. The reviewed main-only
  deployment job may assemble `electricpeak-sensitive` into that ignored path.
- Pull-request jobs must run on GitHub-hosted runners and must not declare the
  `production` environment, receive production credentials, check out private
  configuration, or connect to the private network or server.
- Keep secrets out of source files. Add non-secret `op://` references to
  `modules/onepassword-secrets/default.nix`; never put resolved values or
  service-account tokens in Nix expressions, Compose files, or the repository.
- In OpNix secret declarations, `owner` names a system user and `group` names
  an existing system group. Do not infer a group from a username. For NixOS
  normal users, the primary group defaults to `users` unless
  `users.users.<name>.group` overrides it. Declare custom groups under
  `users.groups` before referencing them.
- When adding or changing optional services or integrations that depend on
  credentials, default them to disabled when those credentials are missing, so
  a missing credential cannot disrupt other services.
- Follow existing Home Manager file-mirroring and `onChange` patterns when
  changing service configuration under `containers/config`.
- Preserve firewall restrictions and overlay-network scoping when adding
  ports or services.

## Validation

Use these checks before opening a PR when applicable:

```bash
nix flake check --no-build
python3 scripts/check-public-boundary.py --history
nix develop .#public --command gitleaks git --redact --no-banner .
```

The public PR workflow also validates example Home Assistant YAML and generated
Compose Nix modules. After those checks pass, pushes to protected `main` deploy
the assembled public and private configuration through the `production`
environment.

## GitHub operations

- Use the connected `@github` connector for repository, branch, issue, and pull
  request operations. Treat it as the default GitHub interface for this repo.
