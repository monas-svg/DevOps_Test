# syntax=docker/dockerfile:1.7
# PHP-FPM image. Build context is ./app (docker build -f app/php/Dockerfile app).

# Stage 1: install the composer dependencies here, so composer itself stays out of the final image.
FROM composer:2 AS vendor
WORKDIR /app
COPY composer.json ./
RUN composer install --no-dev --no-interaction --no-progress --prefer-dist --optimize-autoloader

# Stage 2: the runtime image.
FROM php:8.3-fpm-alpine AS runtime

# pdo_mysql is the only extension the app needs.
RUN docker-php-ext-install -j"$(nproc)" pdo_mysql \
 && rm -rf /tmp/* /var/cache/apk/*

# Pool settings, and the production php.ini instead of the dev one.
COPY php/zz-app.conf /usr/local/etc/php-fpm.d/zz-app.conf
RUN mv "$PHP_INI_DIR/php.ini-production" "$PHP_INI_DIR/php.ini"

WORKDIR /var/www/html
COPY --from=vendor /app/vendor ./vendor
COPY src ./src
COPY public ./public

# 9000 is the FastCGI port nginx talks to. The pool workers run as www-data (see zz-app.conf).
EXPOSE 9000
CMD ["php-fpm", "--nodaemonize"]
