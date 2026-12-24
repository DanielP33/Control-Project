# Control Project — AWS infrastructure and monitoring lab

A hands-on systems administration lab from 2024: a central Ubuntu management VM, Linux web servers, a Windows Server IIS host, and a Windows workstation in one AWS Availability Zone. The exercise explored remote administration, network access controls, host monitoring and HTTP/HTTPS services across Linux and Windows.

> **Scope:** This is a historical lab and a case study, not a fully provisioned infrastructure-as-code project or a production design. The checked-in Nginx and Apache examples can be run locally with Docker Compose; provisioning and configuring the AWS hosts, Windows systems, and monitoring services were manual parts of the original exercise.

## Architecture

```mermaid
flowchart LR
    O[Administrator workstation]
    subgraph AWS["AWS • historical single-AZ lab"]
        C["Ubuntu control center<br/>SSH / RDP • Wazuh manager"]
        D["Debian Linux<br/>Nginx • HTTP"]
        R["Red Hat Linux<br/>Apache • HTTPS"]
        W["Windows Server 2022<br/>IIS • HTTP / HTTPS"]
        A["Windows 11 client"]

        C -->|SSH| D
        C -->|SSH| R
        D -. Host monitoring .-> C
        R -. Host monitoring .-> C
        W -. Host monitoring .-> C
    end
    O -->|SSH / RDP| C
    O -->|SSH| D
    O -->|SSH| R
    O -->|RDP| W
    O -->|RDP| A
```

This is a conceptual view of the roles and documented administration routes; it is not a reconstruction of actual addresses, network ACLs, routes or telemetry flows.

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

The original notes list security-group rules but do not include a complete network inventory, alert configuration, or monitoring results. See [sanitized historical implementation notes](docs/implementation-notes.md) for what was manually configured and how the lab's security choices could be improved.

## Repository layout

| Path | What it contains |
| --- | --- |
| [Debian/Nginx](Debian/Nginx/) | Local Nginx HTTP Compose example and test page |
| [RedHat/apache](RedHat/apache/) | Local Apache HTTPS image, Compose example and a script for generating an isolated development certificate |
| [docs/implementation-notes.md](docs/implementation-notes.md) | Sanitized historical AWS and monitoring notes |
| [scripts/verify-local.sh](scripts/verify-local.sh) | HTTP and certificate-verified HTTPS smoke check for the local examples |

## Try the web services locally

No AWS account is required. Install Docker Engine (or Docker Desktop) with **Compose v2**, OpenSSL 1.1.1+ and curl. These commands use Bash from the repository root (e.g. Linux, macOS or WSL with Docker integration).

Both services only bind to the local machine by default, on ports **8080** and **8443**. Ensure those ports are free before starting. The container image tags constrain the major/minor family, but are not immutable digests; this is a learning lab, not a supply-chain-pinned deployment.

### 1. Nginx over HTTP

```sh
docker compose -f Debian/Nginx/docker-compose.yaml config
docker compose -f Debian/Nginx/docker-compose.yaml up -d
curl --fail http://127.0.0.1:8080/
```

Expect a page containing `Control Project | Nginx HTTP`.

### 2. Apache over HTTPS

Generate a fresh short-lived certificate for localhost. The script refuses to overwrite an existing TLS directory.

```sh
bash RedHat/apache/generate-tls.sh
docker compose -f RedHat/apache/docker-compose.yaml config
docker compose -f RedHat/apache/docker-compose.yaml up -d --build
curl --fail --cacert RedHat/apache/tls/server.crt https://localhost:8443/
```

Expect a page containing `Control Project | Apache HTTPS`. The client checks the certificate using the supplied development certificate rather than disabling TLS verification. This private key is generated locally, ignored by Git and mounted at runtime; it is never needed during the image build. A browser may warn because the certificate is self-signed; do not install it as a system-wide trust anchor.

On systems enforcing SELinux, bind mounts may need the appropriate container file labels. Keep SELinux enabled and follow the platform's container-volume guidance if a local permission error occurs.

### 3. Verify both services

```sh
bash scripts/verify-local.sh
```

The smoke check tests both response markers and validates Apache's localhost certificate without `curl -k`.

### 4. Tear down

```sh
docker compose -f RedHat/apache/docker-compose.yaml down
docker compose -f Debian/Nginx/docker-compose.yaml down
```

These commands target the two separate Compose projects. The Apache development certificate remains in `RedHat/apache/tls/` for reuse; if you need to regenerate it, stop the demo and intentionally remove that generated directory first. Never reuse this key for a real deployment.

## Security and production boundaries

- The original exercise recorded historical instance sizes and remote-management rules; it is not a recipe to deploy those exact cloud resources again.
- Prefer temporary credentials, narrowly scoped IAM/security groups, a VPN or managed connection such as AWS Systems Manager where appropriate, and restrict outbound traffic based on actual service requirements.
- The original lab used self-signed certificates for teaching. Production services require a proper certificate lifecycle, trusted identities, patching, monitoring and recovery procedures.
- Never commit SSH keys, private certificates, vendor API keys, passwords or account identifiers. The current lab files intentionally use locally generated certificates and no embedded credentials. Existing Git history has not been rewritten; rotate any credential if it was ever real.
- The cloud services and Windows configuration are documented historically; there is no Terraform, CloudFormation, complete AWS deployment script or currently verified live AWS environment in this repository.

## Validation

The local smoke check is provided so readers can verify the running demos themselves. Deploying a complete AWS environment, configuring proprietary monitoring accounts, and exercising a Windows desktop are intentionally out of scope for this repository.
