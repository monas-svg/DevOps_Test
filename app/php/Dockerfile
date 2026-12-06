# syntax=docker/dockerfile:1.7

FROM composer:2 AS vendor
WORKDIR /app
COPY composer.json composer.lock ./
RUN composer install --no-dev --no-interaction --no-progress --prefer-dist --optimize-autoloader

FROM php:8.6-fpm-alpine AS runtime

RUN docker-php-ext-install -j"$(nproc)" pdo_mysql \
 && rm -rf /tmp/* /var/cache/apk/*

COPY php/zz-app.conf /usr/local/etc/php-fpm.d/

RUN mv "$PHP_INI_DIR/php.ini-production" "$PHP_INI_DIR/php.ini"

WORKDIR /var/www/html
COPY --from=vendor /app/vendor ./vendor
COPY src ./src
COPY public ./public

EXPOSE 9000
CMD ["php-fpm", "--nodaemonize"]
