# SkillNet

### Recruitment & Talent Management Platform
**Software Architecture Coursework | Group Project | Independent Engineering Enhancements**

SkillNet is a full-stack recruitment and talent management platform designed to streamline job postings, candidate applications, recruiter operations, and interview management.

Originally developed as a group project for the Software Architecture module, the application follows a layered architecture that emphasizes separation of concerns, maintainability, and modular development.

This branch represents my individual contributions to the original coursework and subsequent independent improvements in application security, containerization, deployment, and infrastructure automation.

---

## Individual Contributions

### Original Coursework
My contributions included:

- **Project Setup:** Established the initial project structure and development environment based on a four-layer software architecture.
- **Job Module:** Developed job posting and management functionality, RESTful APIs, and database integration.
- **Recruiter Module:** Implemented recruiter profiles and recruitment management workflows.
- **Database Structure:** Contributed to relational database design, entity relationships, and application data integration.

### Post-Coursework Enhancements
Following the completion of the academic project, I independently revisited SkillNet to improve its deployment infrastructure, security, and operational maintainability.

- Containerized the frontend, backend, and SQL Server database.
- Implemented multi-stage Docker builds.
- Configured Docker networking and persistent database storage.
- Configured Nginx as a reverse proxy for frontend and backend communication.
- Reconciled the database schema and established a dedicated EF Core migration baseline.
- Implemented restricted database access following the principle of least privilege.
- Strengthened authentication, authorization, and session management with AI-assisted development.
- Developed a custom PowerShell CLI for automated application lifecycle management.
- Performed container integration testing and application runtime validation.

---

## Core Features

| Module | Functionality |
| --- | --- |
| Authentication | User registration, login, JWT authentication and session management |
| Candidate | Candidate profiles, skills, resumes and job applications |
| Recruiter | Recruiter profiles, job management and applicant management |
| Job Management | Job creation, publishing, searching and categorization |
| Interview Management | Hiring dashboard scheduling, assignments and evaluations; the standalone scheduling form is a disabled UI preview |
| Administration | User management, roles, departments and system configuration |

---

## Software Architecture
SkillNet follows a four-layer architecture to maintain clear separation between business logic, domain models, infrastructure, and application interfaces.

```mermaid
flowchart TD
    Client["React Frontend"]
    API["Presentation Layer — ASP.NET Core Web API"]
    Application["Application Layer — Business Logic"]
    Domain["Domain Layer — Entities"]
    Infrastructure["Infrastructure Layer — Data Access"]
    DB[("SQL Server")]

    Client --> API
    API --> Application
    Application --> Domain
    Infrastructure --> Domain
    Infrastructure --> Application
    API --> Infrastructure
    Infrastructure --> DB
```

| Layer | Responsibility |
| --- | --- |
| Domain | Core entities and domain models |
| Application | Business logic, services, interfaces and DTOs |
| Infrastructure | Database access, repositories and external services |
| Presentation | RESTful API endpoints and application configuration |

### Architectural Principles

- Separation of Concerns
- Dependency Injection
- Modular Design
- Repository Pattern
- RESTful API Design
- Layered Architecture

---

## Technology Stack

### Application Stack (Current)

| Category | Technology |
| --- | --- |
| Frontend | React 19, JavaScript, Vite 8 |
| Backend | C#, ASP.NET Core |
| Database | Microsoft SQL Server |
| ORM | Entity Framework Core 10 |
| API | RESTful APIs |
| Version Control | Git, GitHub |

### Independent Enhancements

| Category | Technology |
| --- | --- |
| Containerization | Docker |
| Web Server | Nginx |
| Build Environment | .NET SDK 10, Node.js 24 |
| Runtime | ASP.NET Core 10 |
| Database Infrastructure | SQL Server 2022 |
| Automation | Windows PowerShell |
| Backend Testing | xUnit |
| Frontend Testing | Node.js Test Runner |

---

## Deployment Architecture
The application is deployed using three independent Docker containers connected through a dedicated Docker network.

