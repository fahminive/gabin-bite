# GabinBite - Laravel + FrankenPHP container (dipakai Render/Github deploy).
# Database: Supabase Postgres (pdo_pgsql, sslmode=require, search_path=gabinbite).
# Build: install pdo_pgsql/pgsql, build Vite/Inertia assets, optimize autoload.
# Semua secrets disuntik lewat environment variables platform (bukan .env).
# Path resmi: https://vercel.com/kb/guide/laravel-php-with-docker (dipakai juga Render).
#
# Adapted to:
#   - install pdo_pgsql / pgsql for Supabase
#   - build the Vite/Inertia assets (they are gitignored)
#   - keep the runtime image lean while shipping public/build

FROM dunglas/frankenphp:1-php8.4-bookworm AS base

RUN cp "$PHP_INI_DIR/php.ini-production" "$PHP_INI_DIR/php.ini" \
    && install-php-extensions \
        bcmath \
        gd \
        intl \
        opcache \
        pdo_pgsql \
        pgsql \
        zip

# Vite/Wayfinder need Node during the build stage only.
COPY --from=node:22-bookworm-slim /usr/local/bin/node /usr/local/bin/node
COPY --from=node:22-bookworm-slim /usr/local/lib/node_modules /usr/local/lib/node_modules
RUN ln -sf /usr/local/lib/node_modules/npm/bin/npm-cli.js /usr/local/bin/npm \
    && ln -sf /usr/local/lib/node_modules/npm/bin/npx-cli.js /usr/local/bin/npx

WORKDIR /app

FROM base AS dependencies

COPY --from=composer:2 /usr/bin/composer /usr/bin/composer

COPY composer.json composer.lock ./
RUN composer install \
    --no-dev \
    --no-interaction \
    --no-progress \
    --no-scripts \
    --optimize-autoloader \
    --prefer-dist

COPY package.json package-lock.json ./
RUN npm ci --no-audit --no-fund

COPY . .

# Wayfinder (vite plugin) needs a bootable Laravel app to generate route types.
# .env is gitignored, so create one from .env.example and generate APP_KEY.
# Use SQLite during build so Wayfinder does not try to connect to Supabase.
RUN cp .env.example .env 2>/dev/null || true \
    && sed -i 's/^DB_CONNECTION=.*/DB_CONNECTION=sqlite/' .env 2>/dev/null || true \
    && sed -i 's/^APP_DEBUG=.*/APP_DEBUG=false/' .env 2>/dev/null || true \
    && php artisan key:generate --force 2>/dev/null || true \
    && mkdir -p \
        storage/framework/cache \
        storage/framework/sessions \
        storage/framework/views \
        storage/fonts \
        bootstrap/cache \
    && npm run build \
    && composer dump-autoload --no-dev --classmap-authoritative --no-interaction \
    && php artisan event:cache \
    && php artisan view:cache

FROM base AS runtime

COPY --from=dependencies --chown=www-data:www-data /app /app
COPY --chown=www-data:www-data Caddyfile /etc/frankenphp/Caddyfile

RUN setcap CAP_NET_BIND_SERVICE=+eip /usr/local/bin/frankenphp \
    && chown -R www-data:www-data /config/caddy /data/caddy \
    && mkdir -p \
        /app/storage/framework/cache \
        /app/storage/framework/sessions \
        /app/storage/framework/views \
        /app/storage/fonts \
        /app/bootstrap/cache \
    && chown -R www-data:www-data \
        /app/storage \
        /app/bootstrap/cache

# Defaults only: real secrets and URLs are provided by Vercel environment
# variables at runtime and always win over these values.
ENV PORT=80 \
    APP_ENV=production \
    APP_DEBUG=false \
    LOG_CHANNEL=stderr \
    DB_CONNECTION=pgsql \
    DB_SSLMODE=require \
    DB_SEARCH_PATH=gabinbite \
    SESSION_DRIVER=database \
    CACHE_STORE=database \
    QUEUE_CONNECTION=sync \
    FILESYSTEM_DISK=local

USER www-data

CMD ["frankenphp", "run", "--config", "/etc/frankenphp/Caddyfile"]
