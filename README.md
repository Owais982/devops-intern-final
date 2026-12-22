# DevOps Intern Final Assessment

[![CI](https://github.com/Owais982/devops-intern-final/actions/workflows/ci.yml/badge.svg)](https://github.com/Owais982/devops-intern-final/actions/workflows/ci.yml)

- **Name:** Muhammad Owais
- **Submission date:** 2026-12-22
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
./scripts/healthcheck.sh
```

Then, to run it under Nomad with logs in Loki (each of the first two needs its own terminal):

```bash
consul agent -dev
sudo nomad agent -dev -bind 0.0.0.0 -network-interface eth0
nomad job run nomad/nginx-app.nomad.hcl
docker compose -f monitoring/docker-compose.yaml up -d
```

Grafana is on http://localhost:3001 (user `admin`, password `admin` on a fresh volume).