```mermaid
flowchart TD
    Browser["Browser — localhost:8080"]

    subgraph Network["skillnet-network"]
        Frontend["React + Nginx<br/>skillnet-frontend :80"]
        Backend["ASP.NET Core<br/>skillnet-backend :8080"]
        Database[("SQL Server 2022<br/>skillnet-db :1433")]

        Frontend -->|"Reverse Proxy /api"| Backend
        Backend -->|"Database Connection"| Database
    end

    Browser --> Frontend
    Database --> Volume[("skillnet-sql-data")]
```

### Container Configuration

| Container | Technology | Host Port |
| --- | --- | --- |
| skillnet-frontend | React + Nginx | 8080 |
| skillnet-backend | ASP.NET Core | 5095 |
| skillnet-db | SQL Server 2022 | 14330 |

### Infrastructure Design

- Multi-stage builds separate compilation from runtime environments.
- Dedicated Docker networking enables container-to-container communication.
- Nginx serves the React application and forwards API requests to the backend.
- Persistent Docker volumes preserve database records across container restarts.
- Runtime credentials are supplied externally rather than embedded in Docker images.
- For local demonstrations, bind published service ports to 127.0.0.1; confirm the actual bindings on your existing containers.

---

## Security
The extended implementation includes security improvements across application and database layers.

- JWT-based authentication.
- Role-based access control.
- Resource ownership validation.
- Refresh token rotation and session revocation.
- Hashed refresh and password reset tokens.
- Restricted public registration roles.
- Dedicated application database identity.
- Table-level database permissions.
- Environment-based secret configuration.
- Non-root backend container execution.

These improvements provide a stronger security foundation for the local demonstration environment. Further security validation is required before production deployment.

---

## CLI Automation
A custom PowerShell-based CLI simplifies local application management.

Once the existing Docker infrastructure has been provisioned, SkillNet can be started, stopped, restarted, and monitored from any directory.

### Install CLI
From the repository root, using Windows PowerShell:

```powershell
.\scripts\install-cli.ps1
. $PROFILE.CurrentUserAllHosts
```

### Available Commands

```powershell
Start-SkillNet
Stop-SkillNet
Restart-SkillNet
Get-SkillNetStatus
```
Start the application without launching the browser:

```powershell
Start-SkillNet -NoBrowser
```

### Startup Workflow

```mermaid
flowchart LR
    A["Start-SkillNet"] --> B["Docker Engine"]
    B --> C["SQL Server"]
    C --> D["ASP.NET Core"]
    D --> E["React + Nginx"]
    E --> F["Service Checks"]
    F --> G["Launch Browser"]
```
The CLI manages service startup in dependency order, performs service reachability checks, and automatically opens the application in the browser.

Shutdown follows the reverse dependency order while preserving existing containers, images, and database data.

The CLI does not modify or remove unrelated Docker resources.

---

## Getting Started

### Prerequisites

- Docker Desktop
- Windows PowerShell 5.1
- Git
- A web browser

### Initial Setup
The initial deployment requires provisioning the database container, Docker network, persistent volume, application database identity, and runtime configuration.

Database setup and security documentation are available in:

- [Database Setup](Database/SkillNetDemo-setup.md)
- [Security and Runtime Configuration](Database/SECURITY-RUNTIME.md)

Runtime configuration templates:

- [Windows backend development](Configuration/windows.env.example): SQL Server at `tcp:127.0.0.1,14330`, backend HTTP port `5095`.
- [Containerized backend](Configuration/docker.env.example): SQL Server at `skillnet-db,1433`, backend HTTP port `8080` mapped to host port `5095`.

These files contain placeholders only. ASP.NET Core does not automatically load dotenv files. For the containerized setup, supply a private runtime environment file, such as `$env:USERPROFILE\skillnet.env`, when creating the backend container. Keep it outside Git and the Docker build context.

