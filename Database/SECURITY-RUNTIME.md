# Security and runtime handoff

This phase changes application code only. No database connection, SQL execution,
migration, Docker operation, or application launch against SQL Server was performed.
The existing demo schema and permissions remain compatible; no new grants or schema
updates are required. User-reported database verification is separate from these checks.

## Authorization matrix

| Area | Allowed callers | Resource boundary |
| --- | --- | --- |
| Registration, login, refresh, logout, forgot/reset password | Public | Registration accepts exactly Candidate or Recruiter. Refresh/logout require possession of the opaque refresh credential; reset requires an unexpired, single-use credential. |
| Current account (`auth/me`) and basic secure test endpoint | Authenticated, active session | Current identity only |
| Users, roles, organizations, departments, audit logs, system settings, admin dashboard | Admin | Administrative access across organizations; self-deactivation/deletion and self-role replacement are rejected. |
| Candidate profile, skills, resumes, dashboard, applications | Candidate | User ID resolved from authenticated identity; existing service checks bind resumes/applications to that candidate. |
| Published job search and categories | Authenticated | Published jobs only; draft/closed detail requires owning Recruiter or Admin. |
| Recruiter profile, company, job mutations and applicant management | Recruiter | Own recruiter profile, company membership, jobs and applications; submitted organization membership is not trusted. |
| Hiring/interview lists, scheduling, edits, cancellation and assignment | HiringManager or Admin | HiringManager requires administrator-assigned Users.OrganizationID matching the application's JobPost.OrganizationId. No organization means no access. Admin has organization-wide override. |
| Interview evaluation submission/edit | HiringManager or Admin | Caller must have their own Interviewer row and an assignment to the interview. Author ID comes from identity, overriding input. Existing evaluation belongs to the same author. |
| Hiring dashboard | HiringManager or Admin | Aggregates use the same organization scope; no global repository aggregate leaks. |

Authentication is the default fallback policy. Public auth actions are explicitly
anonymous. Bearer validation checks signature, issuer, audience, expiry, permitted
algorithm, active account/session and current role assignments. Access tokens last
15 minutes with 30 seconds of clock tolerance; refresh sessions last seven days.

Refresh and reset credentials are stored as SHA-256 hashes, not reusable plaintext.
Refresh rotation consumes the old credential and inserts its replacement in one SQL
transaction, locking the user before the session. Reset consumes its credential and
revokes all sessions transactionally. Administrative edits, status changes and resets
revoke sessions; relational administrative mutations use serializable transactions
to prevent concurrent session insertion escaping the revocation read. SQL Server
concurrency/locking behavior still needs manual integration testing.

Existing access/refresh/reset tokens issued before this change are intentionally
incompatible. Sign in again. No token rows need manual deletion.

The shared frontend API wrapper attaches bearer headers, shares refresh work across
concurrent 401 responses, retries once and clears failed sessions. A 403 is not
refreshed. Browser localStorage remains in use for compatibility; it is exposed to
same-origin script execution. Moving to HttpOnly cookie sessions requires a separate
CSRF/session design. Client route guards provide navigation behavior, not authorization.

## External configuration

Templates: [Windows](../Configuration/windows.env.example),
[future backend container](../Configuration/docker.env.example).
These are examples, not automatically loaded dotenv files. Keep actual values in
process environment, development user secrets, or a private runtime environment file.
Never pass secrets as Docker build arguments or put them in an image layer.

Required keys:

| Key | Requirement |
| --- | --- |
| ConnectionStrings__DefaultConnection | Dedicated skillnet_app login; Windows server `tcp:127.0.0.1,14330`, future container server `skillnet-db,1433`; database SkillNetDemoDB. No default LocalDB connection remains. |
| Jwt__Key | Independently generated random secret, at least 32 UTF-8 bytes. Use 64 random bytes encoded as base64. Keep stable across restarts. |
| Jwt__Issuer / Jwt__Audience | Defaults SkillNetServer / SkillNetClient; must match token issuance and validation. |
| Smtp__Enabled | `false` for demonstrations. No SMTP connection or actual mail is attempted when disabled. Password reset delivery cannot be demonstrated end-to-end without an explicitly configured mail sink/provider. |
| ASPNETCORE_ENVIRONMENT | Development locally, Production in the future container. |
| ASPNETCORE_HTTP_PORTS | `5095` locally or `8080` in the future container; standard ASP.NET Core hosting binding. ASPNETCORE_URLS and launch profiles can override it. |
| Https__Redirect | `false` for loopback HTTP demonstrations or HTTP behind a TLS terminator. Default true. Use TLS for remotely accessible credentials. No development certificate is needed for the documented HTTP demo. |
| Cors__AllowedOrigins__0, etc. | Exact browser origins if different from the default localhost 5173/3000 list. No wildcard credential policy. |
| ResumeStorage__UploadDirectory | Defaults `Storage/Resumes`; set to a writable persistent directory in Linux. Profile images currently require writable `wwwroot/uploads/profile-images`. |

