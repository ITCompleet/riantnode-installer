# RiantNode installer

> **Bèta (versie 2.0.0-beta).** Werkt en is op meerdere systemen getest, maar nog niet op elke combinatie. Iets raars? Open een [issue](https://github.com/ITCompleet/riantnode-installer/issues).

Pterodactyl, een webserver of allebei op je eigen server, met één commando. Draai hem later opnieuw om iets toe te voegen, bij te werken, te controleren of weg te halen: hij kijkt eerst wat er staat en laat je kiezen.

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/ITCompleet/riantnode-installer/main/install.sh)
```

Draai het als root op Debian 12 of 13, of Ubuntu 22.04 of 24.04. Geen curl? Eerst `apt-get install -y curl`.

## Wat je kunt kiezen

| Onderdeel | Keuzes |
|---|---|
| Pterodactyl | installeren (alles, alleen panel of alleen Wings), eggs toevoegen, node toevoegen, de database open- of dichtzetten voor je eigen pc, bijwerken, controleren, verwijderen |
| Webserver | installeren, een site toevoegen of verwijderen (statisch, PHP met of zonder database, doorsturen naar een app), bijwerken, controleren, verwijderen |

Wat niet kan, staat er in het menu bij met de reden. Pterodactyl en de webserver kunnen naast elkaar op één server. Heb je eerder met versie 1 van deze installer geïnstalleerd, dan herkent hij dat en neemt hij het over.

## Pterodactyl installeren

Je beantwoordt een paar vragen; alles heeft een standaard, dus Enter is altijd goed:

1. **Wat** je installeert: alles op deze server, alleen het panel, of alleen Wings.
2. **Domein**. Leeg laten: alles op het IP-adres, zonder SSL. Met een domein vraagt hij zelf een certificaat aan bij Let's Encrypt.
3. **E-mailadres** voor je beheeraccount.
4. **Naam** van je panel. Standaard je domein, zonder domein "Pterodactyl".
5. **Eggs**: FiveM staat aan, verder RedM, Rust, Palworld, Valheim en Discord-bots in Node.js of Python. Minecraft zit standaard in Pterodactyl.
6. **Welkomstbericht** bij je eerste inlog, weg te klikken.
7. **Database openzetten** voor je eigen pc: standaard dicht, zie hieronder.

Na afloop meet hij of alles echt draait: de inlogpagina, de wachtrij, Wings, de verbinding tussen browser en Wings, de databasehost, het certificaat en de firewall. Wat hij niet kan bevestigen, staat niet groen. Daarna zie je je adres, gebruiker en wachtwoord, met een QR-code om het panel op je telefoon te openen.

Wachtwoorden staan daarna ook in `/root/riantnode-installer.txt` (alleen leesbaar voor root). Het logboek staat in `/var/log/riantnode-installer.log`.

## Database openzetten voor je eigen pc

Gameservers praten met MariaDB via `172.18.0.1`. Dat adres bestaat alleen op de server zelf, dus met HeidiSQL of iets dergelijks kom je daar van buiten niet bij. Twee manieren:

- **SSH-tunnel** (veiligst, standaard): in HeidiSQL kies je bij Netwerktype "MariaDB or MySQL (SSH tunnel)", vul je bij SSH-tunnel het IP van je server en je SSH-login in, en bij Instellingen host `172.18.0.1`, poort 3306, met gebruiker en wachtwoord uit het panel.
- **Openzetten**: kies het bij de installatie, of later in het menu. Dan gaat poort 3306 open. Iedereen op internet kan dan proberen in te loggen; de wachtwoorden die het panel maakt zijn sterk, maar een tunnel blijft veiliger. Dichtzetten kan op dezelfde plek.

## Een site

Kies een domein (met Let's Encrypt) of laat het leeg voor het IP-adres. Zonder domein kan er op één IP-adres maar één ding op poort 80; staat daar al iets, dan vraagt hij een eigen poort. Zolang je eigen bestanden er niet staan, zie je een welkomstpagina met waar je bestanden heen moeten. Die pagina laadt niets van Google of andere partijen.

## Zonder vragen

Geef de antwoorden mee als omgevingsvariabele. Met `RN_JA=1` stelt hij geen enkele vraag, handig voor cloud-init of een eigen script.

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

Met een domein vraagt de installer een certificaat aan bij Let's Encrypt. Daarmee ga je akkoord met [hun voorwaarden](https://letsencrypt.org/repository/).

## Eerlijk over de grenzen

- **Verwijderen** doet hij alleen bij wat hij zelf heeft neergezet. Een Pterodactyl van iemand anders kan hij wel controleren en bijwerken.
- **Bijwerken** blijft binnen 1.x. Pterodactyl 2.0 krijgt een eigen overstap, pas als die stabiel en getest is. Staat er een thema of addon op, dan ziet hij dat en stopt hij standaard: een update overschrijft aangepaste bestanden. Bij Blueprint verwijst hij naar Blueprint zelf.
- **Apache of Caddy** laat hij met rust. Sites zet hij neer met nginx.
- **Cloudflare-proxy uit.** Wings en Let's Encrypt werken niet achter de oranje wolk. Zet het record op grijs (DNS only).
- **Achter NAT** (thuis of bij sommige clouds) praat Wings lokaal met het panel; dat lost de installer zelf op. Spelers hebben wel doorgestuurde poorten nodig op je router.
- **FiveM op arm64** kan niet: FiveM bestaat alleen voor x86_64. Op arm64 slaat hij de game-eggs over.
- **E-mail** stelt hij niet in. Doe dat in het panel bij Admin, Settings, Mail.
- **Getest** in deze bèta: Debian 13 en Ubuntu 24.04 (panel v1.15.3, Wings v1.13.6), interactief en zonder vragen, en het overnemen van een installatie van versie 1. Nog niet: de route met een domein en Let's Encrypt, het openzetten van de database, Debian 12 en Ubuntu 22.04.

## Over

Gemaakt door [RiantNode](https://riantnode.com), open source onder de MIT-licentie. Gratis en zonder garantie: na de installatie is de server helemaal van jou.

Pterodactyl is een project van de [Pterodactyl-ontwikkelaars](https://pterodactyl.io) en staat los van RiantNode. De game-eggs komen uit [pterodactyl/game-eggs](https://github.com/pterodactyl/game-eggs), de bot-eggs uit [pelican-eggs/generic](https://github.com/pelican-eggs/generic). Het logo en de lettertypen Bitter en IBM Plex Sans (OFL, licenties in `assets/`) staan in deze repo.

Iets kapot? Open een [issue](https://github.com/ITCompleet/riantnode-installer/issues) met het logboek erbij (haal er eerst wachtwoorden uit).
