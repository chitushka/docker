# syntax=docker/dockerfile:1

ARG ROCKY_VERSION=8
ARG IBM_MQ_IMAGE=ibmcom/mq:9.2.0.0-r1

FROM ${IBM_MQ_IMAGE} AS ibm-mq-client

# Use IBM's public image as a reproducible source for the MQ C client runtime;
# only /opt/mqm is copied into the resulting Rocky Linux image.
RUN test -f /opt/mqm/lib64/libmqic_r.so \
    && ln -sf libmqic_r.so /opt/mqm/lib64/libmqic.so


FROM rockylinux:${ROCKY_VERSION} AS php-builder

ARG PHP_REPOSITORY=https://github.com/php/php-src.git
ARG PHP_BRANCH=PHP-7.4-CVE-2026-109618-109619
ARG PHP_COMMIT=712e60f9edfd03f0960fc4fc3c2c375f42b90aa2
ARG OCI8_VERSION=2.2.0
ARG SQLSRV_VERSION=5.10.1
ARG MQSERIES_VERSION=0.15.0
ARG MQSERIES_COMMIT=66638a0deedb06e72cf0b01fb6001e5f2543ea15
ARG IBM_MQ_HEADERS_COMMIT=ab19f247ed2f54c8e15f4d53f256e334b48ec881

SHELL ["/bin/bash", "-o", "pipefail", "-c"]

# Build dependencies and database client SDKs.  Rocky 8's PowerTools repository
# contains a few of the development packages needed by PHP 7.4.
RUN dnf -y install dnf-plugins-core \
    && dnf config-manager --set-enabled powertools \
    && printf '%s\n' \
       '[packages-microsoft-com-prod]' \
       'name=Microsoft SQL Server packages' \
       'baseurl=https://packages.microsoft.com/rhel/8/prod/' \
       'enabled=1' \
       'gpgcheck=1' \
       'gpgkey=https://packages.microsoft.com/keys/microsoft.asc' \
       > /etc/yum.repos.d/microsoft-prod.repo \
    && printf '%s\n' \
       '[oracle-instantclient]' \
       'name=Oracle Instant Client 21 for Oracle Linux 8' \
       'baseurl=https://yum.oracle.com/repo/OracleLinux/OL8/oracle/instantclient21/x86_64/' \
       'enabled=1' \
       'gpgcheck=1' \
       'gpgkey=https://yum.oracle.com/RPM-GPG-KEY-oracle-ol8' \
       > /etc/yum.repos.d/oracle-instantclient.repo \
    && ACCEPT_EULA=Y dnf -y install \
       autoconf \
       bison \
       bzip2-devel \
       curl-devel \
       gcc \
       gcc-c++ \
       git \
       libedit-devel \
       libicu-devel \
       libjpeg-turbo-devel \
       libpng-devel \
       libxml2-devel \
       libxslt-devel \
       libzip-devel \
       make \
       msodbcsql18 \
       oniguruma-devel \
       openldap-devel \
       openssl-devel \
       oracle-instantclient-basic \
       oracle-instantclient-devel \
       postgresql-devel \
       re2c \
       readline-devel \
       sqlite-devel \
       unixODBC-devel \
       wget \
       zlib-devel \
    && dnf clean all

WORKDIR /usr/src

