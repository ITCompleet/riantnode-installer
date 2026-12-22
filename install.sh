#!/usr/bin/env bash
# ---------------------------------------------------------------------------
#  RiantNode installer
#  Pterodactyl, een webserver of allebei, op je eigen server. Draai hem
#  opnieuw om iets toe te voegen, bij te werken, te controleren of weg te halen.
#
#  Gebruik:   bash <(curl -fsSL https://raw.githubusercontent.com/ITCompleet/riantnode-installer/main/install.sh)
#  Hulp:      bash install.sh --help
#
#  Open source onder de MIT-licentie. Pterodactyl zelf is een project van de
#  Pterodactyl-ontwikkelaars (pterodactyl.io), niet van RiantNode.
# ---------------------------------------------------------------------------
set -Eeuo pipefail

VERSIE="2.0.0-beta"
LOG=/var/log/riantnode-installer.log
GEGEVENS=/root/riantnode-installer.txt
PANEEL=/var/www/pterodactyl
WERKMAP=/var/lib/riantnode-installer
STAAT_MAP=/etc/riantnode
STAAT=$STAAT_MAP/installer.env
SITES_MAP=$STAAT_MAP/sites
BACKUP_MAP=/root/riantnode-backup
BEWAAR_MAP=/root/riantnode-bewaard
WELKOM_MAP=/usr/share/riantnode
GAME_EGGS="https://raw.githubusercontent.com/pterodactyl/game-eggs/main"
GENERIC_EGGS="https://raw.githubusercontent.com/pelican-eggs/generic/main"
# IP-reeksen van RiantNode-VPS'en (VirtFusion op node01, gelezen 02-12-2026). Uit 45.140.140.0/26 zijn
# alleen .38 t/m .40 (Hercul, 07-12-2026) en .42 (13-12-2026) van ons, dus die staan er los in. Zo ook .15 t/m .17
# uit 94.154.115.0/26 (22-12-2026).
RIANT_REEKSEN="45.137.205.128/25 45.140.142.192/26 45.140.140.38/32 45.140.140.39/32 45.140.140.40/32 45.140.140.42/32 94.154.115.15/32 94.154.115.16/32 94.154.115.17/32"
MC_POORTEN="25565-25574"
# Logo en lettertypen (Bitter en IBM Plex Sans, OFL) komen uit deze repo en worden in de pagina ingebakken:
# zo laadt een welkomstpagina niets van Google of anderen. Controlesommen houden de bestanden eerlijk.
MERK_URL=${RN_MERK_URL:-https://raw.githubusercontent.com/ITCompleet/riantnode-installer/main/assets}
MERK_BESTANDEN=(
  "logo-op-donker.svg|3dcd0f875ce65b4e275cd0ae81c8584ff7ad7f23a56bb0edf02c54ca6641ebc6"
  "favicon.svg|6a9e994f2072d21d0ddcc096314e2058d4daf870453b48f15f83b821029e7337"
  "bitter.woff2|b00cde4d8d601cf60ee17e0a24d7c22ed00cf636692f7daf44d5916dbac83de7"
  "plexsans.woff2|c97e911bbb620e43d49a14150c7cade1070a3f0a9211a88e414bd7d6e9afa5b8"
)
TTY=/dev/tty
export DEBIAN_FRONTEND=noninteractive
export LC_ALL=C.UTF-8

# Eggs die je kunt kiezen: id|naam|bron (pad)|poorten
EGGS=(
  "fivem|FiveM met txAdmin|$GAME_EGGS/gta/fivem/egg-five-m.json|30120-30129 40120-40129"
  "redm|RedM|$GAME_EGGS/rdr/redm/egg-red-m.json|30120-30129 40120-40129"
  "rust|Rust|$GAME_EGGS/rust/rust_autowipe/egg-rust-autowipe.json|28015-28024"
  "palworld|Palworld|$GAME_EGGS/palworld/egg-palworld.json|8211-8220"
  "valheim|Valheim|$GAME_EGGS/valheim/valheim_vanilla/egg-valheim.json|2456-2465"
  "node|Discord-bot (Node.js)|$GENERIC_EGGS/nodejs/egg-pterodactyl-nodejs-generic.json|8100-8109"
  "python|Discord-bot (Python)|$GENERIC_EGGS/python/egg-pterodactyl-python-generic.json|8100-8109"
)
egg_veld() { # id, veldnummer (2 naam, 3 url, 4 poorten)
  local e; for e in "${EGGS[@]}"; do [[ ${e%%|*} == "$1" ]] && { cut -d'|' -f"$2" <<<"$e"; return 0; }; done; return 1
}
egg_bron() { local u; u=$(egg_veld "$1" 3); case $u in *game-eggs*) echo "pterodactyl/game-eggs" ;; *) echo "pelican-eggs/generic" ;; esac; }

# ---------------------------------------------------------------------------
#  Kleuren en vormen
# ---------------------------------------------------------------------------
R="" B="" D="" ERTS="" ERTS_BG="" INKT="" ROOD="" GROEN="" GEEL=""
VERLOOP=("" "" "" "" "" "")
KLEUR=0
kleuren() {
  if [[ -t 1 && -z "${NO_COLOR:-}" && "${TERM:-dumb}" != "dumb" ]]; then
    KLEUR=1
    R=$'\e[0m' B=$'\e[1m' D=$'\e[2m'
    if [[ "${COLORTERM:-}" == "truecolor" || "${COLORTERM:-}" == "24bit" ]]; then
      ERTS=$'\e[38;2;200;150;44m' ERTS_BG=$'\e[48;2;200;150;44m' INKT=$'\e[38;2;30;25;21m'
      ROOD=$'\e[38;2;226;92;68m' GROEN=$'\e[38;2;126;186;96m' GEEL=$'\e[38;2;232;184;84m'
      VERLOOP=($'\e[38;2;240;196;96m' $'\e[38;2;226;178;72m' $'\e[38;2;210;160;52m'
               $'\e[38;2;200;150;44m' $'\e[38;2;176;128;36m' $'\e[38;2;140;100;28m')
    else
      ERTS=$'\e[38;5;178m' ERTS_BG=$'\e[48;5;178m' INKT=$'\e[38;5;234m'
      ROOD=$'\e[38;5;167m' GROEN=$'\e[38;5;107m' GEEL=$'\e[38;5;222m'
      VERLOOP=($'\e[38;5;222m' $'\e[38;5;221m' $'\e[38;5;178m' $'\e[38;5;178m' $'\e[38;5;136m' $'\e[38;5;94m')
    fi
  fi
}

heeft_tty() { { : <"$TTY"; } 2>/dev/null; }

breedte() {
  local c=80
  if heeft_tty; then c=$( { stty size <"$TTY"; } 2>/dev/null | awk '{print $2}') || true; fi
  [[ "$c" =~ ^[0-9]+$ && "$c" -gt 20 ]] || c=80
  echo "$c"
}

lijn() { # teken, lengte
  local s
  printf -v s '%*s' "$2" ''
  printf '%s' "${s// /$1}"
}

woordmerk() { printf '%s%s%s Riant %s%sNode%s%s.%s' "$ERTS_BG" "$INKT" "$B" "$R" "$B" "$R" "$ERTS" "$R"; }

# Blokletters, zes regels hoog
declare -A LETTER=(
  [R0]='██████╗ ' [R1]='██╔══██╗' [R2]='██████╔╝' [R3]='██╔══██╗' [R4]='██║  ██║' [R5]='╚═╝  ╚═╝'
  [I0]='██╗' [I1]='██║' [I2]='██║' [I3]='██║' [I4]='██║' [I5]='╚═╝'
  [A0]=' █████╗ ' [A1]='██╔══██╗' [A2]='███████║' [A3]='██╔══██║' [A4]='██║  ██║' [A5]='╚═╝  ╚═╝'
  [N0]='███╗   ██╗' [N1]='████╗  ██║' [N2]='██╔██╗ ██║' [N3]='██║╚██╗██║' [N4]='██║ ╚████║' [N5]='╚═╝  ╚═══╝'
  [T0]='████████╗' [T1]='╚══██╔══╝' [T2]='   ██║   ' [T3]='   ██║   ' [T4]='   ██║   ' [T5]='   ╚═╝   '
  [O0]=' ██████╗ ' [O1]='██╔═══██╗' [O2]='██║   ██║' [O3]='██║   ██║' [O4]='╚██████╔╝' [O5]=' ╚═════╝ '
  [D0]='██████╗ ' [D1]='██╔══██╗' [D2]='██║  ██║' [D3]='██║  ██║' [D4]='██████╔╝' [D5]='╚═════╝ '
  [E0]='███████╗' [E1]='██╔════╝' [E2]='█████╗  ' [E3]='██╔══╝  ' [E4]='███████╗' [E5]='╚══════╝'
  [K0]='██╗  ██╗' [K1]='██║ ██╔╝' [K2]='█████╔╝ ' [K3]='██╔═██╗ ' [K4]='██║  ██╗' [K5]='╚═╝  ╚═╝'
  [L0]='██╗     ' [L1]='██║     ' [L2]='██║     ' [L3]='██║     ' [L4]='███████╗' [L5]='╚══════╝'
  [P0]='   ' [P1]='   ' [P2]='   ' [P3]='   ' [P4]='██╗' [P5]='╚═╝'
)
blokwoord() { # woord (letters uit LETTER, P = punt), regel
  local w=$1 i=$2 s="" k
  for (( k=0; k<${#w}; k++ )); do s+=${LETTER[${w:k:1}$i]}; done
  printf '%s' "$s"
}

logo() {
  local i
  echo
  if [[ $(breedte) -ge 82 ]]; then
    for i in 0 1 2 3 4 5; do
      printf '  %s%s%s%s%s%s%s%s\n' "${VERLOOP[$i]}" "$B" "$(blokwoord RIANT "$i")" "$(blokwoord NODE "$i")" "$R" "$ERTS$B" "$(blokwoord P "$i")" "$R"
    done
  else
    printf '  %s\n' "$(woordmerk)"
  fi
  echo
  printf '  %sInstaller%s  %s·%s  Pterodactyl, webserver of allebei  %s·%s  %sv%s%s\n' \
    "$B" "$R" "$ERTS" "$R" "$ERTS" "$R" "$D" "$VERSIE" "$R"
  printf '  %s%s%s\n' "$ERTS" "$(lijn '━' $(( $(breedte) > 82 ? 78 : $(breedte) - 4 )))" "$R"
}

kop() {
  local w; w=$(breedte); (( w > 82 )) && w=82
  local t=" $1 "
  local rest=$(( w - ${#t} - 6 ))
  (( rest < 2 )) && rest=2
  printf '\n  %s%s▐█▌%s%s%s%s %s%s%s\n' "$ERTS_BG" "$INKT" "$R" "$B" "$t" "$R" "$D" "$(lijn '─' "$rest")" "$R"
}

info()  { printf '  %s●%s %s\n' "$ERTS" "$R" "$*"; }
goed()  { printf '  %s●%s %s\n' "$GROEN" "$R" "$*"; }
let_op(){ printf '  %s▲%s %s\n' "$GEEL" "$R" "$*"; }
fout()  { printf '  %s■%s %s%s%s\n' "$ROOD" "$R" "$B" "$*" "$R" >&2; }
grijs() { printf '    %s%s%s\n' "$D" "$*" "$R"; }

stop_met() { echo; fout "$1"; [[ -n "${2:-}" ]] && grijs "$2"; echo; exit 1; }
klaar_zonder() { echo; info "${1:-Er is niets veranderd. Tot de volgende keer.}"; echo; exit 0; }

# ---------------------------------------------------------------------------
#  Vragen
# ---------------------------------------------------------------------------
NIET_INTERACTIEF=0

vraag() { # variabele, label, uitleg, standaard
  local __var=$1 label=$2 uitleg=$3 std=${4:-} antw=""
  if [[ -n "${!__var:-}" ]]; then return 0; fi
  if [[ $NIET_INTERACTIEF == 1 ]]; then printf -v "$__var" '%s' "$std"; return 0; fi
  printf '\n  %s▸%s %s%s%s\n' "$ERTS" "$R" "$B" "$label" "$R"
  [[ -n "$uitleg" ]] && printf '    %s%s%s\n' "$D" "$uitleg" "$R"
  if [[ -n "$std" ]]; then printf '    %s›%s %s[%s]%s ' "$ERTS" "$R" "$D" "$std" "$R"; else printf '    %s›%s ' "$ERTS" "$R"; fi
  IFS= read -r antw <"$TTY" || antw=""
  printf -v "$__var" '%s' "${antw:-$std}"
}

vraag_jn() { # variabele, label, uitleg, standaard j/n
  local __var=$1 label=$2 uitleg=$3 std=$4 antw=""
  if [[ -n "${!__var:-}" ]]; then
    case "${!__var}" in j|J|ja|y|Y|yes|1|true) printf -v "$__var" j ;; *) printf -v "$__var" n ;; esac
    return 0
  fi
  if [[ $NIET_INTERACTIEF == 1 ]]; then printf -v "$__var" '%s' "$std"; return 0; fi
  local keuze="Y/n"; [[ $std == n ]] && keuze="y/N"
  printf '\n  %s▸%s %s%s%s %s(%s)%s\n' "$ERTS" "$R" "$B" "$label" "$R" "$D" "$keuze" "$R"
  [[ -n "$uitleg" ]] && printf '    %s%s%s\n' "$D" "$uitleg" "$R"
  printf '    %s›%s ' "$ERTS" "$R"
  IFS= read -r antw <"$TTY" || antw=""
  antw=${antw:-$std}
  case "$antw" in j|J|ja|Ja|JA|y|Y|yes|Yes) printf -v "$__var" j ;; *) printf -v "$__var" n ;; esac
}

# Menu: MENU bevat regels "actie|label|uitleg|reden-niet-beschikbaar|extra". actie "kop" is een tussenkop.
MENU=() KEUZE=""
menu() { # titel, standaard-actie (mag leeg)
  local titel=$1 std=${2:-} item actie label uitleg uit extra nr=0 k stdnr=""
  local -a acties=()
  [[ -n "$titel" ]] && kop "$titel"
  local breed=1 tel=0
  for item in "${MENU[@]}"; do IFS='|' read -r actie label uitleg uit extra <<<"$item"; [[ $actie != kop && -z "$uit" ]] && tel=$(( tel + 1 )); done
  (( tel >= 10 )) && breed=2
  for item in "${MENU[@]}"; do
    IFS='|' read -r actie label uitleg uit extra <<<"$item"
    if [[ $actie == kop ]]; then printf '\n  %s%s%s\n' "$ERTS$B" "$label" "$R"; continue; fi
    if [[ -n "$uit" ]]; then
      printf '   %s %*s %s  %s%s%s\n' "$D" "$breed" "·" "$R" "$D" "$label" "$R"
      grijs "    $uit"
      continue
    fi
    nr=$(( nr + 1 )); acties[$nr]=$actie
    [[ $actie == "$std" ]] && stdnr=$nr
    printf '   %s%s %*d %s  %s%s%s%s\n' "$ERTS_BG" "$INKT$B" "$breed" "$nr" "$R" "$B" "$label" "$R" "${extra:+ $ERTS$extra$R}"
    [[ -n "$uitleg" ]] && grijs "    $uitleg"
  done
  while true; do
    if [[ -n "$stdnr" ]]; then printf '\n    %s›%s %s[%s]%s ' "$ERTS" "$R" "$D" "$stdnr" "$R"; else printf '\n    %s›%s ' "$ERTS" "$R"; fi
    IFS= read -r k <"$TTY" || k=""
    k=${k:-$stdnr}
    if [[ "$k" =~ ^[0-9]+$ ]] && (( k >= 1 && k <= nr )); then KEUZE=${acties[$k]}; return 0; fi
    if (( nr == 1 )); then let_op "Kies 1."; elif (( nr == 2 )); then let_op "Kies 1 of 2."; else let_op "Kies 1 tot en met $nr."; fi
  done
}

geheim() { # sterk wachtwoord, alleen letters en cijfers
  local s=""
  while (( ${#s} < 28 )); do
    s+=$(head -c 96 /dev/urandom | base64 -w0)
    s=${s//[^A-Za-z0-9]/}
  done
  printf '%s' "${s:0:${1:-28}}"
}

# ---------------------------------------------------------------------------
#  Stappen met voortgang
# ---------------------------------------------------------------------------
STAP=0
STAPPEN=0
KIND=0
BEGIN=0

tijd() { printf '%d:%02d' $(( $1 / 60 )) $(( $1 % 60 )); }

balk() {
  local cellen=14 vol
  vol=$(( STAP * cellen / STAPPEN ))
  printf '%s%s%s%s%s' "$ERTS" "$(lijn '▰' "$vol")" "$D" "$(lijn '▱' $(( cellen - vol )))" "$R"
}

stap() { # titel, functie
  local titel=$1; shift
  STAP=$(( STAP + 1 ))
  local nr; printf -v nr '%02d/%02d' "$STAP" "$STAPPEN"
  printf '\n===== [%s] %s (%s) =====\n' "$nr" "$titel" "$(date '+%F %T')" >>"$LOG"
  ( set -Eeuo pipefail; "$@" ) >>"$LOG" 2>&1 &
  KIND=$!
  local start=$SECONDS frames=('⠋' '⠙' '⠹' '⠸' '⠼' '⠴' '⠦' '⠧' '⠇' '⠏') i=0
  if [[ $KLEUR == 1 ]]; then
    printf '\e[?25l'
    while kill -0 "$KIND" 2>/dev/null; do
      printf '\r  %s%s%s  %s  %s%s%s  %-34s %s%s%s ' "$ERTS" "${frames[i]}" "$R" "$(balk)" "$D" "$nr" "$R" "$titel" "$D" "$(tijd $(( SECONDS - start )))" "$R"
      i=$(( (i + 1) % 10 ))
      sleep 0.1
    done
  else
    printf '  [%s] %s ... ' "$nr" "$titel"
  fi
  local code=0
  wait "$KIND" || code=$?
  KIND=0
  local duur; duur=$(tijd $(( SECONDS - start )))
  if [[ $code -eq 0 ]]; then
    if [[ $KLEUR == 1 ]]; then
      printf '\r  %s●%s  %s  %s%s%s  %-34s %s%s%s \n' "$GROEN" "$R" "$(balk)" "$D" "$nr" "$R" "$titel" "$D" "$duur" "$R"
    else
      printf 'klaar (%s)\n' "$duur"
    fi
  else
    if [[ $KLEUR == 1 ]]; then
      printf '\r  %s■%s  %s  %s%s%s  %s%-34s%s %s%s%s \n' "$ROOD" "$R" "$(balk)" "$D" "$nr" "$R" "$B" "$titel" "$R" "$D" "$duur" "$R"
      printf '\e[?25h'
    else
      printf 'mislukt (%s)\n' "$duur"
    fi
    echo
    fout "Deze stap is mislukt (code $code). De laatste regels uit het logboek:"
    echo
    tail -n 18 "$LOG" | sed "s/^/    ${D}│${R} /"
    echo
    grijs "Het hele logboek: $LOG"
    [[ -f "$GEGEVENS" ]] && grijs "Je gegevens tot nu toe: $GEGEVENS"
    grijs "Kom je er niet uit? Meld het op github.com/ITCompleet/riantnode-installer en stuur dit logboek mee."
    echo
    exit 1
  fi
}

voer_uit() { # titel van het blok; PLAN bevat "titel|functie"
  STAP=0; STAPPEN=${#PLAN[@]}; BEGIN=$SECONDS
  touch "$LOG"; chmod 600 "$LOG"
  mkdir -p "$WERKMAP"; chmod 755 "$WERKMAP"
  kop "$1"
  echo
  local p
  for p in "${PLAN[@]}"; do stap "${p%%|*}" "${p#*|}"; done
}

opruimen() {
  local code=$?
  if [[ $KIND -gt 0 ]]; then kill "$KIND" 2>/dev/null || true; fi
  [[ $KLEUR == 1 ]] && printf '\e[?25h'
  rm -f "$WERKMAP/helper.php" 2>/dev/null || true
  exit "$code"
}
trap opruimen EXIT
trap 'echo; fout "Afgebroken."; exit 130' INT TERM

# ---------------------------------------------------------------------------
#  Hulp
# ---------------------------------------------------------------------------
hulp() {
  kleuren
  logo
  cat <<EOF

  ${B}Gebruik${R}
    bash install.sh              kijkt wat er staat en laat je kiezen
    bash install.sh --help       deze uitleg

  ${B}Wat je kunt kiezen${R}
    Pterodactyl    installeren, eggs of een node toevoegen, bijwerken, controleren, verwijderen
    Webserver      installeren, een site toevoegen of verwijderen, bijwerken, controleren, verwijderen
    Draai de installer gewoon opnieuw: het menu past zich aan op wat er al staat.

  ${B}Zonder vragen${R} (RN_JA=1)
    RN_ACTIE        pterodactyl | site | bijwerken | controleren     (standaard: pterodactyl)

    Pterodactyl
    RN_MODUS        alles | panel | wings                 (standaard: alles)
    RN_DOMEIN       domein van panel en node, leeg = alleen IP zonder SSL
    RN_EMAIL        e-mail van de beheerder, ook voor Let's Encrypt
    RN_NAAM         naam van het panel                     (standaard: het domein, anders Pterodactyl)
    RN_EGGS         eggs, met spaties: fivem redm rust palworld valheim node python   (standaard: fivem)
    RN_WELKOM       y/n  welkomstbericht bij de eerste inlog (standaard: y)
    RN_DB_OPEN      y/n  database openzetten voor je eigen pc (standaard: n, gebruik een SSH-tunnel)
    RN_GEBRUIKER    gebruikersnaam van de beheerder        (standaard: beheer)
    RN_WACHTWOORD   wachtwoord van de beheerder            (leeg = sterk, gegenereerd)
    RN_TIJDZONE     tijdzone                               (standaard: Europe/Amsterdam)
    RN_SSL          y/n  certificaat via Let's Encrypt     (standaard: y met domein)
    RN_FIREWALL     y/n  firewall (ufw) instellen          (standaard: y)
    RN_POORTEN      poortreeksen voor servers              (standaard: volgt uit je eggs)
    RN_PANEEL_POORT poort voor het panel zonder domein     (alleen als 80 al bezet is)
    RN_KOPPEL       bij RN_MODUS=wings: het commando uit het panel (Configuration, Generate Token)

    Site
    RN_SITE_DOMEIN  domein van de site, leeg = op het IP-adres
    RN_SITE_SOORT   statisch | php | doorsturen          (standaard: statisch)
    RN_SITE_DB      y/n  database erbij (bij php)        (standaard: n)
    RN_SITE_APP     poort van je app (bij doorsturen)    (standaard: 3000)
    RN_SITE_POORT   poort zonder domein, als 80 al bezet is

    Bijwerken
    RN_FORCEER      y  ook bijwerken als er een thema of addon is gevonden (aangepaste bestanden worden overschreven)

  ${B}Voorbeeld${R}
    RN_JA=1 RN_DOMEIN=panel.voorbeeld.nl RN_EMAIL=jij@voorbeeld.nl bash install.sh

  Met een domein vraagt de installer zelf een certificaat aan bij Let's Encrypt.
  Daarmee ga je akkoord met hun voorwaarden: letsencrypt.org/repository

EOF
}

# ---------------------------------------------------------------------------
#  Controles vooraf
# ---------------------------------------------------------------------------
OS_ID="" OS_VERSIE="" OS_NAAM="" ARCH="" PV="" PHP="" REDIS=""
PANEEL_TAG="" WINGS_TAG="" PUBLIEK_IP="" LOKAAL_IP=""

controleer_systeem() {
  [[ $EUID -eq 0 ]] || stop_met "Draai de installer als root." "Bijvoorbeeld: sudo bash install.sh"
  [[ -r /etc/os-release ]] || stop_met "Kan het besturingssysteem niet bepalen (geen /etc/os-release)."
  # shellcheck disable=SC1091
  . /etc/os-release
  OS_ID=${ID:-} OS_VERSIE=${VERSION_ID:-} OS_NAAM=${PRETTY_NAME:-onbekend}
  case "$OS_ID:$OS_VERSIE" in
    debian:12)    PV=8.2 ;;   # PHP 8.2 uit Debian zelf
    debian:13)    PV=8.3 ;;   # Debian 13 heeft 8.4, Pterodactyl 1.x wil 8.2 of 8.3: via packages.sury.org
    ubuntu:22.04) PV=8.3 ;;   # via ppa:ondrej/php
    ubuntu:24.04) PV=8.3 ;;   # PHP 8.3 uit Ubuntu zelf
    *) stop_met "$OS_NAAM wordt niet ondersteund." "Wel: Debian 12 en 13, Ubuntu 22.04 en 24.04. Liever eerlijk stoppen dan half installeren." ;;
  esac
  PHP="php$PV"
  case "$(uname -m)" in
    x86_64) ARCH=amd64 ;;
    aarch64|arm64) ARCH=arm64 ;;
    *) stop_met "Processor $(uname -m) wordt niet ondersteund (alleen x86_64 en arm64)." ;;
  esac
  if [[ $NIET_INTERACTIEF == 0 ]] && ! heeft_tty; then
    stop_met "Er is geen terminal om vragen te stellen." "Start de installer in een gewone terminal, of gebruik RN_JA=1 met de variabelen uit --help."
  fi
  command -v curl >/dev/null || stop_met "curl ontbreekt." "Installeer het eerst: apt-get install -y curl"
  local code; code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 10 https://github.com || true)
  [[ "$code" =~ ^[23] ]] || stop_met "Geen verbinding met GitHub (${code:-geen antwoord})." "De installer haalt Pterodactyl daar op; controleer de internetverbinding en DNS."
}

