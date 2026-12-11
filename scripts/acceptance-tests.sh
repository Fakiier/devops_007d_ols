#!/usr/bin/env bash
# Pruebas de aceptacion de ms-productos contra un entorno desplegado.
# Se ejecutan en staging; si alguna falla, el pipeline no despliega en produccion.
#
# Uso: scripts/acceptance-tests.sh <url-base>
#   ej: scripts/acceptance-tests.sh http://localhost:8080
# Variables:
#   JWT_SECRET     clave con la que el servicio valida los tokens (obligatoria)
#   EXPECT_ISTIO   "true" para exigir que la respuesta pase por el gateway de Istio
#   REPORT_FILE    archivo Markdown donde se escribe el resultado (opcional)
set -uo pipefail

BASE_URL="${1:?Uso: $0 <url-base>}"
BASE_URL="${BASE_URL%/}"
: "${JWT_SECRET:?Falta JWT_SECRET}"
EXPECT_ISTIO="${EXPECT_ISTIO:-false}"
REPORT_FILE="${REPORT_FILE:-}"
API="$BASE_URL/api/v1/productos"

passed=0
failed=0
results=()
BODY=$(mktemp)
HEADERS=$(mktemp)
trap 'rm -f "$BODY" "$HEADERS"' EXIT

b64url() { openssl base64 -A | tr '+/' '-_' | tr -d '='; }

# Genera un JWT firmado con la misma clave que usa el servicio.
# El algoritmo se elige segun el largo de la clave, igual que Keys.hmacShaKeyFor de jjwt.
make_jwt() {
  local role="$1" exp_offset="${2:-600}" now alg bits header payload signature
  now=$(date +%s)
  if   [[ "${#JWT_SECRET}" -ge 64 ]]; then alg=HS512; bits=512
  elif [[ "${#JWT_SECRET}" -ge 48 ]]; then alg=HS384; bits=384
  else alg=HS256; bits=256; fi
  header=$(printf '{"alg":"%s","typ":"JWT"}' "$alg" | b64url)
  payload=$(printf '{"sub":"aceptacion-%s","role":"%s","iat":%d,"exp":%d}' \
    "${role,,}" "$role" "$now" "$((now + exp_offset))" | b64url)
  signature=$(printf '%s.%s' "$header" "$payload" \
    | openssl dgst -binary "-sha${bits}" -hmac "$JWT_SECRET" | b64url)
  printf '%s.%s.%s' "$header" "$payload" "$signature"
}

# request <metodo> <url> [token] [json]  -> deja el codigo HTTP en $STATUS
request() {
  local method="$1" url="$2" token="${3:-}" data="${4:-}"
  local args=(-s -o "$BODY" -D "$HEADERS" -w '%{http_code}' -X "$method" --max-time 15)
  [[ -n "$token" ]] && args+=(-H "Authorization: Bearer $token")
  [[ -n "$data" ]] && args+=(-H "Content-Type: application/json" -d "$data")
  STATUS=$(curl "${args[@]}" "$url") || STATUS="000"
}

check() {
  local name="$1" ok="$2" detail="$3"
  if [[ "$ok" = "true" ]]; then
    passed=$((passed + 1)); results+=("| ✅ | $name | $detail |"); echo "PASA  $name ($detail)"
  else
    failed=$((failed + 1)); results+=("| ❌ | $name | $detail |"); echo "FALLA $name ($detail)"
    echo "      respuesta: $(head -c 300 "$BODY")"
  fi
}

in_list() { [[ " $2 " == *" $1 "* ]]; }

ADMIN_TOKEN=$(make_jwt ADMIN)
USER_TOKEN=$(make_jwt USER)
EXPIRED_TOKEN=$(make_jwt ADMIN -60)
NOMBRE="Producto aceptacion $(date +%s)"

echo "Pruebas de aceptacion contra $BASE_URL"

# 1. El servicio esta disponible
request GET "$BASE_URL/actuator/health"
estado=$(jq -r '.status // empty' "$BODY" 2>/dev/null)
check "El servicio responde UP en /actuator/health" "$([[ "$STATUS" = 200 ]] && [[ "$estado" = UP ]] && echo true || echo false)" "HTTP $STATUS, status=$estado"

# 2. La solicitud entro por el gateway de Istio
if [[ "$EXPECT_ISTIO" = "true" ]]; then
  servidor=$(grep -i '^server:' "$HEADERS" | tr -d '\r' | cut -d' ' -f2-)
  check "La solicitud pasa por el ingress gateway de Istio" "$([[ "$servidor" = istio-envoy ]] && echo true || echo false)" "server: ${servidor:-sin cabecera}"
