FROM php:8.3-apache

# --- Apache ---
RUN a2enmod headers rewrite \
 && { echo "ServerName localhost" > /etc/apache2/conf-available/servername.conf; } \
 && a2enconf servername

# VHost inkl. DirectoryIndex
RUN set -eux; \
  { \
    echo '<VirtualHost *:80>'; \
    echo '  ServerAdmin webmaster@localhost'; \
    echo '  DocumentRoot /var/www/html'; \
    echo '  AddType image/webp .webp'; \
    echo '  <Directory /var/www/html>'; \
    echo '    Options FollowSymLinks'; \
    echo '    AllowOverride All'; \
    echo '    Require all granted'; \
    echo '  </Directory>'; \
    echo '  DirectoryIndex index.php index.html'; \
    echo '  ErrorLog ${APACHE_LOG_DIR}/error.log'; \
    echo '  CustomLog ${APACHE_LOG_DIR}/access.log combined'; \
    echo '  Header always set X-Content-Type-Options nosniff'; \
    echo '</VirtualHost>'; \
  } > /etc/apache2/sites-available/000-default.conf

# --- Systempakete / Libs für PHP-Extensions ---
RUN apt-get update && apt-get install -y --no-install-recommends \
    curl unzip ca-certificates \
    pkg-config g++ \
    libicu-dev \
    libonig-dev \
    libxslt1-dev \
    libzip-dev \
    libpng-dev libjpeg62-turbo-dev libfreetype6-dev libwebp-dev \
    libxml2-dev \
    libcurl4-openssl-dev \
    imagemagick libmagickwand-dev \
 && rm -rf /var/lib/apt/lists/*

# --- PHP-Extensions ---
RUN docker-php-ext-configure gd --with-freetype --with-jpeg --with-webp \
 && docker-php-ext-install -j"$(nproc)" xsl mbstring pdo pdo_mysql zip gd opcache intl \
 && { pecl install imagick && docker-php-ext-enable imagick || true; }

# WebP-Unterstützung verifizieren (GD muss WebP können; Imagick nur warnen)
RUN php -r 'if (!function_exists("imagewebp")) { fwrite(STDERR, "GD WebP support missing\n"); exit(1); }' \
 && php -r 'try { if (extension_loaded("imagick") && !Imagick::queryFormats("WEBP")) { fwrite(STDERR, "Warnung: Imagick ohne WebP-Unterstützung\n"); } } catch (Throwable) { fwrite(STDERR, "Warnung: Imagick-Check fehlgeschlagen\n"); }'

# --- Optionaler Build-Cache für wSetup.zip ---
ARG WSETUP_URL="https://dev.weblication.de/dev/downloads/wSetup.zip"
RUN set -eux; mkdir -p /opt/weblication; \
    if curl -fSL "$WSETUP_URL" -o /opt/weblication/wSetup.zip; then \
      echo "wSetup.zip gecached."; \
    else \
      echo "WARN: wSetup.zip konnte beim Build nicht geladen werden – wird zur Laufzeit versucht."; \
    fi

# --- Entrypoint & Agenten-Regeln ---
COPY entrypoint.sh /usr/local/bin/entrypoint.sh
COPY sync-agent-rules.sh /usr/local/bin/sync-agent-rules.sh
COPY weblication-rules /opt/weblication/weblication-rules
RUN chmod +x /usr/local/bin/entrypoint.sh /usr/local/bin/sync-agent-rules.sh \
 && chown -R www-data:www-data /var/www/html

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
CMD ["apache2-foreground"]
