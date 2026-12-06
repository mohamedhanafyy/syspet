# One small base image shared by collector, brain, guard and report.
# The scripts are NOT copied in: each service mounts its own folder read-only,
# so editing a script only needs a container restart, not a rebuild.
FROM alpine:3

# bash    - all our scripts are bash
# gawk    - same awk on every machine (busybox awk has small differences)
# procps  - real "ps aux --sort=-%cpu" for the guard dog (busybox ps has no --sort)
# iproute2- "ss -tuln" for the guard dog's port check
# coreutils - GNU df/date/sha256sum, same flags as on Ubuntu
RUN apk add --no-cache bash gawk procps iproute2 coreutils

# Never run as root; compose can still override with user:
USER 1000:1000
WORKDIR /app
