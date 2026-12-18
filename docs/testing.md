SmartBooking — Technical Testing and Validation
1. Scope
- Environment: local Docker Compose on Windows (Docker Desktop and Git Bash).
- Assessment date: December 17, 2026.
- Components: Nginx reverse proxy, three Flask/Gunicorn replicas and Redis.
- Objective: validate functionality, resilience, security, persistence and recovery before distributed deployment on Azure.
2. Test summary
ID	Test	Result	Evidence / observation
FUN-01	Create reservation	Passed	Reservation records created in Redis.
FUN-02	Reject overlapping workshop reservation	Passed	Sequential availability test: one unit available before booking, zero afterward.
FUN-03	Adjacent reservation slot	Passed	Adjacent 17:00 slot remained available after a 15:00–17:00 reservation.
FUN-04	Admin authentication and dashboard	Reported passed	Operator confirmed successful login and dashboard access.
FUN-05	Concurrent booking race	Pending	Simultaneous requests have not been conclusively validated.
RES-01	Load balancing	Passed	30 requests distributed evenly across three Flask replicas.
RES-02	Stop one Flask replica	Passed	After convergence, 30 requests distributed evenly across two remaining replicas.
RES-03	Restart Flask replica	Passed	After convergence, 30 requests distributed evenly across three replicas.
NET-01	Nginx to Flask connectivity	Passed	HTTP health endpoint reachable.
NET-02	Flask to Redis connectivity	Passed	TCP port 6379 reachable.
NET-03	Nginx to Redis isolation	Passed	Redis DNS lookup failed and direct TCP access failed during initial isolation testing.
NET-04	Redis external connectivity	Passed	External ping failed on the internal backend network.
NET-05	Host port exposure	Passed	Only Nginx published locally at 127.0.0.1:9000.
SEC-01	Redis authentication	Passed	Unauthenticated request returned NOAUTH; authenticated request returned PONG.
SEC-02	Non-root processes	Passed	Flask UID 1000, Nginx UID 101, Redis PID 1 UID 999.
SEC-03	Runtime filesystem protection	Passed	Root filesystem writes rejected; writable temporary storage available.
SEC-04	Capabilities and privilege escalation	Passed	Effective capabilities zero for inspected processes; NoNewPrivs enabled.
SEC-05	Resource limits	Passed	CPU, memory and PID limits inspected.
SEC-06	Image vulnerability remediation	Partial	Zero Critical and two High detections remain across final images.
DAT-01	Persistence after Compose recreation	Passed	Existing reservation keys retained after down/up without volume removal.
DAT-02	Manual backup and restoration	Passed	Archive checksum verified and isolated Redis recovered 17 keys.
DAT-03	Automated backup	Passed	Bash script generated archive and verified checksum.
DAT-04	Active-volume backup protection	Passed	Backup script rejected volume used by running Redis.
DAT-05	Existing-volume restore protection	Passed	Restore script rejected original volume as destination.
DAT-06	Automated isolated restoration	Passed	Redis returned PONG, 17 keys and five expected reservation references.
DAT-07	Corrupted archive rejection	Pending confirmation	Negative test procedure prepared; execution output not confirmed.
DAT-08	Application health after recovery	Passed	HTTP health endpoint reported Redis connected and application healthy.
3. Load balancing and resilience
Scenario	Replica 1	Replica 2	Replica 3	Successful requests
Normal operation	10	10	10	30/30
Replica 2 stopped	15	0	15	30/30
Replica 2 restarted	10	10	10	30/30
These observations were collected after allowing Nginx DNS resolution to converge. They demonstrate request distribution and recovery after a replica interruption, not uninterrupted availability during the transition. Compose does not automatically reconcile a manually stopped replica.
4. Runtime security and resource validation
Service	CPU limit	Memory limit	PID limit	Observed idle memory
Nginx	0.5	128 MiB	64	8.812 MiB
Flask replica 1	0.5	256 MiB	64	59.64 MiB
Flask replica 2	0.5	256 MiB	64	60.24 MiB
Flask replica 3	0.5	256 MiB	64	59.68 MiB
Redis	0.5	256 MiB	64	7.035 MiB
Total observed memory: approximately 195.4 MiB against 1,152 MiB of configured limits. This is an idle snapshot, not a capacity or performance benchmark.

Runtime checks included process identity, /proc/1/status, filesystem write attempts, Docker inspection and network connectivity tests. Redis retains limited startup capabilities; its inspected database process had zero effective capabilities.
5. Vulnerability assessment
Component	Initial Critical	Initial High	Final Critical	Final High
Flask application	0	6	0	0
Nginx	34	101	0	2
Redis	0	10	0	0
Total	34	117	0	2
Critical and High detections decreased from 151 to 2 (98.7%). Counts are image-level detections, not necessarily unique CVEs. See [security documentation](security/README.md) and [remediation report](security/vulnerability-report.md).
6. Backup and recovery evidence
Automated archive: deployment_redis-data-20261217-192225.tar.gz.
- Archive checksum verification: successful.
- Original volume: deployment_redis-data.
- Independent recovery volume: smartbooking-auto-restore.
- Isolated recovery container: smartbooking-auto-test.
- Redis connectivity: PONG.
- Recovered key count: 17 (five reservation records and twelve slot keys).
- All five expected reservation references recovered.
- Original application health: {"redis":"connected","status":"healthy"}.
Recovery validation did not compare every stored value. See [backup and recovery procedures](backup-restore.md).
7. Reproducible validation commands
Run from the repository root while the local Compose application is active:
docker compose -f deployment/compose.yaml ps
curl http://localhost:9000/health
curl http://localhost:9000/api/info
docker stats --no-stream
docker compose -f deployment/compose.yaml exec web id
docker compose -f deployment/compose.yaml exec web cat /proc/1/status
docker compose -f deployment/compose.yaml exec nginx wget -qO- http://web:5000/health
docker compose -f deployment/compose.yaml exec redis redis-cli ping
The last command intentionally omits authentication and should return NOAUTH. Do not publish passwords, secret files or reservation data as test evidence.

To sample request distribution (requires jq):
for i in $(seq 1 30); do
  curl -fsS http://localhost:9000/api/info | jq -r '.hostname'
done | sort | uniq -c
8. Outstanding tests and limitations
- Concurrent booking requests and atomic reservation enforcement under contention.
- Corrupted-backup rejection execution confirmation.
- Linux execution of backup and restore scripts.
- Full data-value comparison after restoration.
- Sustained load, latency and resource exhaustion testing.
- Application-level security testing, HTTPS and administrator login rate limiting.
- Docker Swarm scheduling, overlay encryption, secrets and rolling updates.
- Azure network controls and host failure recovery.
- Off-site encrypted backups and measured RPO/RTO.
Nginx and Redis are single points of failure in the local Compose environment. The results do not establish production readiness or full high availability.
9. Conclusion
Local testing demonstrates functional reservation workflows, replica load balancing, container hardening, network segmentation, persistent storage and automated backup recovery. The outstanding tests and residual risks must be addressed or explicitly accepted before production use. Distributed Azure and Swarm validation will be documented separately after deployment.
