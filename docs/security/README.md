# SmartBooking — Security Architecture

## 1. Overview

SmartBooking implements a defense-in-depth security approach to protect its application, container infrastructure, network communications and persistent data.

The security strategy covers image security, runtime hardening, network segmentation, secrets management and disaster recovery.

## 2. Image Security

Docker Scout was used to identify vulnerabilities in the application, Nginx and Redis container images.

The remediation process included:

- Updating base images.
- Upgrading vulnerable operating system packages.
- Migrating the Python application to an Alpine-based image.
- Reducing image size and unnecessary dependencies.
- Performing vulnerability scans before and after remediation.

### Vulnerability Results

| Severity | Before | After |
|---|---:|---:|
| Critical | 34 | 0 |
| High | 117 | 2 |
| Total | 151 | 2 |

The remediation process achieved a 98.7% reduction in detected Critical and High vulnerabilities.

Detailed scan reports are available in this directory.

## 3. Runtime Hardening

The following security controls were implemented:

- Non-root application and Nginx processes.
- Restricted Linux capabilities.
- Read-only container root filesystems.
- Temporary writable directories using tmpfs.
- Prevention of privilege escalation using no-new-privileges.
- CPU, memory and process limits.
- Container health checks.

Redis retains only the startup capabilities required to initialize its environment before running the database process as a non-root user.

## 4. Network Security

The application uses two separate Docker networks:

- **Frontend network:** communication between Nginx and Flask application containers.
- **Backend network:** internal communication between Flask and Redis.

Redis and Flask ports are not published to the host. External application access is provided exclusively through Nginx.

During local testing, Nginx is accessible through localhost on port 9000.

## 5. Secrets Management

Sensitive credentials are provided through Docker Compose secrets:

- Redis authentication password.
- Flask session signing key.
- Administrator password.

Secrets are mounted under `/run/secrets/` rather than embedded in container images or committed to the Git repository.

The secrets directory is excluded from version control.

## 6. Resource Protection

Container resource limits reduce the risk of uncontrolled resource consumption.

| Service | CPU Limit | Memory Limit | PID Limit |
|---|---:|---:|---:|
| Nginx | 0.5 | 128 MB | 64 |
| Flask (per replica) | 0.5 | 256 MB | 64 |
| Redis | 0.5 | 256 MB | 64 |

## 7. Data Protection and Disaster Recovery

Redis data is stored in a persistent Docker volume using Append-Only File persistence.

Backup and restoration procedures include:

- Consistent offline backups.
- Compressed backup archives.
- SHA-256 integrity verification.
- Automated Bash backup and restoration scripts.
- Protection against overwriting existing volumes.
- Recovery validation using an isolated Redis container.

Recovery testing successfully restored 17 Redis keys, including five reservation records.

## 8. Security Validation

The implemented security controls were validated through:

- Container vulnerability scanning.
- User and process privilege inspection.
- Linux capability inspection.
- Read-only filesystem testing.
- Network isolation testing.
- Redis authentication testing.
- Application load balancing testing.
- Backup and restoration testing.

## 9. Known Limitations and Future Improvements

SmartBooking is a laboratory and portfolio project rather than a production-ready reservation platform.

The following improvements remain planned:

- HTTPS and TLS certificate management.
- Encrypted and off-site backups.
- Automated vulnerability scanning through CI/CD.
- Docker Swarm encrypted overlay networks.
- Docker Swarm secrets management.
- Centralized monitoring and logging.
- Redis high availability.
- Remediation of remaining High-severity vulnerabilities.

## 10. Security Tools

- Docker Scout
- Docker Engine
- Docker Compose
- Linux security mechanisms
- Bash
- SHA-256
- Git and GitHub
