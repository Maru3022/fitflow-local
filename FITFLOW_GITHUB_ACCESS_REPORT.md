# FitFlow GitHub Access Report

Date: 2026-11-27

## Authentication

- GitHub CLI account: `Maru3022`
- GitHub CLI status: authenticated for `github.com`
- GitHub CLI protocol: HTTPS
- GitHub CLI scopes: `gist`, `read:org`, `repo`
- GitHub Copilot account: not verifiable from GitHub CLI or Git configuration; the Copilot and GitHub CLI identities are separate systems
- Git commit identity: `Vitali Artyomchik <pdijsj2992@gmail.com>`
- Git credential helper: `manager`
- Git credential scope: system and global configuration use the existing Git Credential Manager
- No tokens or passwords were displayed or modified

## Repository Access

| Repository | Remote read | Remote write | Repository API | Actions | Pull requests |
|---|---:|---:|---:|---:|---:|
| Maru3022/API_Gateway | Available | Admin/push | Available | Available; latest CI success | 2 open PRs |
| Maru3022/Eureka-server | Available | Admin/push | Available | Available; latest CodeQL failure | 1 open PR |
| Maru3022/fitflow-local | Available | Admin/push | Available | Available; no workflow runs | None |
| Maru3022/My_Faang_Project | Available | Admin/push | Available | Available; latest success | Dependabot PRs |
| Maru3022/Pattern-Observer | Available | Admin/push | Available | Available; no workflow runs | None |
| Maru3022/Recommendation-Service | Available | Admin/push | Available | Available; latest success | Open and closed PRs |
| Maru3022/Saga-Orchestrator | Available | Admin/push | Available | Available; latest success | 3 open/closed PRs |
| Maru3022/Training-Nutrition | Available | Admin/push | Available | Available; latest CodeQL failure | 1 open PR |
| Maru3022/Training-Servive | Available | Admin/push | Available | Available; latest success | 3 PRs |
| Maru3022/Training_Notification | Available | Admin/push | Available | Available; latest success | Open Dependabot PRs |
| Maru3022/Trains-Service | Available | Admin/push | Available | Available; latest success | Open and closed PRs |
| Maru3022/Project | Unavailable | Unverified | HTTP 404 | Unverified | Unverified |
| Maru3022/telegram-bot | Unavailable | Unverified | HTTP 404 | Unverified | Unverified |

All available repositories report `admin`, `maintain`, `pull`, `push`, `triage`, and read/write permissions for the authenticated account.

## Access Problems

- `Project` remote returns `Repository not found` for `git ls-remote` and HTTP 404 from GitHub API.
- `telegram-bot` remote returns `Repository not found` for `git ls-remote` and HTTP 404 from GitHub API.
- The repository names may be deleted, renamed, private, or owned elsewhere; the remote URLs were not changed.
- No access to a private repository can be distinguished from a deleted or renamed repository because GitHub returns the same 404 shape.
- Eureka-server and Training-Nutrition have failed latest CodeQL runs.
- Current account identity is `Maru3022`; no evidence indicated that GitHub Copilot account switching changed Git credentials.

## Disk State

- C: free: 6.22 GB (final check)
- D: free: 570.15 GB (current check)
- No heavy Docker builds, image pulls, Kubernetes cluster creation, or load tests were started. Maven migration compilation and tests ran with a D: local repository.

## Local fitflow-local State

Current branch: `tech/project-documentation`

| Local branch | Commit SHA | Status |
|---|---|---|
| `baseline/initial` | `775d646` | Local baseline |
| `fix/ci-pipeline-failures` | `c86abaa7fcb6dd2cb0e60eda0a51834c66b7280f` | Local, in worktree `fitflow-local-ci` |
| `fix/stage-1` | `c86abaa7fcb6dd2cb0e60eda0a51834c66b7280f` | Duplicate label of local fix commit |
| `tech/ci-pipeline-recovery-local` | `0377ac7` | Awaiting publication |
| `tech/kafka-persistence` | `b49db31` | Awaiting publication |
| `tech/nginx-hardening-local` | `644ba5a` | Awaiting publication |
| `tech/project-documentation` | `2655dba738048b8e195f99050fbaed198d599ff4` | Awaiting publication |

