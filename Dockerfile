FROM docker.io/library/ruby:4.0.10-slim-trixie AS builder
WORKDIR /opt/bbs
COPY Gemfile Gemfile.lock ./
# hadolint ignore=DL3008
RUN apt-get update \
  && apt-get -y --no-install-recommends install build-essential \
  && rm -rf /var/lib/apt/lists/* \
  && bundle install \
  && rm -rf /root/.bundle/cache \
  && rm -rf /usr/local/bundle/cache/*.gem \
  && find /usr/local/bundle/gems/ -regex ".*\.[cho]" -delete \
  && find /usr/local/bundle/gems/ \( -name "*.md" -o -name "*.txt" -o -name "CHANGELOG*" -o -name "README*" \) -delete \
  && find /usr/local/bundle/gems/ -type d \( -name test -o -name spec \) -prune -exec rm -rf {} +

FROM docker.io/library/ruby:4.0.10-slim-trixie
COPY --from=builder /usr/local/bundle /usr/local/bundle
# TODO: Remove package upgrades once base image includes libzstd1 >= 1.5.7+dfsg-1+deb13u1 (CVE-2026-124851) and libssl3t64 >= 3.5.10-1~deb13u1 (CVE-2026-107494, CVE-2026-124709)
# TODO: Remove json cleanup once base image includes json >= 2.19.9 (CVE-2026-33210, CVE-2026-54696)
# hadolint ignore=DL3008
RUN apt-get update \
  && apt-get -y --no-install-recommends install curl \
  && apt-get -y --no-install-recommends --only-upgrade install libzstd1 libssl3t64 openssl openssl-provider-legacy \
  && rm -rf /var/lib/apt/lists/* \
  && rm -f /usr/local/lib/ruby/gems/*/specifications/default/json-*.gemspec \
  && ruby_lib=$(ruby -e 'puts RbConfig::CONFIG["rubylibdir"]') \
  && ruby_arch=$(ruby -e 'puts RbConfig::CONFIG["rubyarchdir"]') \
  && rm -r "$ruby_lib/json.rb" "$ruby_lib/json" "$ruby_arch/json" \
  && groupadd --gid 5501 bbs \
  && useradd --uid 5501 --gid bbs --home-dir /opt/bbs --shell /bin/false --create-home --skel /dev/null bbs
WORKDIR /opt/bbs
COPY --chown=bbs:bbs app.rb ./
COPY --chown=bbs:bbs views ./views
COPY --chown=bbs:bbs public ./public
EXPOSE 4567
USER 5501:5501
ARG SOURCE_COMMIT
LABEL org.opencontainers.image.revision=$SOURCE_COMMIT
CMD ["ruby", "app.rb"]
