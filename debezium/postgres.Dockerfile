FROM postgres:16-alpine

# Refresh Alpine security fixes and replace the old Go-built gosu binary
# with Alpine's maintained su-exec (compatible argv/UID switching used by
# the upstream PostgreSQL entrypoint).
RUN set -eux; \
    apk upgrade --no-cache; \
    apk add --no-cache su-exec; \
    test -x /sbin/su-exec; \
    rm -f /usr/local/bin/gosu; \
    ln -s /sbin/su-exec /usr/local/bin/gosu
