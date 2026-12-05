# syntax=docker/dockerfile:1.7
# PHP-FPM image. Build context is ./app  ->  docker build -f app/php/Dockerfile app

# --- stage 1: resolve PHP dependencies without shipping composer in the final image
FROM composer:2 AS vendor
WORKDIR /app
COPY composer.json ./
RUN composer install --no-dev --no-interaction --no-progress --prefer-dist --optimize-autoloader

# --- stage 2: runtime
FROM php:8.3-fpm-alpine AS runtime

# pdo_mysql is the only extension the app needs
RUN docker-php-ext-install -j"$(nproc)" pdo_mysql \
 && rm -rf /tmp/* /var/cache/apk/*

# php-fpm pool tuning + prod php.ini
COPY php/zz-app.conf /usr/local/etc/php-fpm.d/zz-app.conf
RUN mv "$PHP_INI_DIR/php.ini-production" "$PHP_INI_DIR/php.ini"

WORKDIR /var/www/html
COPY --from=vendor /app/vendor ./vendor
COPY src ./src
COPY public ./public

# Cloud Run runs every request in a container we do not control the uid of,
# so stay unprivileged: workers run as www-data (configured in zz-app.conf).
EXPOSE 9000
CMD ["php-fpm", "--nodaemonize"]