Configure `ConnectionStrings__DefaultConnection`, `Jwt__Key`, `Smtp__Enabled=false`, `ASPNETCORE_ENVIRONMENT`, `ASPNETCORE_HTTP_PORTS` and `Https__Redirect=false` for the local HTTP demo. See the security documentation for JWT key generation and configuration details. Do not regenerate the signing key on each restart. Email delivery is disabled for demonstrations, so password reset email delivery is not demonstrated.

The CLI starts existing containers; it does not reload the environment file or update their configuration. Database initialization, permissions and reference-data scripts are explicit manual operations, never automatic startup steps.

Build the application images:

```powershell
docker build -f Dockerfile.backend -t skillnet-backend:1.0 .
docker build -f Dockerfile.frontend -t skillnet-frontend:1.0 .
```
After the containers have been provisioned, follow the [CLI documentation](scripts/README.md) to install and use the application management commands.

### Access the Application

| Service | Address |
| --- | --- |
| Web Application | [http://localhost:8080](http://localhost:8080) |
| Backend API | [http://localhost:5095](http://localhost:5095) |
| SQL Server | tcp:127.0.0.1,14330 |

---

## Testing and Validation
The following results were recorded during the independent enhancement phase. They describe prior checks, not tests rerun for this README update. The PowerShell tests use isolated mocks; they do not start real containers or modify the user profile.

| Test Suite | Reported Result |
| --- | --- |
| Backend automated tests | 40 passed |
| Frontend automated tests | 3 passed |
| PowerShell CLI tests | 20 passed |
| Backend compilation | Passed |
| Frontend production build | Passed |

### Reported Manual Runtime Validation

The project owner reported successful validation of:

- SQL Server container connectivity.
- Database initialization and reference-data seeding.
- Restricted database identity authentication.
- Backend-to-database communication.
- Candidate registration and login.
- JWT-authenticated API requests.
- Frontend and backend integration.
- Browser-based application access.

Manual CLI installation and a complete start/stop/restart cycle still require verification on the target laptop. CLI probes check SQL listener readiness, HTTP service reachability and Nginx proxy routing; they do not authenticate to the database or validate complete database-backed workflows. Sign in and exercise a representative workflow before a demonstration.

---

## Project Structure

```text
SkillNet/
├── SkillNet.Domain/
├── SkillNet.Application/
├── SkillNet.Infrastructure/
├── SkillNet.WebApi/
├── SkillNet.DemoMigrations/
├── SkillNet.Tests/
├── skillnet.client/
├── Database/
├── Configuration/
├── scripts/
├── Dockerfile.backend
├── Dockerfile.frontend
├── nginx.conf
├── .dockerignore
└── README.md
```

---

## Known Limitations

- Frontend dependency advisories remain open; see the [security and runtime handoff](Database/SECURITY-RUNTIME.md).
- Database-backed authorization, ownership boundaries and concurrent token/session operations need further integration testing.
- Resume and profile image persistence across container replacement still requires dedicated upload storage.
- Previously tracked uploads require a privacy review before public distribution.
- The standalone interview scheduling page is a UI preview; use the hiring dashboard workflow and verify it before presenting.
- AI capabilities and accuracy have not been validated for this demonstration; no AI accuracy or production-readiness claim is made.

## Roadmap

- Introduce Docker Compose for reproducible infrastructure provisioning.
- Implement dedicated application health-check endpoints.
- Establish persistent application upload storage.
- Resolve outstanding frontend dependency advisories.
- Review and remove previously tracked personal uploads.
- Expand database-backed integration and end-to-end tests.
- Introduce CI/CD pipelines using GitHub Actions.
- Improve production deployment configuration.

---

## Project Status
The project owner has verified containerized registration, login, JWT authentication, database connectivity and browser access in a local development and demonstration environment. This does not establish that every module or authorization boundary has passed end-to-end testing.

This implementation serves as a practical exploration of software architecture, full-stack development, application security, containerization, and DevOps automation.

It is not currently intended for public production deployment.

---

## Acknowledgements
SkillNet was originally developed collaboratively as part of the Software Architecture module coursework.

The original application reflects the collective contributions of the project team. This branch documents my individual coursework contributions and independent post-coursework engineering enhancements.