# Pin the security branch to its signed mitigation commit so a future branch
# update cannot silently change this build.  Set PHP_COMMIT at build time if a
# later reviewed commit from the same branch should be used.
RUN git clone --branch "${PHP_BRANCH}" --single-branch --depth 1 "${PHP_REPOSITORY}" php-src \
    && cd php-src \
    && git checkout --detach "${PHP_COMMIT}" \
    && test "$(git rev-parse HEAD)" = "${PHP_COMMIT}" \
    && ./buildconf --force \
    && ./configure \
       --prefix=/usr/local \
       --sysconfdir=/usr/local/etc \
       --with-libdir=lib64 \
       --with-config-file-path=/usr/local/etc \
       --with-config-file-scan-dir=/usr/local/etc/php.d \
       --disable-cgi \
       --enable-bcmath \
       --enable-exif \
       --enable-fpm \
       --enable-intl \
       --enable-mbstring \
       --enable-opcache \
       --enable-pcntl \
       --enable-sockets \
       --with-bz2 \
       --with-curl \
       --with-freetype \
       --with-gettext \
       --with-jpeg \
       --with-ldap \
       --with-ldap-sasl \
       --with-libxml \
       --with-mysqli=mysqlnd \
       --with-openssl \
       --with-pdo-mysql=mysqlnd \
       --with-pdo-pgsql \
       --with-pgsql \
       --with-readline \
       --with-xsl \
       --with-zip \
       --with-zlib \
    && make -j"$(nproc)" \
    && make install \
    && install -Dm644 php.ini-production /usr/local/etc/php.ini \
    && install -Dm644 /usr/local/etc/php-fpm.conf.default /usr/local/etc/php-fpm.conf \
    && install -Dm644 /usr/local/etc/php-fpm.d/www.conf.default /usr/local/etc/php-fpm.d/www.conf \
    && mkdir -p /usr/local/etc/php.d \
    && sed -ri 's!^;?daemonize\s*=.*!daemonize = no!' /usr/local/etc/php-fpm.conf \
    && sed -ri 's!^;?error_log\s*=.*!error_log = /proc/self/fd/2!' /usr/local/etc/php-fpm.conf \
    && sed -ri 's!^listen\s*=.*!listen = 9000!' /usr/local/etc/php-fpm.d/www.conf

# Build shared database extensions explicitly with this PHP's phpize. OCI8 2.2
# is bundled in the PHP 7.4 source tree; SQLSRV 5.10 is the last line
# supporting both PHP 7.4 and RHEL 8.
RUN oracle_lib_dir=/usr/lib/oracle/21/client64/lib \
    && test -f "${oracle_lib_dir}/libclntsh.so" \
    && cd /usr/src/php-src/ext/oci8 \
    && phpize \
    && ./configure --with-php-config=/usr/local/bin/php-config --with-oci8="instantclient,${oracle_lib_dir}" \
    && make -j"$(nproc)" \
    && make install \
    && git clone --branch "v${SQLSRV_VERSION}" --single-branch --depth 1 \
       https://github.com/microsoft/msphpsql.git /tmp/msphpsql \
    && cd /tmp/msphpsql/source \
    && bash ./packagize.sh \
    && for extension in sqlsrv pdo_sqlsrv; do \
         cd "/tmp/msphpsql/source/${extension}"; \
         phpize; \
         ./configure --with-php-config=/usr/local/bin/php-config; \
         make -j"$(nproc)"; \
         make install; \
       done \
    && printf '%s\n' \
       'extension=oci8.so' \
       'extension=sqlsrv.so' \
       'extension=pdo_sqlsrv.so' \
       > /usr/local/etc/php.d/20-database-drivers.ini \
    && php --modules | grep -Fx oci8 \
    && php --modules | grep -Fx sqlsrv \
    && php --modules | grep -Fx pdo_sqlsrv \
    && php --modules | grep -Fx pgsql \
    && php --modules | grep -Fx ldap \
    && test "$(php -r 'echo phpversion("oci8");')" = "${OCI8_VERSION}"

COPY --from=ibm-mq-client /opt/mqm /opt/mqm

