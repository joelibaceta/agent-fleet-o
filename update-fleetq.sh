#!/usr/bin/env bash
# Actualiza FleetQ preservando nuestro fork: mergea el último tag de upstream
# sobre la rama main (fork) y reconstruye. Uso: ./update-fleetq.sh [vX.Y.Z]
set -euo pipefail
cd "$(dirname "$0")"
PHP="php -d disable_functions="

echo "== fetch tags de upstream (origin) =="
git fetch --tags origin
TAG="${1:-$(git tag --sort=-v:refname | head -1)}"
BR="$(git rev-parse --abbrev-ref HEAD)"
echo "== merge $TAG sobre $BR (conserva nuestros parches) =="
if ! git merge --no-edit "$TAG"; then
  echo "!! CONFLICTO con $TAG. Resuelve a mano:"
  echo "   git status  ->  editar  ->  git add -A && git commit"
  echo "   luego: docker compose build app horizon scheduler && docker compose up -d --force-recreate && docker compose restart nginx"
  exit 1
fi

echo "== rebuild de las 3 imágenes (app, horizon, scheduler) + recreate =="
docker compose build app horizon scheduler
docker compose up -d --force-recreate app horizon scheduler reverb
docker compose restart nginx   # re-resuelve la IP de app (evita 502)

echo "== composer / npm / build / migrate / permisos =="
docker compose exec -T app $PHP /usr/bin/composer install --no-interaction --optimize-autoloader
docker compose exec -T app npm install
docker compose exec -T app npm run build
docker compose exec -T app $PHP artisan migrate --force
docker compose exec -T -u root app sh -c "chmod -R 0777 storage bootstrap/cache; chown -R www-data:www-data storage bootstrap/cache"
docker compose exec -T app $PHP artisan view:clear
docker compose exec -T app $PHP artisan config:clear
docker compose restart horizon scheduler   # recargan config en memoria

echo "== push del merge al fork =="
git push fork HEAD

echo "== OK: FleetQ en $(cat .version) =="
