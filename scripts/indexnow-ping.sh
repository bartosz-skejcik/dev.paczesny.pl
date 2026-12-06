#!/bin/bash
# IndexNow dla dev.paczesny.pl: zgłasza TYLKO podane, zmienione adresy (nigdy całej witryny).
# Użycie:
#   scripts/indexnow-ping.sh https://dev.paczesny.pl/ https://dev.paczesny.pl/blog/some-post
#       bez --send: tylko kontrole i wypisanie JSON-a (nic nie wysyła)
#   scripts/indexnow-ping.sh --send <adres> [<adres> ...]
#       wysyła POST na https://api.indexnow.org/indexnow (po wdrożeniu, gdy plik klucza jest na żywo)
# Odpowiedź 200 = przyjęte, 202 = przyjęte, klucz w weryfikacji (pierwsze zgłoszenie).
# 403 = klucz nie pasuje do pliku, 422 = adres spoza hosta, 429 = za dużo zgłoszeń (traktowane jak spam).
# Klucz jest jawny z definicji protokołu: leży w public/<klucz>.txt i na serwerze pod /<klucz>.txt.
set -euo pipefail

HOST=dev.paczesny.pl
KEY=415a670890d15674cb4a84b2b0bfaa59
KEY_URL="https://$HOST/$KEY.txt"
ENDPOINT=https://api.indexnow.org/indexnow
MAX_URLS=100   # zabezpieczenie: to skrypt do kilku zmienionych stron, nie do całej mapy

SEND=0
if [[ "${1:-}" == "--send" ]]; then SEND=1; shift; fi
if [[ $# -eq 0 ]]; then
  echo "Podaj zmienione adresy (https://$HOST/...). Cała witryna jest celowo niedozwolona." >&2
  exit 2
fi
if [[ $# -gt $MAX_URLS ]]; then
  echo "STOP: $# adresów (limit $MAX_URLS). IndexNow służy do zmienionych stron, nie całej witryny." >&2
  exit 2
fi
for u in "$@"; do
  if [[ "$u" != "https://$HOST/"* ]]; then
    echo "STOP: adres spoza https://$HOST/: $u" >&2
    exit 2
  fi
  if [[ "$u" =~ [[:space:]\"\\] ]]; then
    echo "STOP: niedozwolony znak w adresie: $u" >&2
    exit 2
  fi
done

# JSON bez zewnętrznych narzędzi (adresy sprawdzone wyżej: bez cudzysłowów, ukośników wstecznych i spacji)
LIST=""
for u in "$@"; do LIST+="${LIST:+,}\"$u\""; done
BODY="{\"host\":\"$HOST\",\"key\":\"$KEY\",\"keyLocation\":\"$KEY_URL\",\"urlList\":[$LIST]}"

echo "$BODY"
if [[ $SEND == 0 ]]; then
  echo "DRY-RUN: nic nie wysłano. Wysyłka: $0 --send <adresy>" >&2
  exit 0
fi

# Plik klucza musi być na żywo i zawierać dokładnie klucz, inaczej IndexNow odrzuci zgłoszenie (403).
LIVE=$(curl -fsS --max-time 15 "$KEY_URL" || true)
if [[ "$LIVE" != "$KEY" ]]; then
  echo "STOP: $KEY_URL nie zwraca klucza (najpierw wdróż public/$KEY.txt)." >&2
  exit 1
fi

CODE=$(curl -sS --max-time 30 -o /dev/stderr -w '%{http_code}' -X POST "$ENDPOINT" \
  -H 'Content-Type: application/json; charset=utf-8' --data "$BODY")
echo "IndexNow HTTP $CODE"
[[ "$CODE" == 200 || "$CODE" == 202 ]] || exit 1
