# DevOps Intern Final Assessment

[![CI](https://github.com/Owais982/devops-intern-final/actions/workflows/ci.yml/badge.svg)](https://github.com/Owais982/devops-intern-final/actions/workflows/ci.yml)

- **Name:** Muhammad Owais
- **Submission date:** 2026-12-27
- **Repository:** https://github.com/Owais982/devops-intern-final
- **Image:** `ghcr.io/owais982/devops-intern-final`

A containerised NGINX web application taken from source control through CI, a
container registry, Nomad orchestration and Loki log aggregation.

## Architecture

```
 developer --git push--> GitHub repository
                               |
                               v
                GitHub Actions CI: lint > build > test > publish
                               |
                               v
        GitHub Container Registry (ghcr.io/owais982/devops-intern-final)
                               |
                               v
   Nomad job (docker driver) <--registers service--> Consul (HTTP check /healthz)
                               |
                  container stdout (NGINX access logs)
                               v
                  Promtail ---> Loki ---> Grafana (Explore, LogQL)
```

Each stage uses the output of the previous one: CI builds the image from `app/`,
publishes it to GHCR, the Nomad job pulls that exact tag, and Promtail ships the
logs of the running container to Loki.

## Prerequisites

| Tool | Version used |
| --- | --- |
| Windows with WSL 2 and Ubuntu | Ubuntu on WSL 2 |
| Docker Desktop | Docker 29.10.2 |
| Git | 2.52.0 |
| Nomad | 2.1.1 |
| Consul | 2.1.1 |
| ShellCheck | 0.11.0 |
| Hadolint (run as a container in CI) | v2.12.0 |

## Quick Start

From a clean clone to a running application (run in Ubuntu):

```bash
git clone https://github.com/Owais982/devops-intern-final.git
cd devops-intern-final
docker build --build-arg BUILD_SHA=$(git rev-parse --short HEAD) -t devops-intern-final:local app
docker run -d --name intern-app -p 8080:8080 devops-intern-final:local
sleep 3 && ./scripts/healthcheck.sh
```

Then, to run it under Nomad with logs in Loki (each of the first two needs its own terminal):

```bash
consul agent -dev
sudo nomad agent -dev -bind 0.0.0.0 -network-interface eth0
nomad job run nomad/nginx-app.nomad.hcl
docker compose -f monitoring/docker-compose.yaml up -d
```

Grafana is on http://localhost:3001 (user `admin`, password `admin` on a fresh volume).

## Task 1: Source control

- Public repository `devops-intern-final`, work done on `feature/*` branches.
- After the initial commit, changes were merged into `main` through pull requests (#1 scripts, #2 docker, #3 CI, #4 readme badge, #5 Nomad, #6 monitoring, #7 documentation, #8 this correction). Pull request #1 includes a written self-review.
- Conventional commit messages (`feat:`, `ci:`, `docs:`, `chore:`).
- `.gitignore` excludes editor metadata (`.idea/`, `.vscode/`), `.env` and logs. `.gitattributes` forces LF line endings for scripts and config files.
- Full commit history: https://github.com/Owais982/devops-intern-final/commits/main
- Release tag: `v1.0.0`

## Task 2: Linux scripting

Two scripts under `scripts/`. Both start with a shebang, use `set -euo pipefail`, pass ShellCheck with no output (exit code 0) and are committed as executable (mode `100755`). They use bash because `pipefail` is not part of plain POSIX `sh`.

    $ shellcheck scripts/*.sh
    $ echo $?
    0

    $ git ls-files --stage scripts
    100755 1a87d4c56bf8baa22d1f6ec5ce46626c2c9d1e5a 0       scripts/healthcheck.sh
    100755 45af625ea84462940637911040f7e561b2273e55 0       scripts/sysinfo.sh

`sysinfo.sh` reports user and effective UID, hostname, kernel, ISO-8601 date, disk, memory and Docker daemon status. Output of `./scripts/sysinfo.sh`:

    User: owais (effective UID: 1000)
    Hostname: DESKTOP-NRSAPSC
    Kernel: 6.18.58.1-microsoft-standard-WSL2
    Date: 2026-12-22T14:48:53+05:00
    Disk usage:
    Filesystem      Size  Used Avail Use% Mounted on
    /dev/sdf       1007G  2.2G  954G   1% /
    Memory usage:
                   total        used        free      shared  buff/cache   available
    Mem:           5.7Gi       1.4Gi       859Mi        50Mi       3.7Gi       4.4Gi
    Swap:          2.0Gi          0B       2.0Gi
    Docker daemon: running

`healthcheck.sh [URL]` defaults to `http://localhost:8080`, asserts HTTP 200 and exits non-zero otherwise.

    $ ./scripts/healthcheck.sh
    FAIL: http://localhost:8080 returned HTTP 000 (expected 200)
    $ echo $?
    1

    $ ./scripts/healthcheck.sh http://172.28.243.25:23668
    OK: http://172.28.243.25:23668 returned HTTP 200
    $ echo $?
    0

The first run failed because nothing was listening yet. The second ran against the container started by Nomad.

## Task 3: Containerisation

`app/Dockerfile` is based on the pinned tag `nginx:1.27-alpine-slim` (no `latest`). `app/nginx.conf` serves the page on port 8080 and returns 200 on `/healthz`. NGINX runs as the non-root `nginx` user, the image declares `EXPOSE 8080` and a `HEALTHCHECK`, and the `BUILD_SHA` build argument is written into the page and into the `X-Build-Sha` response header.

Build and run:

    docker build --build-arg BUILD_SHA=$(git rev-parse --short HEAD) -t devops-intern-final:local app
    docker run -d --name intern-app -p 8080:8080 devops-intern-final:local

Image size (`docker images`), well under the 60 MB limit:

    REPOSITORY            TAG       SIZE      IMAGE ID
    devops-intern-final   local     19.5MB    05e55ca95032

Container evidence (`docker ps`, `curl`, `whoami`):

    $ docker ps --filter name=intern-app
    CONTAINER ID   IMAGE                       STATUS                   PORTS
    caf82a640ffa   devops-intern-final:local   Up (healthy)             0.0.0.0:8080->8080/tcp

    $ curl -i http://localhost:8080/
    HTTP/1.1 200 OK
    Server: nginx
    Content-Type: text/html
    X-Build-Sha: a084fd7
    ...
      <h1>DevOps Intern Final Assessment</h1>
      <p>Name: Muhammad Owais</p>
      <p>Assessment date: 2026-12-20</p>
      <p>Build ID: a084fd7</p>

    $ curl -i http://localhost:8080/healthz
    HTTP/1.1 200 OK
    Content-Type: text/plain
    X-Build-Sha: a084fd7

    ok

    $ docker exec intern-app whoami
    nginx

The container runs as the non-root `nginx` user, `/healthz` returns 200 and the build ID from the build argument appears in both the page and the response header. The `HEALTHCHECK` in the Dockerfile marks the container `healthy` after about 30 seconds.

## Task 4: Continuous integration

`.github/workflows/ci.yml` runs on every push and pull request to `main`. The four jobs run in order (`needs:`), so each one consumes the output of the previous one:

| Job | What it does |
| --- | --- |
| `lint` | ShellCheck on `scripts/*.sh` and Hadolint (v2.12.0, run as a container) on `app/Dockerfile` |
| `build` | Builds the image with `BUILD_SHA=${{ github.sha }}` and passes it on as an artifact, so the same image is tested and published |
| `test` | Loads that image, starts the container, waits until `/healthz` answers, then runs `scripts/healthcheck.sh`. If the endpoint does not return 200 the script exits non-zero, the job fails and `publish` never runs |
| `publish` | Only on a push to `main`: pushes the image to `ghcr.io` tagged with the commit SHA and with `latest` |

Security choices:

- Third-party actions are pinned to a major version (`actions/checkout@v4`, `actions/upload-artifact@v4`, `actions/download-artifact@v4`, `docker/login-action@v3`).
- The workflow-level `GITHUB_TOKEN` permission is `contents: read`. Only the `publish` job gets `packages: write`.
- The registry login uses the automatic `GITHUB_TOKEN`. There are no long-lived credentials in the repository.

Evidence:

- Pull request #3 (the workflow itself): `lint`, `build` and `test` all succeeded, and `publish` was skipped as intended on a pull request.
- After the merge, the run on `main` (CI #2) completed successfully with all four jobs, including `publish`.
- All runs: https://github.com/Owais982/devops-intern-final/actions
- The published package is public and has one tag per commit pushed to main plus `latest`. The version deployed by Nomad is `c38133410b3e6eca1b761cc7c21ba16d637ad5e4`:

      docker pull ghcr.io/owais982/devops-intern-final:latest

The CI status badge is at the top of this README.

CI run on main, all four jobs green:

![CI run](docs/screenshots/ci-green.png)

Published package in GHCR (public):

![GHCR package](docs/screenshots/ghcr-package.png)

## Task 5: Orchestration with Nomad

`nomad/nginx-app.nomad.hcl` deploys the image that CI published.

| Requirement | How the job does it |
| --- | --- |
| `type = "service"`, one group, one task, docker driver | `job "nginx-app"`, group `web`, task `nginx` |
| Image from GHCR, tag as an HCL variable | `image = "ghcr.io/owais982/devops-intern-final:${var.image_tag}"`, variable `image_tag` defaults to the commit SHA published by CI |
| 100 MHz CPU, 64 MB memory | `resources { cpu = 100  memory = 64 }` (no deviation) |
| Dynamic named port | `port "http" { to = 8080 }`, Nomad picks the host port |
| Consul service with HTTP check | `service "nginx-app"`, check `GET /healthz`, interval 10s, timeout 2s |
| Rolling update | `update { max_parallel = 1  min_healthy_time = "10s"  healthy_deadline = "2m"  auto_revert = true }` |
| Restart and reschedule | `restart` (3 attempts in 5 minutes, then fail), `reschedule` with exponential delay |

Nomad and Consul ran locally as dev agents (Nomad 2.1.1, Consul 2.1.1):

    consul agent -dev
    sudo nomad agent -dev -bind 0.0.0.0 -network-interface eth0

Validate:

    $ nomad job validate nomad/nginx-app.nomad.hcl
    Job Warnings:
    1 warning:
    
    * group "web" defines services, but neither the group nor any of its tasks have shutdown_delay set
    
    Job validation successful

Plan:

    $ nomad job plan nomad/nginx-app.nomad.hcl
    Job: "nginx-app"
    Task Group: "web" (1 ignore)
      Task: "nginx"
    
    Scheduler dry-run:
    - All tasks successfully allocated.
    
    Job Warnings:
    1 warning:
    
    * group "web" defines services, but neither the group nor any of its tasks have shutdown_delay set
    
    Job Modify Index: 12
    To submit the job with version verification run:
    
    nomad job run -check-index 12 nomad/nginx-app.nomad.hcl
    
    When running the job with the check-index flag, the job will only be run if the
    job modify index given matches the server-side version. If the index has
    changed, another user has modified the job and the plan's results are
    potentially invalid.

Status (allocation running, deployment successful, 1 healthy):

    $ nomad job status nginx-app
    ID            = nginx-app
    Name          = nginx-app
    Submit Date   = 2026-12-22T14:14:25+05:00
    Type          = service
    Priority      = 50
    Datacenters   = dc1
    Namespace     = default
    Node Pool     = default
    Status        = running
    Periodic      = false
    Parameterized = false
    
    Summary
    Task Group  Queued  Starting  Running  Failed  Complete  Lost  Unknown
    web         0       0         1        0       0         0     0
    
    Latest Deployment
    ID          = 3d2b9ee1
    Status      = successful
    Description = Deployment completed successfully
    
    Deployed
    Task Group  Auto Revert  Desired  Placed  Healthy  Unhealthy  Progress Deadline
    web         true         1        1       1        0          2026-12-22T14:24:53+05:00
    
    Allocations
    ID        Node ID   Task Group  Version  Desired  Status   Created    Modified
    41daf35a  9539be57  web         0        run      running  54m6s ago  53m37s ago
    
    
    ==> View job details and metrics in the Web UI: http://127.0.0.1:4646/ui/jobs/nginx-app@default

Run (first deployment, output captured at submit time):

    $ nomad job run nomad/nginx-app.nomad.hcl
    ==> 2026-12-22T14:14:25+05:00: Monitoring evaluation "e93e583d"
        2026-12-22T14:14:25+05:00: Evaluation triggered by job "nginx-app"
        2026-12-22T14:14:25+05:00: Evaluation within deployment: "3d2b9ee1"
        2026-12-22T14:14:25+05:00: Allocation "41daf35a" created: node "9539be57", group "web"
        2026-12-22T14:14:25+05:00: Evaluation status changed: "pending" -> "complete"
    ==> 2026-12-22T14:14:25+05:00: Evaluation "e93e583d" finished with status "complete"
    ==> 2026-12-22T14:14:25+05:00: Monitoring deployment "3d2b9ee1"
      ✓ Deployment "3d2b9ee1" successful

Dynamic port, Consul registration and health check:

    $ nomad alloc status 41daf35a | grep -A3 "Allocation Addresses"
    Allocation Addresses:
    Label  Dynamic  Address
    *http  yes      172.28.243.25:23668 -> 8080

The Consul health API (`/v1/health/service/nginx-app?passing`) listed the service `nginx-app` with the check `service: "nginx-app" check` in status `passing`, with the output `HTTP GET http://172.28.243.25:31086/healthz: 200 OK Output: ok` (this was captured on the first run, when Nomad had assigned port 31086; after restarting Docker Desktop the job got port 23668).

The application responds on the Nomad-assigned port, and the build ID is the commit SHA published by CI:

    $ ./scripts/healthcheck.sh http://172.28.243.25:23668
    OK: http://172.28.243.25:23668 returned HTTP 200

    $ curl -i http://172.28.243.25:31086/healthz
    HTTP/1.1 200 OK
    X-Build-Sha: c38133410b3e6eca1b761cc7c21ba16d637ad5e4

    ok

The `shutdown_delay` warning in the output is a known suggestion that I did not apply (see Known Limitations).

Nomad UI, job running and healthy:

![Nomad job](docs/screenshots/nomad-job.png)

Consul UI, service registered with a passing check:

![Consul service](docs/screenshots/consul-service.png)

## Task 6: Log aggregation with Grafana Loki

The stack lives in `monitoring/`: `docker-compose.yaml` (Loki 3.5.0, Promtail 3.5.0, Grafana 12.0.0, all pinned), `loki-config.yaml` and `promtail-config.yaml`. Both config files are committed and mounted read-only, so nothing is a default pulled at runtime. Full notes: [monitoring/loki_setup.md](monitoring/loki_setup.md).

Start and check:

    docker compose -f monitoring/docker-compose.yaml up -d
    curl -s http://localhost:3100/ready
    ready

Promtail finds the container that Nomad started (`nginx-<allocation id>`) through the Docker socket and attaches these labels: `job`, `service`, `container` and `nomad_alloc_id`.

I requested two missing paths on purpose (`/does-not-exist` and `/missing-page`), which gave HTTP 404, and then queried Loki through its API:

    $ curl -s -G "http://localhost:3100/loki/api/v1/query_range" --data-urlencode 'query={job="nginx-app"} |= " 404 "'

The result contained exactly the two 404 access-log lines with their labels:

    {"container":"nginx-41daf35a-f8a1-bfef-41fa-85e820f550a3","job":"nginx-app","nomad_alloc_id":"41daf35a-f8a1-bfef-41fa-85e820f550a3","service":"nginx-app"}
    172.17.0.1 - - [22/Dec/2026:09:20:19 +0000] "GET /missing-page HTTP/1.1" 404 146 "-" "curl/8.18.0"
    172.17.0.1 - - [22/Dec/2026:09:20:10 +0000] "GET /does-not-exist HTTP/1.1" 404 146 "-" "curl/8.18.0"

The same LogQL query in Grafana Explore (data source Loki at `http://loki:3100`, Grafana on port 3001):

    {job="nginx-app"} |= " 404 "

![Grafana Explore showing the 404 lines](docs/screenshots/grafana-explore.jpg)

## Troubleshooting

Problems I actually hit and how I fixed them:

1. **`env: 'bash\r': No such file or directory` when running `healthcheck.sh`.** Windows Git had checked the scripts out with CRLF line endings. I removed the carriage returns with `sed -i 's/\r$//' scripts/*.sh` and added a `.gitattributes` file (`*.sh text eol=lf`, plus Dockerfile and config files) so the files always use LF.
2. **`docker: command not found` inside Ubuntu.** Docker Desktop's WSL integration was off. I enabled it under Settings, Resources, WSL integration for Ubuntu, then reopened the Ubuntu window.
3. **Grafana did not start: `ports are not available: exposing port TCP 0.0.0.0:3000`.** Another program on the host used port 3000. I changed the mapping to `3001:3000` and ran `docker compose up -d` again.
4. **`git push` from Ubuntu asked for a username and failed with "Password authentication is not supported".** Git inside WSL was not signed in to GitHub. I pushed from Windows PowerShell, which was already authenticated. The repository is shared between both.
5. **After restarting Docker Desktop, every container was `Exited (255)` and Nomad and Consul had stopped.** Nomad dev mode keeps no state, so I restarted Consul and Nomad, submitted the job again (new allocation and a new dynamic port) and ran `docker compose up -d` again.
6. **Grafana login failed after the restart.** The admin password had been changed earlier and stored in the Grafana volume. I reset it with `docker exec -it monitoring-grafana-1 grafana cli admin reset-admin-password <new password>`.

## Known Limitations

This is a learning setup, not a production system.

- Nomad and Consul run in single-node development mode: no clustering, no ACLs, no TLS and no persistent state.
- The Nomad job's default `image_tag` is hard-coded to a CI commit SHA. A real pipeline would pass the new tag automatically after each publish. Nothing deploys to Nomad from CI yet.
- `shutdown_delay` is not set, so Nomad warns that Consul may still route traffic to a task while it stops.
- Promtail is deprecated in favour of Grafana Alloy. I used Promtail because the task asks for `promtail-config.yaml`. I would migrate to Alloy.
- Promtail has read access to the Docker socket, which is a security risk. A production setup would restrict it.
- Grafana uses the default admin account on a fresh volume, and Loki has authentication turned off.
- Only NGINX access and error logs are collected, with no metrics or alerts.
- The Nomad job uses a public image from GHCR. A private registry would need credentials in the job.
- I did not attempt an optional extension.

With more time I would add an automated deploy job, Alloy, metrics with Prometheus and alerting.
