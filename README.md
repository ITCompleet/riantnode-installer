# RiantNode installer

> **Bèta (versie 2.0.0-beta).** Hij werkt en is op meerdere systemen getest, maar nog niet op elke combinatie. Iets raars? Open een [issue](https://github.com/ITCompleet/riantnode-installer/issues).

Met één commando zet je Pterodactyl, een webserver of allebei op je eigen server. Draai je de installer later nog een keer, dan kijkt hij eerst wat er staat en kun je iets toevoegen, bijwerken, laten controleren of weghalen.

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/ITCompleet/riantnode-installer/main/install.sh)
```

Voer het uit als root, op Debian 12 of 13 of Ubuntu 22.04 of 24.04. Staat curl er niet op? Installeer het dan eerst met `apt-get install -y curl`.

## Wat je kunt kiezen

| Onderdeel | Keuzes |
|---|---|
| Pterodactyl | installeren (alles, alleen panel of alleen Wings), eggs toevoegen, node toevoegen, de database open- of dichtzetten voor je eigen pc, bijwerken, controleren, verwijderen |
| Webserver | installeren, een site toevoegen of verwijderen (statisch, PHP met of zonder database, doorsturen naar een app), bijwerken, controleren, verwijderen |

Wat niet kan, staat in het menu met de reden erbij. Pterodactyl en een webserver kunnen naast elkaar op dezelfde server staan. Heb je eerder versie 1 van de installer gebruikt, dan herkent hij dat en neemt hij het over.

## Pterodactyl installeren

Je beantwoordt een paar vragen. Bij elke vraag staat een standaardantwoord, dus Enter is altijd goed:

1. **Wat** je installeert: alles op deze server, alleen het panel, of alleen Wings.
2. **Domein**. Laat je het leeg, dan draait alles op het IP-adres, zonder SSL. Met een domein vraagt de installer zelf een certificaat aan bij Let's Encrypt.
3. **E-mailadres** voor je beheeraccount.
4. **Naam** van je panel. Standaard is dat je domein, of "Pterodactyl" als je geen domein hebt.
5. **Eggs**: FiveM staat aan, verder RedM, Rust, Palworld, Valheim en Discord-bots in Node.js of Python. Minecraft zit standaard in Pterodactyl.
6. **Welkomstbericht** bij je eerste inlog, dat je kunt wegklikken.
7. **Database openzetten** voor je eigen pc. Standaard blijft hij dicht, zie hieronder.

Na afloop controleert de installer of alles echt werkt: de inlogpagina, de wachtrij, Wings, de verbinding tussen browser en Wings, de databasehost, het certificaat en de firewall. Wat hij niet kan bevestigen, wordt niet groen. Daarna zie je je adres, gebruikersnaam en wachtwoord, met een QR-code om het panel op je telefoon te openen.

Wachtwoorden staan daarna ook in `/root/riantnode-installer.txt` (alleen leesbaar voor root). Het logboek staat in `/var/log/riantnode-installer.log`.

## Database openzetten voor je eigen pc

Je gameservers bereiken MariaDB via `172.18.0.1`. Dat adres bestaat alleen op de server zelf, dus vanaf je eigen pc kom je er met HeidiSQL of een ander programma niet bij. Er zijn twee manieren om dat op te lossen:

- **Via een SSH-tunnel** (de veiligste manier, en de standaard): kies in HeidiSQL bij Netwerktype "MariaDB or MySQL (SSH tunnel)". Vul op het tabblad SSH-tunnel het IP-adres van je server en je SSH-gegevens in. Vul bij Instellingen host `172.18.0.1` in, poort 3306, en de gebruiker en het wachtwoord uit het panel.
- **Openzetten**: kies het bij de installatie, of later in het menu. Dan gaat poort 3306 open. Iedereen op internet kan dan proberen in te loggen. De wachtwoorden die het panel maakt zijn sterk, maar een tunnel blijft veiliger. Dichtzetten kan op dezelfde plek, via het menu.

## Een site

Kies een domein (met Let's Encrypt), of laat het leeg om het IP-adres te gebruiken. Zonder domein kan er op één IP-adres maar één ding op poort 80 staan. Staat daar al iets, dan vraagt de installer om een eigen poort. Zolang je eigen bestanden er nog niet staan, zie je een welkomstpagina die laat zien waar je bestanden heen moeten. Die pagina laadt niets van Google of andere partijen.

## Zonder vragen

Geef je antwoorden mee als omgevingsvariabelen. Met `RN_JA=1` stelt de installer geen enkele vraag. Handig voor cloud-init of een eigen script.

```bash
RN_JA=1 RN_DOMEIN=panel.voorbeeld.nl RN_EMAIL=jij@voorbeeld.nl bash install.sh
```

Alle variabelen staan in `bash install.sh --help`. De belangrijkste:

| Variabele | Betekenis | Standaard |
|---|---|---|
| `RN_ACTIE` | `pterodactyl`, `site`, `bijwerken` of `controleren` | `pterodactyl` |
| `RN_MODUS` | `alles`, `panel` of `wings` | `alles` |
| `RN_DOMEIN` | domein van panel en node | leeg, alleen IP |
| `RN_EMAIL` | e-mail van de beheerder | verplicht |
| `RN_EGGS` | `fivem redm rust palworld valheim node python` | `fivem` |
| `RN_DB_OPEN` | `y`/`n` database openzetten voor je eigen pc | `n` |
| `RN_KOPPEL` | bij `wings`: het commando uit het panel | leeg |
| `RN_SITE_DOMEIN`, `RN_SITE_SOORT` | site: domein en `statisch`, `php` of `doorsturen` | leeg, `statisch` |
| `RN_FORCEER` | `y`: ook bijwerken als er een thema of addon is gevonden | leeg |

Heb je een domein, dan vraagt de installer een certificaat aan bij Let's Encrypt. Daarmee ga je akkoord met [hun voorwaarden](https://letsencrypt.org/repository/).

## Eerlijk over de grenzen

- **Verwijderen** kan alleen bij wat de installer zelf heeft neergezet. Een Pterodactyl van iemand anders kan hij wel controleren en bijwerken.
- **Bijwerken** blijft binnen 1.x. Pterodactyl 2.0 krijgt een eigen overstap, pas als die stabiel en getest is. Staat er een thema of addon op je panel, dan stopt de installer standaard, want een update overschrijft aangepaste bestanden. Bij Blueprint verwijst hij naar Blueprint zelf.
- **Apache of Caddy** laat hij met rust. Sites zet hij neer met nginx.
- **Cloudflare-proxy uit.** Wings en Let's Encrypt werken niet achter de oranje wolk. Zet het record op grijs (DNS only).
- **Achter NAT** (thuis of bij sommige clouds) praat Wings lokaal met het panel. Dat lost de installer zelf op. Spelers hebben wel doorgestuurde poorten nodig op je router.
- **FiveM op arm64** kan niet: FiveM bestaat alleen voor x86_64. Op arm64 slaat hij de game-eggs over.
- **E-mail** stelt de installer niet voor je in. Dat doe je in het panel, bij Admin, Settings, Mail.
- **Getest** in deze bèta: Debian 13 en Ubuntu 24.04 (panel v1.15.3, Wings v1.13.6), interactief en zonder vragen, het overnemen van een installatie van versie 1 en het openzetten van de database. Nog niet getest: de route met een domein en Let's Encrypt, het dichtzetten van de database, Debian 12 en Ubuntu 22.04.

## Voor ontwikkelaars

Alles staat in één bestand, `install.sh`. Wat op `main` staat, draaien mensen meteen via de one-liner, dus test een
wijziging eerst.

- **Syntax:** `bash -n install.sh`.
- **Testen** doe je op een wegwerpserver of -container (Debian of Ubuntu, bij een container met nesting aan), elke keer
  schoon opnieuw opgebouwd. Een server waar al een panel op staat, test de installatieroute niet meer. Zonder vragen
  testen kan met `RN_JA=1` en de variabelen uit `bash install.sh --help`. Test de route die je raakt, en daarna
  `RN_ACTIE=controleren`.
- **Achter NAT** komt Wings niet via het eigen publieke IP bij het panel (hairpin); daarom praat Wings bij "alles" lokaal.
  Houd daar rekening mee als je in een thuisnetwerk test.
- **Logo en lettertypen** komen uit `assets/` in deze repo, met een controlesom per bestand in `MERK_BESTANDEN`. Pas je
  een bestand aan, werk dan ook de som bij. Het script haalt ze van `main` op GitHub; met `RN_MERK_URL` wijs je een andere
  plek aan.
- **Laravel-opdrachten** in het panel eindigen bij een uitzondering soms met exitcode 0. Daarom controleert elke stap
  daarna zelf in de database of het gelukt is; doe dat ook bij een nieuwe stap.
- **Telemetrie:** `--telemetry=false` zet telemetrie in Pterodactyl 1.x juist aan. Gebruik `0`.
- **MariaDB:** het panel komt binnen vanaf het eigen IP van de server, niet vanaf `172.18.0.1`, en MariaDB draait met
  `skip-name-resolve`. De databasegebruiker staat er daarom voor beide adressen in.

## Over

Gemaakt door [RiantNode](https://riantnode.com), open source onder de MIT-licentie. Gratis en zonder garantie: na de installatie is de server helemaal van jou.

Pterodactyl is een project van de [Pterodactyl-ontwikkelaars](https://pterodactyl.io) en staat los van RiantNode. De game-eggs komen uit [pterodactyl/game-eggs](https://github.com/pterodactyl/game-eggs), de bot-eggs uit [pelican-eggs/generic](https://github.com/pelican-eggs/generic). Het logo en de lettertypen Bitter en IBM Plex Sans (OFL, licenties in `assets/`) staan in deze repo.

Is er iets kapot? Meld het in een [issue](https://github.com/ITCompleet/riantnode-installer/issues) en stuur het logboek mee (haal er eerst wachtwoorden uit).
