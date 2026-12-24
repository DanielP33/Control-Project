# Historical implementation notes (2024)

These sanitized notes preserve the scope of the original manually configured AWS systems administration exercise. They are a case study, not a version-specific installation manual. Real addresses, identifiers and credential examples have been omitted. Do not copy historical commands to a live system.

## Control center — Ubuntu

- Updated the operating system and configured an identifiable hostname.
- Used SSH to administer the Debian and Red Hat hosts from the control host.
- Installed XFCE and XRDP for a lightweight graphical management session.
- Installed Wazuh Manager and used its guided instructions to enroll Linux and Windows agents.
- Explored vendor-managed infrastructure monitoring, with New Relic, UptimeRobot, PagerDuty and Splunk listed in the original notes.

The original design described SSH and RDP from the operator's trusted address only. All outbound traffic was permitted for the exercise. For a repeat implementation, use a managed connection or private administration path when feasible; avoid transferring long-lived private keys to a shared control host. Restrict outbound access once dependencies are understood. Prefer vendor-provided installation instructions, inspect installers before executing, and supply enrollment credentials securely at runtime rather than storing them in a repository or command history.

## Debian Linux — web server

- Applied system updates, set a hostname and installed the Wazuh agent using manager-generated instructions.
- Installed Docker and Compose, then configured Nginx for HTTP.
- The original rules documented SSH from the operator and control host. No complete public web ingress or routing configuration was recorded.

The updated standalone local example lives in `Debian/Nginx/`; it does not depend on AWS, any historical private address, or a monitoring account.

## Red Hat Linux — HTTPS web server

- Applied system updates, set a hostname and configured a Wazuh agent.
- Installed Docker and created an Apache HTTPS example with a self-signed certificate.
- The original rules documented SSH from the operator and control host.

The updated local example lives in `RedHat/apache/`. It generates a new development TLS certificate outside the image and does not check in a private key, certificate or certificate request. For a public service, use a trusted certificate and managed renewal instead.

## Windows Server 2022 — IIS

- Set up a local administrator password without embedding it in public documentation.
- Installed IIS using Server Manager and added an HTTPS binding with a self-signed certificate generated through IIS Manager.
- Enrolled the Wazuh Windows agent using the manager's guided setup.
- The original security-group notes limited RDP to the operator.

IIS configuration and Wazuh deployment were manual. No Windows provisioning script or IIS export was checked in, so these steps are documented as historical outcomes rather than a reproducible installation. Modern implementations should apply secure local credential handling, restrict RDP to a trusted management path, and use approved endpoint management.

## Windows 11 — client

The workstation was an additional RDP-managed node in the lab. No further software or monitoring-agent configuration was recorded.

## Monitoring and security

The source notes describe Wazuh Manager/agents, New Relic guided installation, UptimeRobot, PagerDuty and Splunk. This establishes the intended monitoring and alerting scope, not a validated integration across every host. No saved alert policies, dashboards, logs or metrics prove current behavior.

For future lab documentation, record expected test cases (authorized and denied ingress, health checks, agent enrollment, synthetic alert and recovery), the results and any relevant sanitized screenshots. Confirm scope and costs before deploying new cloud infrastructure or enrolling vendor services.
