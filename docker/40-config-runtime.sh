#!/bin/sh
# Gera /config.js na subida do container com as variáveis do Easypanel (URL e chave PUBLICÁVEL do Supabase).
# Assim a configuração não depende de build args. Nunca coloque chaves secretas aqui: este arquivo é público.
set -eu
limpar() { printf '%s' "${1:-}" | tr -d '"\\\n\r<>'; }
URL=$(limpar "${VITE_SUPABASE_URL:-}")
CHAVE=$(limpar "${VITE_SUPABASE_PUBLISHABLE_KEY:-}")
VAPID=$(limpar "${VITE_VAPID_PUBLIC_KEY:-}")
case "$CHAVE" in
  sb_secret_*) echo "ERRO: VITE_SUPABASE_PUBLISHABLE_KEY recebeu uma chave SECRETA. Use a publicável (sb_publishable_...)." >&2; CHAVE="" ;;
esac
cat > /usr/share/nginx/html/config.js <<JS
window.__CONFIG__ = { supabaseUrl: "${URL}", supabaseKey: "${CHAVE}", vapidPublicKey: "${VAPID}" };
JS
echo "config.js gerado (url: ${URL:-vazia})"
