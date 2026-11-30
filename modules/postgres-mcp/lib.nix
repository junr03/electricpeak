{ lib }:
{
  secretName = name: "postgresMcp${lib.concatMapStrings lib.toSentenceCase (lib.splitString "-" name)}";
  roleService = name: "postgres-mcp-${name}-role";
}
