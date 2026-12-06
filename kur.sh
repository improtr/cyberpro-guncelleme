#!/usr/bin/env bash
# CyberPro tek komutla kurulum:
#   curl -fsSL https://raw.githubusercontent.com/improtr/cyberpro-guncelleme/main/kur.sh | sudo bash
# Kurulum kodunu sorar, son sürümü indirir, imzasını doğrular ve kurar. Mevcut kurulum varsa günceller.
# (Şablon: scripts/surum-yayinla.sh açık imza anahtarını yerleştirip güncelleme deposuna koyar.)
set -euo pipefail

ana() {
  ADRES="${CYBERPRO_ADRES:-https://raw.githubusercontent.com/improtr/cyberpro-guncelleme/main}"
  hata() { printf '\033[1;31mHATA: %s\033[0m\n' "$*" >&2; exit 1; }
  adim() { printf '\033[1;36m==> %s\033[0m\n' "$*"; }
  [ "$(id -u)" = 0 ] || hata "Komutu sudo ile çalıştırın: curl -fsSL $ADRES/kur.sh | sudo bash"
  [ "$(uname -s)" = Linux ] || hata "Yalnız Linux sunucularda çalışır."
  [ "$(uname -m)" = x86_64 ] || hata "Yalnız 64 bit Intel/AMD (x86_64) sunucularda çalışır."

  EKSIK=()
  for k in openssl tar gzip; do command -v "$k" >/dev/null 2>&1 || EKSIK+=("$k"); done
  if [ ${#EKSIK[@]} -gt 0 ]; then
    adim "Gerekli araçlar kuruluyor: ${EKSIK[*]}"
    if command -v apt-get >/dev/null 2>&1; then
      { apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq "${EKSIK[@]}"; } >/dev/null </dev/null || hata "Kurulamadı: ${EKSIK[*]}"
    else
      dnf install -y -q "${EKSIK[@]}" >/dev/null </dev/null || hata "Kurulamadı: ${EKSIK[*]}"
    fi
  fi

  umask 077
  T="$(mktemp -d /var/tmp/cyberpro.XXXXXX)"
  trap 'rm -rf "$T"' EXIT
  cat > "$T/imza.pub" <<'ACIK'
-----BEGIN PUBLIC KEY-----
MIICIjANBgkqhkiG9w0BAQEFAAOCAg8AMIICCgKCAgEA3rB1eQBTtvx0qPMNq8k7
g2cENqCKag0ZRD4iFVwJU79pT/YpQgkhJZjghzInln1xuYm0W3CNX3M616EXESdS
THpTtmLqNEgJY4VTaQTGh9vrhEMK1eDdNut9lHAfC7z/p1WDkp8NaCEFwPpX94Wf
9QzNVSRBykqb4qPxuN5Dc5Qib8fDA0LBuXX1WXwANd1C07S5Fsg7prQjnZ0Sev2e
U99otitrs0zghWtIt3vbRlvS32UpWD0fRB60HR1DBwRWY0cWgJnz4Df/q9U0nNRw
CmqNwBjxIn2RBLlC4mFJq/UHc+tqjedO8NKTYtJe/yVYrQQAWT0P4/IP485g3kk5
Pz84sEo9rLlWFM9hDzubFhL5hdxTIMUaOpAvwc5LLof73HFdJ/SfhjlGqt8leZyF
hHfpHbJLi28uQmtbDMfz8l9/MsYLFd2Nww8f3OIQL2MONgkVAAmlFcMcfXosVSfz
PyHBRovqBrl+Cd6PRVcgpzsulm/+4eZFjTHWxvZdhh8HBRQ65Gr+hucU4FL3rZeB
B7dMYNG+ZjdJn8wzpWm+mR4jozL3ZeruoE5ia4O51jjglAjFzuGrLzLCBZZEmxJv
V0HEuuoJTMolJt9mpwww/hekXZevr4gyRuQrw45f+8KAcrkdzGvDx0F4xYIVVG0K
YIDZlduZ12LST8wo9DdE+6ECAwEAAQ==
-----END PUBLIC KEY-----
ACIK
  indir() { curl -fsSL --retry 3 -m "$3" -o "$2" "$ADRES/$1" || hata "İndirilemedi: $ADRES/$1 (sunucunun internet erişimini denetleyin)"; }
  coz() { openssl enc -d -aes-256-cbc -pbkdf2 -iter "$1" -md sha256 -pass "file:$2" 2>/dev/null; }

  # --- Kurulum kodu ---
  indir kurulum.txt "$T/kurulum" 60
  for deneme in 1 2 3; do
    KOD="${CYBERPRO_KOD:-}"
    if [ -z "$KOD" ]; then
      { : < /dev/tty; } 2>/dev/null || hata "Kurulum kodu sorulamadı; komutu bir terminalde çalıştırın."
      read -r -p "Kurulum kodu: " KOD < /dev/tty
    fi
    printf '%s' "$KOD" | tr -d ' \r\n-' | tr '[:lower:]' '[:upper:]' > "$T/kod"
    if [ -s "$T/kod" ] && openssl base64 -d -A < "$T/kurulum" | coz 600000 "$T/kod" > "$T/anahtar" && grep -qaxE '[0-9a-f]{64}' "$T/anahtar"; then break; fi
    [ "$deneme" -lt 3 ] && [ -z "${CYBERPRO_KOD:-}" ] || hata "Kurulum kodu yanlış."
    echo "Kod yanlış, yeniden deneyin."
  done
  rm -f "$T/kod"

  # --- Son sürüm: imzalı bilgi, sonra özeti bilgiyle tutan paket ---
  adim "Son sürüm indiriliyor"
  indir kanal.txt "$T/kanal" 60
  sed -n 1p "$T/kanal" | tr -d '\r\n' > "$T/veri"
  sed -n 2p "$T/kanal" | tr -d '\r\n' | openssl base64 -d -A > "$T/imza"
  openssl dgst -sha256 -verify "$T/imza.pub" -signature "$T/imza" "$T/veri" >/dev/null 2>&1 || hata "Sürüm bilgisinin imzası geçersiz."
  openssl base64 -d -A < "$T/veri" | coz 100000 "$T/anahtar" > "$T/bilgi.json" || hata "Sürüm bilgisi çözülemedi."
  alan() { sed -n "s/^ *\"$1\": \"\([^\"]*\)\".*/\1/p" "$T/bilgi.json" | head -1; }
  PAKET="$(alan paket)"; OZET="$(alan sha256)"
  [[ "$PAKET" =~ ^paket/[A-Za-z0-9._-]+$ && "$OZET" =~ ^[0-9a-f]{64}$ ]] || hata "Sürüm bilgisi eksik."
  indir "$PAKET" "$T/paket.bin" 1800
  echo "$OZET  $T/paket.bin" | sha256sum -c --status || hata "İndirilen paket bozuk, komutu yeniden çalıştırın."
  mkdir "$T/ic"
  coz 100000 "$T/anahtar" < "$T/paket.bin" | tar xz --no-same-owner -p --strip-components=1 -C "$T/ic" || hata "Paket açılamadı."
  (umask 022; bash "$T/ic/kur.sh" --evet </dev/null)
}
ana "$@"
