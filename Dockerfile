FROM python:3.12-alpine3.24 AS build-stage
LABEL maintainer="mail@zveronline.ru"

WORKDIR /sopds

# Branch of ichbinkirgiz/sopds to build (e.g. --build-arg SOPDS_REF=update for testing)
ARG SOPDS_REF=master
ADD https://github.com/ichbinkirgiz/sopds/archive/refs/heads/${SOPDS_REF}.zip /sopds.zip
ARG FB2C_I386=https://github.com/rupor-github/fb2converter/releases/download/v1.78.5/fb2c-linux-386.zip
ARG FB2C_ARM64=https://github.com/rupor-github/fb2converter/releases/download/v1.78.5/fb2c-linux-arm64.zip

RUN apk add --no-cache -U unzip \
    && unzip /sopds.zip && rm /sopds.zip && mv sopds-*/* ./

COPY scripts/fb2conv /fb2conv
COPY scripts/superuser.exp .

# postgresql-dev is only needed if psycopg2 has to be compiled (no wheel available)
RUN apk add --no-cache -U tzdata build-base libxml2-dev libxslt-dev postgresql-dev libffi-dev libc-dev jpeg-dev zlib-dev curl \
    && pip3 install --upgrade pip setuptools \
    && pip3 install --upgrade -r requirements.txt \
    && if [ $(uname -m) = "aarch64" ]; then \
        curl -L -o /fb2c_linux.zip ${FB2C_ARM64}; \
    else \
        curl -L -o /fb2c_linux.zip ${FB2C_I386}; \
    fi \
    && unzip /fb2c_linux.zip -d /sopds/convert/fb2c/ \
    && rm /fb2c_linux.zip \
    && pip install toml-cli \
    && /sopds/convert/fb2c/fb2c export /sopds/convert/fb2c/ \
    && toml set --toml-path /sopds/convert/fb2c/configuration.toml logger.file.level none \
    && mv /fb2conv /sopds/convert/fb2c/fb2conv \
    && chmod +x /sopds/convert/fb2c/fb2conv \
    && ln -sT /sopds/convert/fb2c/fb2conv /sopds/convert/fb2c/fb2epub \
    && ln -sT /sopds/convert/fb2c/fb2conv /sopds/convert/fb2c/fb2mobi \
    && mkdir -p /sopds/tmp/ \
    && chmod ugo+w /sopds/tmp/

# Django admin files (and the project's own static files) for nginx; settings need dummy DB variables
RUN DB_NAME=x DB_USER=x DB_PASS=x DB_HOST=x DB_PORT=x TIME_ZONE=UTC python3 manage.py collectstatic --noinput

FROM python:3.12-alpine3.24 AS production-stage
LABEL maintainer="mail@zveronline.ru"

# PostgreSQL is NOT part of this image: run it as a separate container (see docker-compose.yml)
ENV LANG=ru_RU.UTF-8 \
    DB_USER="sopds" \
    DB_NAME="sopds" \
    DB_PASS="sopds" \
    DB_HOST="db" \
    DB_PORT="5432" \
    TIME_ZONE="Europe/Moscow" \
    SOPDS_ROOT_LIB="/library" \
    SOPDS_INPX_ENABLE="True" \
    SOPDS_LANGUAGE="ru-RU" \
    SOPDS_SU_NAME="admin" \
    SOPDS_SU_EMAIL="admin@localhost" \
    SOPDS_SU_PASS="admin" \
    SOPDS_TMBOT_ENABLE="False" \
    MIGRATE="True" \
    CSRF_TRUSTED_ORIGINS="" \
    CONV_LOG="/sopds/opds_catalog/log" \
    VERSION="0.47-devel"

COPY --from=build-stage /sopds /sopds
COPY --from=build-stage /usr/local/lib/python3.12/site-packages/ /usr/local/lib/python3.12/site-packages/

# tzdata: Django (zoneinfo) needs the time zone database for TIME_ZONE
RUN apk add --no-cache -U libxml2 libxslt libffi libjpeg zlib tzdata expect nginx bash
RUN pip install supervisor --no-cache-dir
RUN sed -i "s/DEBUG = True/DEBUG = False/g" /sopds/sopds/settings.py
COPY configs/nginx.conf /etc/nginx/
COPY configs/supervisord.conf /etc/supervisord.conf
COPY --chmod=755 scripts/wait_pg.sh /usr/local/bin/wait_pg.sh
COPY --chmod=700 scripts/start.sh /start.sh

WORKDIR /sopds

EXPOSE 80

ENTRYPOINT ["/start.sh"]
CMD ["supervisord", "-n", "-c", "/etc/supervisord.conf" ]