fi

# 3. Seguridad: sin token, con token vencido o con rol insuficiente no se puede operar
request GET "$API"
check "Sin token no se puede listar productos" "$(in_list "$STATUS" "401 403" && echo true || echo false)" "HTTP $STATUS"

request GET "$API" "$EXPIRED_TOKEN"
check "Un token vencido es rechazado" "$(in_list "$STATUS" "401 403" && echo true || echo false)" "HTTP $STATUS"

request GET "$API" "token.invalido.xyz"
check "Un token mal firmado es rechazado" "$(in_list "$STATUS" "401 403" && echo true || echo false)" "HTTP $STATUS"

request POST "$API" "$USER_TOKEN" '{"nombre":"No deberia crearse","categoria":"GAME","precio":10,"stock":1}'
check "Un usuario sin rol ADMIN no puede crear productos" "$([[ "$STATUS" = 403 ]] && echo true || echo false)" "HTTP $STATUS"

# 4. Flujo principal del catalogo con un ADMIN
request POST "$API" "$ADMIN_TOKEN" "{\"nombre\":\"$NOMBRE\",\"categoria\":\"COMIC\",\"precio\":14.99,\"descripcion\":\"Creado por las pruebas de aceptacion\",\"stock\":5}"
ID=$(jq -r '.producto.id // empty' "$BODY" 2>/dev/null)
check "Un ADMIN crea un producto" "$([[ "$STATUS" = 201 ]] && [[ -n "$ID" ]] && echo true || echo false)" "HTTP $STATUS, id=${ID:-ninguno}"

if [[ -n "$ID" ]]; then
  request GET "$API/$ID" "$USER_TOKEN"
  nombre=$(jq -r '.nombre // empty' "$BODY" 2>/dev/null)
  check "Un usuario autenticado consulta el producto creado" "$([[ "$STATUS" = 200 ]] && [[ "$nombre" = "$NOMBRE" ]] && echo true || echo false)" "HTTP $STATUS"

  request GET "$API" "$USER_TOKEN"
  aparece=$(jq --argjson id "$ID" '[.productos[]? | select(.id == $id)] | length' "$BODY" 2>/dev/null)
  check "El producto aparece en el listado" "$([[ "$STATUS" = 200 ]] && [[ "${aparece:-0}" -ge 1 ]] && echo true || echo false)" "HTTP $STATUS"

  request GET "$API/exists/$ID" "$USER_TOKEN"
  existe=$(jq -r '.exists // empty' "$BODY" 2>/dev/null)
  check "El endpoint exists confirma el producto" "$([[ "$STATUS" = 200 ]] && [[ "$existe" = true ]] && echo true || echo false)" "HTTP $STATUS, exists=$existe"

  request DELETE "$API/$ID" "$ADMIN_TOKEN"
  check "Un ADMIN elimina el producto" "$([[ "$STATUS" = 200 ]] && echo true || echo false)" "HTTP $STATUS"

  request GET "$API/$ID" "$ADMIN_TOKEN"
  check "El producto eliminado ya no existe" "$([[ "$STATUS" = 404 ]] && echo true || echo false)" "HTTP $STATUS"
fi

# 5. Validaciones de datos
request POST "$API" "$ADMIN_TOKEN" '{"nombre":"Precio invalido","categoria":"COMIC","precio":-5,"stock":1}'
check "Un precio negativo es rechazado" "$([[ "$STATUS" = 400 ]] && echo true || echo false)" "HTTP $STATUS"

request POST "$API" "$ADMIN_TOKEN" '{"nombre":"Categoria invalida","categoria":"LIBRO","precio":5,"stock":1}'
check "Una categoria fuera de GAME/COMIC es rechazada" "$([[ "$STATUS" = 400 ]] && echo true || echo false)" "HTTP $STATUS"

request GET "$API/999999999" "$ADMIN_TOKEN"
check "Un producto inexistente responde 404" "$([[ "$STATUS" = 404 ]] && echo true || echo false)" "HTTP $STATUS"

total=$((passed + failed))
echo
echo "Resultado: $passed de $total pruebas pasaron"

if [[ -n "$REPORT_FILE" ]]; then
  {
    echo "### Pruebas de aceptacion: $passed de $total pasaron"
    echo
    echo "| | Prueba | Detalle |"
    echo "|---|---|---|"
    printf '%s\n' "${results[@]}"
  } > "$REPORT_FILE"
fi

[[ "$failed" -eq 0 ]]