laatste_versie() { # repo -> laatste stabiele v1.x.y (2.0 heeft een eigen overstap)
  local v
  v=$(curl -fsSL --max-time 15 "https://api.github.com/repos/$1/releases?per_page=40" 2>/dev/null \
    | grep -oE '"tag_name": *"v1\.[0-9]+\.[0-9]+"' | grep -oE 'v1\.[0-9]+\.[0-9]+' | sort -V | tail -n 1 || true)
  # De API heeft een limiet van 60 per uur per IP (gedeelde IP's bij clouds halen die snel). De releasefeed niet.
  [[ -z "$v" ]] && v=$(curl -fsSL --max-time 15 "https://github.com/$1/releases.atom" 2>/dev/null \
    | grep -oE 'releases/tag/v1\.[0-9]+\.[0-9]+"' | grep -oE 'v1\.[0-9]+\.[0-9]+' | sort -V | tail -n 1 || true)
  echo "$v"
}

meet_omgeving() {
  PUBLIEK_IP=$(curl -4 -fsS --max-time 6 https://api.ipify.org 2>/dev/null || true)
  LOKAAL_IP=$(ip -4 route get 1.1.1.1 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="src"){print $(i+1); exit}}' || true)
  [[ -n "$LOKAAL_IP" ]] || LOKAAL_IP=$(hostname -I 2>/dev/null | awk '{print $1}')
  [[ -n "$PUBLIEK_IP" ]] || PUBLIEK_IP=$LOKAAL_IP
  PANEEL_TAG=$(laatste_versie pterodactyl/panel || true)
  WINGS_TAG=$(laatste_versie pterodactyl/wings || true)
}
vereis_versies() {
  [[ -n "$PANEEL_TAG" && -n "$WINGS_TAG" ]] || stop_met "Kon de laatste Pterodactyl-versie niet ophalen bij GitHub." "Controleer of github.com bereikbaar is, en probeer het straks opnieuw."
}

ram_mb()   { awk '/MemTotal/{print int($2/1024)}' /proc/meminfo; }
schijf_mb(){ mkdir -p /var/lib/pterodactyl; df -Pm /var/lib/pterodactyl | awk 'NR==2{print int($4*0.9)}'; }
vrij_gb()  { df -Pm / | awk 'NR==2{print int($4/1024)}'; }

dns_van() { getent ahostsv4 "$1" 2>/dev/null | awk 'NR==1{print $1}'; }

