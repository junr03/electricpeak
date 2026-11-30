{ lib, identifier, literal, instance }:
let
  role = identifier instance.role;
  roleValue = literal instance.role;
  schemas = lib.attrNames instance.tables;
  allowedRelations = lib.concatStringsSep ", " (lib.concatMap (schema:
    map (table: "${literal "${identifier schema}.${identifier table}"}::regclass") instance.tables.${schema}
  ) schemas);
in
''
  \getenv mcp_password PGPASSWORD
  SELECT length(:'mcp_password') > 0 AS valid_password \gset
  \if :valid_password
  \else
    DO $mcp$ BEGIN RAISE EXCEPTION 'MCP credential must contain a nonempty PGPASSWORD.'; END $mcp$;
  \endif
  BEGIN;
  SELECT format('CREATE ROLE %I', ${roleValue})
    WHERE NOT EXISTS (SELECT FROM pg_roles WHERE rolname = ${roleValue})
  \gexec
  -- Reconciliation must never remove objects or inherit another login's privileges.
  SELECT EXISTS (
    SELECT FROM pg_shdepend WHERE refclassid = 'pg_authid'::regclass
      AND refobjid = (SELECT oid FROM pg_roles WHERE rolname = ${roleValue}) AND deptype = 'o'
    UNION ALL
    SELECT FROM pg_auth_members WHERE member = (SELECT oid FROM pg_roles WHERE rolname = ${roleValue})
  ) AS unsafe_role \gset
  \if :unsafe_role
    DO $mcp$ BEGIN RAISE EXCEPTION 'MCP requires a dedicated role without owned objects or role memberships.'; END $mcp$;
  \endif
  ALTER ROLE ${role} LOGIN PASSWORD :'mcp_password'
    NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT NOREPLICATION NOBYPASSRLS CONNECTION LIMIT 4;
  \unset mcp_password
  -- Clear direct grants throughout this database, including removed schemas.
  SELECT format('REVOKE ALL PRIVILEGES ON ALL TABLES IN SCHEMA %I FROM %I', nspname, ${roleValue})
    FROM pg_namespace WHERE nspname !~ '^pg_' AND nspname <> 'information_schema'
  \gexec
  SELECT format('REVOKE ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA %I FROM %I', nspname, ${roleValue})
    FROM pg_namespace WHERE nspname !~ '^pg_' AND nspname <> 'information_schema'
  \gexec
  SELECT format('REVOKE ALL PRIVILEGES ON SCHEMA %I FROM %I', nspname, ${roleValue})
    FROM pg_namespace WHERE nspname !~ '^pg_' AND nspname <> 'information_schema'
  \gexec
  REVOKE ALL PRIVILEGES ON DATABASE ${identifier instance.database} FROM ${role};
  GRANT CONNECT ON DATABASE ${identifier instance.database} TO ${role};
  ${lib.concatMapStringsSep "\n" (schema: ''
    GRANT USAGE ON SCHEMA ${identifier schema} TO ${role};
    ${lib.concatMapStringsSep "\n" (table:
      "GRANT SELECT ON TABLE ${identifier schema}.${identifier table} TO ${role};"
    ) instance.tables.${schema}}
  '') schemas}
  ALTER ROLE ${role} SET default_transaction_read_only = on;
  ALTER ROLE ${role} SET statement_timeout = '15s';
  ALTER ROLE ${role} SET lock_timeout = '3s';
  ALTER ROLE ${role} SET idle_in_transaction_session_timeout = '15s';
  ALTER ROLE ${role} SET search_path = ${lib.concatMapStringsSep ", " identifier schemas}, pg_catalog;
  -- PUBLIC grants also count: refuse a configuration that cannot enforce the allowlist.
  SELECT EXISTS (
    SELECT FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
      WHERE n.nspname !~ '^pg_' AND n.nspname <> 'information_schema'
        AND c.relkind IN ('r', 'p', 'v', 'm', 'f')
        AND (has_table_privilege(${roleValue}, c.oid, 'INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER')
          OR has_any_column_privilege(${roleValue}, c.oid, 'INSERT, UPDATE, REFERENCES')
          OR (has_any_column_privilege(${roleValue}, c.oid, 'SELECT') AND c.oid NOT IN (${allowedRelations})))
    UNION ALL
    SELECT FROM pg_namespace WHERE nspname !~ '^pg_' AND nspname <> 'information_schema'
      AND has_schema_privilege(${roleValue}, oid, 'CREATE')
    UNION ALL
    SELECT FROM pg_database WHERE datname = ${literal instance.database}
      AND has_database_privilege(${roleValue}, oid, 'CREATE')
  ) AS unsafe_privileges \gset
  \if :unsafe_privileges
    DO $mcp$ BEGIN RAISE EXCEPTION 'Existing privileges exceed the MCP SELECT allowlist; no changes committed.'; END $mcp$;
  \endif
  COMMIT;
''
