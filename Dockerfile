FROM debian:bookworm-slim

LABEL maintainer="Raphael Lekies <raphael.lekies@it4smart.com> (IT4smart GmbH)"

ENV ZNUNY_VERSION=7.3.1
ENV ZNUNY_ROOT="/opt/znuny/"
ENV ZNUNY_CONFIG_MOUNT_DIR="/Kernel"
ENV ZNUNY_SKINS_MOUNT_DIR="/skins/"
ENV SKINS_PATH="${ZNUNY_ROOT}/var/httpd/htdocs/skins/"
ENV LANG=en_US.UTF-8
ENV LANGUAGE=en_US.UTF-8
ENV LC_ALL=en_US.UTF-8
ENV DEBIAN_FRONTEND=noninteractive

# PostgreSQL client from the PGDG repository. pg_dump refuses to dump servers
# newer than itself, so the client must be at least as new as the server.
ARG POSTGRESQL_CLIENT_VERSION=18

WORKDIR /opt/znuny

RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates curl \
    && install -d /usr/share/postgresql-common/pgdg \
    && curl -fsSL -o /usr/share/postgresql-common/pgdg/apt.postgresql.org.asc https://www.postgresql.org/media/keys/ACCC4CF8.asc \
    && echo "deb [signed-by=/usr/share/postgresql-common/pgdg/apt.postgresql.org.asc] https://apt.postgresql.org/pub/repos/apt bookworm-pgdg main" > /etc/apt/sources.list.d/pgdg.list \
    && apt-get update \
    && apt-get install -y --no-install-recommends \
        locales \
        apache2 \
        tar \
        libapache2-mod-perl2 \
        libdbd-mysql-perl \
        libdbd-pg-perl \
        libtimedate-perl \
        libnet-dns-perl \
        libnet-ldap-perl \
        libio-socket-ssl-perl \
        libpdf-api2-perl \
        libsoap-lite-perl \
        libtext-csv-xs-perl \
        libjson-xs-perl \
        libapache-dbi-perl \
        libxml-libxml-perl \
        libxml-libxslt-perl \
        libyaml-perl \
        libarchive-zip-perl \
        libcrypt-eksblowfish-perl \
        libencode-hanextra-perl \
        libmail-imapclient-perl \
        libtemplate-perl \
        libdatetime-perl \
        libmoo-perl \
        bash-completion \
        libyaml-libyaml-perl \
        libjavascript-minifier-xs-perl \
        libcss-minifier-xs-perl \
        libauthen-sasl-perl \
        libauthen-ntlm-perl \
        libhash-merge-perl \
        libical-parser-perl \
        libspreadsheet-xlsx-perl \
        libdata-uuid-perl \
        supervisor \
        cron \
        curl \
        openssl \
        libcap2-bin \
        mariadb-client \
        postgresql-client-${POSTGRESQL_CLIENT_VERSION} \
        libxml2-dev \
        pkg-config \
        build-essential \
        zlib1g-dev \
        libexpat1-dev \
        xmlsec1 \
        libxmlsec1-dev \
        cpanminus \
        make \
        libapache2-mod-auth-mellon \
    && echo "en_US.UTF-8 UTF-8" >> /etc/locale.gen \
    && locale-gen \
    && { cpanm Net::SAML2@0.85 || cpanm Net::SAML2@0.85 \
         || { tail -n 200 /root/.cpanm/latest-build/build.log; exit 1; }; } \
    && curl -fsSL https://download.znuny.org/releases/znuny-${ZNUNY_VERSION}.tar.gz --output /tmp/znuny.tar.gz \
    && tar -xzf /tmp/znuny.tar.gz -C /opt/znuny --strip-components=1 \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/* /tmp/* /var/tmp/* /root/.cpanm \
    && cp /opt/znuny/Kernel/Config.pm.dist /opt/znuny/Kernel/Config.pm \
    && groupadd -r -g 999 znuny \
    && useradd -r -u 999 -g znuny -m -d /opt/znuny -c "ZNUNY user" -G www-data znuny \
    && { /opt/znuny/bin/otrs.CheckModules.pl || true; } \
    && install -Dm644 /opt/znuny/scripts/apache2-httpd.include.conf /etc/apache2/conf-available/znuny.conf \
    && sed -i 's/DirectoryIndex index.html/DirectoryIndex index.pl index.html/' /etc/apache2/mods-enabled/dir.conf \
    && a2dismod mpm_event \
    && a2enmod mpm_prefork headers filter perl auth_mellon \
    && a2enmod ssl rewrite \
    && a2enconf znuny \
    && sed -i -e 's/^[[:space:]]*Listen 80$/Listen 8080/' -e 's/^[[:space:]]*Listen 443$/Listen 8443/' /etc/apache2/ports.conf \
    && sed -i 's/^export APACHE_RUN_USER=.*/export APACHE_RUN_USER=znuny/' /etc/apache2/envvars \
    && sed -i 's/^export APACHE_RUN_GROUP=.*/export APACHE_RUN_GROUP=znuny/' /etc/apache2/envvars \
    && setcap cap_net_bind_service=+ep /usr/sbin/apache2 \
    && mkdir -p /etc/apache2/saml \
    && chown znuny:znuny /etc/apache2/saml