The repository has this additional untracked artifact set: `browser-check.cjs`, `browser-profile-verified.png`, patch files, diagnostic scripts, `openapi.json`, and `load/`. These existing files were not modified or deleted.

## Local Fixes and Reports

Previously prepared local fixes include Compose startup and proxy repair, nginx validation, smoke-route protection, Kafka persistence, nginx hardening, and documentation/audit/report updates. Existing report files are available in `fitflow-local`.

An additional access report and this local Git state inventory are now added to `tech/project-documentation`.

## Changes Awaiting Push

- No push was executed.
- `fitflow-local` local branches have no remote branch evidence for publication.
- `API_Gateway` has three modified files and one new staged test file; these changes are not committed.
- `Project` is one commit ahead of `origin/main`, but the remote is unavailable.
- Existing remote-facing thematic branches remain in their repositories and were not republished.

## CI and Remaining Vulnerabilities

- Latest checked active security workflows (runs on 2026-11-27):
  - All eight `Analyze Java` CodeQL jobs succeeded.
  - The `Trivy filesystem scan` job failed on all eight SAST branches because the CRITICAL/HIGH gate returned exit code 1. This is a real finding gate, not a CodeQL analyzer failure; no checks were weakened.
  - `Gitleaks secret scan` failed only for Training_Notification, on its historical `spring.mail.password` finding in commit `48e669253fcb621b8636e030488566de21145f8e`. The value is not reproduced here. Credential validity and rotation remain operator actions.
  - Trains-Service CI/CD run `46016078706` failed because `mvnw` requested the unavailable Maven 3.9.12 ZIP. The already prepared local branch `tech/ci-pipeline-recovery-main` has the verified Maven 3.9.9 fix and successful run `46028836775`. That commit was merged locally into `tech/security-sast`; local head is `255d1e0d6c61a77a061c0231a0e0dada8e102e70`, verified with `mvnw.cmd -version`. Status: **Исправлено локально, ожидает push и проверки CI**.
  - Current `main` CI/CD runs on 2026-11-20 succeeded for the service repositories. Older failures from April-June 2026 belong to legacy workflow names/runs and are not the latest active `main` pipeline results.
  - `fitflow-local` has no GitHub Actions runs.
- Open Trivy code-scanning alert counts currently reported by GitHub (CRITICAL/HIGH/MEDIUM/LOW): API_Gateway 6/48/72/11; Recommendation-Service 4/18/13/7; Saga-Orchestrator 14/62/77/15; Training-Nutrition 16/76/99/17; Training-Servive 12/45/40/8; Training_Notification 14/56/2/1. Eureka-server and Trains-Service currently return zero open code-scanning alerts, despite the latest Trivy job failures; that mismatch needs SARIF/result investigation and is not evidence that the gate passed.
- Spring advisories list OSS fixes for some findings in Framework 7.0.9 or later, but their published severities are MEDIUM/LOW/MEDIUM for CVE-2026-47884/47890/47892. Boot 4.0.10 candidates (Cloud 2025.1.5 where used) were tested in isolated local branches; they are not applied to `main` and are not merge-ready. Several CVEs have narrower Boot 3.5 / Framework 6.2 fixes. See `FITFLOW_DEPENDENCY_MIGRATION_REPORT.md`; all remote/base findings remain pending verification.
- Existing successful dependency PR checks remain available for Saga-Orchestrator PostgreSQL and Training_Notification dependency updates; merge them before the SAST gate after reviewing their exact heads.
- Remaining runtime, Kubernetes, Kafka, auth, CORS, load, and cross-service tests are documented in `FITFLOW_FINAL_AUDIT.md`.

None of the local-only changes is claimed as CI-validated. The CI fix on the local Trains-Service SAST branch specifically awaits publication and a new remote CI run.

## Storage Locations and Safe D-Drive Plan

Observed without moving or deleting data:

- Final check: C: 6.22 GB free; D: 570.15 GB free. Values are point-in-time and change with normal system activity.
- Docker Desktop uses WSL2. Its data image is `C:\Users\user\AppData\Local\Docker\wsl\disk\docker_data.vhdx` (31.47 GB on disk); Docker reports 35 images, 22 containers, and 24 volumes. Twelve volumes are active. All current FitFlow and observability containers are running; no prune/build/pull was run.
- Maven repository: `%USERPROFILE%\.m2\repository` (3.93 GB); wrapper distributions: `%USERPROFILE%\.m2\wrapper\dists` (0.11 GB).
- `TEMP` and `TMP` both point to `C:\Users\user\AppData\Local\Temp`.
- FitFlow worktrees are on C:, including `C:\Users\user\IdeaProjects\.fitflow-work` (about 0.25 GB). They were not moved.
- Kubernetes client configuration/cache is under `%USERPROFILE%\.kube` on C:. The configured API at `127.0.0.1:33874` refused connections. No separate active Kubernetes data disk was found; Docker Desktop cluster storage is part of the WSL Docker disk image.

Safe transfer proposal, **not executed**:

1. Back up important Compose data and record `docker volume ls`/`docker inspect` results. Then, with Docker Desktop stopped cleanly and separate approval, use **Docker Desktop → Settings → Resources → Advanced → Disk image location** to move the disk image to a new dedicated directory such as `D:\DockerDesktopData`. Do not manually move the VHDX, unregister WSL distributions, or prune volumes. After the supported move, verify the same volume names and services before resuming.
2. With separate approval, copy (do not move) `%USERPROFILE%\.m2\repository` to `D:\FitFlowCache\m2\repository`; configure `%USERPROFILE%\.m2\settings.xml` with `<localRepository>D:\FitFlowCache\m2\repository</localRepository>`. Keep the old C: cache until offline Maven validation succeeds. Preserve any existing settings content and credentials.
3. For future test processes only, create a dedicated `D:\FitFlowTemp` and set `$env:TEMP`/`$env:TMP` in that process; do not change global environment variables without approval.
4. Put only newly created FitFlow worktrees/test output under a dedicated D: directory (for example `D:\FitFlowWorktrees`). Do not relocate existing worktrees, repositories, volumes, databases, containers, or Kubernetes data.

### Migration storage update

- New Boot 4 candidate worktrees are on D: under `D:\FitFlowWorktrees`; Maven migration dependencies and logs are under `D:\FitFlowMavenMigrationCache`. The Trivy database is also cached on D:.
- The existing Docker Desktop WSL VHDX remains on C: at the path above; Maven's existing `%USERPROFILE%\.m2\repository`, Kubernetes client state, and existing project worktrees have not been moved.
- The migration ran Maven compilation/tests only. No Docker build, image pull, Kubernetes creation, volume change, or data deletion was performed.

## Future Publication Commands

These commands are prepared only and must not be executed until separate approval.

```powershell
git switch tech/project-documentation
git push -u origin tech/project-documentation

git switch fix/ci-pipeline-failures
git push -u origin fix/ci-pipeline-failures

git switch tech/ci-pipeline-recovery-local
git push -u origin tech/ci-pipeline-recovery-local

git switch tech/kafka-persistence
git push -u origin tech/kafka-persistence

git switch tech/nginx-hardening-local
git push -u origin tech/nginx-hardening-local
```

## Blockers and Required Actions

1. Owner confirmation is required before any push, remote branch creation, PR, merge, workflow rerun, or remote settings change.
2. For `Project` and `telegram-bot`, confirm whether the repositories were deleted or renamed and correct or add remotes only after approval.
3. For the historical SMTP credential in Training_Notification, confirm the account and rotate/revoke the credential.
4. Publish the local fitflow-local branches, then run remote CI checks.

## Spring Boot migration status

The eight local `tech/spring-boot-4-migration` branches use Boot 4.0.10 and Cloud 2025.1.5 where used, and are based on `origin/main`; changes are uncommitted and no migration commit SHA exists. All test compilation passed, but three services have 28 `mvn verify` errors in total. Candidate Trivy scans were inconclusive and no remote Actions were run. Official Spring advisories also rate CVE-2026-47884/47890/47892 MEDIUM/LOW/MEDIUM, in conflict with CRITICAL labels from the existing Trivy-derived alerts. The detailed compatibility, CVE, test and local SHA report is `FITFLOW_DEPENDENCY_MIGRATION_REPORT.md`. No migration push/PR/merge was performed.
