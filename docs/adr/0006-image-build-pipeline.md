# ADR 0006: Image build pipeline - Docker socket, Trivy gate, pinned tools

Date: 2026-12-13
Status: Accepted

## Decisions

1. **Jenkins builds images through the host Docker socket** (CLI in the Jenkins image,
   `/var/run/docker.sock` mounted, jenkins user in the socket's group).
   - Risk: socket access is root-equivalent on the host. Any build can control every
     container on the machine (including unrelated NanoPaaS containers).
   - Accepted for a single-user laptop. A shared Jenkins should use rootless BuildKit or
     dedicated build agents instead.

2. **Trivy gate**: fail on HIGH/CRITICAL vulnerabilities that have a fix (`--ignore-unfixed`).
   - First run blocked the image: 9 HIGH findings, all in Debian base packages (glibc,
     OpenSSL, zstd), all with fixed versions; Python packages were clean.
   - Fix: `apt-get upgrade` during the image build. Trade-off: builds a week apart may
     contain different OS package versions; the git-SHA tag and the scan log record what shipped.

3. **Image tags are git commit SHAs**, never `latest`: every running image maps to exact code.

4. **Build tools are pinned and come from container registries, not live downloads.**
   - GitHub release downloads (`release-assets.githubusercontent.com`) are reset by the
     campus network; tflint now comes from `ghcr.io/terraform-linters/tflint:<version>`.
   - Trivy runs as a pinned `aquasec/trivy:<version>` container; its DB is cached in a volume.
   - All remaining `curl` downloads retry on connection resets.

5. **Registry login uses the Jenkins service principal**, with Docker credentials written to
   the build workspace (`DOCKER_CONFIG`) and deleted by `cleanWs()`.