# supercronic runs the backup schedule as the unprivileged znuny user
# (cron needs root). https://github.com/aptible/supercronic/releases
ARG SUPERCRONIC_VERSION=v0.2.51
ARG SUPERCRONIC_SHA256_AMD64=cc232108374e8e2b537045f2d5eaa1229f619db314c3ba6a14d38b35dc0aa123
ARG SUPERCRONIC_SHA256_ARM64=4ae22576a78223d8ccdf5f3b3660a5cbb5288416bf0ca96afc4a36d195932b94
ARG TARGETARCH=amd64

# Separate step: the "|| true" in the step above would swallow a failed checksum.
RUN case "${TARGETARCH}" in \
      amd64) SUPERCRONIC_SHA256="${SUPERCRONIC_SHA256_AMD64}" ;; \
      arm64) SUPERCRONIC_SHA256="${SUPERCRONIC_SHA256_ARM64}" ;; \
      *) echo "Unsupported architecture for supercronic: ${TARGETARCH}" >&2; exit 1 ;; \
    esac \
    && curl -fsSL -o /usr/local/bin/supercronic "https://github.com/aptible/supercronic/releases/download/${SUPERCRONIC_VERSION}/supercronic-linux-${TARGETARCH}" \
    && echo "${SUPERCRONIC_SHA256}  /usr/local/bin/supercronic" > /tmp/supercronic.sha256 \
    && sha256sum -c /tmp/supercronic.sha256 \
    && rm /tmp/supercronic.sha256 \
    && chmod 755 /usr/local/bin/supercronic

COPY files/supervisord-main.conf /etc/supervisor/supervisord.conf
COPY files/supervisord.conf /etc/supervisor/conf.d/znuny.conf
COPY files/apache-logging.conf /etc/apache2/conf-available/apache-logging.conf
COPY files/znuny-site.conf /etc/apache2/sites-available/znuny-site.conf
COPY files/run.sh /run.sh
COPY files/functions.sh /functions.sh
COPY files/util_functions.sh /util_functions.sh
COPY files/znuny_backup.sh /znuny_backup.sh
RUN chmod +x /znuny_backup.sh

RUN a2enconf apache-logging \
    && a2dissite 000-default default-ssl || true \
    && a2ensite znuny-site \
    && touch ${ZNUNY_ROOT}var/tmp/firsttime \
    && mkdir -p /etc/ssl/znuny /etc/apache2/sites-available /etc/apache2/sites-enabled /tmp/supervisor \
    && chown -R znuny:znuny /etc/ssl/znuny /etc/apache2/sites-available /etc/apache2/sites-enabled /tmp/supervisor \
    && chmod 755 /etc/ssl/znuny /etc/apache2/sites-available /etc/apache2/sites-enabled /tmp/supervisor \
    && chmod 1777 /run \
    && mv /opt/znuny/Kernel /Kernel \
    && mv /opt/znuny/var/httpd/htdocs/skins /skins \
    && chown -R znuny:znuny /var/log/apache2 \
    && ln -sf /dev/stdout /var/log/apache2/access.log \
    && ln -sf /dev/stderr /var/log/apache2/error.log \
    && chown -R znuny:znuny /var/run/apache2 \
    && chown -R znuny:znuny /opt/znuny \
    && chmod 755 /opt/znuny \
    && touch /etc/cron.d/znuny_backup \
    && chown znuny:znuny /etc/cron.d/znuny_backup \
    && mkdir -p /var/znuny/backups \
    && chown -R znuny:znuny /var/znuny

# Numeric UID of the znuny user (DL3066, allows runAsNonRoot checks). No explicit
# group, otherwise Docker drops the supplementary group www-data.
USER 999

WORKDIR /opt/znuny/var/cron

RUN for foo in *.dist; do cp $foo `basename $foo .dist`; done

WORKDIR /opt/znuny

CMD ["/run.sh"]
