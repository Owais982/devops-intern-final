# Loki log aggregation

## How I started the stack

The stack (Loki, Promtail, Grafana) runs from `monitoring/docker-compose.yaml`
with pinned image versions. Nomad and Consul were already running locally.

    docker compose -f monitoring/docker-compose.yaml up -d
    docker compose -f monitoring/docker-compose.yaml ps
    curl -s http://localhost:3100/ready

Loki prints `ready` about 15 to 30 seconds after it starts.
Grafana is published on host port 3001 (see Problems below).

## Configuration

- `loki-config.yaml`: single-node Loki with filesystem storage and the tsdb v13 schema.
- `promtail-config.yaml`: Promtail discovers containers through the Docker socket
  and keeps only the ones Nomad names `nginx-<allocation id>`.
- Both files are mounted read-only into the containers, so nothing is a default pulled at runtime.

## Labels applied

| Label | Value |
| --- | --- |
| job | nginx-app |
| service | nginx-app |
| container | nginx-<allocation id> |
| nomad_alloc_id | the Nomad allocation ID |

## LogQL queries

Grafana data source: Loki at `http://loki:3100`. Explore, time range Last 15 minutes.

All logs of the app:

    {job="nginx-app"}

Only the 404 responses, after deliberately requesting `/does-not-exist` and `/missing-page`:

    {job="nginx-app"} |= " 404 "

## Results

The second query returned exactly the two 404 lines, both with the labels
`container`, `job`, `service` and `nomad_alloc_id`:

    GET /missing-page HTTP/1.1" 404 146
    GET /does-not-exist HTTP/1.1" 404 146

I confirmed the same through the Loki HTTP API:

    curl -s -G "http://localhost:3100/loki/api/v1/query_range" \
      --data-urlencode 'query={job="nginx-app"} |= " 404 "'

Screenshot: ![Grafana Explore](../docs/screenshots/grafana-explore.jpg)

## Problems and how I fixed them

1. Grafana failed to start: `ports are not available: exposing port TCP 0.0.0.0:3000`.
   Something on my machine already used port 3000. I changed the mapping to
   `3001:3000` in the Compose file and ran `up -d` again.
2. After restarting Docker Desktop, all containers were `Exited (255)` and Nomad
   and Consul had stopped. I restarted Consul and Nomad, submitted the job again
   (new allocation and port) and ran `docker compose up -d` again.
3. Grafana rejected the login after the restart because the admin password had
   been changed earlier and stored in the Grafana volume. I reset it with
   `grafana cli admin reset-admin-password` inside the container.
4. Loki answered `Ingester not ready` for the first seconds after starting.
   Waiting about 30 seconds fixed it.
