# 2026-04-12: Pinned to nginx:stable-alpine3.21 instead of unpinned 'nginx'
# (Debian-based). The unpinned image pulled in 15 HIGH vulnerabilities from
# the full Debian userland (systemd, glibc, etc.) that a static-file server
# doesn't need. Alpine base cuts the vuln count drastically.
# nginx-unprivileged (2026-08-29): same nginx, but the master process runs
# as uid 101 from the start and listens on 8080 — no root phase, so the
# deployment can satisfy the `restricted` Pod Security Standard now enforced
# on the default namespace.
# 2026-12-08: off stable-alpine3.21 (Alpine 3.21 is out of support since
# November 2026) to a versioned tag on the current stable branch, from the
# image's current home (nginx/, not the old nginxinc/ namespace).
FROM docker.io/nginx/nginx-unprivileged:1.30.8-alpine@sha256:6d0c064fead7c19190cfaefb10a39281936be40cf2420da36596c74b4ebd82fd
USER root
# Patch OS packages to the current Alpine security level (the base can lag
# behind the Alpine repo's security fixes between nginx releases).
RUN apk update && apk upgrade --no-cache
# Health server for the kubelet's probes (2026-12-28): its own port, 8081,
# which is not in the Service, so no route leads to it: the probe path
# is never on the internet and the site's paths stay probe-free.
RUN printf '%s\n' 'server {' '  listen 8081;' '  access_log off;' '  location = /healthz { default_type text/plain; return 200 ok; }' '  location / { return 404; }' '}' > /etc/nginx/conf.d/health.conf
# Cache lifetimes (2026-12-29): without them Cloudflare keeps a file for its
# default 4 hours and then asks the origin again, and once a file drops out
# of its cache the next visitor waits for it to come up the home upload:
# the autoplaying MP3 (3 MB) and the video (6.8 MB) on every first visit.
# Media and images rarely change: 30 days; CSS and scripts 7 days; HTML 10
# minutes, so an edit shows up soon. (conf.d is included in the http block.)
RUN printf '%s\n' \
  'map $sent_http_content_type $site_expires {' \
  '  default         1h;' \
  '  ~^text/html     10m;' \
  '  ~^text/css      7d;' \
  '  ~javascript     7d;' \
  '  ~^image/        30d;' \
  '  ~^audio/        30d;' \
  '  ~^video/        30d;' \
  '}' \
  'expires $site_expires;' > /etc/nginx/conf.d/cache.conf
# /datenschutz without .html (2026-12-29): a path without extension is tried
# as <path>.html too. Fails the build if the stock config changes.
RUN sed -i 's|index  index.html index.htm;|index  index.html index.htm;\n        try_files $uri $uri.html $uri/ =404;|' /etc/nginx/conf.d/default.conf \
 && grep -q 'try_files' /etc/nginx/conf.d/default.conf
USER 101
COPY . /usr/share/nginx/html
