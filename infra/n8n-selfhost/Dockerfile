FROM alpine:3.22 AS helper
RUN apk add --no-cache su-exec

FROM docker.n8n.io/n8nio/n8n:latest
USER root
COPY --from=helper /sbin/su-exec /sbin/su-exec
COPY vidnexa-entrypoint.sh /usr/local/bin/vidnexa-entrypoint.sh
RUN chmod 0755 /usr/local/bin/vidnexa-entrypoint.sh
ENTRYPOINT ["tini","--","/usr/local/bin/vidnexa-entrypoint.sh"]
CMD ["start"]