SQL Server's local demo certificate uses Encrypt=True;TrustServerCertificate=True.
For a deployed environment, install a trusted certificate and set TrustServerCertificate=False.
Runtime startup validates configuration syntax without opening a database connection.
Normal startup performs no migrations, schema SQL or reference/demo seeding.

### Manual Windows configuration and launch

These commands are instructions only; they were not executed during this phase.
From the repository root, use a secure prompt for the **complete connection string**
with the actual password substituted locally. This avoids placing it in shell history:

```powershell
$privateConnection = Read-Host 'Complete SkillNetDemoDB connection string' -AsSecureString
$env:ConnectionStrings__DefaultConnection = [System.Net.NetworkCredential]::new('', $privateConnection).Password
$privateJwt = Read-Host 'Existing private JWT signing key' -AsSecureString
$env:Jwt__Key = [System.Net.NetworkCredential]::new('', $privateJwt).Password
$env:Smtp__Enabled = 'false'
$env:ASPNETCORE_ENVIRONMENT = 'Development'
$env:ASPNETCORE_HTTP_PORTS = '5095'
$env:Https__Redirect = 'false'
dotnet run --project SkillNet.WebApi/SkillNet.WebApi.csproj --no-launch-profile -p:BuildFrontend=false
```

For first-time JWT generation, generate random bytes locally and save the result
directly to your private secret store; never paste it into chat or tracked files:

```powershell
$jwtBytes = New-Object byte[] 64
$random = [System.Security.Cryptography.RandomNumberGenerator]::Create()
$random.GetBytes($jwtBytes)
$random.Dispose()
$env:Jwt__Key = [Convert]::ToBase64String($jwtBytes)
```

Do not regenerate this key on every restart. The above command writes only a process
environment variable and prints no secret. Close the terminal after use. User secrets
are an alternative for Development; they are not loaded by default in Production.

Run the frontend separately with its existing Vite proxy, or set VITE_API_BASE_URL to
the backend origin at frontend build time. VITE values are public and must never contain
secrets. The future image should run the published DLL, not the SPA development proxy.
No Dockerfile or Compose file was created. Packaging static frontend output and TLS
termination are manual next-phase decisions.

## Validation and remaining release gates

Backend tests use an independent in-memory HTTP host and EF InMemory; they do not invoke
Program startup, connect to SQL Server, send mail, or operate Docker. They cover public
role rejection, inactive login, token signatures/issuer/audience, stale roles/revoked
sessions, admin/candidate/hiring boundaries, interview organization ownership and
evaluation authorship, account deactivation/reset revocation and required configuration.
EF InMemory does not validate SQL Server transactions, constraints or locking.

Final validation: backend compilation and the isolated migration-project build pass;
40 backend tests and 3 frontend tests pass; frontend production build passes;
git diff --check passes. The test runner emits a non-failing legacy Test SDK artifact
directory notice; no unrelated test-platform upgrade was made. An initial simultaneous
build of shared projects hit a file lock; sequential validation resolved it.

Commands for repeatable offline validation after dependency restore:

```powershell
dotnet build SkillNet.WebApi/SkillNet.WebApi.csproj --no-restore -p:BuildFrontend=false
dotnet test SkillNet.Tests/SkillNet.Tests.csproj --no-restore -p:BuildFrontend=false
dotnet build SkillNet.DemoMigrations/SkillNet.DemoMigrations.csproj --no-restore
cd skillnet.client
npm.cmd test
npm.cmd run build
```

BuildFrontend=false conditionally excludes the JavaScript project reference using
MSBuild, allowing independent backend builds without invoking npm. It does not disable
backend compilation. Existing frontend dependency versions and lockfile remain unchanged.