ip_getal() { local IFS=.; local -a d; read -r -a d <<<"$1"; echo $(( (d[0]<<24) + (d[1]<<16) + (d[2]<<8) + d[3] )); }
in_reeks() { # ip, net/lengte
  local net=${2%/*} len=${2#*/}
  [[ "$1" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] || return 1
  local masker=$(( (0xFFFFFFFF << (32 - len)) & 0xFFFFFFFF ))
  (( ( $(ip_getal "$1") & masker ) == ( $(ip_getal "$net") & masker ) ))
}
is_riant() { local r; for r in $RIANT_REEKSEN; do in_reeks "$PUBLIEK_IP" "$r" && return 0; done; return 1; }

# ---------------------------------------------------------------------------
#  Statusbestand: wat deze installer heeft neergezet
# ---------------------------------------------------------------------------
staat_zet() { # sleutel, waarde (in STAAT)
  mkdir -p "$STAAT_MAP"; chmod 700 "$STAAT_MAP"
  touch "$STAAT"; chmod 600 "$STAAT"
  local regel; regel="$1=$(printf '%q' "$2")"
  if grep -q "^$1=" "$STAAT"; then
    local tmp; tmp=$(mktemp); grep -v "^$1=" "$STAAT" >"$tmp" || true; echo "$regel" >>"$tmp"; cat "$tmp" >"$STAAT"; rm -f "$tmp"
  else
    echo "$regel" >>"$STAAT"
  fi
}
staat_weg() { [[ -f "$STAAT" ]] && sed -i "/^$1=/d" "$STAAT"; return 0; }
staat_lees() { # sleutel -> waarde
  [[ -f "$STAAT" ]] || return 0
  ( set +u; # shellcheck disable=SC1090
    . "$STAAT"; eval "printf '%s' \"\${$1:-}\"" )
}
site_bestand() { echo "$SITES_MAP/$1.env"; }
site_lees() { # sleutel-van-site, veld
  local f; f=$(site_bestand "$1"); [[ -f "$f" ]] || return 0
  ( set +u; # shellcheck disable=SC1090
    . "$f"; eval "printf '%s' \"\${$2:-}\"" )
}

# ---------------------------------------------------------------------------
#  Detectie: wat staat er al
# ---------------------------------------------------------------------------
HEEFT_PANEEL=n PANEEL_VERSIE="" HEEFT_WINGS=n WINGS_VERSIE="" PTERO_EIGEN=n BLUEPRINT=n
WEB="" SITES=() RIANT=n
POORT80_VAN=""   # wie poort 80 op het IP-adres heeft (zonder domein): "het panel" of "de site ..."

paneel_versie() { grep -oE "'version' => '[^']+'" "$PANEEL/config/app.php" 2>/dev/null | grep -oE "[0-9]+\.[0-9]+\.[0-9]+[^']*" | head -n1; }

detecteer() {
  HEEFT_PANEEL=n HEEFT_WINGS=n PTERO_EIGEN=n BLUEPRINT=n WEB="" SITES=() POORT80_VAN=""
  if [[ -f "$PANEEL/artisan" ]]; then
    HEEFT_PANEEL=j
    PANEEL_VERSIE=$(paneel_versie || true)
    [[ -f "$PANEEL/blueprint.sh" ]] && BLUEPRINT=j
  fi
  if [[ -x /usr/local/bin/wings ]]; then
    HEEFT_WINGS=j
    WINGS_VERSIE=$(/usr/local/bin/wings version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -n1 || true)
  fi
  if [[ "$(staat_lees PTERO)" == j ]]; then
    PTERO_EIGEN=j
  elif [[ $HEEFT_PANEEL == j || $HEEFT_WINGS == j ]]; then
    # Versie 1 van de installer had nog geen statusbestand, maar liet wel sporen na.
    if grep -qs 'Gemaakt door de RiantNode-installer' /etc/systemd/system/pteroq.service /etc/systemd/system/wings.service \
       && [[ -f "$GEGEVENS" ]]; then
      PTERO_EIGEN=j
      neem_v1_over
    fi
  fi
  if [[ $PTERO_EIGEN == j && $HEEFT_PANEEL == n && $HEEFT_WINGS == n ]]; then
    # Statusbestand zegt ja, maar er staat niets meer: met de hand weggehaald.
    PTERO_EIGEN=n; staat_weg PTERO
  fi
  local f
  for f in "$SITES_MAP"/*.env; do [[ -f "$f" ]] && SITES+=("$(basename "$f" .env)"); done
  if systemctl is-active --quiet apache2 2>/dev/null || pgrep -x apache2 >/dev/null 2>&1; then WEB=apache
  elif systemctl is-active --quiet caddy 2>/dev/null; then WEB=caddy
  elif command -v nginx >/dev/null 2>&1; then WEB=nginx
  fi
  # Wie heeft poort 80 op het IP-adres (zonder domein)?
  if [[ $HEEFT_PANEEL == j ]] && [[ "$(staat_lees PTERO_DOMEIN)" == "" ]] && [[ "$(staat_lees PTERO_POORT)" == "80" ]]; then POORT80_VAN="het panel"; fi
  local s
  for s in "${SITES[@]}"; do
    if [[ -z "$(site_lees "$s" DOMEIN)" && "$(site_lees "$s" POORT)" == "80" ]]; then POORT80_VAN="de site $s"; fi
  done
  if is_riant; then RIANT=j; else RIANT=n; fi
}

neem_v1_over() { # installatie van versie 1: gegevens overnemen in het statusbestand
  local url dom modus=alles
  url=$(grep -E '^APP_URL=' "$PANEEL/.env" 2>/dev/null | cut -d= -f2- | tr -d '"' || true)
  dom=""; [[ "$url" == https://* ]] && dom=${url#https://}
  [[ -f "$PANEEL/artisan" && ! -x /usr/local/bin/wings ]] && modus=panel
  [[ ! -f "$PANEEL/artisan" && -x /usr/local/bin/wings ]] && modus=wings
  staat_zet PTERO j
  staat_zet PTERO_MODUS "$modus"
  staat_zet PTERO_DOMEIN "${dom%%/*}"
  if [[ -z "$dom" ]]; then staat_zet PTERO_POORT 80; else staat_zet PTERO_POORT 443; fi
  staat_zet PTERO_URL "$url"
  staat_zet PTERO_WELKOM n
  staat_zet PTERO_POORTEN "25565-25574 30120-30129 40120-40129"
  if [[ -n "$(mysql -N -B panel -e "SELECT e.id FROM eggs e JOIN nests n ON n.id=e.nest_id WHERE n.name='FiveM' LIMIT 1" 2>/dev/null || true)" ]]; then staat_zet PTERO_EGGS fivem; fi
  staat_zet PTERO_FIREWALL "$(ufw status 2>/dev/null | grep -q 'Status: active' && echo j || echo n)"
  staat_zet MAIL "$(sed -nE 's/^Gebruiker: +[^ ]+ \(([^)]+)\).*/\1/p' "$GEGEVENS" | head -n1)"
  staat_zet PTERO_VAN "versie 1 van de installer"
}

toon_detectie() {
  kop "Wat staat er al"
  echo
  info "$OS_NAAM, $ARCH, $(ram_mb) MB geheugen, $(vrij_gb) GB vrij"
  if [[ $RIANT == j ]]; then
    goed "RiantNode-VPS: $PUBLIEK_IP hoort bij ons netwerk"
    grijs "Op een RiantNode-VPS staat poort 25 dicht. Mail versturen kan via een externe SMTP-dienst."
  elif [[ "$PUBLIEK_IP" != "$LOKAAL_IP" ]]; then
    info "IP-adres: $PUBLIEK_IP (lokaal $LOKAAL_IP, achter NAT)"
  else
    info "IP-adres: $PUBLIEK_IP"
  fi
  if [[ $HEEFT_PANEEL == j ]]; then goed "Panel v${PANEEL_VERSIE:-?} in $PANEEL"; else grijs "Pterodactyl: niet gevonden"; fi
  [[ $HEEFT_WINGS == j ]] && goed "Wings v${WINGS_VERSIE:-?}$(systemctl is-active --quiet wings && echo ', draait')"
  if [[ $HEEFT_PANEEL == j || $HEEFT_WINGS == j ]]; then
    if [[ $PTERO_EIGEN == j ]]; then goed "Neergezet door deze installer"; else let_op "Niet door deze installer neergezet"; fi
    [[ $BLUEPRINT == j ]] && let_op "Blueprint gevonden (thema's en addons voor Pterodactyl)"
  fi
  case $WEB in
    apache) let_op "Apache draait. Deze installer werkt met nginx en laat Apache met rust." ;;
    caddy)  let_op "Caddy draait. Deze installer werkt met nginx en laat Caddy met rust." ;;
    nginx)
      if (( ${#SITES[@]} )); then goed "nginx met $(printf '%s, ' "${SITES[@]}" | sed 's/, $//')"
      elif [[ $HEEFT_PANEEL == j ]]; then info "nginx draait voor het panel, een site kan ernaast"
      else info "nginx staat erop, zonder sites van deze installer"; fi ;;
    *) grijs "Webserver: niet gevonden" ;;
  esac
  [[ -n "$POORT80_VAN" ]] && info "Poort 80 op het IP-adres is van $POORT80_VAN"
  local s p
  for s in "${SITES[@]}"; do
    p=$(site_lees "$s" POORT)
    [[ -z "$(site_lees "$s" DOMEIN)" && -n "$p" && "$p" != 80 ]] && info "Poort $p op het IP-adres is van de site $s"
  done
  return 0
}

# ---------------------------------------------------------------------------
#  Intro
# ---------------------------------------------------------------------------
intro() {
  [[ $KLEUR == 1 && $NIET_INTERACTIEF == 0 ]] && printf '\e[2J\e[H'
  logo
  echo
  if [[ $RIANT == j ]]; then
    printf '  %sHé, je draait op een RiantNode-VPS. Fijn dat je bij ons zit, dat waarderen we echt %s:)%s\n' "$B" "$ERTS" "$R"
  else
    printf '  %sWelkom.%s\n' "$B" "$R"
    printf '  %sOef, je host niet bij RiantNode. We doen alsof we het niet gezien hebben.%s\n' "$D" "$R"
  fi
  echo "  In een paar minuten staat alles wat je kiest op deze server, aan elkaar gekoppeld."
  echo "  Eerst kijk ik wat er al staat. Er verandert niets voordat jij ja zegt."
  [[ $VERSIE == *beta* ]] && printf '  %sDit is een bètaversie. Iets raars? Meld het op github.com/ITCompleet/riantnode-installer.%s\n' "$D" "$R"
  return 0
}

# ---------------------------------------------------------------------------
#  Hulpscript voor het panel (draait als www-data, geheimen via de omgeving)
# ---------------------------------------------------------------------------
schrijf_helper() {
  mkdir -p "$WERKMAP"
  cat >"$WERKMAP/helper.php" <<'PHP'
<?php
// RiantNode installer: kleine handelingen in Pterodactyl via de eigen services van het panel.
require '/var/www/pterodactyl/vendor/autoload.php';
$app = require '/var/www/pterodactyl/bootstrap/app.php';
$app->make(Illuminate\Contracts\Console\Kernel::class)->bootstrap();

$actie = $argv[1] ?? '';

// Laravel vangt een losse uitzondering zelf af en eindigt dan met exit 0 (gemeten 24-11-2026, panel 1.15.2).
// Daarom vangen we alles hier en stoppen we zelf met exit 1, anders wordt een mislukte stap groen.
try {
    rn_actie($app, $actie, $argv);
} catch (Throwable $e) {
    fwrite(STDERR, get_class($e) . ': ' . $e->getMessage() . "\n");
    exit(1);
}
exit(0);

function rn_actie($app, string $actie, array $argv): void
{
if ($actie === 'gebruiker') {
    $email = getenv('RN_H_EMAIL');
    $naam = getenv('RN_H_GEBRUIKER');
    if (Pterodactyl\Models\User::query()->where('email', $email)->orWhere('username', $naam)->exists()) {
        echo "Gebruiker bestaat al, niets gedaan\n";
        return;
    }
    $app->make(Pterodactyl\Services\Users\UserCreationService::class)->handle([
        'email' => $email,
        'username' => $naam,
        'name_first' => 'Beheer',
        'name_last' => 'Paneel',
        'password' => getenv('RN_H_WW'),
        'root_admin' => true,
    ]);
    echo "Beheerder aangemaakt: $naam\n";
    return;
}

if ($actie === 'egg') {
    $pad = $argv[2];
    $nestNaam = $argv[3];
    $nest = Pterodactyl\Models\Nest::query()->where('name', $nestNaam)->first()
        ?? $app->make(Pterodactyl\Services\Nests\NestCreationService::class)->handle([
            'name' => $nestNaam,
            'description' => 'Eggs van de RiantNode-installer.',
        ]);
    $bestand = new Illuminate\Http\UploadedFile($pad, basename($pad), 'application/json', null, true);
    $naam = json_decode(file_get_contents($pad), true)['name'] ?? '';
    $bestaand = Pterodactyl\Models\Egg::query()->where('nest_id', $nest->id)->where('name', $naam)->first();
    if ($bestaand) {
        $app->make(Pterodactyl\Services\Eggs\Sharing\EggUpdateImporterService::class)->handle($bestaand, $bestand);
        echo "Egg bijgewerkt: $naam (nest $nestNaam)\n";
    } else {
        $egg = $app->make(Pterodactyl\Services\Eggs\Sharing\EggImporterService::class)->handle($bestand, $nest->id);
        echo "Egg geïmporteerd: {$egg->name} (nest $nestNaam, id {$egg->id})\n";
    }
    return;
}

if ($actie === 'dbhost') {
    $host = $argv[2];
    if (Pterodactyl\Models\DatabaseHost::query()->where('host', $host)->exists()) {
        echo "Databasehost bestaat al, niets gedaan\n";
        return;
    }
    $app->make(Pterodactyl\Services\Databases\Hosts\HostCreationService::class)->handle([
        'name' => 'Deze server',
        'host' => $host,
        'port' => 3306,
        'username' => getenv('RN_H_GEBRUIKER'),
        'password' => getenv('RN_H_WW'),
        'node_id' => (int) $argv[3],
    ]);
    echo "Databasehost toegevoegd: $host\n";
    return;
}

if ($actie === 'apisleutel') {
    // Zelfde sleutel als de knop Generate Token bij een node: nodes lezen en schrijven (r_nodes 3), verder niets.
    // Alleen lezen is te weinig: de nodeconfiguratie ophalen vraagt schrijfrecht (gemeten 02-12-2026, panel 1.15.3).
    $gebruiker = Pterodactyl\Models\User::query()->where('root_admin', true)->orderBy('id')->firstOrFail();
    $sleutel = $app->make(Pterodactyl\Services\Api\KeyCreationService::class)
        ->setKeyType(Pterodactyl\Models\ApiKey::TYPE_APPLICATION)
        ->handle([
            'user_id' => $gebruiker->id,
            'memo' => 'Node koppelen (RiantNode-installer)',
            'allowed_ips' => [],
        ], ['r_nodes' => 3]);
    echo $sleutel->identifier . decrypt($sleutel->token) . "\n";
    return;
}

throw new InvalidArgumentException("Onbekende actie: $actie");
}
PHP
  chmod 644 "$WERKMAP/helper.php"
  chmod 755 "$WERKMAP"
}

als_www() { (cd "$PANEEL" && runuser -u www-data -- "$PHP" "$@"); }
artisan() { (cd "$PANEEL" && "$PHP" artisan -n "$@"); }
sql()     { mysql -N -B "${PANEEL_DB:-panel}" -e "$1"; }

apt_in() { apt-get -y -q -o DPkg::Lock::Timeout=300 -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold install "$@"; }
apt_bij() { apt-get -q -o DPkg::Lock::Timeout=300 update; }

# PHP-versie van een panel dat er al staat (ook een panel van iemand anders)
php_van_paneel() {
  local v
  v=$(grep -hoE 'php[0-9]+\.[0-9]+-fpm\.sock' /etc/nginx/sites-enabled/* /etc/nginx/conf.d/* 2>/dev/null | head -n1 | grep -oE '[0-9]+\.[0-9]+' || true)
  [[ -z "$v" ]] && v=$(php -r 'echo PHP_MAJOR_VERSION.".".PHP_MINOR_VERSION;' 2>/dev/null || true)
  [[ -n "$v" ]] && { PV=$v; PHP="php$v"; }
  PANEEL_DB=$(grep -E '^DB_DATABASE=' "$PANEEL/.env" 2>/dev/null | cut -d= -f2- | tr -d '"' || true)
  PANEEL_DB=${PANEEL_DB:-panel}
}

# ---------------------------------------------------------------------------
#  Pterodactyl: vragen
# ---------------------------------------------------------------------------
RN_MODUS=${RN_MODUS:-} RN_DOMEIN=${RN_DOMEIN:-} RN_EMAIL=${RN_EMAIL:-} RN_GEBRUIKER=${RN_GEBRUIKER:-}
RN_WACHTWOORD=${RN_WACHTWOORD:-} RN_TIJDZONE=${RN_TIJDZONE:-} RN_SSL=${RN_SSL:-} RN_NAAM=${RN_NAAM:-}
RN_FIREWALL=${RN_FIREWALL:-} RN_FIVEM=${RN_FIVEM:-} RN_POORTEN=${RN_POORTEN:-} RN_KOPPEL=${RN_KOPPEL:-}
RN_EGGS=${RN_EGGS-__standaard__} RN_WELKOM=${RN_WELKOM:-} RN_DB_OPEN=${RN_DB_OPEN:-} RN_PANEEL_POORT=${RN_PANEEL_POORT:-${RN_PAANEEL_POORT:-}}
PANEEL_URL="" NODE_FQDN="" SCHEME="" WW_GEGENEREERD=n DB_WW="" DBH_WW="" PANEEL_POORT=80 PANEEL_DB=panel
GEKOZEN_EGGS=()

kies_modus() {
  if [[ -n "$RN_MODUS" ]]; then
    case "$RN_MODUS" in alles|panel|wings) return 0 ;; *) stop_met "RN_MODUS moet alles, panel of wings zijn." ;; esac
  fi
  if [[ $NIET_INTERACTIEF == 1 ]]; then RN_MODUS=alles; return 0; fi
  MENU=(
    "alles|Alles op deze server|Panel, database, Wings en je eggs, meteen aan elkaar gekoppeld.||(aanbevolen)"
    "panel|Alleen het panel|Wings komt op een andere server.||"
    "wings|Alleen Wings|Een extra node voor een panel dat al draait.||"
  )
  menu "Wat wil je installeren?" alles
  RN_MODUS=$KEUZE
}

vraag_domein() { # label, uitleg, variabele
  local __var=$3 d
  while true; do
    vraag "$__var" "$1" "$2" ""
    d=${!__var,,}; d=${d#http://}; d=${d#https://}; d=${d%%/*}
    printf -v "$__var" '%s' "$d"
    if [[ -z "$d" || "$d" =~ ^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,}$ ]]; then return 0; fi
    [[ $NIET_INTERACTIEF == 1 ]] && stop_met "'$d' is geen geldig domein."
    let_op "Dat is geen geldig domein."; printf -v "$__var" '%s' ""
  done
}

controleer_dns() { # domein, variabele die leeg wordt als je zonder domein verder gaat
  local dom=$1 __var=$2 wijst opnieuw
  while true; do
    wijst=$(dns_van "$dom" || true)
    if [[ "$wijst" == "$PUBLIEK_IP" ]]; then
      goed "$dom wijst naar deze server ($PUBLIEK_IP). Gemeten."
      return 0
    fi
    echo
    if [[ -z "$wijst" ]]; then
      let_op "$dom heeft (nog) geen A-record."
    else
      let_op "$dom wijst naar $wijst, maar deze server is $PUBLIEK_IP."
      grijs "Gebruik je Cloudflare? Zet de oranje wolk dan op grijs (DNS only), want Let's Encrypt en Wings werken niet via de proxy."
    fi
    grijs "Maak een A-record voor $dom dat naar $PUBLIEK_IP wijst. Zonder dat lukt het certificaat niet."
    [[ $NIET_INTERACTIEF == 1 ]] && stop_met "Het domein wijst niet naar deze server." "Zet de DNS goed, of laat het domein leeg voor een installatie op IP."
    opnieuw=""
    vraag_jn opnieuw "DNS aangepast? Opnieuw meten" "Typ n om zonder domein en SSL verder te gaan, op het IP-adres." j
    if [[ $opnieuw != j ]]; then
      printf -v "$__var" '%s' ""
      let_op "Dan gaan we zonder domein verder, op $PUBLIEK_IP."
      return 0
    fi
  done
}

# Zonder domein kan er op het IP-adres maar één ding op poort 80. Vraag anders een eigen poort.
vraag_ip_poort() { # wat (bv "het panel"), variabele, RN-variabele met vooraf gekozen poort
  local wat=$1 __var=$2 vooraf=${3:-} p
  if poort80_bruikbaar; then printf -v "$__var" '%s' 80; return 0; fi
  echo
  if [[ -n "$POORT80_VAN" ]]; then let_op "Poort 80 op $PUBLIEK_IP is al van $POORT80_VAN."
  else let_op "Poort 80 op $PUBLIEK_IP is al in gebruik."; fi
  grijs "Zonder domein kan er op een IP-adres maar één ding op poort 80."
  p=$vooraf
  while true; do
    vraag p "Op welke poort moet $wat komen?" "8080 en 2022 zijn van Wings, die slaan we over." "$(vrije_poort)"
    if ! [[ "$p" =~ ^[0-9]+$ ]] || (( p < 1024 || p > 65535 )); then let_op "Kies een poort tussen 1024 en 65535."
    elif (( p == 8080 || p == 2022 )); then let_op "Poort $p is van Wings."
    elif (( p == 3306 )); then let_op "Poort 3306 is van MariaDB."
    elif poort_bezet "$p"; then let_op "Poort $p is al bezet."
    else printf -v "$__var" '%s' "$p"; return 0; fi
    [[ $NIET_INTERACTIEF == 1 ]] && stop_met "Poort '$p' kan niet." "Kies er een met RN_PANEEL_POORT of RN_SITE_POORT."
    p=""
  done
}
poort_bezet() { # poort -> waar als er iets op luistert of een eigen site/panel hem heeft
  local s
  ss -Htln "sport = :$1" 2>/dev/null | grep -q . && return 0
  [[ "$(staat_lees PTERO_POORT)" == "$1" && -z "$(staat_lees PTERO_DOMEIN)" ]] && return 0
  for s in "${SITES[@]}"; do [[ "$(site_lees "$s" POORT)" == "$1" ]] && return 0; done
  return 1
}
# Poort 80 kan als niemand luistert, of alleen onze eigen nginx (die kiest op de naam),
# en als geen panel of site hem al zonder domein heeft.
poort80_bruikbaar() {
  [[ -z "$POORT80_VAN" ]] || return 1
  local wie; wie=$(ss -Htlnp "sport = :80" 2>/dev/null || true)
  [[ -z "$wie" ]] && return 0
  grep -q '"nginx"' <<<"$wie"
}
vrije_poort() { local p=8081; while poort_bezet "$p"; do p=$(( p + 1 )); done; echo "$p"; }

vraag_email() {
  while true; do
    vraag RN_EMAIL "E-mailadres voor je beheeraccount" "$1" ""
    [[ "$RN_EMAIL" =~ ^[^@[:space:]]+@[^@[:space:]]+\.[a-zA-Z]{2,}$ ]] && return 0
    [[ $NIET_INTERACTIEF == 1 ]] && stop_met "RN_EMAIL ontbreekt of is ongeldig."
    let_op "Dat is geen geldig e-mailadres. Een voorbeeld: jij@voorbeeld.nl"; RN_EMAIL=""
  done
}

ja_nee() { # zet een opgegeven variabele om naar j/n, met standaard
  local __var=$1 std=$2
  case "${!__var:-$std}" in j|J|ja|y|Y|yes|1|true) printf -v "$__var" j ;; *) printf -v "$__var" n ;; esac
}

# Keuzelijst met eggs. Al aanwezig = vast (grijs).
kies_eggs() { # titel, aanwezige ids, standaard aan
  local titel=$1 vast=" $2 " aan=" $3 " i e id naam k t
  GEKOZEN_EGGS=()
  if [[ $NIET_INTERACTIEF == 1 ]]; then
    for id in $3; do egg_veld "$id" 2 >/dev/null || stop_met "Egg '$id' ken ik niet." "Wel: fivem redm rust palworld valheim node python."; [[ $vast == *" $id "* ]] || GEKOZEN_EGGS+=("$id"); done
    return 0
  fi
  printf '\n  %s▸%s %s%s%s\n' "$ERTS" "$R" "$B" "$titel" "$R"
  grijs "Typ de nummers die je aan of uit wilt zetten. Druk op Enter als het goed is."
  while true; do
    printf '   %s·  %s%s[x]%s %-26s %s%s%s\n' "$D" "$R" "$D" "$R" "Minecraft Java" "$D" "zit standaard in Pterodactyl" "$R"
    i=0
    for e in "${EGGS[@]}"; do
      i=$(( i + 1 )); id=${e%%|*}; naam=$(cut -d'|' -f2 <<<"$e")
      if [[ $vast == *" $id "* ]]; then
        printf '   %s%-3s[x] %-26s staat er al%s\n' "$D" "$i" "$naam" "$R"
      elif [[ $aan == *" $id "* ]]; then
        printf '   %s%s%-3s%s%s[x]%s %-26s %s%s%s\n' "$ERTS" "$B" "$i" "$R" "$ERTS$B" "$R" "$naam" "$D" "$(egg_bron "$id")" "$R"
      else
        printf '   %s%s%-3s%s[ ] %-26s %s%s%s\n' "$ERTS" "$B" "$i" "$R" "$naam" "$D" "$(egg_bron "$id")" "$R"
      fi
    done
    printf '    %s›%s ' "$ERTS" "$R"
    IFS= read -r k <"$TTY" || k=""
    [[ -z "${k// /}" ]] && break
    for t in ${k//,/ }; do
      if [[ "$t" =~ ^[0-9]+$ ]] && (( t >= 1 && t <= ${#EGGS[@]} )); then
        id=${EGGS[$((t-1))]%%|*}
        [[ $vast == *" $id "* ]] && continue
        if [[ $aan == *" $id "* ]]; then aan=${aan/ $id / }; else aan+="$id "; fi
      else
        let_op "Nummer $t ken ik niet."
      fi
    done
    echo
  done
  for id in $aan; do [[ $vast == *" $id "* ]] || GEKOZEN_EGGS+=("$id"); done
}

poorten_voor_eggs() { # ids -> poortreeksen (uniek), altijd met Minecraft
  local id p uit=" $MC_POORTEN "
  for id in "$@"; do for p in $(egg_veld "$id" 4); do [[ $uit == *" $p "* ]] || uit+="$p "; done; done
  echo "$uit" | xargs
}

vragenronde_pterodactyl() {
  kies_modus

  local dom_label="Domein voor het panel"
  [[ $RN_MODUS == wings ]] && dom_label="Domein van deze node"
  vraag_domein "$dom_label" "Bijvoorbeeld panel.jouwdomein.nl, met een A-record naar ${PUBLIEK_IP}. Laat je het leeg, dan draait alles op het IP-adres, zonder SSL." RN_DOMEIN
  if [[ -n "$RN_DOMEIN" ]]; then
    ja_nee RN_SSL j
    [[ $RN_SSL == j ]] && controleer_dns "$RN_DOMEIN" RN_DOMEIN
    [[ -z "$RN_DOMEIN" ]] && RN_SSL=n
  else
    RN_SSL=n
  fi
  if [[ $RN_SSL == j ]]; then SCHEME=https; PANEEL_POORT=443; else SCHEME=http; fi
  if [[ -n "$RN_DOMEIN" ]]; then NODE_FQDN=$RN_DOMEIN; else NODE_FQDN=$PUBLIEK_IP; fi
  if [[ $RN_MODUS != wings && -z "$RN_DOMEIN" ]]; then
    vraag_ip_poort "het panel" PANEEL_POORT "$RN_PANEEL_POORT"
  fi
  if [[ $SCHEME == https || $PANEEL_POORT == 80 ]]; then PANEEL_URL="$SCHEME://$NODE_FQDN"; else PANEEL_URL="http://$NODE_FQDN:$PANEEL_POORT"; fi

  if [[ $RN_MODUS != wings ]]; then
    vraag_email "Hiermee log je in op het panel. Let's Encrypt mailt naar dit adres als het verlengen van je certificaat misgaat."
    local std_naam=${RN_DOMEIN:-Pterodactyl}
    while true; do
      vraag RN_NAAM "Naam van je panel" "Die zie je bovenin het panel en in het tabblad van je browser." "$std_naam"
      [[ "$RN_NAAM" =~ ^[[:alnum:]][[:alnum:]\ ._\'-]{0,48}$ ]] && break
      [[ $NIET_INTERACTIEF == 1 ]] && stop_met "RN_NAAM '$RN_NAAM' kan niet." "Letters, cijfers, spaties, punt, streepje; hooguit 49 tekens."
      let_op "Houd het bij letters, cijfers, spaties, punt en streepje."; RN_NAAM=""
    done
    RN_GEBRUIKER=${RN_GEBRUIKER:-beheer}
    [[ "$RN_GEBRUIKER" =~ ^[a-zA-Z0-9][a-zA-Z0-9._-]{2,190}$ ]] || stop_met "RN_GEBRUIKER '$RN_GEBRUIKER' is ongeldig."
    if [[ -z "$RN_WACHTWOORD" ]]; then RN_WACHTWOORD=$(geheim); WW_GEGENEREERD=j; fi
    if [[ -z "$RN_TIJDZONE" ]]; then
      RN_TIJDZONE=$(timedatectl show -p Timezone --value 2>/dev/null || cat /etc/timezone 2>/dev/null || true)
      [[ -z "$RN_TIJDZONE" || "$RN_TIJDZONE" == "Etc/UTC" || "$RN_TIJDZONE" == "UTC" ]] && RN_TIJDZONE="Europe/Amsterdam"
    fi
    [[ -e "/usr/share/zoneinfo/$RN_TIJDZONE" ]] || stop_met "Tijdzone '$RN_TIJDZONE' bestaat niet."

    # Eggs: versie 1 kende alleen RN_FIVEM; dat blijft werken.
    local std_eggs="fivem"
    [[ "${RN_FIVEM:-}" =~ ^(n|N|nee|no|0|false)$ ]] && std_eggs=""
    [[ "$RN_EGGS" != "__standaard__" ]] && std_eggs=$RN_EGGS
    if [[ $ARCH == arm64 ]]; then
      GEKOZEN_EGGS=(); let_op "Op arm64 slaan we de game-eggs over: FiveM, RedM en de meeste games bestaan alleen voor x86_64."
    else
      kies_eggs "Welke eggs wil je erbij?" "" "$std_eggs"
    fi
    ja_nee RN_WELKOM j
    if [[ $NIET_INTERACTIEF == 0 && -z "${RN_WELKOM_GEZET:-}" ]]; then
      local w=""; vraag_jn w "Welkomstbericht van RiantNode bij je eerste inlog?" "Een balk bovenin het panel, weg te klikken." j; RN_WELKOM=$w
    fi
  fi
  ja_nee RN_FIREWALL j
  if [[ $RN_MODUS == alles ]]; then
    if [[ $NIET_INTERACTIEF == 1 || -n "$RN_DB_OPEN" ]]; then ja_nee RN_DB_OPEN n
    else
      local dbo=""
      vraag_jn dbo "Database openzetten voor je eigen pc?" "Om vanaf je eigen pc met HeidiSQL of een ander programma te verbinden. Standaard blijft hij dicht; je kunt er dan nog steeds bij via een SSH-tunnel." n
      RN_DB_OPEN=$dbo
    fi
  else
    RN_DB_OPEN=n
  fi
  [[ -z "$RN_POORTEN" ]] && RN_POORTEN=$(poorten_voor_eggs "${GEKOZEN_EGGS[@]}")
  local p
  for p in $RN_POORTEN; do
    [[ "$p" =~ ^[0-9]{2,5}(-[0-9]{2,5})?$ ]] || stop_met "Poortreeks '$p' klopt niet." "Schrijf het als 30120-30129 of als losse poort 25565."
  done

  if [[ $RN_MODUS == wings ]]; then
    vraag RN_KOPPEL "Plak het koppelcommando uit je panel (mag leeg)" "Je vindt het in je panel bij Admin, Nodes, jouw node, Configuration, Generate Token. Laat je het leeg, dan koppel je later zelf." ""
  fi
}

samenvatting_pterodactyl() {
  kop "Klaar om te installeren"
  echo
  local -a rijen=()
  local ssl="geen" fw="niet aanraken" eggs="Minecraft Java" id
  [[ $RN_SSL == j ]] && ssl="Let's Encrypt"
  [[ $RN_FIREWALL == j ]] && fw="ufw aan, alleen de nodige poorten open"
  for id in "${GEKOZEN_EGGS[@]}"; do eggs+=", $(egg_veld "$id" 2)"; done
  case $RN_MODUS in
    alles) rijen+=("Wat|Panel, database en Wings") ;;
    panel) rijen+=("Wat|Alleen het panel") ;;
    wings) rijen+=("Wat|Alleen Wings") ;;
  esac
  rijen+=("Systeem|$OS_NAAM ($ARCH)")
  [[ $RN_MODUS != wings ]] && rijen+=("Pterodactyl|panel $PANEEL_TAG, PHP $PV")
  [[ $RN_MODUS != panel ]] && rijen+=("Wings|$WINGS_TAG met Docker")
  rijen+=("Adres|$PANEEL_URL")
  rijen+=("SSL|$ssl")
  if [[ $RN_MODUS != wings ]]; then
    rijen+=("Naam|$RN_NAAM")
    if [[ $WW_GEGENEREERD == j ]]; then rijen+=("Beheerder|$RN_GEBRUIKER ($RN_EMAIL), sterk wachtwoord dat je aan het eind ziet")
    else rijen+=("Beheerder|$RN_GEBRUIKER ($RN_EMAIL)"); fi
    rijen+=("Eggs|$eggs")
    rijen+=("Welkom|$([[ $RN_WELKOM == j ]] && echo 'bericht van RiantNode bij de eerste inlog' || echo 'geen')")
    [[ $RN_MODUS == alles ]] && rijen+=("Database|$([[ $RN_DB_OPEN == j ]] && echo 'open voor je eigen pc, poort 3306' || echo 'alleen voor je gameservers (vanaf je pc via een SSH-tunnel)')")
    rijen+=("Tijdzone|$RN_TIJDZONE")
  fi
  [[ $RN_MODUS != panel ]] && rijen+=("Poorten|$RN_POORTEN")
  rijen+=("Firewall|$fw")
  local rij
  for rij in "${rijen[@]}"; do
    printf '    %s%-13s%s %s\n' "$D" "${rij%%|*}" "$R" "${rij#*|}"
  done
  if [[ $RN_MODUS == alles && $RN_FIREWALL != j ]]; then
    echo
    let_op "Zonder firewall is MariaDB (poort 3306) van buitenaf bereikbaar, omdat je gameservers hem nodig hebben."
    grijs "Sluit poort 3306 zelf af voor alles behalve 172.18.0.0/16, of laat de firewall aan."
  fi
  echo
  [[ $RN_SSL == j ]] && grijs "Met Starten ga je akkoord met de voorwaarden van Let's Encrypt (letsencrypt.org/repository)."
  grijs "Dit duurt meestal 5 tot 10 minuten. Alles wat er gebeurt, komt in $LOG."
  grijs "De wachtwoorden worden bewaard in $GEGEVENS (alleen leesbaar voor root)."
  if [[ $NIET_INTERACTIEF == 0 ]]; then
    local ga=""
    vraag_jn ga "Starten?" "" j
    [[ $ga == j ]] || klaar_zonder
  fi
}

# ---------------------------------------------------------------------------
#  Pterodactyl: de stappen
# ---------------------------------------------------------------------------
s_basis() {
  apt_bij
  apt_in ca-certificates curl gnupg lsb-release tar unzip git cron openssl qrencode
}

s_php_bron() {
  case "$OS_ID:$OS_VERSIE" in
    debian:13)
      curl -fsSL -o /usr/share/keyrings/deb.sury.org-php.gpg https://packages.sury.org/php/apt.gpg
      echo "deb [signed-by=/usr/share/keyrings/deb.sury.org-php.gpg] https://packages.sury.org/php/ $(lsb_release -sc) main" \
        >/etc/apt/sources.list.d/php-sury.list
      ;;
    ubuntu:22.04)
      apt_in software-properties-common
      LC_ALL=C.UTF-8 add-apt-repository -y ppa:ondrej/php
      ;;
    *) echo "PHP $PV komt uit de eigen bronnen van $OS_NAAM, geen extra bron nodig" ;;
  esac
  apt_bij
}

s_pakketten() {
  if apt-cache show redis-server >/dev/null 2>&1; then REDIS="redis-server"; else REDIS="valkey-server"; fi
  echo "$REDIS" >"$WERKMAP/redis"
  apt_in "$PHP"-{common,cli,gd,mysql,mbstring,bcmath,xml,fpm,curl,zip} mariadb-server nginx "$REDIS"
  systemctl enable --now mariadb nginx "$PHP-fpm" "$REDIS"
  "$PHP" -v
}

s_composer() {
  if [[ -x /usr/local/bin/composer ]]; then echo "Composer staat er al"; return 0; fi
  local verwacht echt
  verwacht=$(curl -fsSL https://composer.github.io/installer.sig)
  curl -fsSL -o "$WERKMAP/composer-setup.php" https://getcomposer.org/installer
  echt=$("$PHP" -r "echo hash_file('sha384', '$WERKMAP/composer-setup.php');")
  if [[ "$verwacht" != "$echt" ]]; then echo "Controlesom van de Composer-installer klopt niet"; return 1; fi
  "$PHP" "$WERKMAP/composer-setup.php" --quiet --install-dir=/usr/local/bin --filename=composer
  rm -f "$WERKMAP/composer-setup.php"
}

s_paneel_downloaden() {
  mkdir -p "$PANEEL"
  curl -fL --retry 3 -o "$WERKMAP/panel.tar.gz" "https://github.com/pterodactyl/panel/releases/download/$PANEEL_TAG/panel.tar.gz"
  tar -xzf "$WERKMAP/panel.tar.gz" -C "$PANEEL"
  rm -f "$WERKMAP/panel.tar.gz"
  chmod -R 755 "$PANEEL"/storage/* "$PANEEL"/bootstrap/cache/
}

s_database() {
  mysql <<SQL
CREATE USER IF NOT EXISTS 'pterodactyl'@'127.0.0.1' IDENTIFIED BY '${DB_WW}';
ALTER USER 'pterodactyl'@'127.0.0.1' IDENTIFIED BY '${DB_WW}';
CREATE DATABASE IF NOT EXISTS panel;
GRANT ALL PRIVILEGES ON panel.* TO 'pterodactyl'@'127.0.0.1' WITH GRANT OPTION;
FLUSH PRIVILEGES;
SQL
  echo "Database 'panel' en gebruiker 'pterodactyl' staan klaar"
}

env_zet() {
  local f="$PANEEL/.env" w=$2
  if grep -q "^$1=" "$f"; then
    local tmp; tmp=$(mktemp); awk -v k="$1" -v v="$w" 'BEGIN{FS=OFS="="} $1==k{print k"="v; next} {print}' "$f" >"$tmp"; cat "$tmp" >"$f"; rm -f "$tmp"
  else
    # .env van Pterodactyl eindigt zonder nieuwe regel: zonder deze regel plakt de sleutel aan de vorige vast.
    [[ -s "$f" && -n "$(tail -c1 "$f")" ]] && echo >>"$f"
    echo "$1=$w" >>"$f"
  fi
}

s_paneel_instellen() {
  cd "$PANEEL"
  [[ -f .env ]] || cp .env.example .env
  COMPOSER_ALLOW_SUPERUSER=1 "$PHP" /usr/local/bin/composer install --no-dev --optimize-autoloader --no-interaction --no-progress
  if ! grep -q '^APP_KEY=base64:' .env; then artisan key:generate --force; fi
  # Let op: --telemetry=false zet telemetrie in 1.x juist AAN (operatorvolgorde in AppSettingsCommand); 0 werkt wel.
  artisan p:environment:setup --author="$RN_EMAIL" --url="$PANEEL_URL" --timezone="$RN_TIJDZONE" \
    --cache=redis --session=redis --queue=redis --redis-host=127.0.0.1 --redis-pass= --redis-port=6379 \
    --settings-ui=true --telemetry=0
  env_zet APP_NAME "\"$RN_NAAM\""
  env_zet DB_CONNECTION mysql
  env_zet DB_HOST 127.0.0.1
  env_zet DB_PORT 3306
  env_zet DB_DATABASE panel
  env_zet DB_USERNAME pterodactyl
  env_zet DB_PASSWORD "$DB_WW"
  artisan config:clear
  artisan migrate --seed --force
  chown -R www-data:www-data "$PANEEL"
  RN_H_EMAIL=$RN_EMAIL RN_H_GEBRUIKER=$RN_GEBRUIKER RN_H_WW=$RN_WACHTWOORD als_www "$WERKMAP/helper.php" gebruiker
  [[ "$(sql "SELECT COUNT(*) FROM users WHERE username='${RN_GEBRUIKER}' AND root_admin=1")" == "1" ]] \
    || { echo "Controle: beheerder staat niet in de database"; return 1; }
}

s_achtergrond() {
  local redis; redis=$(cat "$WERKMAP/redis")
  cat >/etc/systemd/system/pteroq.service <<EOF
# Gemaakt door de RiantNode-installer
[Unit]
Description=Pterodactyl Queue Worker
After=${redis}.service

[Service]
User=www-data
Group=www-data
Restart=always
ExecStart=/usr/bin/${PHP} ${PANEEL}/artisan queue:work --queue=high,standard,low --sleep=3 --tries=3
StartLimitInterval=180
StartLimitBurst=30
RestartSec=5s

[Install]
WantedBy=multi-user.target
EOF
  echo "* * * * * www-data /usr/bin/${PHP} ${PANEEL}/artisan schedule:run >> /dev/null 2>&1" >/etc/cron.d/pterodactyl
  chmod 644 /etc/cron.d/pterodactyl
  systemctl daemon-reload
  systemctl enable --now pteroq.service
}

certificaat() { # domein, e-mail (mag leeg), na-vernieuwen-commando
  local dom=$1 mail=$2 na=${3:-true}
  local le_mail=(--register-unsafely-without-email)
  [[ -n "$mail" ]] && le_mail=(--email "$mail")
  command -v certbot >/dev/null || apt_in certbot
  if [[ -s "/etc/letsencrypt/live/$dom/fullchain.pem" ]]; then echo "Certificaat voor $dom staat er al"; return 0; fi
  systemctl stop nginx 2>/dev/null || true
  certbot certonly --standalone --non-interactive --agree-tos --no-eff-email \
    -d "$dom" "${le_mail[@]}" \
    --pre-hook "systemctl stop nginx 2>/dev/null || true" \
    --post-hook "systemctl start nginx 2>/dev/null || true" \
    --deploy-hook "$na" \
    || { systemctl start nginx 2>/dev/null || true; return 1; }
  systemctl start nginx 2>/dev/null || true
  test -s "/etc/letsencrypt/live/$dom/fullchain.pem"
}
s_certificaat() { certificaat "$RN_DOMEIN" "$RN_EMAIL" "systemctl restart wings 2>/dev/null || true"; }

s_webserver() {
  local conf=/etc/nginx/sites-available/pterodactyl.conf luister="listen 80 default_server;"
  [[ $PANEEL_POORT != 80 ]] && luister="listen ${PANEEL_POORT};"
  if [[ $RN_SSL == j ]]; then
    cat >"$conf" <<'NGINX'
# Gemaakt door de RiantNode-installer
server {
    listen 80;
    server_name __NAAM__;
    return 301 https://$server_name$request_uri;
}

server {
    listen 443 ssl http2;
    server_name __NAAM__;

    root /var/www/pterodactyl/public;
    index index.php;

    access_log /var/log/nginx/pterodactyl.app-access.log;
    error_log  /var/log/nginx/pterodactyl.app-error.log error;

    client_max_body_size 100m;
    client_body_timeout 120s;
    sendfile off;

    ssl_certificate /etc/letsencrypt/live/__NAAM__/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/__NAAM__/privkey.pem;
    ssl_session_cache shared:SSL:10m;
    ssl_protocols TLSv1.2 TLSv1.3;
    ssl_ciphers "ECDHE-ECDSA-AES128-GCM-SHA256:ECDHE-RSA-AES128-GCM-SHA256:ECDHE-ECDSA-AES256-GCM-SHA384:ECDHE-RSA-AES256-GCM-SHA384:ECDHE-ECDSA-CHACHA20-POLY1305:ECDHE-RSA-CHACHA20-POLY1305:DHE-RSA-AES128-GCM-SHA256:DHE-RSA-AES256-GCM-SHA384";
    ssl_prefer_server_ciphers on;

    add_header X-Content-Type-Options nosniff;
    add_header X-XSS-Protection "1; mode=block";
    add_header X-Robots-Tag none;
    add_header Content-Security-Policy "frame-ancestors 'self'";
    add_header X-Frame-Options DENY;
    add_header Referrer-Policy same-origin;

    location / {
        try_files $uri $uri/ /index.php?$query_string;
    }

    location ~ \.php$ {
        fastcgi_split_path_info ^(.+\.php)(/.+)$;
        fastcgi_pass unix:/run/php/php__PV__-fpm.sock;
        fastcgi_index index.php;
        include fastcgi_params;
        fastcgi_param PHP_VALUE "upload_max_filesize = 100M \n post_max_size=100M";
        fastcgi_param SCRIPT_FILENAME $document_root$fastcgi_script_name;
        fastcgi_param HTTP_PROXY "";
        fastcgi_intercept_errors off;
        fastcgi_buffer_size 16k;
        fastcgi_buffers 4 16k;
        fastcgi_connect_timeout 300;
        fastcgi_send_timeout 300;
        fastcgi_read_timeout 300;
    }

    location ~ /\.ht {
        deny all;
    }
}
NGINX
  else
    cat >"$conf" <<'NGINX'
# Gemaakt door de RiantNode-installer
server {
    __LUISTER__
    server_name __NAAM__;

    root /var/www/pterodactyl/public;
    index index.html index.htm index.php;
    charset utf-8;

    location / {
        try_files $uri $uri/ /index.php?$query_string;
    }

    location = /favicon.ico { access_log off; log_not_found off; }
    location = /robots.txt  { access_log off; log_not_found off; }

    access_log off;
    error_log  /var/log/nginx/pterodactyl.app-error.log error;

    client_max_body_size 100m;
    client_body_timeout 120s;
    sendfile off;

    location ~ \.php$ {
        fastcgi_split_path_info ^(.+\.php)(/.+)$;
        fastcgi_pass unix:/run/php/php__PV__-fpm.sock;
        fastcgi_index index.php;
        include fastcgi_params;
        fastcgi_param PHP_VALUE "upload_max_filesize = 100M \n post_max_size=100M";
        fastcgi_param SCRIPT_FILENAME $document_root$fastcgi_script_name;
        fastcgi_param HTTP_PROXY "";
        fastcgi_intercept_errors off;
        fastcgi_buffer_size 16k;
        fastcgi_buffers 4 16k;
        fastcgi_connect_timeout 300;
        fastcgi_send_timeout 300;
        fastcgi_read_timeout 300;
    }

    location ~ /\.ht {
        deny all;
    }
}
NGINX
  fi
  sed -i "s|__NAAM__|${NODE_FQDN}|g; s|__PV__|${PV}|g; s|__LUISTER__|${luister}|" "$conf"
  rm -f /etc/nginx/sites-enabled/default
  ln -sf "$conf" /etc/nginx/sites-enabled/pterodactyl.conf
  nginx -t
  systemctl restart nginx
}

s_docker() {
  if command -v docker >/dev/null 2>&1; then
    echo "Docker staat er al: $(docker --version)"
  else
    curl -fsSL https://get.docker.com -o "$WERKMAP/get-docker.sh"
    sh "$WERKMAP/get-docker.sh"
    rm -f "$WERKMAP/get-docker.sh"
  fi
  systemctl enable --now docker
  docker info >/dev/null
}

wings_service() {
  cat >/etc/systemd/system/wings.service <<'EOF'
# Gemaakt door de RiantNode-installer
[Unit]
Description=Pterodactyl Wings Daemon
After=docker.service
Requires=docker.service
PartOf=docker.service

[Service]
User=root
WorkingDirectory=/etc/pterodactyl
LimitNOFILE=4096
PIDFile=/var/run/wings/daemon.pid
ExecStart=/usr/local/bin/wings
Restart=on-failure
StartLimitInterval=180
StartLimitBurst=30
RestartSec=5s

[Install]
WantedBy=multi-user.target
EOF
}

s_wings() {
  mkdir -p /etc/pterodactyl /var/lib/pterodactyl/volumes
  curl -fL --retry 3 -o /usr/local/bin/wings "https://github.com/pterodactyl/wings/releases/download/$WINGS_TAG/wings_linux_$ARCH"
  chmod 755 /usr/local/bin/wings
  /usr/local/bin/wings version
  wings_service
  systemctl daemon-reload
  systemctl enable wings
}

wacht_op_wings() {
  local i
  for i in $(seq 1 45); do
    if systemctl is-active --quiet wings && ip -4 addr show pterodactyl0 >/dev/null 2>&1; then
      echo "Wings draait en het Docker-netwerk pterodactyl0 bestaat (na ${i}s)"
      return 0
    fi
    sleep 1
  done
  systemctl status wings --no-pager || true
  journalctl -u wings -n 40 --no-pager || true
  if journalctl -u wings -n 3 --no-pager 2>/dev/null | grep -q 'fetching list of servers'; then
    echo
    echo ">> Wings kan het panel niet bereiken op $(awk '/^remote:/{print $2}' /etc/pterodactyl/config.yml)."
    echo ">> Controleer of dat adres vanaf deze server antwoordt: curl -I <adres>"
  fi
  return 1
}

poorten_sql() { # node-id, ip, alias, reeksen
  local node=$1 ip=$2 alias=$3 reeksen=$4 reeks van tot p waarden=""
  local alias_sql="NULL"; [[ -n "$alias" ]] && alias_sql="'$alias'"
  for reeks in $reeksen; do
    van=${reeks%-*}; tot=${reeks#*-}
    for (( p=van; p<=tot; p++ )); do
      waarden+="(${node},'${ip}',${alias_sql},${p},NOW(),NOW()),"
    done
  done
  [[ -z "$waarden" ]] && return 0
  echo "INSERT IGNORE INTO allocations (node_id, ip, ip_alias, port, created_at, updated_at) VALUES ${waarden%,};"
}

allowed_origin_erbij() { # url
  local url=$1 cfg=/etc/pterodactyl/config.yml
  if ! grep -q '^allowed_origins:' "$cfg"; then
    printf 'allowed_origins:\n- %s\n' "$url" >>"$cfg"
  elif grep -q '^allowed_origins: \[\]' "$cfg"; then
    sed -i "s|^allowed_origins: \[\]|allowed_origins:\n- ${url}|" "$cfg"
  elif ! grep -qF -- "- ${url}" "$cfg"; then
    sed -i "/^allowed_origins:/a - ${url}" "$cfg"
  fi
}

s_node_koppelen() {
  local loc node alias=""
  loc=$(sql "SELECT id FROM locations WHERE short='hoofd' LIMIT 1")
  if [[ -z "$loc" ]]; then
    artisan p:location:make --short=hoofd --long="Hoofdlocatie"
    loc=$(sql "SELECT id FROM locations WHERE short='hoofd' LIMIT 1")
  fi
  local naam; naam=$(hostname -s)
  node=$(sql "SELECT id FROM nodes WHERE name='${naam}' LIMIT 1")
  if [[ -z "$node" ]]; then
    artisan p:node:make --name="$naam" --description="Gemaakt door de RiantNode-installer" --locationId="$loc" \
      --fqdn="$NODE_FQDN" --public=1 --scheme="$SCHEME" --proxy=0 --maintenance=0 \
      --maxMemory="$(ram_mb)" --overallocateMemory=0 --maxDisk="$(schijf_mb)" --overallocateDisk=0 \
      --uploadSize=100 --daemonListeningPort=8080 --daemonSFTPPort=2022 --daemonBase=/var/lib/pterodactyl/volumes
    node=$(sql "SELECT id FROM nodes WHERE name='${naam}' LIMIT 1")
  fi
  [[ -n "$node" ]] || { echo "Node is niet aangemaakt"; return 1; }
  echo "$node" >"$WERKMAP/node"
  artisan p:node:configuration "$node" >"$WERKMAP/config.yml"
  grep -q '^uuid:' "$WERKMAP/config.yml" || { echo "Onverwachte uitvoer van p:node:configuration:"; cat "$WERKMAP/config.yml"; return 1; }
  install -m 600 "$WERKMAP/config.yml" /etc/pterodactyl/config.yml
  rm -f "$WERKMAP/config.yml"
  # Panel en Wings staan op dezelfde server: Wings praat lokaal met het panel. Achter NAT (thuis, sommige clouds)
  # komt verkeer naar het eigen publieke IP namelijk niet terug (hairpin-NAT) en blijft Wings eindeloos wachten.
  if [[ $RN_SSL == j ]]; then
    grep -qE "^127\.0\.0\.1[[:space:]].*[[:space:]]${RN_DOMEIN//./\\.}([[:space:]]|$)" /etc/hosts \
      || echo "127.0.0.1 ${RN_DOMEIN} # RiantNode-installer: Wings praat lokaal met het panel" >>/etc/hosts
  else
    local lokaal="http://127.0.0.1"; [[ $PANEEL_POORT != 80 ]] && lokaal="http://127.0.0.1:$PANEEL_POORT"
    sed -i "s|^remote: .*|remote: '${lokaal}'|" /etc/pterodactyl/config.yml
    # Wings gebruikt zijn remote ook als de toegestane origin voor de browser (CORS). Met remote op 127.0.0.1
    # weigert hij het panel op het publieke IP: rood hartje, geen console (gevonden 26-11 op Ubuntu 24.04).
    allowed_origin_erbij "$PANEEL_URL"
  fi
  grep '^remote:' /etc/pterodactyl/config.yml
  if [[ "$(sql "SELECT COUNT(*) FROM allocations WHERE node_id=${node}")" == "0" ]]; then
    [[ "$PUBLIEK_IP" != "$LOKAAL_IP" ]] && alias=$PUBLIEK_IP
    sql "$(poorten_sql "$node" "$LOKAAL_IP" "$alias" "$RN_POORTEN")"
    echo "Poorten toegevoegd op $LOKAAL_IP${alias:+ (alias $alias)}: $RN_POORTEN"
  fi
  chown -R www-data:www-data "$PANEEL"
  systemctl restart wings
  wacht_op_wings
}

s_dbhost() {
  local node; node=$(cat "$WERKMAP/node")
  cat >/etc/mysql/mariadb.conf.d/99-riantnode.cnf <<'EOF'
# Gemaakt door de RiantNode-installer: gameservers in Docker (172.18.0.0/16) mogen bij MariaDB.
[mysqld]
bind-address = 0.0.0.0
# Zonder dit zoekt MariaDB bij 172.18.0.1 de hostnaam van de server op en past de gebruiker op 172.18.0.% niet meer.
skip-name-resolve = 1
EOF
  systemctl restart mariadb
  # Twee ingangen: gameservers komen uit Docker (172.18.0.%), het panel komt binnen vanaf het eigen IP van de
  # server, niet vanaf 172.18.0.1 (gemeten 24-11-2026). Poort 3306 staat in de firewall alleen open voor Docker.
  local h
  for h in '172.18.0.%' "$LOKAAL_IP"; do
    mysql <<SQL
CREATE USER IF NOT EXISTS 'riantnode'@'${h}' IDENTIFIED BY '${DBH_WW}';
ALTER USER 'riantnode'@'${h}' IDENTIFIED BY '${DBH_WW}';
GRANT ALL PRIVILEGES ON *.* TO 'riantnode'@'${h}' WITH GRANT OPTION;
SQL
  done
  mysql -e 'FLUSH PRIVILEGES;'
  RN_H_GEBRUIKER=riantnode RN_H_WW=$DBH_WW als_www "$WERKMAP/helper.php" dbhost 172.18.0.1 "$node"
  [[ "$(sql "SELECT COUNT(*) FROM database_hosts WHERE host='172.18.0.1'")" == "1" ]] \
    || { echo "Controle: databasehost staat niet in de database"; return 1; }
}

s_eggs() { # ids uit GEKOZEN_EGGS
  local id url f
  for id in "${GEKOZEN_EGGS[@]}"; do
    url=$(egg_veld "$id" 3)
    f="$WERKMAP/egg-$id.json"
    curl -fsSL --retry 3 -o "$f" "$url"
    # shellcheck disable=SC2016
    "$PHP" -r 'json_decode(file_get_contents($argv[1]), false, 512, JSON_THROW_ON_ERROR);' "$f"
    chmod 644 "$f"
    als_www "$WERKMAP/helper.php" egg "$f" RiantNode
    rm -f "$f"
  done
  local n; n=$(sql "SELECT COUNT(*) FROM eggs e JOIN nests n ON n.id=e.nest_id WHERE n.name='RiantNode'")
  (( n >= ${#GEKOZEN_EGGS[@]} )) || { echo "Controle: niet alle eggs staan in het nest RiantNode ($n)"; return 1; }
  echo "Nest RiantNode heeft nu $n eggs"
}

s_wings_koppelen() {
  local url="" token="" node=""
  [[ "$RN_KOPPEL" =~ --panel-url[=\ ]+([^ ]+) ]] && url=${BASH_REMATCH[1]}
  [[ "$RN_KOPPEL" =~ --token[=\ ]+([^ ]+) ]] && token=${BASH_REMATCH[1]}
  [[ "$RN_KOPPEL" =~ --node[=\ ]+([0-9]+) ]] && node=${BASH_REMATCH[1]}
  if [[ -z "$url" || -z "$token" || -z "$node" ]]; then echo "Koppelcommando niet herkend (panel-url, token en node nodig)"; return 1; fi
  local extra=()
  [[ "$url" == http://* ]] && extra+=(--allow-insecure)
  (cd /etc/pterodactyl && /usr/local/bin/wings configure --panel-url "$url" --token "$token" --node "$node" "${extra[@]}")
  systemctl restart wings
  wacht_op_wings
}

# Welkomstbericht bij de eerste inlog: een kleine eigen aanpassing van het panel, die de installer zelf herkent.
WELKOM_PARTIAL="resources/views/riantnode/welkom.blade.php"
WELKOM_WRAPPER="resources/views/templates/wrapper.blade.php"
WELKOM_MERK="riantnode-welkom"
welkom_aanbrengen() {
  local vragen='Vragen? De assistent op <a href="https://riantnode.com" style="color:#C8962C">riantnode.com</a> of onze <a href="https://discord.riantnode.com" style="color:#C8962C">Discord</a>.'
  [[ $RIANT == j ]] && vragen='Vragen? Je klantenpaneel op <a href="https://mijn.riantnode.com" style="color:#C8962C">mijn.riantnode.com</a>.'
  local merk='<span style="font:800 17px/1 Georgia,serif;white-space:nowrap"><span style="background:#C8962C;color:#1E1915;padding:3px 7px">Riant</span> Node<span style="color:#C8962C">.</span></span>'
  merk_ophalen >/dev/null && merk="<img alt=\"RiantNode\" style=\"height:34px;width:auto;margin:-4px 0 -4px -8px\" src=\"data:image/svg+xml;base64,$(merk_b64 logo-op-donker.svg)\">"
  mkdir -p "$PANEEL/resources/views/riantnode"
  cat >"$PANEEL/$WELKOM_PARTIAL" <<BLADE
{{-- Gemaakt door de RiantNode-installer: welkomstbericht bij je eerste inlog. Weghalen mag. --}}
@if(Auth::check())
<div id="rn-welkom" style="display:none;background:#1F1B17;color:#F3EDE1;font:15px/1.55 system-ui,-apple-system,'Segoe UI',sans-serif;padding:14px 24px;align-items:center;gap:12px 20px;flex-wrap:wrap">
  ${merk}
  <span style="flex:1 1 420px;min-width:0;color:#E8E0CF"><strong style="color:#F3EDE1">Welkom in je eigen panel.</strong> Begin bij <a href="/admin/servers" style="color:#C8962C">Admin, Servers</a>. ${vragen} Succes ermee, groetjes van RiantNode.</span>
  <button type="button" id="rn-welkom-dicht" style="min-height:40px;padding:8px 16px;border-radius:10px;border:2px solid #5A5147;background:transparent;color:#F3EDE1;font:600 14px system-ui,sans-serif;cursor:pointer">Sluiten</button>
</div>
<script>(function(){var d=document.getElementById('rn-welkom');try{if(localStorage.getItem('rn-welkom-weg'))return;}catch(e){}d.style.display='flex';document.getElementById('rn-welkom-dicht').onclick=function(){d.parentNode.removeChild(d);try{localStorage.setItem('rn-welkom-weg','1');}catch(e){}};})();</script>
@endif
BLADE
  local w="$PANEEL/$WELKOM_WRAPPER"
  [[ -f "$w" ]] || { echo "Geen $WELKOM_WRAPPER in deze versie, welkomstbericht overgeslagen"; return 0; }
  if ! grep -q "$WELKOM_MERK" "$w"; then
    grep -qE '<body[^>]*>' "$w" || { echo "Geen <body> in $WELKOM_WRAPPER, welkomstbericht overgeslagen"; return 0; }
    sed -i -E "0,/<body[^>]*>/s//&\n        @include('riantnode.welkom') {{-- ${WELKOM_MERK} --}}/" "$w"
  fi
  grep -q "$WELKOM_MERK" "$w" || { echo "Welkomstbericht niet ingevoegd"; return 1; }
  chown -R www-data:www-data "$PANEEL/resources/views"
  artisan view:clear
  echo "Welkomstbericht staat in het panel"
}
s_welkom() { welkom_aanbrengen; }

ssh_poorten() {
  local p; p=$(sshd -T 2>/dev/null | awk '$1=="port"{print $2}' | sort -u || true)
  echo "${p:-22}"
}

s_firewall() {
  command -v ufw >/dev/null || apt_in ufw
  local p reeks
  for p in $(ssh_poorten); do ufw allow "$p/tcp" comment 'SSH'; done
  if [[ $RN_MODUS != wings ]]; then
    if [[ $PANEEL_POORT == 80 || $PANEEL_POORT == 443 ]]; then
      ufw allow 80/tcp comment 'Panel'
      ufw allow 443/tcp comment 'Panel'
    else
      ufw allow "$PANEEL_POORT/tcp" comment 'Panel'
    fi
  elif [[ $RN_SSL == j ]]; then
    ufw allow 80/tcp comment 'Lets Encrypt'
  fi
  if [[ $RN_MODUS != panel ]]; then
    ufw allow 8080/tcp comment 'Wings'
    ufw allow 2022/tcp comment 'Wings SFTP'
    for reeks in $RN_POORTEN; do
      ufw allow "${reeks/-/:}/tcp" comment 'Gameservers'
      ufw allow "${reeks/-/:}/udp" comment 'Gameservers'
    done
  fi
  if [[ $RN_MODUS == alles ]]; then
    ufw allow from 172.18.0.0/16 to any port 3306 proto tcp comment 'MariaDB voor gameservers'
  fi
  # Sites die er al staan, moeten bereikbaar blijven als de firewall nu aangaat.
  local s sp
  for s in "${SITES[@]}"; do
    sp=$(site_lees "$s" POORT)
    if [[ -n "$(site_lees "$s" DOMEIN)" || $sp == 80 || $sp == 443 ]]; then
      ufw allow 80/tcp comment 'Webserver'; ufw allow 443/tcp comment 'Webserver'
    elif [[ -n "$sp" ]]; then
      ufw allow "$sp/tcp" comment "Site $s"
    fi
  done
  ufw --force enable
  ufw status verbose
}

s_staat_pterodactyl() {
  staat_zet PTERO j
  staat_zet PTERO_MODUS "$RN_MODUS"
  staat_zet PTERO_DOMEIN "$RN_DOMEIN"
  staat_zet PTERO_POORT "$PANEEL_POORT"
  staat_zet PTERO_URL "$PANEEL_URL"
  staat_zet PTERO_WELKOM "${RN_WELKOM:-n}"
  staat_zet PTERO_EGGS "${GEKOZEN_EGGS[*]}"
  staat_zet PTERO_POORTEN "$RN_POORTEN"
  staat_zet PTERO_FIREWALL "$RN_FIREWALL"
  staat_zet PTERO_DB_OPEN "${RN_DB_OPEN:-n}"
  staat_zet MAIL "$RN_EMAIL"
  staat_zet PTERO_VAN "versie $VERSIE van de installer, $(date '+%F')"
  echo "Statusbestand: $STAAT"
}

# ---------------------------------------------------------------------------
#  Na afloop: meten wat er echt draait
# ---------------------------------------------------------------------------
METINGEN=()
meet() { METINGEN+=("$1|$2|$3"); } # status(goed/let/fout), wat, uitkomst

wacht_actief() { # dienst, seconden: een dienst die net herstart krijgt even de tijd
  local i; for (( i=0; i<$2; i++ )); do systemctl is-active --quiet "$1" && return 0; sleep 1; done; return 1
}

meet_pterodactyl() { # gebruikt PANEEL_URL, RN_SSL, RN_DOMEIN, RN_MODUS
  local code
  if [[ -f "$PANEEL/artisan" ]]; then
    if [[ $RN_SSL == j ]]; then
      code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 15 --resolve "$RN_DOMEIN:443:127.0.0.1" "https://$RN_DOMEIN/auth/login" || true)
    else
      local poort; poort=$(sed -nE 's|^http://[^/:]+:([0-9]+).*|\1|p' <<<"$PANEEL_URL"); poort=${poort:-80}
      code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 15 "http://127.0.0.1:$poort/auth/login" || true)
    fi
    if [[ "$code" == "200" ]]; then meet goed "Inlogpagina" "geeft 200"; else meet fout "Inlogpagina" "gaf HTTP ${code:-geen antwoord}"; fi
    if wacht_actief pteroq 15; then meet goed "Wachtrij" "draait"; else meet fout "Wachtrij" "pteroq draait niet"; fi
  fi
  if [[ -x /usr/local/bin/wings ]]; then
    local wscheme=http
    [[ "$(awk '/^api:/{a=1;next} a&&/^[^ ]/{a=0} a&&/^  ssl:/{s=1;next} s&&/^  [^ ]/{s=0} s&&/enabled:/{print $2; exit}' /etc/pterodactyl/config.yml 2>/dev/null)" == true ]] && wscheme=https
    if systemctl is-active --quiet wings; then
      code=$(curl -sk -o /dev/null -w '%{http_code}' --max-time 10 "$wscheme://127.0.0.1:8080/api/system" || true)
      if [[ "$code" == "401" ]]; then meet goed "Wings" "draait, API antwoordt op 8080"
      else meet let "Wings" "draait, API gaf HTTP ${code:-geen antwoord}"; fi
    elif [[ ! -s /etc/pterodactyl/config.yml ]]; then
      meet let "Wings" "geïnstalleerd, wacht op koppeling met je panel"
    else
      meet fout "Wings" "draait niet"
    fi
    if [[ -f "$PANEEL/artisan" ]] && systemctl is-active --quiet wings; then
      # Het hartje in het panel komt uit de browser: Wings moet het panel-adres als origin toestaan (26-11).
      local origin
      origin=$(curl -sk -o /dev/null -D - -X OPTIONS --max-time 10 "$wscheme://127.0.0.1:8080/api/system" \
        -H "Origin: $PANEEL_URL" -H "Access-Control-Request-Method: GET" 2>/dev/null \
        | tr -d '\r' | awk -F': ' 'tolower($1)=="access-control-allow-origin"{print $2}')
      if [[ "$origin" == "$PANEEL_URL" ]]; then meet goed "Browser" "panel mag met Wings praten (console, hartje)"
      else meet fout "Browser" "Wings laat het panel niet toe (${origin:-geen antwoord}); kijk bij allowed_origins in /etc/pterodactyl/config.yml"; fi
    fi
  fi
  if [[ -f "$PANEEL/artisan" && -x /usr/local/bin/wings ]]; then
    local dbh_ww; dbh_ww=$(awk '/Databasehost voor gameservers/{f=1} f&&/wachtwoord:/{print $2; exit}' "$GEGEVENS" 2>/dev/null || true)
    if [[ "$(sql "SELECT COUNT(*) FROM database_hosts WHERE host='172.18.0.1'" 2>/dev/null || true)" == "1" ]]; then
      if [[ -z "$dbh_ww" ]] || mysql -h 172.18.0.1 -u riantnode -p"$dbh_ww" -e 'SELECT 1' >/dev/null 2>&1; then
        meet goed "Databasehost" "bereikbaar op 172.18.0.1"
      else
        meet fout "Databasehost" "staat in het panel, maar inloggen op 172.18.0.1 lukt niet"
      fi
    fi
  fi
  if [[ $RN_SSL == j ]]; then
    local tot; tot=$(openssl x509 -enddate -noout -in "/etc/letsencrypt/live/$RN_DOMEIN/fullchain.pem" 2>/dev/null | cut -d= -f2 || true)
    if [[ -n "$tot" ]]; then meet goed "Certificaat" "geldig tot $(date -d "$tot" '+%d-%m-%Y' 2>/dev/null || echo "$tot"), verlengt zichzelf"
    else meet fout "Certificaat" "niet gevonden"; fi
  fi
  if [[ -f "$PANEEL/artisan" ]]; then
    local n; n=$(sql "SELECT COUNT(*) FROM eggs e JOIN nests n ON n.id=e.nest_id WHERE n.name IN ('RiantNode','FiveM')" 2>/dev/null || echo 0)
    (( n > 0 )) && meet goed "Eggs" "$n van de installer, plus Minecraft"
    if [[ "$(staat_lees PTERO_WELKOM)" == j || "${RN_WELKOM:-}" == j ]]; then
      if grep -q "$WELKOM_MERK" "$PANEEL/$WELKOM_WRAPPER" 2>/dev/null && [[ -f "$PANEEL/$WELKOM_PARTIAL" ]]; then meet goed "Welkom" "bericht staat klaar voor je eerste inlog"
      else meet let "Welkom" "bericht staat niet in het panel"; fi
    fi
  fi
  if [[ -f "$PANEEL/artisan" ]] && [[ "$(sql "SELECT COUNT(*) FROM database_hosts" 2>/dev/null || echo 0)" -ge 1 ]]; then
    if [[ "$(staat_lees PTERO_DB_OPEN)" == j || "${RN_DB_OPEN:-}" == j ]]; then meet let "Database" "open voor internet op poort 3306"
    else meet goed "Database" "alleen voor je gameservers"; fi
  fi
  if ufw status 2>/dev/null | grep -q 'Status: active'; then meet goed "Firewall" "aan"
  elif [[ "${RN_FIREWALL:-$(staat_lees PTERO_FIREWALL)}" == j ]]; then meet fout "Firewall" "ufw staat niet aan"; fi
}

toon_metingen() {
  local rij teken kleur
  for rij in "${METINGEN[@]}"; do
    case "${rij%%|*}" in goed) teken="●" kleur=$GROEN ;; let) teken="▲" kleur=$GEEL ;; *) teken="■" kleur=$ROOD ;; esac
    rij=${rij#*|}
    printf '  %s%s%s %-14s %s\n' "$kleur" "$teken" "$R" "${rij%%|*}" "${rij#*|}"
  done
}
metingen_fout() { local r; for r in "${METINGEN[@]}"; do [[ ${r%%|*} == fout ]] && return 0; done; return 1; }

# Een kader met box-tekens, met de QR-code ernaast als hij past, anders eronder.
# KAART bevat "label|waarde|soort"; soort: link, ww of leeg.
KAART=()
toon_kaart() { # titel, tip, qr-adres (mag leeg)
  local titel=$1 tip=$2 qr=${3:-} W=60 rij label waarde soort zicht vul
  local -a regels=() q=()
  regels+=("${ERTS}┏$(lijn '━' $W)┓${R}")
  vul=$(( W - 4 - ${#titel} ))
  regels+=("${ERTS}┃${R}  ${ERTS_BG}${INKT}${B} ${titel^^} ${R}$(printf '%*s' "$vul" '')${ERTS}┃${R}")
  regels+=("${ERTS}┃${R}$(printf '%*s' "$W" '')${ERTS}┃${R}")
  for rij in "${KAART[@]}"; do
    IFS='|' read -r label waarde soort <<<"$rij"
    case $soort in
      link) if [[ $KLEUR == 1 ]]; then zicht=$'\e]8;;'"$waarde"$'\e\\'"${ERTS}${B}${waarde}${R}"$'\e]8;;\e\\'; else zicht=$waarde; fi; vul=${#waarde} ;;
      ww)   zicht="${ERTS_BG}${INKT}${B} ${waarde} ${R}"; vul=$(( ${#waarde} + 2 )) ;;
      *)    zicht="${B}${waarde}${R}"; vul=${#waarde} ;;
    esac
    vul=$(( W - 2 - 12 - vul )); (( vul < 1 )) && vul=1
    regels+=("${ERTS}┃${R}  ${D}$(printf '%-12s' "$label")${R}${zicht}$(printf '%*s' "$vul" '')${ERTS}┃${R}")
  done
  regels+=("${ERTS}┃${R}$(printf '%*s' "$W" '')${ERTS}┃${R}")
  vul=$(( W - 2 - ${#tip} )); (( vul < 1 )) && vul=1
  regels+=("${ERTS}┃${R}  ${D}${tip}${R}$(printf '%*s' "$vul" '')${ERTS}┃${R}")
  regels+=("${ERTS}┗$(lijn '━' $W)┛${R}")
  if [[ -n "$qr" ]] && command -v qrencode >/dev/null 2>&1; then
    mapfile -t q < <(qrencode -t UTF8 -m 3 "$qr" 2>/dev/null || true)
  fi
  local i n=${#regels[@]} qb=0
  (( ${#q[@]} )) && qb=${#q[0]}
  if (( ${#q[@]} )) && (( $(breedte) >= W + 2 + 4 + qb + 3 )); then
    (( ${#q[@]} > n )) && n=${#q[@]}
    for (( i=0; i<n; i++ )); do
      if (( i < ${#regels[@]} )); then printf '  %s' "${regels[i]}"; else printf '  %*s' $(( W + 2 )) ''; fi
      (( i < ${#q[@]} )) && printf '   %s' "${q[i]}"
      echo
    done
    printf '  %*s   %sscan om te openen%s\n' $(( W + 2 )) '' "$D" "$R"
  else
    for (( i=0; i<${#regels[@]}; i++ )); do printf '  %s\n' "${regels[i]}"; done
    if (( ${#q[@]} )); then
      echo
      for (( i=0; i<${#q[@]}; i++ )); do printf '  %s\n' "${q[i]}"; done
      printf '  %sscan om te openen%s\n' "$D" "$R"
    fi
  fi
}

klaar_letters() {
  local i
  if [[ $(breedte) -ge 50 ]]; then
    echo
    for i in 0 1 2 3 4 5; do printf '  %s%s%s%s\n' "${VERLOOP[$i]}" "$B" "$(blokwoord KLAAR "$i")" "$R"; done
  else
    printf '\n  %s%s KLAAR %s\n' "$ERTS_BG" "$INKT$B" "$R"
  fi
}

duur_tekst() { local s=$(( SECONDS - BEGIN )) m; m=$(( s / 60 )); s=$(( s % 60 ))
  if (( m == 0 )); then echo "$s seconden"; elif (( m == 1 )); then echo "1 minuut en $s seconden"; else echo "$m minuten en $s seconden"; fi; }

groet() {
  echo
  if [[ $RIANT == j ]]; then printf '  %s%sBedankt dat je bij RiantNode draait. Veel plezier ermee :)%s\n' "$ERTS" "$B" "$R"
  else printf '  %s%sVeel plezier ermee. Groetjes, RiantNode.%s\n' "$ERTS" "$B" "$R"; fi
  printf '  %s%s%s\n\n' "$ERTS" "$(lijn '━' 78)" "$R"
}
vragen_regel() {
  if [[ $RIANT == j ]]; then grijs "Vragen? Je klantenpaneel op mijn.riantnode.com, of de assistent daar rechtsonder."
  else grijs "Vragen? De assistent op riantnode.com, of kom langs in onze Discord."; fi
}

eindscherm_pterodactyl() {
  kop "Gemeten"
  echo
  toon_metingen
  if metingen_fout; then
    echo
    let_op "Niet alles is groen. Kijk in het logboek: $LOG"
  fi
  klaar_letters
  echo
  case $RN_MODUS in
    wings) printf '  %sWings staat. Dat ging in %s.%s\n' "$B" "$(duur_tekst)" "$R" ;;
    *)     printf '  %sJe panel staat. Dat ging in %s.%s\n' "$B" "$(duur_tekst)" "$R" ;;
  esac
  echo
  if [[ $RN_MODUS != wings ]]; then
    local ww=$RN_WACHTWOORD; [[ $WW_GEGENEREERD == j ]] || ww="het wachtwoord dat je koos"
    KAART=("Adres|$PANEEL_URL|link" "Gebruiker|$RN_GEBRUIKER|" "Wachtwoord|$ww|$([[ $WW_GEGENEREERD == j ]] && echo ww)")
    toon_kaart "Inloggen" "Ctrl+klik op het adres, of scan de code." "$PANEEL_URL"
  fi
  printf '\n  %s%sEn nu%s\n\n' "$ERTS" "$B" "$R"
  local -a nu=()
  case $RN_MODUS in
    alles)
      nu+=("Log in en kijk bij Admin, Nodes of je node een groen hartje heeft.")
      if [[ " ${GEKOZEN_EGGS[*]} " == *" fivem "* ]]; then nu+=("Maak een server met FiveM uit het nest RiantNode. Je sleutel haal je op portal.cfx.re.")
      else nu+=("Maak je eerste server, met Minecraft of een egg uit het nest RiantNode."); fi
      nu+=("Stel mail in bij Admin, Settings, Mail. Anders komt wachtwoord vergeten nergens aan.") ;;
    panel)
      nu+=("Log in en maak bij Admin, Nodes je eerste node, of kies hier straks Node toevoegen.")
      nu+=("Draai deze installer op die server en kies Alleen Wings.")
      nu+=("Stel mail in bij Admin, Settings, Mail.") ;;
    wings)
      if [[ -z "$RN_KOPPEL" ]]; then
        nu+=("Ga in je panel naar Admin, Nodes, jouw node, Configuration en klik op Generate Token.")
        nu+=("Draai deze installer opnieuw en plak dat commando. Of voer zelf wings configure uit en start Wings daarna opnieuw met systemctl restart wings.")
      else
        nu+=("Kijk in je panel bij Admin, Nodes: de node hoort een groen hartje te hebben.")
      fi ;;
  esac
  local i
  for i in "${!nu[@]}"; do printf '    %s%s%d%s  %s\n' "$ERTS" "$B" $(( i + 1 )) "$R" "${nu[i]}"; done
  echo
  grijs "Iets toevoegen of bijwerken? Plak hetzelfde commando gewoon nog een keer."
  [[ $RN_MODUS != wings ]] && grijs "Het wachtwoord staat ook in $GEGEVENS (alleen root)."
  if [[ $RN_MODUS == alles ]]; then
    if [[ $RN_DB_OPEN == j ]]; then grijs "De database staat open op ${PUBLIEK_IP}:3306. Dichtzetten kan via het menu."
    else db_tunnel_tip; fi
  fi
  grijs "Logboek: $LOG"
  vragen_regel
  groet
}

bewaar_gegevens() {
  umask 077
  {
    echo "RiantNode installer v$VERSIE, $(date '+%F %T')"
    echo
    [[ $RN_MODUS != wings ]] && {
      echo "Panel:        $PANEEL_URL"
      echo "Gebruiker:    $RN_GEBRUIKER ($RN_EMAIL)"
      echo "Wachtwoord:   $RN_WACHTWOORD"
      echo
      echo "Database panel (MariaDB op 127.0.0.1:3306)"
      echo "  database:   panel"
      echo "  gebruiker:  pterodactyl"
      echo "  wachtwoord: $DB_WW"
    }
    [[ $RN_MODUS == alles ]] && {
      echo
      echo "Databasehost voor gameservers (172.18.0.1:3306)"
      echo "  gebruiker:  riantnode"
      echo "  wachtwoord: $DBH_WW"
    }
  } >>"$GEGEVENS"
  chmod 600 "$GEGEVENS"
  umask 022
}
gegevens_erbij() { # tekst (regels) achteraan in het gegevensbestand
  umask 077; printf '\n%s\n' "$1" >>"$GEGEVENS"; chmod 600 "$GEGEVENS"; umask 022
}

actie_pterodactyl() {
  vereis_versies
  if [[ $HEEFT_PANEEL == j || $HEEFT_WINGS == j ]]; then
    stop_met "Pterodactyl staat hier al." "Kies in het menu bijwerken of controleren. Installeren doet deze installer alleen op een schone plek."
  fi
  if [[ $WEB == apache || $WEB == caddy ]]; then
    stop_met "${WEB^} draait op deze server." "Het panel heeft nginx nodig op poort 80 en 443. Deze installer laat ${WEB^} met rust."
  fi
  vragenronde_pterodactyl
  samenvatting_pterodactyl
  DB_WW=$(geheim); DBH_WW=$(geheim)
  touch "$LOG"; chmod 600 "$LOG"
  bewaar_gegevens
  PLAN=("Systeem bijwerken|s_basis")
  if [[ $RN_MODUS != wings ]]; then
    PLAN+=("Bron voor PHP $PV|s_php_bron")
    PLAN+=("PHP, MariaDB, Redis, nginx|s_pakketten")
    PLAN+=("Composer|s_composer")
    PLAN+=("Panel $PANEEL_TAG downloaden|s_paneel_downloaden")
    PLAN+=("Database aanmaken|s_database")
    PLAN+=("Panel instellen|s_paneel_instellen")
    PLAN+=("Wachtrij en planner|s_achtergrond")
  fi
  [[ $RN_SSL == j ]] && PLAN+=("Certificaat aanvragen|s_certificaat")
  [[ $RN_MODUS != wings ]] && PLAN+=("Webserver|s_webserver")
  if [[ $RN_MODUS != panel ]]; then
    PLAN+=("Docker|s_docker")
    PLAN+=("Wings $WINGS_TAG|s_wings")
  fi
  if [[ $RN_MODUS == alles ]]; then
    PLAN+=("Node aanmaken en koppelen|s_node_koppelen")
    PLAN+=("Databasehost voor servers|s_dbhost")
  fi
  [[ $RN_MODUS == wings && -n "$RN_KOPPEL" ]] && PLAN+=("Wings koppelen aan panel|s_wings_koppelen")
  (( ${#GEKOZEN_EGGS[@]} )) && [[ $RN_MODUS != wings ]] && PLAN+=("Eggs importeren|s_eggs")
  [[ $RN_WELKOM == j && $RN_MODUS != wings ]] && PLAN+=("Welkomstbericht|s_welkom")
  [[ $RN_FIREWALL == j ]] && PLAN+=("Firewall|s_firewall")
  [[ $RN_DB_OPEN == j ]] && PLAN+=("Database openzetten|s_db_open")
  PLAN+=("Statusbestand|s_staat_pterodactyl")
  [[ $RN_MODUS != wings ]] && schrijf_helper
  voer_uit "Installeren"
  meet_pterodactyl
  eindscherm_pterodactyl
}

# ---------------------------------------------------------------------------
#  Pterodactyl bijwerken
# ---------------------------------------------------------------------------
AANGEPAST=() TOEGEVOEGD=()
vergelijk_met_release() { # versie (zonder v) -> vult AANGEPAST en TOEGEVOEGD
  local v=$1 tmp f rel
  AANGEPAST=() TOEGEVOEGD=()
  tmp=$(mktemp -d)
  curl -fsSL --retry 3 -o "$tmp/panel.tar.gz" "https://github.com/pterodactyl/panel/releases/download/v$v/panel.tar.gz" || { rm -rf "$tmp"; return 1; }
  mkdir "$tmp/p"; tar -xzf "$tmp/panel.tar.gz" -C "$tmp/p"
  while IFS= read -r -d '' f; do
    rel=${f#"$tmp/p/"}
    [[ -f "$PANEEL/$rel" ]] || continue
    if [[ $rel == "$WELKOM_WRAPPER" ]]; then
      cmp -s <(grep -v "$WELKOM_MERK" "$PANEEL/$rel") "$f" || AANGEPAST+=("$rel")
    else
      cmp -s "$PANEEL/$rel" "$f" || AANGEPAST+=("$rel")
    fi
  done < <(find "$tmp/p" -type f -print0)
  while IFS= read -r -d '' f; do
    rel=${f#"$PANEEL/"}
    [[ $rel == "$WELKOM_PARTIAL" ]] && continue
    [[ -e "$tmp/p/$rel" ]] || TOEGEVOEGD+=("$rel")
  done < <(find "$PANEEL/app" "$PANEEL/resources" "$PANEEL/routes" "$PANEEL/config" "$PANEEL/database" "$PANEEL/public" \
             -type f -not -path '*/node_modules/*' -print0 2>/dev/null)
  rm -rf "$tmp"
}

s_backup_paneel() {
  local map; map="$BACKUP_MAP/$(date '+%F-%H%M')"
  mkdir -p "$map"; chmod 700 "$BACKUP_MAP" "$map"
  tar -czf "$map/panel-bestanden.tar.gz" --exclude="./vendor" --exclude="./node_modules" -C "$PANEEL" .
  mysqldump --single-transaction "$PANEEL_DB" | gzip >"$map/panel-database.sql.gz"
  cp "$PANEEL/.env" "$map/panel.env"
  chmod 600 "$map"/*
  echo "$map" >"$WERKMAP/backup"
  echo "Backup in $map"
}
s_onderhoud_aan() { artisan down || true; }
s_paneel_uitpakken() {
  curl -fL --retry 3 -o "$WERKMAP/panel.tar.gz" "https://github.com/pterodactyl/panel/releases/download/$PANEEL_TAG/panel.tar.gz"
  tar -xzf "$WERKMAP/panel.tar.gz" -C "$PANEEL"
  rm -f "$WERKMAP/panel.tar.gz"
  chmod -R 755 "$PANEEL"/storage/* "$PANEEL"/bootstrap/cache/
}
s_paneel_composer() {
  [[ -x /usr/local/bin/composer ]] || s_composer
  (cd "$PANEEL" && COMPOSER_ALLOW_SUPERUSER=1 "$PHP" /usr/local/bin/composer install --no-dev --optimize-autoloader --no-interaction --no-progress)
}
s_paneel_migreren() {
  artisan view:clear
  artisan config:clear
  artisan migrate --seed --force
  chown -R www-data:www-data "$PANEEL"
  artisan queue:restart
}
s_onderhoud_uit() { artisan up; }
s_wings_bijwerken() {
  systemctl stop wings || true
  curl -fL --retry 3 -o /usr/local/bin/wings.nieuw "https://github.com/pterodactyl/wings/releases/download/$WINGS_TAG/wings_linux_$ARCH"
  chmod 755 /usr/local/bin/wings.nieuw
  mv -f /usr/local/bin/wings.nieuw /usr/local/bin/wings
  /usr/local/bin/wings version
  systemctl start wings
  wacht_op_wings
}

actie_bijwerken() {
  vereis_versies
  local nieuw_p=n nieuw_w=n
  [[ $HEEFT_PANEEL == j && "v$PANEEL_VERSIE" != "$PANEEL_TAG" ]] && nieuw_p=j
  [[ $HEEFT_WINGS == j && "v$WINGS_VERSIE" != "$WINGS_TAG" ]] && nieuw_w=j
  kop "Bijwerken"
  echo
  if [[ $HEEFT_PANEEL == j ]]; then
    if [[ $nieuw_p == j ]]; then printf '    %s%-13s%s v%s  →  %s\n' "$D" "Panel" "$R" "$PANEEL_VERSIE" "$PANEEL_TAG"
    else printf '    %s%-13s%s v%s, de nieuwste\n' "$D" "Panel" "$R" "$PANEEL_VERSIE"; fi
  fi
  if [[ $HEEFT_WINGS == j ]]; then
    if [[ $nieuw_w == j ]]; then printf '    %s%-13s%s v%s  →  %s\n' "$D" "Wings" "$R" "$WINGS_VERSIE" "$WINGS_TAG"
    else printf '    %s%-13s%s v%s, de nieuwste\n' "$D" "Wings" "$R" "$WINGS_VERSIE"; fi
  fi
  echo
  grijs "Pterodactyl 2.0 is nog niet stabiel. Deze installer werkt daarom alleen bij binnen 1.x, tot de overstap naar 2.0 getest is."
  if [[ $nieuw_p == n && $nieuw_w == n ]]; then
    echo; goed "Je hebt de nieuwste 1.x al. Er is niets te doen."; echo; return 0
  fi
  if [[ $nieuw_p == j ]]; then
    [[ "$PANEEL_VERSIE" =~ ^1\. ]] || stop_met "Panel v$PANEEL_VERSIE is geen 1.x." "Deze installer werkt alleen binnen 1.x bij."
    if [[ $BLUEPRINT == j ]]; then
      echo
      let_op "Blueprint gevonden. Blueprint en zijn extensies werk je bij met Blueprint zelf."
      grijs "Een gewone update overschrijft de bestanden die Blueprint heeft aangepast. Volg de handleiding van Blueprint."
      [[ $nieuw_w == j ]] || { echo; return 0; }
      nieuw_p=n
    fi
  fi
  if [[ $nieuw_p == j ]]; then
    php_van_paneel
    info "Vergelijken met de officiële v$PANEEL_VERSIE ..."
    if ! vergelijk_met_release "$PANEEL_VERSIE"; then
      stop_met "Kon v$PANEEL_VERSIE niet ophalen om te vergelijken." "Zonder die vergelijking weet ik niet of er een thema op staat. Probeer het later opnieuw."
    fi
    local totaal=$(( ${#AANGEPAST[@]} + ${#TOEGEVOEGD[@]} ))
    if (( totaal == 0 )); then
      goed "Geen aanpassingen gevonden."
    else
      let_op "$totaal bestanden wijken af van de officiële release, onder andere:"
      local f n=0
      for f in "${AANGEPAST[@]}"; do (( n++ < 4 )) && grijs "$f  (aangepast)"; done
      for f in "${TOEGEVOEGD[@]}"; do (( n++ < 6 )) && grijs "$f  (erbij)"; done
      echo
      let_op "Bijwerken overschrijft de aangepaste bestanden, dus je thema of addon werkt daarna waarschijnlijk niet meer."
      grijs "De installer pakt $PANEEL_TAG uit over de oude bestanden. Bestanden die je zelf hebt toegevoegd, blijven staan."
      if [[ $NIET_INTERACTIEF == 1 ]]; then
        [[ "${RN_FORCEER:-}" =~ ^(j|y|1|ja|yes)$ ]] || stop_met "Gestopt: er zijn aanpassingen gevonden." "Wil je toch bijwerken, en mogen die aanpassingen overschreven worden? Zet RN_FORCEER=y."
      else
        MENU=(
          "stop|Stoppen|Er verandert niets. Werk eerst je thema bij volgens de maker.||(aanbevolen)"
          "toch|Toch bijwerken|Met eerst een volledige backup. Aangepaste bestanden worden overschreven.||"
        )
        menu "" stop
        [[ $KEUZE == toch ]] || klaar_zonder "Niets veranderd."
      fi
    fi
  fi
  if [[ $NIET_INTERACTIEF == 0 ]]; then
    local ga=""; vraag_jn ga "Bijwerken?" "Eerst een backup, het panel staat even in onderhoud." j
    [[ $ga == j ]] || klaar_zonder
  fi
  PLAN=()
  if [[ $nieuw_p == j ]]; then
    schrijf_helper
    PLAN+=("Backup van panel en database|s_backup_paneel")
    PLAN+=("Onderhoudsstand aan|s_onderhoud_aan")
    PLAN+=("Panel $PANEEL_TAG uitpakken|s_paneel_uitpakken")
    PLAN+=("Composer|s_paneel_composer")
    PLAN+=("Database migreren|s_paneel_migreren")
    [[ "$(staat_lees PTERO_WELKOM)" == j ]] && PLAN+=("Welkomstbericht terugzetten|s_welkom")
    PLAN+=("Onderhoudsstand uit|s_onderhoud_uit")
  fi
  [[ $nieuw_w == j ]] && PLAN+=("Wings $WINGS_TAG|s_wings_bijwerken")
  voer_uit "Bijwerken"
  instellingen_van_bestaand
  METINGEN=()
  meet_pterodactyl
  kop "Gemeten"
  echo
  toon_metingen
  echo
  [[ $nieuw_p == j ]] && goed "Panel bijgewerkt naar $PANEEL_TAG. Backup: $(cat "$WERKMAP/backup" 2>/dev/null)"
  [[ $nieuw_w == j ]] && goed "Wings bijgewerkt naar $WINGS_TAG."
  vragen_regel
  groet
}

# Instellingen afleiden van wat er staat (voor controleren en bijwerken)
instellingen_van_bestaand() {
  PANEEL_URL=$(staat_lees PTERO_URL)
  [[ -z "$PANEEL_URL" ]] && PANEEL_URL=$(grep -E '^APP_URL=' "$PANEEL/.env" 2>/dev/null | cut -d= -f2- | tr -d '"' || true)
  RN_SSL=n RN_DOMEIN=""
  if [[ "$PANEEL_URL" == https://* ]]; then RN_SSL=j; RN_DOMEIN=${PANEEL_URL#https://}; RN_DOMEIN=${RN_DOMEIN%%[/:]*}; fi
  RN_MODUS=$(staat_lees PTERO_MODUS)
  if [[ -z "$RN_MODUS" ]]; then
    if [[ $HEEFT_PANEEL == j && $HEEFT_WINGS == j ]]; then RN_MODUS=alles; elif [[ $HEEFT_PANEEL == j ]]; then RN_MODUS=panel; else RN_MODUS=wings; fi
  fi
  RN_FIREWALL=$(staat_lees PTERO_FIREWALL)
  [[ $HEEFT_PANEEL == j ]] && php_van_paneel
  return 0
}

# ---------------------------------------------------------------------------
#  Databases van buiten: open of dicht
# ---------------------------------------------------------------------------
# MariaDB luistert al op alle adressen (gameservers in Docker hebben hem nodig); de firewall bepaalt wie erbij mag.
# De beheerder 'riantnode' bestaat alleen voor Docker en voor de server zelf, dus open gaat alleen over de
# databasegebruikers die het panel per gameserver maakt (met sterke, gegenereerde wachtwoorden).
db_open_staat() { [[ "$(staat_lees PTERO_DB_OPEN)" == j ]]; }
heeft_dbhost() { [[ $HEEFT_PANEEL == j ]] && [[ "$(sql "SELECT COUNT(*) FROM database_hosts" 2>/dev/null || echo 0)" -ge 1 ]]; }
s_db_open() {
  if command -v ufw >/dev/null && ufw status | grep -q 'Status: active'; then
    ufw allow 3306/tcp comment 'MariaDB van buiten'
  else
    echo "ufw staat niet aan: MariaDB was al van buiten bereikbaar"
  fi
  # Heeft de server zijn publieke IP zelf, dan toont het panel klanten meteen het goede adres. Gameservers kunnen
  # dat adres ook gebruiken. Achter NAT kan dat niet (hairpin): dan blijft 172.18.0.1 staan.
  if [[ "$PUBLIEK_IP" == "$LOKAAL_IP" ]]; then
    sql "UPDATE database_hosts SET host='${PUBLIEK_IP}' WHERE host='172.18.0.1'"
    echo "Databasehost in het panel: ${PUBLIEK_IP}"
  fi
  staat_zet PTERO_DB_OPEN j
}
s_db_dicht() {
  if command -v ufw >/dev/null; then ufw delete allow 3306/tcp 2>/dev/null || true; fi
  [[ "$PUBLIEK_IP" == "$LOKAAL_IP" ]] && sql "UPDATE database_hosts SET host='172.18.0.1' WHERE host='${PUBLIEK_IP}'"
  staat_zet PTERO_DB_OPEN n
  echo "Databases alleen nog vanaf deze server"
}
actie_db_wissel() {
  php_van_paneel
  kop "$(db_open_staat && echo 'Database dichtzetten' || echo 'Database openzetten')"
  echo
  if db_open_staat; then
    info "Nu staat de database open op ${PUBLIEK_IP}:3306."
    grijs "Dichtzetten: gameservers blijven gewoon werken. Van buiten kan het dan via een SSH-tunnel."
    local ga=""; vraag_jn ga "Dichtzetten?" "" j; [[ $ga == j ]] || klaar_zonder "Niets veranderd."
    PLAN=("Database dichtzetten|s_db_dicht")
  else
    info "Nu kunnen alleen je gameservers bij de database."
    let_op "Zet je hem open, dan kan iedereen op internet proberen in te loggen op poort 3306."
    grijs "De wachtwoorden die het panel maakt zijn sterk, maar een SSH-tunnel blijft veiliger."
    local ga=""; vraag_jn ga "Openzetten?" "" n; [[ $ga == j ]] || klaar_zonder "Niets veranderd."
    PLAN=("Database openzetten|s_db_open")
  fi
  voer_uit "Database"
  echo
  if db_open_staat; then
    goed "De database staat open op ${PUBLIEK_IP}:3306."
    [[ "$PUBLIEK_IP" != "$LOKAAL_IP" ]] && grijs "Deze server zit achter NAT: stuur poort 3306 op je router door naar ${LOKAAL_IP}. In het panel blijft 172.18.0.1 staan; gebruik van buiten ${PUBLIEK_IP}."
    grijs "In HeidiSQL: host ${PUBLIEK_IP}, poort 3306, gebruiker en wachtwoord uit het panel."
  else
    goed "De database is weer dicht: alleen je gameservers kunnen erbij."
    db_tunnel_tip
  fi
  groet
}
db_tunnel_tip() {
  grijs "Wil je er van buiten bij, bijvoorbeeld met HeidiSQL? Gebruik dan een SSH-tunnel naar ${PUBLIEK_IP} met je serverlogin,"
  grijs "en vul daarna 172.18.0.1 in als host, met poort 3306 en de gebruiker en het wachtwoord uit het panel."
}

# ---------------------------------------------------------------------------
#  Controleren
# ---------------------------------------------------------------------------
actie_controleren() { # wat: ptero, web, alles
  local wat=${1:-alles}
  METINGEN=()
  if [[ $wat != web ]]; then
    if [[ $HEEFT_PANEEL == j || $HEEFT_WINGS == j ]]; then
      instellingen_van_bestaand
      meet_pterodactyl
      if [[ $HEEFT_PANEEL == j && -n "$PANEEL_TAG" ]]; then
        if [[ "v$PANEEL_VERSIE" == "$PANEEL_TAG" ]]; then meet goed "Versie" "panel v$PANEEL_VERSIE, de nieuwste 1.x"
        else meet let "Versie" "panel v$PANEEL_VERSIE, $PANEEL_TAG is uit"; fi
      fi
    else
      meet let "Pterodactyl" "staat er niet"
    fi
  fi
  if [[ $wat != ptero ]]; then meet_sites; fi
  kop "Gemeten"
  echo
  toon_metingen
  echo
  if metingen_fout; then let_op "Niet alles is groen."; grijs "Het logboek van eerdere installaties: $LOG"
  else goed "Alles wat ik kon meten, is in orde."; fi
  vragen_regel
  echo
}

meet_sites() {
  local s dom poort soort code url
  if [[ $WEB == apache || $WEB == caddy ]]; then
    code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 10 http://127.0.0.1/ || true)
    meet let "${WEB^}" "draait (HTTP ${code:-geen antwoord} op poort 80). Ik controleer hem alleen, ik beheer hem niet."
  fi
  (( ${#SITES[@]} )) || { [[ $WEB == nginx || -z "$WEB" ]] && meet let "Sites" "geen sites van deze installer"; return 0; }
  for s in "${SITES[@]}"; do
    dom=$(site_lees "$s" DOMEIN); poort=$(site_lees "$s" POORT); soort=$(site_lees "$s" SOORT)
    if [[ -n "$dom" ]]; then
      code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 10 --resolve "$dom:443:127.0.0.1" "https://$dom/" || true)
      local tot; tot=$(openssl x509 -enddate -noout -in "/etc/letsencrypt/live/$dom/fullchain.pem" 2>/dev/null | cut -d= -f2 || true)
      local dagen=""; [[ -n "$tot" ]] && dagen=$(( ( $(date -d "$tot" +%s) - $(date +%s) ) / 86400 ))
      if [[ "$code" =~ ^(200|301|302|403)$ ]]; then meet goed "$s" "geeft $code${dagen:+, certificaat nog $dagen dagen}"
      else meet fout "$s" "gaf HTTP ${code:-geen antwoord}"; fi
    else
      code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 10 "http://127.0.0.1:${poort:-80}/" || true)
      if [[ "$code" =~ ^(200|301|302|403)$ ]]; then meet goed "$s" "geeft $code op poort ${poort:-80}"
      else meet fout "$s" "gaf HTTP ${code:-geen antwoord} op poort ${poort:-80}"; fi
    fi
    [[ $soort == doorsturen ]] && ! ss -Htln "sport = :$(site_lees "$s" APP)" | grep -q . && meet let "$s" "je app op poort $(site_lees "$s" APP) draait nog niet"
  done
  if systemctl is-active --quiet nginx; then nginx -t >/dev/null 2>&1 && meet goed "nginx" "draait, instellingen in orde" || meet fout "nginx" "instellingen kloppen niet (nginx -t)"
  else meet fout "nginx" "draait niet"; fi
}

# ---------------------------------------------------------------------------
#  Pterodactyl verwijderen (alleen wat deze installer neerzette)
# ---------------------------------------------------------------------------
VERWIJDER_SERVERS=n
s_verwijder_backup() {
  local map; map="$BACKUP_MAP/$(date '+%F-%H%M')-verwijderd"
  mkdir -p "$map"; chmod 700 "$BACKUP_MAP" "$map"
  if [[ -f "$PANEEL/artisan" ]]; then
    tar -czf "$map/panel-bestanden.tar.gz" --exclude="./vendor" --exclude="./node_modules" -C "$PANEEL" .
    mysqldump --single-transaction "$PANEEL_DB" | gzip >"$map/panel-database.sql.gz" || true
  fi
  [[ -d /etc/pterodactyl ]] && cp -a /etc/pterodactyl "$map/etc-pterodactyl"
  [[ -f "$GEGEVENS" ]] && cp "$GEGEVENS" "$map/"
  chmod -R go-rwx "$map"
  echo "$map" >"$WERKMAP/backup"
  echo "Backup in $map"
}
s_verwijder_wings() {
  systemctl disable --now wings 2>/dev/null || true
  if command -v docker >/dev/null 2>&1; then
    local ids; ids=$(docker ps -aq --filter "label=Service=Pterodactyl" 2>/dev/null || true)
    [[ -n "$ids" ]] && docker rm -f $ids || true
    docker network rm pterodactyl_nw 2>/dev/null || true
  fi
  rm -f /usr/local/bin/wings /etc/systemd/system/wings.service
  rm -rf /etc/pterodactyl /var/run/wings
  if [[ $VERWIJDER_SERVERS == j ]]; then rm -rf /var/lib/pterodactyl; echo "Gameservers weggehaald"; else echo "Gameservers blijven in /var/lib/pterodactyl"; fi
  systemctl daemon-reload
}
s_verwijder_paneel() {
  systemctl disable --now pteroq 2>/dev/null || true
  rm -f /etc/systemd/system/pteroq.service /etc/cron.d/pterodactyl
  systemctl daemon-reload
  mysql -e "DROP DATABASE IF EXISTS \`${PANEEL_DB}\`; DROP USER IF EXISTS 'pterodactyl'@'127.0.0.1';" || true
  local h; for h in $(mysql -N -B -e "SELECT host FROM mysql.user WHERE user='riantnode'" 2>/dev/null); do mysql -e "DROP USER IF EXISTS 'riantnode'@'$h';" || true; done
  rm -f /etc/mysql/mariadb.conf.d/99-riantnode.cnf
  systemctl restart mariadb 2>/dev/null || true
  rm -rf "$PANEEL"
}
s_verwijder_nginx_paneel() {
  rm -f /etc/nginx/sites-enabled/pterodactyl.conf /etc/nginx/sites-available/pterodactyl.conf
  local dom; dom=$(staat_lees PTERO_DOMEIN)
  if [[ -n "$dom" ]]; then
    certbot delete --non-interactive --cert-name "$dom" 2>/dev/null || true
    sed -i "/RiantNode-installer: Wings praat lokaal met het panel/d" /etc/hosts
  fi
  if command -v nginx >/dev/null 2>&1; then nginx -t && systemctl reload nginx || true; fi
}
sites_op_80() { # gebruikt een site van ons poort 80 of 443?
  local s p; for s in "${SITES[@]}"; do p=$(site_lees "$s" POORT); [[ $p == 80 || $p == 443 ]] && return 0; done; return 1
}
s_verwijder_firewall_ptero() {
  command -v ufw >/dev/null || return 0
  local reeks p; p=$(staat_lees PTERO_POORT)
  ufw delete allow 8080/tcp 2>/dev/null || true
  ufw delete allow 2022/tcp 2>/dev/null || true
  for reeks in $(staat_lees PTERO_POORTEN); do
    ufw delete allow "${reeks/-/:}/tcp" 2>/dev/null || true
    ufw delete allow "${reeks/-/:}/udp" 2>/dev/null || true
  done
  ufw delete allow from 172.18.0.0/16 to any port 3306 proto tcp 2>/dev/null || true
  ufw delete allow 3306/tcp 2>/dev/null || true
  if [[ -n "$p" && $p != 80 && $p != 443 ]]; then ufw delete allow "$p/tcp" 2>/dev/null || true
  elif ! sites_op_80; then ufw delete allow 80/tcp 2>/dev/null || true; ufw delete allow 443/tcp 2>/dev/null || true; fi
  ufw status verbose || true
}
s_verwijder_staat_ptero() {
  local k; for k in PTERO PTERO_MODUS PTERO_DOMEIN PTERO_POORT PTERO_URL PTERO_WELKOM PTERO_EGGS PTERO_POORTEN PTERO_FIREWALL PTERO_DB_OPEN PTERO_VAN; do staat_weg "$k"; done
  [[ -f "$GEGEVENS" ]] && mv -f "$GEGEVENS" "$(cat "$WERKMAP/backup")/" 2>/dev/null || true
  echo "Statusbestand bijgewerkt"
}

actie_verwijderen_ptero() {
  [[ $PTERO_EIGEN == j ]] || stop_met "Deze Pterodactyl is niet door deze installer neergezet." "Verwijderen doe ik alleen bij een installatie van mezelf. Controleren en bijwerken kan wel."
  [[ $HEEFT_PANEEL == j ]] && php_van_paneel
  kop "Pterodactyl verwijderen"
  echo
  local weg="Wings, de containers"
  [[ $HEEFT_PANEEL == j ]] && weg="het panel, de paneldatabase, de wachtrij, de site in nginx, $weg"
  let_op "Dit wordt verwijderd: $weg."
  info "Eerst een backup naar $BACKUP_MAP."
  grijs "PHP, MariaDB, nginx en Docker blijven staan, want andere dingen op je server kunnen ze nodig hebben."
  if [[ $HEEFT_WINGS == j ]]; then
    VERWIJDER_SERVERS=""
    vraag_jn VERWIJDER_SERVERS "Ook alle gameservers en hun bestanden?" "Ze staan in /var/lib/pterodactyl." n
  fi
  local bevestig=""
  vraag bevestig "Typ verwijderen om door te gaan" "Al het andere stopt zonder iets te veranderen." ""
  [[ "$bevestig" == "verwijderen" ]] || klaar_zonder "Gestopt. Er is niets veranderd."
  PLAN=("Backup|s_verwijder_backup")
  [[ $HEEFT_WINGS == j ]] && PLAN+=("Wings en containers|s_verwijder_wings")
  [[ $HEEFT_PANEEL == j ]] && PLAN+=("Panel en database|s_verwijder_paneel") && PLAN+=("Site in nginx|s_verwijder_nginx_paneel")
  PLAN+=("Firewall terugzetten|s_verwijder_firewall_ptero")
  PLAN+=("Statusbestand|s_verwijder_staat_ptero")
  voer_uit "Verwijderen"
  echo
  goed "Pterodactyl is verwijderd. Backup: $(cat "$WERKMAP/backup" 2>/dev/null)"
  groet
}

# ---------------------------------------------------------------------------
#  Eggs toevoegen
# ---------------------------------------------------------------------------
NIEUWE_POORTEN=""
s_eggs_poorten() {
  [[ -z "$NIEUWE_POORTEN" ]] && { echo "Geen nieuwe poorten nodig"; return 0; }
  local node; node=$(sql "SELECT id FROM nodes WHERE name='$(hostname -s)' LIMIT 1")
  if [[ -n "$node" ]]; then
    local ip alias=""; ip=$(sql "SELECT ip FROM allocations WHERE node_id=$node LIMIT 1"); ip=${ip:-$LOKAAL_IP}
    alias=$(sql "SELECT IFNULL(ip_alias,'') FROM allocations WHERE node_id=$node LIMIT 1")
    sql "$(poorten_sql "$node" "$ip" "$alias" "$NIEUWE_POORTEN")"
    echo "Poorten toegevoegd aan node $node: $NIEUWE_POORTEN"
  fi
  if command -v ufw >/dev/null && ufw status | grep -q 'Status: active'; then
    local reeks; for reeks in $NIEUWE_POORTEN; do ufw allow "${reeks/-/:}/tcp" comment 'Gameservers'; ufw allow "${reeks/-/:}/udp" comment 'Gameservers'; done
  fi
  staat_zet PTERO_POORTEN "$(echo "$(staat_lees PTERO_POORTEN) $NIEUWE_POORTEN" | xargs)"
  staat_zet PTERO_EGGS "$(echo "$(staat_lees PTERO_EGGS) ${GEKOZEN_EGGS[*]}" | xargs)"
}

actie_eggs() {
  php_van_paneel
  local aanwezig="" e id
  for e in "${EGGS[@]}"; do
    id=${e%%|*}
    [[ " $(staat_lees PTERO_EGGS) " == *" $id "* ]] && aanwezig+="$id "
  done
  # Ook herkennen wat er in het panel staat: versie 1 zette FiveM in een eigen nest "FiveM".
  [[ -n "$(sql "SELECT e.id FROM eggs e JOIN nests n ON n.id=e.nest_id WHERE n.name IN ('FiveM','RiantNode') AND e.name='FiveM' LIMIT 1" 2>/dev/null || true)" ]] && aanwezig+="fivem "
  local namen; namen=$(sql "SELECT LOWER(name) FROM eggs" 2>/dev/null || true)
  grep -qx 'fivem' <<<"$namen" && aanwezig+="fivem "
  grep -qx 'redm' <<<"$namen" && aanwezig+="redm "
  grep -qx 'palworld' <<<"$namen" && aanwezig+="palworld "
  grep -qix 'valheim' <<<"$namen" && aanwezig+="valheim "
  kies_eggs "Welke eggs wil je erbij?" "$aanwezig" ""
  (( ${#GEKOZEN_EGGS[@]} )) || klaar_zonder "Niets veranderd."
  local bestaande; bestaande=" $(staat_lees PTERO_POORTEN) "
  [[ $bestaande == "  " ]] && bestaande=" $MC_POORTEN 30120-30129 40120-40129 "
  NIEUWE_POORTEN=""
  local p; for p in $(poorten_voor_eggs "${GEKOZEN_EGGS[@]}"); do [[ $bestaande == *" $p "* ]] || NIEUWE_POORTEN+="$p "; done
  schrijf_helper
  PLAN=("Eggs importeren|s_eggs" "Poorten en firewall|s_eggs_poorten")
  voer_uit "Eggs toevoegen"
  echo
  goed "${#GEKOZEN_EGGS[@]} egg$( (( ${#GEKOZEN_EGGS[@]} == 1 )) || echo s) erbij, in het nest RiantNode."
  [[ -n "$NIEUWE_POORTEN" ]] && grijs "Nieuwe poorten: $NIEUWE_POORTEN"
  groet
}

# ---------------------------------------------------------------------------
#  Node toevoegen (een tweede server met Wings)
# ---------------------------------------------------------------------------
NN_NAAM="" NN_DOMEIN="" NN_IP="" NN_SCHEME="" NN_ID=""
s_node_maken() {
  local loc; loc=$(sql "SELECT id FROM locations ORDER BY id LIMIT 1")
  if [[ -z "$loc" ]]; then artisan p:location:make --short=hoofd --long="Hoofdlocatie"; loc=$(sql "SELECT id FROM locations WHERE short='hoofd' LIMIT 1"); fi
  [[ -z "$(sql "SELECT id FROM nodes WHERE name='${NN_NAAM}' LIMIT 1")" ]] || { echo "Er is al een node $NN_NAAM"; return 1; }
  artisan p:node:make --name="$NN_NAAM" --description="Gemaakt door de RiantNode-installer" --locationId="$loc" \
    --fqdn="${NN_DOMEIN:-$NN_IP}" --public=1 --scheme="$NN_SCHEME" --proxy=0 --maintenance=0 \
    --maxMemory=4096 --overallocateMemory=0 --maxDisk=51200 --overallocateDisk=0 \
    --uploadSize=100 --daemonListeningPort=8080 --daemonSFTPPort=2022 --daemonBase=/var/lib/pterodactyl/volumes
  NN_ID=$(sql "SELECT id FROM nodes WHERE name='${NN_NAAM}' LIMIT 1")
  [[ -n "$NN_ID" ]] || { echo "Node is niet aangemaakt"; return 1; }
  local poorten; poorten=$(staat_lees PTERO_POORTEN); poorten=${poorten:-$MC_POORTEN}
  sql "$(poorten_sql "$NN_ID" "$NN_IP" "" "$poorten")"
  echo "$NN_ID" >"$WERKMAP/nieuwe-node"
  echo "Node $NN_NAAM (id $NN_ID) met poorten op $NN_IP"
}
s_node_token() {
  local t; t=$(als_www "$WERKMAP/helper.php" apisleutel | tail -n1)
  [[ "$t" =~ ^ptla_ ]] || { echo "Geen geldige sleutel gekregen"; return 1; }
  umask 077; echo "$t" >"$WERKMAP/token"; umask 022
  echo "Sleutel gemaakt (alleen nodes, lezen en schrijven)"
}

actie_node() {
  php_van_paneel
  local url; url=$(staat_lees PTERO_URL); [[ -z "$url" ]] && url=$(grep -E '^APP_URL=' "$PANEEL/.env" | cut -d= -f2- | tr -d '"')
  kop "Node toevoegen"
  vraag NN_NAAM "Naam van de nieuwe node" "Zie je terug in het panel." "node02"
  [[ "$NN_NAAM" =~ ^[a-zA-Z0-9][a-zA-Z0-9._-]{0,60}$ ]] || stop_met "Die naam kan niet." "Letters, cijfers, punt en streepje."
  local uitleg="Met een A-record naar die server. Leeg laten: op het IP-adres, zonder SSL."
  [[ $url == https://* ]] && uitleg="Met een A-record naar die server. Nodig: je panel draait op https, dan moet de node dat ook."
  vraag_domein "Domein van de nieuwe server" "$uitleg" NN_DOMEIN
  if [[ -n "$NN_DOMEIN" ]]; then
    NN_IP=$(dns_van "$NN_DOMEIN" || true)
    [[ -n "$NN_IP" ]] || stop_met "$NN_DOMEIN heeft geen A-record." "Maak eerst het record naar de nieuwe server aan."
    NN_SCHEME=https
  else
    [[ $url == https://* ]] && stop_met "Je panel draait op https." "Dan heeft de node een domein met SSL nodig, anders blokkeert de browser de console."
    vraag NN_IP "IP-adres van de nieuwe server" "" ""
    [[ "$NN_IP" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] || stop_met "'$NN_IP' is geen IPv4-adres."
    NN_SCHEME=http
  fi
  local ga=""; vraag_jn ga "Node $NN_NAAM aanmaken op ${NN_DOMEIN:-$NN_IP}?" "" j
  [[ $ga == j ]] || klaar_zonder
  schrijf_helper
  PLAN=("Node aanmaken|s_node_maken" "Sleutel maken|s_node_token")
  voer_uit "Node toevoegen"
  local id token; id=$(cat "$WERKMAP/nieuwe-node"); token=$(cat "$WERKMAP/token"); rm -f "$WERKMAP/token"
  local koppel="cd /etc/pterodactyl && sudo wings configure --panel-url $url --token $token --node $id"
  echo
  printf '  %s%sPlak dit commando op de nieuwe server:%s\n\n' "$ERTS" "$B" "$R"
  local poorten; poorten=$(staat_lees PTERO_POORTEN); poorten=${poorten:-$MC_POORTEN}
  printf "    RN_JA=1 RN_MODUS=wings%s RN_POORTEN='%s' RN_KOPPEL='%s' bash <(curl -fsSL https://raw.githubusercontent.com/ITCompleet/riantnode-installer/main/install.sh)\n" "${NN_DOMEIN:+ RN_DOMEIN=$NN_DOMEIN}" "$poorten" "$koppel"
  echo
  grijs "De sleutel geeft alleen toegang tot nodes, net als de knop Generate Token in je panel. Je vindt hem terug bij Application API."
  [[ $url == http://* ]] && grijs "Je panel draait zonder SSL: Wings koppelt dan met --allow-insecure."
  groet
}

# ---------------------------------------------------------------------------
#  Webserver: sites
# ---------------------------------------------------------------------------
RN_SITE_DOMEIN=${RN_SITE_DOMEIN:-} RN_SITE_SOORT=${RN_SITE_SOORT:-} RN_SITE_DB=${RN_SITE_DB:-}
RN_SITE_APP=${RN_SITE_APP:-} RN_SITE_POORT=${RN_SITE_POORT:-}
S_SLEUTEL="" S_POORT=80 S_MAP="" S_SSL=n S_PV="" S_DB_NAAM="" S_DB_GEBR="" S_DB_WW="" S_ADRES=""

site_php_versie() { # PHP voor sites: die van het panel als dat er staat, anders die van het systeem
  if [[ $HEEFT_PANEEL == j ]]; then php_van_paneel; S_PV=$PV; return 0; fi
  local v; v=$(apt-cache policy php-fpm 2>/dev/null | awk '/Candidate:/{print $2}' | grep -oE '^[0-9]:?[0-9]+\.[0-9]+' | sed 's/^[0-9]://' || true)
  case "$OS_ID:$OS_VERSIE" in debian:12) S_PV=8.2 ;; debian:13) S_PV=8.4 ;; ubuntu:22.04) S_PV=8.1 ;; ubuntu:24.04) S_PV=8.3 ;; esac
  [[ -n "$v" ]] && S_PV=$v
  return 0
}

s_qrencode() { apt_bij; apt_in qrencode; }
s_site_nginx_installeren() {
  apt_bij
  apt_in nginx
  rm -f /etc/nginx/sites-enabled/default
  systemctl enable --now nginx
}
s_site_php() {
  if [[ -S "/run/php/php${S_PV}-fpm.sock" ]]; then echo "PHP $S_PV draait al"; return 0; fi
  apt_in "php${S_PV}-fpm" "php${S_PV}-mysql" "php${S_PV}-mbstring" "php${S_PV}-xml" "php${S_PV}-curl" "php${S_PV}-gd" "php${S_PV}-zip"
  systemctl enable --now "php${S_PV}-fpm"
}
s_site_db() {
  command -v mysql >/dev/null || { apt_in mariadb-server; systemctl enable --now mariadb; }
  mysql <<SQL
CREATE DATABASE IF NOT EXISTS \`${S_DB_NAAM}\`;
CREATE USER IF NOT EXISTS '${S_DB_GEBR}'@'localhost' IDENTIFIED BY '${S_DB_WW}';
ALTER USER '${S_DB_GEBR}'@'localhost' IDENTIFIED BY '${S_DB_WW}';
GRANT ALL PRIVILEGES ON \`${S_DB_NAAM}\`.* TO '${S_DB_GEBR}'@'localhost';
FLUSH PRIVILEGES;
SQL
  echo "Database $S_DB_NAAM met gebruiker $S_DB_GEBR"
}

merk_ophalen() { # haalt logo en lettertypen op in $WERKMAP/merk; geeft 1 als het niet lukt
  local m="$WERKMAP/merk" item naam som
  mkdir -p "$m"
  for item in "${MERK_BESTANDEN[@]}"; do
    naam=${item%%|*}; som=${item#*|}
    if [[ ! -s "$m/$naam" ]] || [[ "$(sha256sum "$m/$naam" | cut -d' ' -f1)" != "$som" ]]; then
      curl -fsSL --retry 2 --max-time 30 -o "$m/$naam" "$MERK_URL/$naam" || { echo "Kon $naam niet ophalen"; rm -f "$m/$naam"; return 1; }
      [[ "$(sha256sum "$m/$naam" | cut -d' ' -f1)" == "$som" ]] || { echo "Controlesom van $naam klopt niet"; rm -f "$m/$naam"; return 1; }
    fi
  done
  return 0
}
merk_b64() { base64 -w0 "$WERKMAP/merk/$1"; }

welkom_html() { # map, doelmap, adres, soort, ssl (j/n), app-poort (bij doorsturen)
  local map=$1 doel=$2 adres=$3 soort=$4 ssl=$5 app=${6:-} sinds ssl_html soort_html hoe_html
  sinds=$(LC_ALL=C date '+%-d %m %Y' | awk '{split("januari februari maart april mei juni juli augustus september oktober november december",m," "); print $1" "m[$2+0]" "$3}')
  if [[ $ssl == j ]]; then ssl_html='<span class="groen">● Let&rsquo;s Encrypt</span>'; else ssl_html='geen'; fi
  case $soort in
    php) soort_html="PHP ${S_PV}" ;;
    doorsturen) soort_html="doorsturen naar poort ${app}" ;;
    *) soort_html="statisch" ;;
  esac
  if [[ $soort == doorsturen ]]; then
    hoe_html="<h2>Zo komt je app hier<span class=\"punt\">.</span></h2>
    <p>Deze site stuurt bezoekers door naar je app op <strong>127.0.0.1:${app}</strong>. Die draait nog niet, daarom zie je mij. Start je app op die poort en ik ben weg.</p>
    <p>Van buiten blijft poort ${app} afgesloten: alleen deze site is bereikbaar.</p>"
  else
    hoe_html="<h2>Zo zet je je site erop<span class=\"punt\">.</span></h2>
    <p>Vanaf je eigen computer, in de map met je site:</p>
    <div class=\"regel\"><code id=\"cmd\">scp -r ./* root@${PUBLIEK_IP}:${doel}/</code><button type=\"button\" id=\"kopie\">Kopieer</button></div>
    <p>Liever slepen? Met FileZilla, WinSCP of Cyberduck: SFTP naar <strong>${PUBLIEK_IP}</strong>, poort 22, met je SSH-login. Zet de bestanden in <strong class=\"mono\">${doel}</strong>.</p>"
  fi
  local fonts="" logo="<span class=\"merk\"><b>Riant</b> Node<span class=\"punt\">.</span></span>" icoon=""
  local kop='Georgia,"Times New Roman",serif' tekst='system-ui,-apple-system,"Segoe UI",Roboto,sans-serif'
  if merk_ophalen >/dev/null; then
    fonts="@font-face{font-family:Bitter;src:url(data:font/woff2;base64,$(merk_b64 bitter.woff2)) format(\"woff2\");font-weight:100 900;font-display:swap}
  @font-face{font-family:\"IBM Plex Sans\";src:url(data:font/woff2;base64,$(merk_b64 plexsans.woff2)) format(\"woff2\");font-weight:100 700;font-display:swap}"
    logo="<img class=\"logo\" alt=\"RiantNode\" src=\"data:image/svg+xml;base64,$(merk_b64 logo-op-donker.svg)\">"
    icoon="<link rel=\"icon\" href=\"data:image/svg+xml;base64,$(merk_b64 favicon.svg)\">"
    kop="Bitter,$kop"; tekst="\"IBM Plex Sans\",$tekst"
  else
    echo "Logo en lettertypen niet opgehaald; de welkomstpagina gebruikt de systeemletter"
  fi
  mkdir -p "$map"
  cat >"$map/index.html" <<HTML
<!doctype html>
<html lang="nl">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex">
<title>Hier komt een site</title>
${icoon}
<!-- Gemaakt door de RiantNode-installer. Zet je eigen index.html of index.php in deze map en deze pagina is weg. -->
<style>
  ${fonts}
  *{box-sizing:border-box}
  body{margin:0;min-height:100vh;background:#1F1B17;color:#F3EDE1;font:16px/1.6 ${tekst};display:flex;flex-direction:column;align-items:center;padding:32px 24px}
  .logo{height:72px;width:auto;display:block;margin:-16px 0 -16px -22px}
  .wrap{max-width:1080px;width:100%;display:flex;flex-direction:column;gap:28px;flex:1}
  header{display:flex;flex-wrap:wrap;align-items:center;justify-content:space-between;gap:12px}
  .merk{font:800 22px/1 Georgia,"Times New Roman",serif;white-space:nowrap}
  .merk b{background:#C8962C;color:#1E1915;padding:5px 8px;font-weight:800;clip-path:polygon(12% 0,100% 0,100% 88%,88% 100%,0 100%,0 12%)}
  .punt{color:#C8962C}
  .draait{display:inline-flex;align-items:center;gap:8px;font-weight:600;font-size:14px;color:#4FD49A}
  .draait i{width:10px;height:10px;border-radius:50%;background:#19C37D;display:inline-block}
  .plaat{background:#C8962C;color:#1E1915;padding:clamp(32px,6vw,64px);clip-path:polygon(4% 0,100% 0,100% 88%,96% 100%,0 100%,0 12%);display:flex;flex-direction:column;gap:18px}
  h1{margin:0;font:800 clamp(46px,8vw,104px)/.98 ${kop};letter-spacing:-.02em}
  .plaat p{margin:0;font-size:clamp(17px,2vw,21px);line-height:1.5;max-width:620px;font-weight:500}
  .rij{display:flex;flex-wrap:wrap;gap:24px;align-items:stretch}
  .hoe{flex:999 1 520px;min-width:0;background:#2C2722;border-radius:18px;padding:28px;display:flex;flex-direction:column;gap:16px;box-shadow:0 18px 40px rgba(0,0,0,.3)}
  .hoe p{margin:0;color:#E8E0CF}
  .hoe strong{color:#F3EDE1}
  h2{margin:0;font:700 26px/1.2 ${kop}}
  .regel{display:flex;flex-wrap:wrap;gap:10px}
  code{flex:1 1 320px;min-width:0;font:15px/1.5 ui-monospace,Menlo,Consolas,monospace;background:#161310;color:#F3EDE1;padding:14px 16px;border-radius:10px;overflow-x:auto;white-space:nowrap}
  button{min-height:48px;padding:10px 18px;border-radius:10px;border:0;background:#C8962C;color:#1E1915;font:700 15px ${tekst};cursor:pointer}
  button:hover{background:#E2B252}
  .mono{font-family:ui-monospace,Menlo,Consolas,monospace}
  .server{flex:1 1 300px;min-width:0;border:2px solid #3A342D;border-radius:18px;padding:24px 26px}
  .server h2{font-size:20px;margin-bottom:10px}
  dl{margin:0}
  dl div{display:flex;flex-wrap:wrap;justify-content:space-between;gap:2px 16px;padding:9px 0;font-size:15px}
  dt{color:#B8AE9E}
  dd{margin:0 0 0 auto;font-weight:600;text-align:right;overflow-wrap:anywhere}
  .goud{color:#C8962C}
  .groen{color:#4FD49A}
  footer{margin-top:auto;padding-top:12px;display:flex;flex-wrap:wrap;gap:8px 24px;justify-content:space-between;font-size:14px;color:#B8AE9E}
  a{color:#C8962C}
</style>
</head>
<body>
<div class="wrap">
  <header>
    ${logo}
    <span class="draait"><i></i>nginx draait</span>
  </header>
  <section class="plaat">
    <h1>Hier komt<br>jouw site.</h1>
    <p>Tot je eigen bestanden er staan, sta ik hier. Dat is voor niemand een verrassing, en zodra jij iets uploadt ben ik weg.</p>
  </section>
  <div class="rij">
    <section class="hoe">
    ${hoe_html}
    </section>
    <section class="server">
      <h2>Deze server</h2>
      <dl>
        <div><dt>Adres</dt><dd class="goud">${adres}</dd></div>
        <div><dt>Map</dt><dd class="mono">${doel}</dd></div>
        <div><dt>Soort</dt><dd>${soort_html}</dd></div>
        <div><dt>SSL</dt><dd>${ssl_html}</dd></div>
        <div><dt>Sinds</dt><dd>${sinds}</dd></div>
      </dl>
    </section>
  </div>
  <footer>
    <span>Deze server is van de eigenaar, niet van ons.</span>
    <span>Neergezet met de <a href="https://github.com/ITCompleet/riantnode-installer">RiantNode-installer</a>. Nog een site erbij? Draai de installer opnieuw.</span>
  </footer>
</div>
<script>
(function(){var k=document.getElementById('kopie');if(!k)return;k.onclick=function(){var t=document.getElementById('cmd').textContent;
function klaar(){k.textContent='Gekopieerd';setTimeout(function(){k.textContent='Kopieer';},1600);}
if(navigator.clipboard&&window.isSecureContext){navigator.clipboard.writeText(t).then(klaar);}else{var r=document.createRange();r.selectNodeContents(document.getElementById('cmd'));var s=window.getSelection();s.removeAllRanges();s.addRange(r);try{document.execCommand('copy');klaar();}catch(e){}}};})();
</script>
</body>
</html>
HTML
}

s_site_map() {
  if [[ $RN_SITE_SOORT == doorsturen ]]; then
    welkom_html "$WELKOM_MAP/$S_SLEUTEL" "-" "$S_ADRES" doorsturen "$S_SSL" "$RN_SITE_APP"
    chmod -R a+rX "$WELKOM_MAP"
    return 0
  fi
  if [[ -d "$S_MAP" ]] && [[ -n "$(ls -A "$S_MAP" 2>/dev/null)" ]]; then echo "$S_MAP heeft al bestanden, die blijven staan"; return 0; fi
  welkom_html "$S_MAP" "$S_MAP" "$S_ADRES" "$RN_SITE_SOORT" "$S_SSL"
  chown -R www-data:www-data "$S_MAP"
  echo "Welkomstpagina in $S_MAP"
}

s_site_nginx() {
  local conf="/etc/nginx/sites-available/rn-${S_SLEUTEL}.conf" naam=${RN_SITE_DOMEIN:-_} luister binnen
  if [[ $S_POORT == 80 && -z "$RN_SITE_DOMEIN" ]]; then luister="listen 80 default_server;"
  elif [[ -z "$RN_SITE_DOMEIN" ]]; then luister="listen ${S_POORT};"
  else luister="listen 80;"; fi
  case $RN_SITE_SOORT in
    statisch)
      binnen="    root ${S_MAP};
    index index.html index.htm;
    location / { try_files \$uri \$uri/ =404; }" ;;
    php)
      binnen="    root ${S_MAP};
    index index.php index.html index.htm;
    client_max_body_size 64m;
    location / { try_files \$uri \$uri/ /index.php?\$query_string; }
    location ~ \.php\$ {
        include snippets/fastcgi-php.conf;
        fastcgi_pass unix:/run/php/php${S_PV}-fpm.sock;
    }
    location ~ /\.(ht|git|env) { deny all; }" ;;
    doorsturen)
      binnen="    location / {
        proxy_pass http://127.0.0.1:${RN_SITE_APP};
        proxy_http_version 1.1;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection \"upgrade\";
        proxy_read_timeout 300;
    }
    error_page 502 503 504 /riantnode-welkom.html;
    location = /riantnode-welkom.html { root ${WELKOM_MAP}/${S_SLEUTEL}; try_files /index.html =404; internal; }" ;;
  esac
  {
    echo "# Gemaakt door de RiantNode-installer: site ${S_SLEUTEL}"
    if [[ $S_SSL == j ]]; then
      cat <<NGINX
server {
    listen 80;
    server_name ${RN_SITE_DOMEIN};
    return 301 https://\$host\$request_uri;
}

server {
    listen 443 ssl http2;
    server_name ${RN_SITE_DOMEIN};
    ssl_certificate /etc/letsencrypt/live/${RN_SITE_DOMEIN}/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/${RN_SITE_DOMEIN}/privkey.pem;
    ssl_protocols TLSv1.2 TLSv1.3;
    add_header X-Content-Type-Options nosniff;
    add_header Referrer-Policy strict-origin-when-cross-origin;
${binnen}
}
NGINX
    else
      cat <<NGINX
server {
    ${luister}
    server_name ${naam};
    add_header X-Content-Type-Options nosniff;
${binnen}
}
NGINX
    fi
  } >"$conf"
  ln -sf "$conf" "/etc/nginx/sites-enabled/rn-${S_SLEUTEL}.conf"
  nginx -t
  systemctl reload nginx
}
s_site_certificaat() { certificaat "$RN_SITE_DOMEIN" "$(staat_lees MAIL)" "systemctl reload nginx 2>/dev/null || true"; }
s_site_firewall() {
  if command -v ufw >/dev/null && ufw status | grep -q 'Status: active'; then
    if [[ $S_POORT == 80 || -n "$RN_SITE_DOMEIN" ]]; then ufw allow 80/tcp comment 'Webserver'; ufw allow 443/tcp comment 'Webserver'
    else ufw allow "$S_POORT/tcp" comment "Site $S_SLEUTEL"; fi
  else
    echo "ufw staat niet aan; de firewall laat ik zoals hij is"
  fi
}
s_site_staat() {
  mkdir -p "$SITES_MAP"; chmod 700 "$SITES_MAP"
  local f; f=$(site_bestand "$S_SLEUTEL")
  {
    echo "DOMEIN=$(printf '%q' "$RN_SITE_DOMEIN")"
    echo "SOORT=$(printf '%q' "$RN_SITE_SOORT")"
    echo "POORT=$(printf '%q' "$S_POORT")"
    echo "MAP=$(printf '%q' "$S_MAP")"
    echo "APP=$(printf '%q' "$RN_SITE_APP")"
    echo "DB=$(printf '%q' "$S_DB_NAAM")"
    echo "DB_GEBRUIKER=$(printf '%q' "$S_DB_GEBR")"
    echo "PHP=$(printf '%q' "$S_PV")"
    echo "SSL=$(printf '%q' "$S_SSL")"
    echo "SINDS=$(date '+%F')"
  } >"$f"
  chmod 600 "$f"
  staat_zet WEB j
  echo "Statusbestand: $f"
}

actie_site() {
  if [[ $WEB == apache || $WEB == caddy ]]; then
    stop_met "${WEB^} draait op deze server." "Sites zet deze installer neer met nginx. Twee webservers op poort 80 en 443 botsen."
  fi
  kop "$([[ $WEB == nginx ]] && echo 'Site toevoegen' || echo 'Webserver installeren')"
  vraag_domein "Domein van de site" "Met een A-record naar ${PUBLIEK_IP}. Laat je het leeg, dan komt de site op het IP-adres, zonder SSL." RN_SITE_DOMEIN
  if [[ -n "$RN_SITE_DOMEIN" ]]; then
    [[ -f "$(site_bestand "$RN_SITE_DOMEIN")" ]] && stop_met "$RN_SITE_DOMEIN staat er al." "Kies Site verwijderen als je hem opnieuw wilt neerzetten."
    [[ "$RN_SITE_DOMEIN" == "$(staat_lees PTERO_DOMEIN)" ]] && stop_met "$RN_SITE_DOMEIN is het adres van je panel."
    controleer_dns "$RN_SITE_DOMEIN" RN_SITE_DOMEIN
  fi
  if [[ -n "$RN_SITE_DOMEIN" ]]; then S_SSL=j; S_POORT=443; S_SLEUTEL=$RN_SITE_DOMEIN
  else
    S_SSL=n
    vraag_ip_poort "de site" S_POORT "$RN_SITE_POORT"
    if [[ $S_POORT == 80 ]]; then S_SLEUTEL="ip"; else S_SLEUTEL="ip-$S_POORT"; fi
  fi
  if [[ -z "$RN_SITE_SOORT" ]]; then
    if [[ $NIET_INTERACTIEF == 1 ]]; then RN_SITE_SOORT=statisch
    else
      MENU=(
        "statisch|Statisch|HTML, CSS en afbeeldingen.||"
        "php|PHP|PHP met FPM, eventueel met een database.||"
        "doorsturen|Doorsturen naar een app|Node.js, Python of iets anders dat op een poort luistert.||"
      )
      echo; printf '  %s▸%s %sWat voor site?%s\n' "$ERTS" "$R" "$B" "$R"
      menu "" statisch; RN_SITE_SOORT=$KEUZE
    fi
  fi
  RN_SITE_SOORT=${RN_SITE_SOORT,,}
  [[ $RN_SITE_SOORT =~ ^(statisch|php|doorsturen)$ ]] || stop_met "RN_SITE_SOORT moet statisch, php of doorsturen zijn."
  S_MAP="/var/www/${S_SLEUTEL}"
  if [[ $RN_SITE_SOORT == php ]]; then
    site_php_versie
    vraag_jn RN_SITE_DB "Een database erbij?" "MariaDB, met een eigen gebruiker voor deze site." n
    if [[ $RN_SITE_DB == j ]]; then
      local basis; basis=$(tr -c 'a-zA-Z0-9\n' '_' <<<"$S_SLEUTEL" | cut -c1-24)
      S_DB_NAAM="site_${basis}"; S_DB_GEBR="site_${basis}"; S_DB_GEBR=${S_DB_GEBR:0:32}; S_DB_WW=$(geheim 24)
    fi
  fi
  if [[ $RN_SITE_SOORT == doorsturen ]]; then
    while true; do
      vraag RN_SITE_APP "Op welke poort luistert je app?" "Je app hoeft alleen op deze server te luisteren. Van buiten blijft hij afgesloten." "3000"
      [[ "$RN_SITE_APP" =~ ^[0-9]+$ ]] && (( RN_SITE_APP >= 1 && RN_SITE_APP <= 65535 )) && break
      [[ $NIET_INTERACTIEF == 1 ]] && stop_met "RN_SITE_APP '$RN_SITE_APP' is geen poort."
      let_op "Dat is geen poort."; RN_SITE_APP=""
    done
  fi
  if [[ $S_SSL == j ]]; then S_ADRES="https://$RN_SITE_DOMEIN"
  elif [[ $S_POORT == 80 ]]; then S_ADRES="http://$PUBLIEK_IP"
  else S_ADRES="http://$PUBLIEK_IP:$S_POORT"; fi

  kop "Klaar om te installeren"
  echo
  printf '    %s%-13s%s %s\n' "$D" "Adres" "$R" "$S_ADRES"
  local soort_tekst; case $RN_SITE_SOORT in php) soort_tekst="PHP" ;; statisch) soort_tekst="Statisch" ;; *) soort_tekst="Doorsturen naar poort $RN_SITE_APP" ;; esac
  [[ $RN_SITE_DB == j ]] && soort_tekst+=" met database"
  printf '    %s%-13s%s %s\n' "$D" "Soort" "$R" "$soort_tekst"
  [[ $RN_SITE_SOORT != doorsturen ]] && printf '    %s%-13s%s %s\n' "$D" "Map" "$R" "$S_MAP"
  [[ $RN_SITE_SOORT == php ]] && printf '    %s%-13s%s %s\n' "$D" "PHP" "$R" "$S_PV"
  printf '    %s%-13s%s %s\n' "$D" "SSL" "$R" "$([[ $S_SSL == j ]] && echo "Let's Encrypt" || echo geen)"
  echo
  [[ $S_SSL == j ]] && grijs "Met Starten ga je akkoord met de voorwaarden van Let's Encrypt (letsencrypt.org/repository)."
  if [[ $NIET_INTERACTIEF == 0 ]]; then local ga=""; vraag_jn ga "Starten?" "" j; [[ $ga == j ]] || klaar_zonder; fi

  PLAN=()
  command -v nginx >/dev/null || PLAN+=("nginx installeren|s_site_nginx_installeren")
  command -v qrencode >/dev/null || PLAN+=("QR-code voor het eindscherm|s_qrencode")
  [[ $RN_SITE_SOORT == php ]] && PLAN+=("PHP $S_PV|s_site_php")
  [[ $RN_SITE_DB == j ]] && PLAN+=("Database|s_site_db")
  PLAN+=("Map met welkomstpagina|s_site_map")
  if [[ $S_SSL == j ]]; then
    PLAN+=("Certificaat aanvragen|s_site_certificaat")
  fi
  PLAN+=("Site in nginx|s_site_nginx")
  PLAN+=("Firewall|s_site_firewall")
  PLAN+=("Statusbestand|s_site_staat")
  voer_uit "Installeren"
  if [[ $RN_SITE_DB == j ]]; then
    gegevens_erbij "Site ${S_SLEUTEL}, $(date '+%F %T')
  database:   ${S_DB_NAAM}
  gebruiker:  ${S_DB_GEBR}
  wachtwoord: ${S_DB_WW}
  host:       localhost"
  fi

  detecteer
  METINGEN=()
  local code
  if [[ $S_SSL == j ]]; then code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 10 --resolve "$RN_SITE_DOMEIN:443:127.0.0.1" "https://$RN_SITE_DOMEIN/" || true)
  else code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 10 "http://127.0.0.1:$S_POORT/" || true); fi
  if [[ "$code" =~ ^(200|502)$ ]]; then meet goed "Site" "$S_ADRES geeft $code$([[ $code == 502 ]] && echo ', je app draait nog niet: welkomstpagina')"
  else meet fout "Site" "$S_ADRES gaf HTTP ${code:-geen antwoord}"; fi
  [[ $S_SSL == j ]] && meet goed "Certificaat" "Let's Encrypt, verlengt zichzelf"
  kop "Gemeten"
  echo
  toon_metingen
  echo
  printf '  %sJe site staat.%s\n\n' "$B" "$R"
  KAART=("Adres|$S_ADRES|link")
  if [[ $RN_SITE_SOORT == doorsturen ]]; then KAART+=("Stuurt naar|127.0.0.1:$RN_SITE_APP|")
  else KAART+=("Map|$S_MAP|" "Uploaden|SFTP, poort 22, je SSH-login|"); fi
  [[ $RN_SITE_DB == j ]] && KAART+=("Database|$S_DB_NAAM|" "Gebruiker|$S_DB_GEBR|" "Wachtwoord|$S_DB_WW|ww")
  local tip="Zet je bestanden in de map, dan is onze pagina weg."
  [[ $RN_SITE_SOORT == doorsturen ]] && tip="Draait je app nog niet? Dan zie je onze welkomstpagina."
  toon_kaart "Je site" "$tip" "$S_ADRES"
  echo
  [[ $RN_SITE_DB == j ]] && grijs "De databasegegevens staan ook in $GEGEVENS (alleen root)."
  grijs "Nog een site erbij? Plak hetzelfde commando gewoon nog een keer."
  vragen_regel
  groet
}

# Site verwijderen: bestanden en database gaan naar de bewaarmap, niet weg.
SW=""
s_site_weg_bewaar() {
  local map; map="$BEWAAR_MAP/${SW}-$(date '+%F-%H%M')"
  mkdir -p "$map"; chmod 700 "$BEWAAR_MAP" "$map"
  local m; m=$(site_lees "$SW" MAP)
  [[ -n "$m" && -d "$m" ]] && mv "$m" "$map/bestanden"
  local db; db=$(site_lees "$SW" DB)
  if [[ -n "$db" ]]; then
    mysqldump --single-transaction "$db" | gzip >"$map/database.sql.gz"
    mysql -e "DROP DATABASE IF EXISTS \`$db\`; DROP USER IF EXISTS '$(site_lees "$SW" DB_GEBRUIKER)'@'localhost';"
  fi
  cp "$(site_bestand "$SW")" "$map/site.env"
  echo "$map" >"$WERKMAP/bewaard"
  echo "Bewaard in $map"
}
s_site_weg_nginx() {
  rm -f "/etc/nginx/sites-enabled/rn-${SW}.conf" "/etc/nginx/sites-available/rn-${SW}.conf"
  rm -rf "${WELKOM_MAP:?}/${SW}"
  local dom; dom=$(site_lees "$SW" DOMEIN)
  [[ -n "$dom" ]] && { certbot delete --non-interactive --cert-name "$dom" 2>/dev/null || true; }
  nginx -t && systemctl reload nginx
}
s_site_weg_staat() {
  local p; p=$(site_lees "$SW" POORT)
  if [[ -z "$(site_lees "$SW" DOMEIN)" && -n "$p" && $p != 80 ]] && command -v ufw >/dev/null; then ufw delete allow "$p/tcp" 2>/dev/null || true; fi
  rm -f "$(site_bestand "$SW")"
  echo "Statusbestand bijgewerkt"
}

actie_site_weg() {
  (( ${#SITES[@]} )) || klaar_zonder "Er zijn geen sites van deze installer."
  local s
  MENU=()
  for s in "${SITES[@]}"; do MENU+=("$s|$s|$(site_lees "$s" SOORT), bestanden gaan naar $BEWAAR_MAP||"); done
  menu "Welke site?" ""
  SW=$KEUZE
  local ga=""; vraag_jn ga "$SW verwijderen?" "De bestanden$([[ -n "$(site_lees "$SW" DB)" ]] && echo ' en de database') gaan naar $BEWAAR_MAP, niet weg." n
  [[ $ga == j ]] || klaar_zonder "Niets veranderd."
  PLAN=("Bestanden bewaren|s_site_weg_bewaar" "Site uit nginx|s_site_weg_nginx" "Statusbestand|s_site_weg_staat")
  voer_uit "Site verwijderen"
  echo
  goed "$SW is verwijderd. De bestanden zijn bewaard in $(cat "$WERKMAP/bewaard" 2>/dev/null)."
  groet
}

s_web_bijwerken() {
  apt_bij
  local pk=(nginx) v
  for v in /run/php/php*-fpm.sock; do [[ -S $v ]] && pk+=("$(basename "$v" -fpm.sock)-fpm"); done
  command -v certbot >/dev/null && pk+=(certbot)
  apt-get -y -q -o DPkg::Lock::Timeout=300 -o Dpkg::Options::=--force-confold install --only-upgrade "${pk[@]}"
}
s_web_testen() { nginx -t; systemctl reload nginx; }
actie_web_bijwerken() {
  if [[ $NIET_INTERACTIEF == 0 ]]; then local ga=""; vraag_jn ga "nginx, PHP en certbot bijwerken?" "Je sites blijven draaien." j; [[ $ga == j ]] || klaar_zonder; fi
  PLAN=("nginx, PHP en certbot|s_web_bijwerken" "Instellingen testen en herladen|s_web_testen")
  voer_uit "Webserver bijwerken"
  METINGEN=(); detecteer; meet_sites
  kop "Gemeten"; echo; toon_metingen; groet
}

s_web_weg() {
  local s
  for s in "${SITES[@]}"; do SW=$s; s_site_weg_bewaar; rm -f "/etc/nginx/sites-enabled/rn-${s}.conf" "/etc/nginx/sites-available/rn-${s}.conf"
    local dom; dom=$(site_lees "$s" DOMEIN); [[ -n "$dom" ]] && { certbot delete --non-interactive --cert-name "$dom" 2>/dev/null || true; }
    s_site_weg_staat; done
  if [[ $HEEFT_PANEEL == j ]]; then
    nginx -t && systemctl reload nginx; echo "nginx blijft, het panel heeft hem nodig"
  else
    systemctl disable --now nginx 2>/dev/null || true
    apt-get -y -q purge nginx nginx-common nginx-core 2>/dev/null || apt-get -y -q purge nginx nginx-common || true
    if command -v ufw >/dev/null; then ufw delete allow 80/tcp 2>/dev/null || true; ufw delete allow 443/tcp 2>/dev/null || true; fi
    echo "nginx weggehaald"
  fi
  staat_weg WEB
}
actie_web_weg() {
  kop "Webserver verwijderen"
  echo
  let_op "Dit wordt verwijderd: $(printf '%s, ' "${SITES[@]}" | sed 's/, $//')$([[ $HEEFT_PANEEL == j ]] && echo '. nginx blijft, het panel heeft hem nodig.' || echo ', en nginx zelf.')"
  info "De bestanden en databases gaan naar $BEWAAR_MAP."
  local bevestig=""
  vraag bevestig "Typ verwijderen om door te gaan" "Al het andere stopt zonder iets te veranderen." ""
  [[ "$bevestig" == "verwijderen" ]] || klaar_zonder "Gestopt. Er is niets veranderd."
  PLAN=("Sites weghalen, bestanden bewaard|s_web_weg")
  voer_uit "Verwijderen"
  echo; goed "De webserver is verwijderd."; groet
}

# ---------------------------------------------------------------------------
#  Hoofdmenu
# ---------------------------------------------------------------------------
hoofdmenu() {
  MENU=("kop|Pterodactyl")
  if [[ $HEEFT_PANEEL == n && $HEEFT_WINGS == n ]]; then
    if [[ $WEB == apache || $WEB == caddy ]]; then MENU+=("pterodactyl|Installeren||Kan niet: ${WEB^} zit op poort 80 en 443.|")
    else MENU+=("pterodactyl|Installeren|Panel, database, Wings en je eggs, meteen gekoppeld.||(aanbevolen)"); fi
  else
    if [[ $HEEFT_PANEEL == j ]]; then
      MENU+=("eggs|Eggs toevoegen|Games en Discord-bots.||")
      MENU+=("node|Node toevoegen|Een tweede server met Wings.||")
    fi
    local versie_tekst="Je hebt de nieuwste 1.x." uit=""
    if [[ $HEEFT_PANEEL == j && -n "$PANEEL_TAG" && "v$PANEEL_VERSIE" != "$PANEEL_TAG" ]]; then versie_tekst="Van v$PANEEL_VERSIE naar $PANEEL_TAG."
    elif [[ $HEEFT_PANEEL == n && $HEEFT_WINGS == j && -n "$WINGS_TAG" && "v$WINGS_VERSIE" != "$WINGS_TAG" ]]; then versie_tekst="Wings van v$WINGS_VERSIE naar $WINGS_TAG."; fi
    if heeft_dbhost; then
      if db_open_staat; then MENU+=("dbwissel|Database dichtzetten|Nu staat poort 3306 open voor iedereen op internet.||")
      else MENU+=("dbwissel|Database openzetten|Nu kunnen alleen je gameservers erbij. Zet open om vanaf je eigen pc te verbinden, met HeidiSQL of iets dergelijks.||"); fi
    fi
    MENU+=("bijwerken|Bijwerken|$versie_tekst||")
    MENU+=("controleren|Controleren|Kijkt of alles werkt.||")
    [[ $PTERO_EIGEN == j ]] || uit="Kan niet: niet door deze installer neergezet."
    MENU+=("verwijderen|Verwijderen|Alles van Pterodactyl, met eerst een backup.|$uit|")
  fi
  MENU+=("kop|Webserver")
  if [[ $WEB == apache || $WEB == caddy ]]; then
    MENU+=("webcontrole|Controleren|Kijkt of ${WEB^} en je sites antwoorden.||")
    MENU+=("site|Site toevoegen||Kan niet: ${WEB^} is niet van deze installer.|")
  elif (( ${#SITES[@]} == 0 )); then
    if [[ $HEEFT_PANEEL == j ]]; then MENU+=("site|Site toevoegen|Naast het panel, op dezelfde nginx.||")
    else MENU+=("site|Installeren|nginx met je eerste site.||"); fi
  else
    MENU+=("site|Site toevoegen|Nu: $(printf '%s, ' "${SITES[@]}" | sed 's/, $//').||")
    MENU+=("siteweg|Site verwijderen|De bestanden gaan naar $BEWAAR_MAP.||")
    MENU+=("webbij|Bijwerken|nginx, PHP en certbot.||")
    MENU+=("webcontrole|Controleren|Kijkt of je sites en certificaten in orde zijn.||")
    MENU+=("webweg|Verwijderen|De webserver en zijn sites, met eerst een backup.||")
  fi
  MENU+=("kop|Verder")
  MENU+=("alles|Alles controleren|Pterodactyl en de webserver.||")
  MENU+=("stop|Stoppen|Er verandert niets.||")
  menu "Wat wil je doen?" ""
}

main() {
  case "${1:-}" in
    -h|--help|help) hulp; exit 0 ;;
    -v|--version|versie) echo "RiantNode installer v$VERSIE"; exit 0 ;;
  esac
  [[ "${RN_JA:-0}" == "1" ]] && NIET_INTERACTIEF=1
  [[ -n "${RN_WELKOM:-}" ]] && RN_WELKOM_GEZET=1
  kleuren
  controleer_systeem
  meet_omgeving
  detecteer
  intro
  [[ $NIET_INTERACTIEF == 0 ]] && sleep 0.6
  toon_detectie

  local actie
  if [[ $NIET_INTERACTIEF == 1 ]]; then
    actie=${RN_ACTIE:-pterodactyl}
  else
    hoofdmenu
    actie=$KEUZE
  fi
  case $actie in
    pterodactyl|installeren) actie_pterodactyl ;;
    eggs)        actie_eggs ;;
    node)        actie_node ;;
    dbwissel)    actie_db_wissel ;;
    bijwerken)   actie_bijwerken ;;
    controleren) actie_controleren ptero ;;
    verwijderen) actie_verwijderen_ptero ;;
    site)        actie_site ;;
    siteweg)     actie_site_weg ;;
    webbij)      actie_web_bijwerken ;;
    webcontrole) actie_controleren web ;;
    webweg)      actie_web_weg ;;
    alles)       actie_controleren alles ;;
    stop)        klaar_zonder ;;
    *) stop_met "RN_ACTIE '$actie' ken ik niet." "Wel: pterodactyl, site, bijwerken, controleren." ;;
  esac
}

main "$@"
