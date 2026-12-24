# Control Project

![Control Project — AWS infrastructure and monitoring lab](docs/assets/control-hero.svg)

[![Local web lab smoke test](https://github.com/DanielP33/Control-Project/actions/workflows/local-smoke.yml/badge.svg?branch=main&event=push)](https://github.com/DanielP33/Control-Project/actions/workflows/local-smoke.yml)

**A mixed Linux/Windows infrastructure lab on AWS, with a modern, locally runnable Nginx HTTP and Apache HTTPS showcase.**

[Architecture](#architecture) · [Quick start](#quick-start) · [Verification](#verification) · [Historical notes](docs/implementation-notes.md)

## A 30-second overview

The original 2024 systems administration exercise explored how to administer and monitor a small fleet of Linux and Windows hosts, restrict management access, and serve web content over HTTP and HTTPS.

This repository separates that **historical manually configured AWS case study** from **reproducible local web-service demos**. You can try the two web servers without creating cloud resources or opening a monitoring account.

| Cloud &amp; systems | Administration &amp; monitoring | Reproducible local demo |
| --- | --- | --- |
| One AWS Availability Zone; Ubuntu, Debian, Red Hat and Windows roles | SSH, RDP, Wazuh manager and host-agent monitoring goals | Nginx HTTP and Apache HTTPS in separate Docker Compose projects |
| Historical manual setup | Documented intent and configuration scope | Loopback-only ports, generated development TLS, automated smoke checks |

**Verified local baseline:** Both running containers passed the HTTP and certificate-verified HTTPS smoke checks on a GitHub-hosted Ubuntu runner. [View the recorded CI run](https://github.com/DanielP33/Control-Project/actions/runs/51594669856). The original AWS/Windows/monitoring infrastructure has not been redeployed or verified here.

## Architecture

![Conceptual AWS lab topology showing the administrator, Ubuntu control center, Debian Nginx, Red Hat Apache, Windows Server IIS and Windows 11 roles](docs/assets/control-topology.svg)

The diagram illustrates the historical roles and documented management paths, not a reconstruction of actual network addresses, routing tables, ACLs or telemetry flows. Direct operator SSH to both Linux web hosts was also documented.

| Host | Original AWS size | Purpose |
| --- | --- | --- |
| Ubuntu control center | m5.large | Central administration and Wazuh manager |
| Debian Linux | t2.micro | Dockerized Nginx HTTP server |
| Red Hat Linux | t2.micro | Dockerized Apache HTTPS server |
| Windows Server 2022 | c5.large | IIS and TLS configuration, host monitoring |
| Windows 11 | c5.large | RDP-accessible client workstation |

### What the original lab aimed to demonstrate

- Restrict administrator SSH/RDP access instead of opening management ports to the Internet.
- Manage Linux systems from a single control host and Windows systems using RDP.
- Explore Wazuh host monitoring; the original notes also identify New Relic, UptimeRobot, PagerDuty and Splunk as tools for monitoring, alerting and log analysis.
- Compare Linux-based HTTP/HTTPS services with Windows IIS and understand certificate handling.

The original notes list security-group rules but do not include a complete network inventory, alert configuration, or monitoring results. See the [sanitized implementation notes](docs/implementation-notes.md) for what was manually configured and how the lab's security choices could be improved.

## Quick start

No AWS account is required. Install Docker Engine (or Docker Desktop) with **Compose v2**, OpenSSL 1.1.1+ and curl. These commands use Bash from the repository root (e.g. Linux, macOS or WSL with Docker integration).

Both services only bind to the local machine by default. Ensure ports **8080** and **8443** are free.

| Endpoint | Service | Access |
| --- | --- | --- |
| [http://127.0.0.1:8080/](http://127.0.0.1:8080/) | Nginx HTTP | Loopback; no certificate needed |
| [https://localhost:8443/](https://localhost:8443/) | Apache HTTPS | Loopback; locally generated development TLS certificate |

The images constrain the major/minor family, but the tags are not immutable digests; this is a learning lab, not a supply-chain-pinned deployment.

### 1 · Nginx over HTTP

```sh
docker compose -f Debian/Nginx/docker-compose.yaml config
docker compose -f Debian/Nginx/docker-compose.yaml up -d
curl --fail --noproxy '*' http://127.0.0.1:8080/
```

Expect a page containing `Control Project | Nginx HTTP`.

### 2 · Apache over HTTPS

Generate a fresh short-lived certificate for localhost. The script refuses to overwrite an existing TLS directory.

```sh
bash RedHat/apache/generate-tls.sh
docker compose -f RedHat/apache/docker-compose.yaml config
docker compose -f RedHat/apache/docker-compose.yaml up -d --build
curl --fail --noproxy '*' --cacert RedHat/apache/tls/server.crt https://localhost:8443/
```

Expect a page containing `Control Project | Apache HTTPS`. The client checks the certificate using the supplied development certificate rather than disabling TLS verification. The private key is generated locally, ignored by Git and mounted at runtime; it is never needed during the image build. A browser may warn because the certificate is self-signed; do not install it as a system-wide trust anchor.

On systems enforcing SELinux, bind mounts may need the appropriate container file labels. Keep SELinux enabled and follow the platform's container-volume guidance if a local permission error occurs.

### 3 · Verify and tear down

```sh
bash scripts/verify-local.sh

docker compose -f RedHat/apache/docker-compose.yaml down
docker compose -f Debian/Nginx/docker-compose.yaml down
```

The smoke check tests both response markers and validates Apache's localhost certificate without `curl -k`. It bypasses inherited HTTP(S) proxies for these loopback services and retries transient transport or startup handshake errors up to six attempts; HTTP status and TLS certificate errors fail immediately. The teardown commands target two separate Compose projects. The Apache development certificate remains in `RedHat/apache/tls/` for reuse; to regenerate it, stop the demo and intentionally remove that generated directory first. Never reuse this key for a real deployment.

## Verification

The [local web lab workflow](.github/workflows/local-smoke.yml) runs for pull requests, pushes to `main`, and manual dispatch on a standard GitHub-hosted Ubuntu runner for a bounded, isolated test:

| Check | What the workflow tests |
| --- | --- |
| Syntax and configuration | Both Bash scripts parse; Compose configurations resolve. |
| Certificate safety | Generation, matching key/certificate, key permissions, no overwrite, missing input, and cleanup after failure or interruption. |
| Live HTTP | Nginx starts in a container and returns the expected page. |
| Live HTTPS | Apache starts separately, supports TLS 1.2/1.3, verifies its localhost certificate, and rejects wrong trust/hostname. |
| Negative paths | Wrong HTTP body and unavailable HTTPS must fail; transport/handshake retry and proxy behavior are exercised deterministically and against the live demos. |
| Isolation | Loopback port bindings, read-only mounts, no generated TLS files in the image, separate networks, and each project stopping/restarting without disrupting the other. |
| Cleanup | Both Compose projects are stopped; the workflow always attempts cleanup. |

[Recorded passing initial smoke run →](https://github.com/DanielP33/Control-Project/actions/runs/51594669856) · [Passing extended regression →](https://github.com/DanielP33/Control-Project/actions/runs/51604009439) · [Current `main` checks →](https://github.com/DanielP33/Control-Project/actions/workflows/local-smoke.yml?query=branch%3Amain)

The extended regression scripts use temporary test fixtures and deliberately stop/restart the two demo projects on an isolated Linux CI runner. For ordinary local verification, use `bash scripts/verify-local.sh`.

Full AWS provisioning, Windows administration and vendor monitoring integrations are intentionally outside this automated test. The tested web-service endpoints bind only to loopback; no AWS accounts or external monitoring services are used by the local smoke workflow.

## Repository layout

| Path | What it contains |
| --- | --- |
| [Debian/Nginx](Debian/Nginx/) | Local Nginx HTTP Compose example and test page |
| [RedHat/apache](RedHat/apache/) | Local Apache HTTPS image, Compose example and certificate-generation script |
| [docs/implementation-notes.md](docs/implementation-notes.md) | Sanitized historical AWS and monitoring notes |
| [scripts/verify-local.sh](scripts/verify-local.sh) | HTTP and certificate-verified HTTPS smoke check |
| [scripts/regression-preflight.sh](scripts/regression-preflight.sh), [scripts/regression-running.sh](scripts/regression-running.sh) | Isolated negative-path, TLS, transport and live container regression checks |
| [.github/workflows/local-smoke.yml](.github/workflows/local-smoke.yml) | Automated local container verification |

## Security and production boundaries

- The original exercise recorded historical instance sizes and remote-management rules; it is not a recipe to deploy those exact cloud resources again.
- Prefer temporary credentials, narrowly scoped IAM/security groups, a VPN or managed connection such as AWS Systems Manager where appropriate, and restrict outbound traffic based on actual service requirements.
- The original lab used self-signed certificates for teaching. Production services require a proper certificate lifecycle, trusted identities, patching, monitoring and recovery procedures.
- Never commit SSH keys, private certificates, vendor API keys, passwords or account identifiers. The current lab files intentionally use locally generated certificates and no embedded credentials. Existing Git history has not been rewritten; rotate any credential if it was ever real.
- The cloud services and Windows configuration are documented historically; there is no Terraform, CloudFormation, complete AWS deployment script or currently verified live AWS environment in this repository.
