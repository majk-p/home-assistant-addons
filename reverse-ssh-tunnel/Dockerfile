ARG BUILD_FROM=ghcr.io/home-assistant/base:3.24
FROM ${BUILD_FROM}
USER root

# Setup base
RUN \
    set -x \ 
    && apk add --no-cache \
        libuv \
        openssh \
        autossh
COPY run.sh /
RUN chmod a+x /run.sh

# Quiet the s6 start/stop chatter; bashio log lines carry ISO 8601 local time
ENV S6_VERBOSITY=0 \
    LOG_TIMESTAMP="%Y-%m-%dT%H:%M:%S%z"


# run.sh's exit status becomes the container's; restarts are the Supervisor watchdog's job
CMD ["/run.sh"]
