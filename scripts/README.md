# SkillNet local CLI

Manage the **existing** local Docker containers from Windows PowerShell 5.1:

| Command | Behavior |
| --- | --- |
| `Start-SkillNet` | Ensure Docker Engine is available; start SQL Server, backend, then frontend; wait for service probes; open the frontend. |
| `Stop-SkillNet` | Stop frontend, backend, then database. Preserve containers and data. |
| `Get-SkillNetStatus` | Show state, uptime, port mappings and practical service probes. Does not launch Docker Desktop. |
| `Restart-SkillNet` | Run the existing shutdown script, then startup only if shutdown succeeded. |

These scripts do not build images, create/recreate containers, change restart policies,
switch Docker contexts, provision databases or run migrations. They operate only on:

- `skillnet-db`
- `skillnet-backend`
- `skillnet-frontend`

The `skillnet-network` network, `skillnet-sql-data` volume and existing images are
untouched. Docker Desktop and unrelated containers/applications are not shut down.
The private `%USERPROFILE%\skillnet.env` file is never opened, printed or changed.
Existing containers retain the runtime configuration supplied when you created them.
Changes to an environment file do not update an already-created container.

## Manual installation

Use **Windows PowerShell 5.1** under your normal user account. No administrator access
is required. Docker Desktop and its CLI must already be installed, with the intended
local Linux-container Docker context selected. The three containers must already exist.

From any directory, run:

```powershell
& 'D:\Y-MyWork\University Projects\SkillNet\scripts\install-cli.ps1'
```

The installer edits only a marked block in `$PROFILE.CurrentUserAllHosts`, normally
`Documents\WindowsPowerShell\profile.ps1` (the Documents location can be redirected).
It derives absolute script paths from its own repository location, handles spaces and
apostrophes, preserves other profile content/encoding, and creates the profile directory
if necessary. Running installation again updates the existing block without duplicates.
If nothing changed, no file write or backup is made.

```powershell
# Open a new Windows PowerShell terminal, or reload the chosen profile:
. $PROFILE.CurrentUserAllHosts

Get-Command Start-SkillNet, Stop-SkillNet, Get-SkillNetStatus, Restart-SkillNet
```

The managed boundaries are:

```powershell
# >>> SkillNet CLI >>>
# four command functions generated here
# <<< SkillNet CLI <<<
```

Do not manually remove just one marker. Incomplete, duplicated or reversed markers
cause a safe failure with no profile write. A user-defined function with the same name
outside an existing managed block is rejected on first installation. Definitions in
other profiles or aliases can still override commands; review `Get-Command -All` if a
name resolves unexpectedly.

Existing profile changes are written atomically and backed up beside the profile as
`profile.ps1.skillnet-backup-<unique-id>`. Backups are retained for manual recovery and
are never loaded automatically. Installation/uninstallation do not change execution
policy or load your profile automatically. If your policy or organizational controls
block scripts/profile loading, resolve that manually using your approved local setup.
`-NoProfile` shells will not load these commands automatically.

After moving the repository, run the installer from the new location and reload the
profile. The functions store absolute paths, so repository moves require reinstallation.

## Usage from any directory

```powershell
Start-SkillNet
Get-SkillNetStatus
Stop-SkillNet
Restart-SkillNet

# Optional settings:
Start-SkillNet -NoBrowser
Start-SkillNet -EngineTimeoutSeconds 240 -SqlTimeoutSeconds 180 -HttpTimeoutSeconds 90
Stop-SkillNet -StopTimeoutSeconds 60
Restart-SkillNet -NoBrowser -StopTimeoutSeconds 60

# Check the result immediately after a CLI command:
$LASTEXITCODE
```

You can also invoke any script by absolute path without installing the CLI:

```powershell
& 'D:\Y-MyWork\University Projects\SkillNet\scripts\status.ps1'
```

Exit codes are `0` for success and `1` for failure, including stopped/unavailable services
reported by status. PowerShell parameter validation may reject invalid arguments before
the script body runs. The four profile functions forward script parameters unchanged;
normal script exits return control to the terminal.

## Startup and readiness

1. Check for `docker.exe` and query Docker Engine using a bounded client process.
2. If the engine is unavailable, launch Docker Desktop from the standard Program Files
   or per-user installation path if it is not already running, then wait for the engine.
   If Desktop is installed elsewhere, start it manually first.
3. Verify **all three named containers** before starting any of them. Missing containers
   cause a failure with instructions to check the existing infrastructure manually.
4. Start `skillnet-db`, or reuse it if already running. If a Docker healthcheck exists,
   wait for `healthy`. Otherwise use the SQL Server error-log readiness message plus an
   in-container TCP listener check on port 1433. The fallback uses only `bash`, `grep`,
   and `timeout` from the official SQL Server image. It never performs a SQL login,
   queries credentials, reads container environment values or prints database logs.
5. Start `skillnet-backend`. GET `http://localhost:5095/api/auth/me` must return **401
   with a Bearer challenge**. This is the expected response to an anonymous request.
   A random 200, redirect, SPA fallback, 500 or unreachable endpoint fails the probe.
6. Start `skillnet-frontend`. Require 200 HTML from `http://localhost:8080`, then the
   same 401 Bearer challenge through `http://localhost:8080/api/auth/me`. This verifies
   that the existing Nginx `/api/` route reaches the backend authentication pipeline.
7. Open `http://localhost:8080` in Chrome, locating it through Windows App Paths and
   standard installation folders. If Chrome is unavailable or fails to open, use the
   default browser. Browser launch failure is non-fatal; the URL is displayed instead.

