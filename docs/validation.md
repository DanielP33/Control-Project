# Developer validation

Run local commands from the repository root.

## Verification

The [local web lab workflow](../.github/workflows/local-smoke.yml) runs for pull requests, pushes to `main`, and manual dispatch on a standard GitHub-hosted Ubuntu runner for a bounded, isolated test:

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
