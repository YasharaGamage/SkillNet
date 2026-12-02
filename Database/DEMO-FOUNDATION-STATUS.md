# Demo database foundation: work in progress

Do not initialize SkillNetDemoDB with the historical migrations or legacy SQL
scripts. Some legacy scripts contain destructive statements. A new baseline is
in SkillNet.DemoMigrations, separate from the historical migrations assembly.
SkillNetDemo-baseline.sql has been generated and inspected offline, but has not
been executed against SQL Server. Runtime permissions and explicit seed commands
have not yet been implemented. The authorization issues remain release blockers.

The backend no longer applies migrations, alters tables, or seeds data at startup.
This change does not make the existing migration chain safe to apply. Always use
the DemoMigrations project and its design-time factory for demo migration tooling;
the normal application context still has the historical migrations assembly.

For manual SSMS review, select the complete SkillNetDemo-baseline.sql file, connect
to the intended server, and select SkillNetDemoDB as the active database. Execute
the whole file, not a highlighted fragment. It checks the database name, requires
VIEW DEFINITION, refuses an existing user table, and runs the generated DDL in one
transaction and one batch. Review output and the migration history afterward.
This static review is not a substitute for execution against an isolated SQL Server.

For a future local configuration, supply ConnectionStrings__DefaultConnection
through a local secret provider. The server component is `tcp:127.0.0.1,14330`
for Windows or `skillnet-db,1433` for a backend container on skillnet-network.
Use database `SkillNetDemoDB` and a dedicated application login once provisioned.
Supply `Jwt__Key` independently as a strong secret of at least 32 UTF-8 bytes.
Do not store either secret in source control or command history.