**These are service reachability checks, not proof of full application readiness.**
The anonymous auth endpoint does not open the application database. A SQL readiness
message/listener or operator-defined healthcheck does not prove that SkillNetDemoDB
exists, permissions/schema/seeds are correct, or registration/login works. The fallback
also trusts the current SQL error log and does not authenticate a TDS session. Manual
login and a representative database-backed workflow remain the final demo check.
Frontend HTML availability does not prove that all JavaScript or UI workflows work.

Defaults: engine wait 180 seconds, SQL wait 120 seconds, and **each** HTTP/proxy wait
60 seconds. Polling is once per second. Docker queries have bounded process timeouts;
HTTP probes have bounded request timeouts. Allow a small margin for the last in-flight
probe and process scheduling. Overall startup includes each sequential stage, rather
than sharing a single timeout across them.

Already-running containers are reused and still probed. Unsupported paused/dead/removing
states require manual attention. A failed stage stops further startup, returns 1 and
leaves existing/partially started containers intact for diagnosis. No automatic rollback
stops containers that might have been running before the command. Correct the issue
and retry, or run `Stop-SkillNet` explicitly.

## Shutdown and restart

Shutdown stops `skillnet-frontend`, `skillnet-backend`, then `skillnet-db`. Already-stopped
containers are skipped. Each `docker stop` gets a 30-second graceful stop allowance by
default; Docker may terminate the container process after that allowance. Increase it
using `-StopTimeoutSeconds` if needed. Only the Docker CLI client is killed if its own
command exceeds the client timeout. The script never kills Docker Desktop/Engine.

If a container cannot be stopped or inspected, shutdown fails immediately and leaves
its dependencies alone. If Docker Engine is unavailable, shutdown reports that it
cannot verify container state and does not launch Desktop. Restart forwards parameters
to the existing scripts and never runs startup after unsuccessful shutdown.

No `rm`, `down`, `prune`, volume deletion, container recreation, image rebuild or SQL
commands are used. SQL Server data remains in the existing persistent volume.

## Status output

Status shows container state, uptime since the latest container start, and port mappings
in `host-address:host-port->container-port/protocol` format. Stopped containers use their
configured bindings; running containers use live mappings. Unpublished exposed ports
are labeled where Docker reports them. Long port fields wrap rather than being hidden.
Uptime uses the host clock and Docker's UTC start timestamp.

The availability column probes SQL readiness, the backend auth challenge, and frontend
HTML/API proxy connectivity. Raw Docker stderr, full inspect output, log contents,
tokens and container environment variables are not shown. Headings are cyan, success
is green, progress is yellow, and errors are red, with consistent status indicators.

## Manual uninstall

```powershell
& 'D:\Y-MyWork\University Projects\SkillNet\scripts\uninstall-cli.ps1'
```

Only the managed SkillNet block is removed. Open a new terminal afterward; existing
functions in an already-open session are not removed automatically. Containers, scripts,
configuration, data, backups and other profile settings remain intact. Repeating
uninstallation succeeds without a write when the block is absent.

Both installers accept `-ProfilePath` for an explicitly selected profile or a disposable
test fixture. If you used it during installation, use the same path during uninstall.

## Validation

Static syntax validation with the Windows PowerShell 5.1 parser:

```powershell
$parseErrors = @()
Get-ChildItem 'D:\Y-MyWork\University Projects\SkillNet\scripts' -Recurse -Filter *.ps1 |
    ForEach-Object {
        $tokens = $null
        $errors = $null
        [void][System.Management.Automation.Language.Parser]::ParseFile(
            $_.FullName, [ref]$tokens, [ref]$errors)
        $parseErrors += $errors
    }
$parseErrors
if ($parseErrors.Count -gt 0) { throw 'PowerShell syntax validation failed.' }
```

Isolated tests, without installing Pester or another dependency:

```powershell
powershell.exe -NoProfile -File 'D:\Y-MyWork\University Projects\SkillNet\scripts\tests\cli.tests.ps1'
```

The test runner copies scripts into a disposable directory, replaces Docker/HTTP/
Desktop/browser operations with mocks, and uses fixture profile files only. Cleanup
checks the absolute scratch path before removing it. It never runs real container
operations or edits your real profile. Use a fresh `-NoProfile` child process as shown.
The runner does not change execution policy.

Validation completed on Windows PowerShell **5.1.26100.9818**: syntax parsing passed and
**20 isolated tests passed**, covering ordering, already-running/stopped services,
missing containers, engine/SQL/HTTP timeouts, proxy failures, safe restart behavior,
status, profile preservation/encoding/idempotency, malformed markers, command conflicts,
profile creation, native argument quoting and strict HTTP response classification.

The tool sandbox initially blocked script loading; tests subsequently ran outside that
sandbox under the unchanged execution policy. No real Docker, database, browser, Desktop
or user-profile operations were performed during implementation. Live startup/shutdown,
Chrome/default-browser discovery, actual SQL readiness and real profile loading remain
for your manual laptop verification. No application build is required for these scripts.

## Files

- [start.ps1](./start.ps1), [stop.ps1](./stop.ps1), [status.ps1](./status.ps1),
  [restart.ps1](./restart.ps1): the four CLI workflows.
- [install-cli.ps1](./install-cli.ps1), [uninstall-cli.ps1](./uninstall-cli.ps1): marked
  profile-block management with backups.
- [common.ps1](./common.ps1): shared Docker process, probe, formatting and profile helpers.
- [tests/cli.tests.ps1](./tests/cli.tests.ps1): isolated mock tests.
- This [README](./README.md): installation, operation and limitations.

Only these new script/documentation files were added in this phase. Existing application
source, Dockerfiles, Nginx configuration and other uncommitted work were preserved.