Microsoft's [CVE-2026-84008](https://github.com/dotnet/runtime/security/advisories/GHSA-846f-f764-76mx)
and [CVE-2026-70162](https://github.com/dotnet/runtime/security/advisories/GHSA-2fmv-rv2c-59x7)
identify 9.0.21 as patched. Application now explicitly pins System.Security.Cryptography.Pkcs
9.0.21, overriding the vulnerable transitive 9.0.13 from SqlClient. Restore and backend
compilation verify compatibility; NuGet's current transitive advisory audit reports no
known vulnerable WebApi packages. This is not proof of absence of all vulnerabilities.

**Remaining blockers:**

- npm audit reports 14 affected packages: 1 critical, 9 high, 4 moderate. Includes
  cross-spawn (Windows development-tool command injection), Vite and React Router,
  plus tooling transitive dependencies. No unrelated upgrades were performed. Some
  Router advisories concern SSR/RSC modes not used here; assess each reachability and
  patch the locked tree in a dedicated dependency phase before release.
- Manually test actual SQL Server permissions and transactions: registration for both
  public roles, login, rotation/replay, reset/replay, logout, deactivation/reactivation,
  role changes and ownership denials. Verify concurrent reset/refresh and revocation.
- Provision privileged accounts only through your controlled manual process after
  review. Hiring managers need explicit organization membership, Interviewer rows and
  assignments; missing setup safely denies access. No privileged accounts were seeded.
- End-to-end browser behavior, Linux runtime/publish output, certificates, storage
  persistence and SMTP were not exercised. No claim of full security or interview
  readiness is made.
- Existing resume PDF and profile-image JPG uploads are already tracked in Git.
  Ignore rules do not remove previously tracked content or history. They were preserved
  as requested; Docker context rules exclude upload directories. Review ownership and
  sensitivity and remove tracked personal files/history through a separately reviewed
  cleanup before presenting the repository publicly.
- Landing-page AI accuracy, automatic extraction and candidate-ranking claims were
  removed. The standalone schedule form is explicitly a disabled preview; use the
  connected hiring dashboard. Reference settings such as reminder hours do not imply
  an implemented reminder scheduler. No AI integration was added.

Modified areas: authentication/user/audit services; admin, jobs, application and hiring
controllers; shared error handling; startup/authentication/configuration helpers;
frontend API wrapper/context and legacy request pages; honest landing/preview copy;
project build switch and targeted Pkcs reference; offline tests; configuration templates
and ignore entries. Historical migrations, baseline SQL, seed SQL and Docker resources
were not changed by this phase. Existing uncommitted work is preserved.

## Working tree file inventory

The tracked-file diff below includes preserved work from earlier phases; it is not a count of this phase alone. Newly created files in this phase are listed separately.

- [.gitignore](../.gitignore)
- [SkillNet.Application/Services/AuditLogService.cs](../SkillNet.Application/Services/AuditLogService.cs)
- [SkillNet.Application/Services/AuthenticationService.cs](../SkillNet.Application/Services/AuthenticationService.cs)
- [SkillNet.Application/Services/JwtTokenService.cs](../SkillNet.Application/Services/JwtTokenService.cs)
- [SkillNet.Application/Services/UserService.cs](../SkillNet.Application/Services/UserService.cs)
- [SkillNet.Application/SkillNet.Application.csproj](../SkillNet.Application/SkillNet.Application.csproj)
- [SkillNet.Domain/Entities/Organization.cs](../SkillNet.Domain/Entities/Organization.cs)
- [SkillNet.Domain/Entities/UserRole.cs](../SkillNet.Domain/Entities/UserRole.cs)
- [SkillNet.Infrastructure/Data/ApplicationDbContext.cs](../SkillNet.Infrastructure/Data/ApplicationDbContext.cs)
- [SkillNet.Infrastructure/Email/SmtpEmailService.cs](../SkillNet.Infrastructure/Email/SmtpEmailService.cs)
- [SkillNet.Infrastructure/Repositories/InterviewRepository.cs](../SkillNet.Infrastructure/Repositories/InterviewRepository.cs)
- [SkillNet.WebApi/Controllers/ApplicationController.cs](../SkillNet.WebApi/Controllers/ApplicationController.cs)
- [SkillNet.WebApi/Controllers/AuditLogController.cs](../SkillNet.WebApi/Controllers/AuditLogController.cs)
- [SkillNet.WebApi/Controllers/AuthController.cs](../SkillNet.WebApi/Controllers/AuthController.cs)
- [SkillNet.WebApi/Controllers/DashboardController.cs](../SkillNet.WebApi/Controllers/DashboardController.cs)
- [SkillNet.WebApi/Controllers/DepartmentController.cs](../SkillNet.WebApi/Controllers/DepartmentController.cs)
- [SkillNet.WebApi/Controllers/HiringController.cs](../SkillNet.WebApi/Controllers/HiringController.cs)
- [SkillNet.WebApi/Controllers/InterviewsController.cs](../SkillNet.WebApi/Controllers/InterviewsController.cs)
- [SkillNet.WebApi/Controllers/JobController.cs](../SkillNet.WebApi/Controllers/JobController.cs)
- [SkillNet.WebApi/Controllers/OrganizationController.cs](../SkillNet.WebApi/Controllers/OrganizationController.cs)
- [SkillNet.WebApi/Controllers/SystemConfigurationController.cs](../SkillNet.WebApi/Controllers/SystemConfigurationController.cs)
- [SkillNet.WebApi/Controllers/UserController.cs](../SkillNet.WebApi/Controllers/UserController.cs)
- [SkillNet.WebApi/Controllers/UserRoleController.cs](../SkillNet.WebApi/Controllers/UserRoleController.cs)
- [SkillNet.WebApi/Middleware/CandidateExceptionMiddleware.cs](../SkillNet.WebApi/Middleware/CandidateExceptionMiddleware.cs)
- [SkillNet.WebApi/Program.cs](../SkillNet.WebApi/Program.cs)
- [SkillNet.WebApi/SkillNet.WebApi.csproj](../SkillNet.WebApi/SkillNet.WebApi.csproj)
- [SkillNet.WebApi/appsettings.json](../SkillNet.WebApi/appsettings.json)
- [SkillNet.slnx](../SkillNet.slnx)
- [skillnet.client/package.json](../skillnet.client/package.json)
- [skillnet.client/src/api/apiClient.js](../skillnet.client/src/api/apiClient.js)
- [skillnet.client/src/context/AuthContext.jsx](../skillnet.client/src/context/AuthContext.jsx)
- [skillnet.client/src/pages/AdminDashboard.jsx](../skillnet.client/src/pages/AdminDashboard.jsx)
- [skillnet.client/src/pages/AuditLogs.jsx](../skillnet.client/src/pages/AuditLogs.jsx)
- [skillnet.client/src/pages/Dashboard.jsx](../skillnet.client/src/pages/Dashboard.jsx)
- [skillnet.client/src/pages/ForgotPassword.jsx](../skillnet.client/src/pages/ForgotPassword.jsx)
- [skillnet.client/src/pages/HiringDashboard.jsx](../skillnet.client/src/pages/HiringDashboard.jsx)
- [skillnet.client/src/pages/InterviewDetails.jsx](../skillnet.client/src/pages/InterviewDetails.jsx)
- [skillnet.client/src/pages/LandingPage.jsx](../skillnet.client/src/pages/LandingPage.jsx)
- [skillnet.client/src/pages/OrganizationManagement.jsx](../skillnet.client/src/pages/OrganizationManagement.jsx)
- [skillnet.client/src/pages/Register.jsx](../skillnet.client/src/pages/Register.jsx)
- [skillnet.client/src/pages/ResetPassword.jsx](../skillnet.client/src/pages/ResetPassword.jsx)
- [skillnet.client/src/pages/ScheduleInterview.jsx](../skillnet.client/src/pages/ScheduleInterview.jsx)
- [skillnet.client/src/pages/SystemSettings.jsx](../skillnet.client/src/pages/SystemSettings.jsx)
- [skillnet.client/src/pages/UserManagement.jsx](../skillnet.client/src/pages/UserManagement.jsx)

New files in this phase:

- [Database/SECURITY-RUNTIME.md](../Database/SECURITY-RUNTIME.md)
- [Configuration/windows.env.example](../Configuration/windows.env.example)
- [Configuration/docker.env.example](../Configuration/docker.env.example)
- [SkillNet.WebApi/Security/AuthenticationSetup.cs](../SkillNet.WebApi/Security/AuthenticationSetup.cs)
- [SkillNet.WebApi/Security/RuntimeConfiguration.cs](../SkillNet.WebApi/Security/RuntimeConfiguration.cs)
- [SkillNet.WebApi/Security/InterviewAccessFilter.cs](../SkillNet.WebApi/Security/InterviewAccessFilter.cs)
- [SkillNet.Tests/SkillNet.Tests.csproj](../SkillNet.Tests/SkillNet.Tests.csproj)
- [SkillNet.Tests/SecurityTests.cs](../SkillNet.Tests/SecurityTests.cs)
- [SkillNet.Tests/InterviewOwnershipTests.cs](../SkillNet.Tests/InterviewOwnershipTests.cs)
- [SkillNet.Tests/AccountAdministrationTests.cs](../SkillNet.Tests/AccountAdministrationTests.cs)
- [skillnet.client/tests/apiClient.test.js](../skillnet.client/tests/apiClient.test.js)
