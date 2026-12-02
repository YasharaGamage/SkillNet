# SkillNetDemoDB permissions and reference data

The SQL files are for manual review and execution as complete batches in SSMS.
They have been statically inspected but have not been executed or verified against
SQL Server. They must be run by a separate provisioning identity, never by the
application identity. The baseline migration must already be present.

## Runtime permissions matrix

The permissions are table-level privileges inferred from the current direct SQL
and EF repositories. They are not a substitute for authorization in the API.
An operation may still fail due to foreign keys or an unrelated application bug.

| Table | Grants | Purpose |
| --- | --- | --- |
| Users | SELECT, INSERT, UPDATE, DELETE | Registration, authentication and user administration |
| Roles | SELECT, INSERT | Role lookup and existing role creation endpoint |
| UserRole | SELECT, INSERT, DELETE | Role lookup and assignment |
| RefreshTokens | SELECT, INSERT, UPDATE | Issue, validate and revoke sessions |
| Organization, Department | SELECT, INSERT, UPDATE, DELETE | Organization and department management |
| AuditLog | SELECT, INSERT | Audit viewer and event creation |
| SystemConfiguration | SELECT, UPDATE | Existing settings viewer and editor |
| Candidates, Resumes | SELECT, INSERT, UPDATE, DELETE | Profile and resume operations |
| Skills | SELECT | Skill catalog lookup |
| CandidateSkills | SELECT, INSERT, DELETE | Candidate skill assignment |
| RecruiterProfile | SELECT, INSERT, UPDATE | Recruiter setup and profile editing |
| JobCategory | SELECT | Job category lookup |
| JobPost | SELECT, INSERT, UPDATE, DELETE | Job management |
| JobSkill | SELECT, INSERT, DELETE | Required job skills |
| JobApplications | SELECT, INSERT, UPDATE | Applications, status changes and withdrawal |
| ApplicationStatusHistories, RecruiterNotes | SELECT, INSERT | Application history and notes |
| Interview | SELECT, INSERT, UPDATE, DELETE | Interview scheduling and management |
| Interviewer | SELECT | Interviewer references |
| InterviewAssignment | SELECT, INSERT | Interview assignments |
| InterviewEvaluation | SELECT, INSERT, UPDATE | Interview feedback |
| InterviewFeedbackHistory | INSERT | Evaluation change history |

No runtime grants are provided for migration history, DDL, security administration,
or reference-data seeding. `ISkillRepository.AddSkillAsync` is currently unused;
runtime skill creation would need a separate reviewed grant if it becomes reachable.
EF and server-side cascade behavior require runtime testing. Do not add broad
`db_owner`, `db_datawriter`, or server roles to work around missing permissions.
The script fails if an identity named `skillnet_app` already exists; it does not
alter or audit permissions of an existing login or user.

## Manual SSMS execution order

1. Confirm the selected server and `SkillNetDemoDB`, and inspect its migration
   history. These scripts require baseline `20261201062937_DemoBaseline`.
2. Open `SkillNetDemo-reference-data.sql`, review it, select the database in SSMS,
   and execute the entire file. Rerunning inserts missing names only; it leaves
   existing descriptions and settings unchanged. No user accounts or emails are
   created or sent. Concurrent execution can fail and roll back; retry after
   reviewing the error. The settings are display data and are not proof of enforcement.
3. Open `SkillNetDemo-permissions.sql`, select the same database, and replace the
   placeholder password in memory with a strong unique password. Execute the whole
   file with a provisioning principal able to create logins, users and grants.
   Do not save the edited file, share the query, or put the password in source
   control. SSMS, SQL Server auditing, and diagnostic tooling may retain query text;
   use a trusted local environment. Reopen the unmodified file afterward.
4. Independently inspect the login, user, role memberships and effective permissions.
   Verify the account cannot perform DDL, then test required application operations
   only after API authorization is fixed. Do not run migrations with this login.

## Configuration

Set `ConnectionStrings__DefaultConnection` through a local secret provider or
process environment, not a checked-in file. Templates (replace the placeholder
locally; use a connection-string builder if the password needs escaping):

```text
Server=tcp:127.0.0.1,14330;Database=SkillNetDemoDB;User ID=skillnet_app;Password=<LOCAL_SECRET>;Encrypt=True;TrustServerCertificate=True
Server=skillnet-db,1433;Database=SkillNetDemoDB;User ID=skillnet_app;Password=<CONTAINER_SECRET>;Encrypt=True;TrustServerCertificate=True
```

The second address requires a future backend container on `skillnet-network`.
`TrustServerCertificate=True` is a local-development tradeoff; it does not
authenticate the server certificate. Use a trusted server certificate and disable
this option outside the local environment. Environment variables can be visible
to processes and container administrators: use your deployment secret mechanism.

Set `Jwt__Key` externally to a unique cryptographically random secret of at least
32 UTF-8 bytes. Generate and store it locally without pasting it into chat, source
control, command history, or logs. Configure the existing `Jwt__Issuer` and
`Jwt__Audience` consistently if overriding them. The removed tracked signing key
must be considered exposed and rotated. Set `Smtp__Enabled=false` for demos; the
checked-in default is also disabled. Registration may continue without welcome
email, but email password reset cannot deliver a token while SMTP is disabled.

## Release blockers

Administrative and interview endpoint authorization remains incomplete. Existing
grants permit the database operations used by those endpoints, so do not expose
the API to untrusted users until authentication, authorization and ownership checks
are fixed and tested. No privileged demo account is seeded by these scripts.
