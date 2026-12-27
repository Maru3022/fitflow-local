FROM postgres:16-alpine

# Refresh distro packages and replace the vulnerable Go-built gosu helper
# with Alpine's maintained su-exec. The official entrypoint only relies on
# the same "user command..." argument contract.
RUN set -eux; \
    apk upgrade --no-cache; \
    apk add --no-cache su-exec; \
    command -v su-exec; \
    rm -f /usr/local/bin/gosu; \
    sed -i 's/gosu/su-exec/g' /usr/local/bin/docker-entrypoint.sh; \
    ! grep -q gosu /usr/local/bin/docker-entrypoint.sh

# The official PostgreSQL entrypoint can initialize the pre-owned data directory as postgres.
USER postgres