# mqseries 0.15.0 is the PECL release updated for PHP 7. The IBM runtime image
# omits SDK headers, so use the archived Apache-licensed header snapshot pinned
# to the MQ 9.x-compatible commit. cmqbc.h is not needed because this extension
# does not call the MQAI API.
RUN git clone --depth 1 https://github.com/ocuil/ibmmq-monitoring-agent.git /tmp/ibmmq-headers \
    && cd /tmp/ibmmq-headers \
    && git fetch --depth 1 origin "${IBM_MQ_HEADERS_COMMIT}" \
    && git checkout --detach "${IBM_MQ_HEADERS_COMMIT}" \
    && mkdir -p /opt/mqm/inc \
    && cp -a CHeaders/. /opt/mqm/inc/ \
    && git clone --branch "mqseries-${MQSERIES_VERSION}" --single-branch --depth 1 \
       https://github.com/php/pecl-networking-mqseries.git /tmp/mqseries \
    && cd /tmp/mqseries \
    && test "$(git rev-parse HEAD)" = "${MQSERIES_COMMIT}" \
    && sed -i '/#include "cmqbc.h"/d' php_mqseries.h \
    && phpize \
    && ./configure \
       --with-php-config=/usr/local/bin/php-config \
       --with-mqseries=/opt/mqm \
       --with-libdir=lib64 \
    && make -j"$(nproc)" \
    && make install \
    && printf '%s\n' 'extension=mqseries.so' > /usr/local/etc/php.d/25-mqseries.ini \
    && LD_LIBRARY_PATH=/opt/mqm/lib64 php --modules | grep -Fx mqseries \
    && test "$(LD_LIBRARY_PATH=/opt/mqm/lib64 php -r 'echo phpversion("mqseries");')" = "${MQSERIES_VERSION}" \
    && rm -rf /tmp/ibmmq-headers /tmp/mqseries


FROM rockylinux:${ROCKY_VERSION}

SHELL ["/bin/bash", "-o", "pipefail", "-c"]

ENV MQ_INSTALLATION_PATH=/opt/mqm \
    LD_LIBRARY_PATH=/opt/mqm/lib64

RUN printf '%s\n' \
       '[packages-microsoft-com-prod]' \
       'name=Microsoft SQL Server packages' \
       'baseurl=https://packages.microsoft.com/rhel/8/prod/' \
       'enabled=1' \
       'gpgcheck=1' \
       'gpgkey=https://packages.microsoft.com/keys/microsoft.asc' \
       > /etc/yum.repos.d/microsoft-prod.repo \
    && printf '%s\n' \
       '[oracle-instantclient]' \
       'name=Oracle Instant Client 21 for Oracle Linux 8' \
       'baseurl=https://yum.oracle.com/repo/OracleLinux/OL8/oracle/instantclient21/x86_64/' \
       'enabled=1' \
       'gpgcheck=1' \
       'gpgkey=https://yum.oracle.com/RPM-GPG-KEY-oracle-ol8' \
       > /etc/yum.repos.d/oracle-instantclient.repo \
    && ACCEPT_EULA=Y dnf -y install \
       ca-certificates \
       git \
       libaio \
       libedit \
       libicu \
       libjpeg-turbo \
       libpng \
       libxml2 \
       libxslt \
       libzip \
       msodbcsql18 \
       oniguruma \
       openldap \
       oracle-instantclient-basic \
       postgresql-libs \
       unixODBC \
       vim-enhanced \
       wget \
    && dnf clean all \
    && rm -rf /var/cache/dnf \
    && mkdir -p /var/www/html

COPY --from=ibm-mq-client /opt/mqm /opt/mqm
COPY --from=php-builder /usr/local/ /usr/local/
COPY --from=composer:2.8 /usr/bin/composer /usr/local/bin/composer

WORKDIR /var/www/html

EXPOSE 9000

STOPSIGNAL SIGQUIT

HEALTHCHECK --interval=30s --timeout=3s --start-period=10s --retries=3 \
    CMD php -r 'exit(extension_loaded("oci8") && extension_loaded("sqlsrv") && extension_loaded("pdo_sqlsrv") && extension_loaded("pgsql") && extension_loaded("pdo_pgsql") && extension_loaded("ldap") && extension_loaded("mqseries") ? 0 : 1);'

CMD ["php-fpm", "-F"]
