#!/usr/bin/env bash
# Actualiza FleetQ al último tag, reaplicando el parche del Dockerfile (claude --version)
# y el fix de permisos de storage. Uso: ./update-fleetq.sh [vX.Y.Z]  (sin arg = último tag)
set -euo pipefail
cd "$(dirname "$0")"
PHP="php -d disable_functions="""

echo "== fetch tags =="
git fetch --tags --quiet origin
TAG="${1:-$(git tag --sort=-v:refname | head -1)}"
echo "== checkout $TAG =="
# descartar artefactos de build que mutan solos
git checkout -- package-lock.json public/sw.js storage/framework/disposable_domains.json docker/php/Dockerfile 2>/dev/null || true
git checkout -B deploy "$TAG"

echo "== parche Dockerfile (claude no-fatal) =="
sed -i "s@    && claude --version@    ; claude --version || true@" docker/php/Dockerfile

echo "== rebuild + up =="
docker compose build app
docker compose up -d app nginx postgres redis horizon scheduler reverb

echo "== composer / npm / build =="
docker compose exec -T app $PHP /usr/bin/composer install --no-interaction --optimize-autoloader
docker compose exec -T app npm install
docker compose exec -T app npm run build

echo "== migrate + perms + clear =="
docker compose exec -T app $PHP artisan migrate --force
docker compose exec -T -u root app sh -c "chmod -R 0777 storage bootstrap/cache; chown -R www-data:www-data storage bootstrap/cache"
docker compose exec -T app $PHP artisan view:clear
docker compose exec -T app $PHP artisan config:clear
docker compose exec -T app $PHP artisan route:clear

echo "== OK: FleetQ en $(cat .version) =="
