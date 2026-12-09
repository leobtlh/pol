<p align="center">
  <img src="docs/images/hero.jpg" alt="Pol, l'assistant qu'on appelle : cinq variantes de l'avatar, un singe polaire au visage en cœur" width="100%">
</p>

<p align="center">
  <b>Un assistant personnel qu'on appelle, comme on appelle un ami.</b><br>
  Tu lui parles, il lit tes mails, gère ton agenda, réserve, compare, et s'en souvient la semaine suivante.
</p>

<p align="center">
  <a href="LICENSE"><img alt="Licence MIT" src="https://img.shields.io/badge/licence-MIT-5CCB8F"></a>
  <img alt="Statut : conception" src="https://img.shields.io/badge/statut-conception-F4AFB4">
  <img alt="La voix d'abord" src="https://img.shields.io/badge/voix-d'abord-15171C">
</p>

---

## Pourquoi Pol

Les assistants IA sont puissants mais demandent d'écrire, de configurer, de brancher des outils.
Pol part de l'inverse : **on appuie sur « Parler à Pol » et on parle.**

- **Un vrai appel, dans l'app.** Pas de chat à taper, pas de numéro de téléphone : la voix passe directement par l'app.
- **« Fais-en une tâche chaque lundi. »** Une phrase suffit pour transformer une demande en tâche récurrente.
- **Il se connecte quand il en a besoin.** Gmail, Agenda, WhatsApp… Pol propose la connexion au moment où une demande la nécessite, avec le droit minimal.
- **Rien ne part sans ton accord.** Paiements, envois et réservations attendent ta validation.
- **Chez toi ou chez nous.** Sur ton propre appareil gratuitement, ou sur notre cloud au prix coûtant + 30 %.
- **Open source, MIT.** Le modèle d'IA par défaut est inclus ; tu peux brancher celui que tu veux.

## L'app

<p align="center">
  <img src="docs/images/ecrans-sombre.jpg" alt="Écrans de l'app en thème sombre : accueil, appel en cours, tâches, réglages" width="100%">
</p>

<p align="center">
  <img src="docs/images/ecrans-clair.jpg" alt="Les mêmes écrans en thème clair, accent vert" width="100%">
</p>

<p align="center"><sub>Accueil · Appel en cours · Tâches · Réglages, en thème sombre (rose) et clair (vert), selon Material Design 3.</sub></p>

## L'avatar

Pol est un singe polaire au visage en cœur. Il existe en cinq pelages, au choix dans les Réglages.

<table align="center">
  <tr>
    <td align="center"><img src="assets/avatar/app/avatar-1-meches-longues-tete.png" width="120" alt=""><br><sub>Mèches longues</sub></td>
    <td align="center"><img src="assets/avatar/app/avatar-2-meches-coeur-tete.png" width="120" alt=""><br><sub>Mèches</sub></td>
    <td align="center"><img src="assets/avatar/app/avatar-3-bouclettes-tete.png" width="120" alt=""><br><sub>Bouclettes</sub></td>
    <td align="center"><img src="assets/avatar/app/avatar-4-duvet-a-tete.png" width="120" alt=""><br><sub>Duvet</sub></td>
    <td align="center"><img src="assets/avatar/app/avatar-5-duvet-b-tete.png" width="120" alt=""><br><sub>Duvet clair</sub></td>
  </tr>
</table>

Tous les fichiers sont dans [`assets/avatar/`](assets/avatar) :

| Dossier | Contenu |
| --- | --- |
| `sources/` | rendus 3D d'origine |
| `detoure/` | fond retiré, pleine résolution |
| `app/` | tailles de l'app : `-corps` (900 px de haut) et `-tete` (520 × 520) |

## Sous le capot

| Brique | Choix |
| --- | --- |
| Agent | [Hermes Agent](https://github.com/NousResearch/hermes-agent) (MIT) |
| Voix | WebRTC dans l'app, transcription en streaming AssemblyAI |
| Accès à distance | Tailscale (`tsnet`), enrôlement automatique |
| Navigateur | Obscura (headless, CDP), Chromium isolé en repli |
| Modèles | API gérée, modèle par défaut + marketplace |

Le détail des choix et les questions encore ouvertes sont dans [`docs/decisions.md`](docs/decisions.md).

## État

**v1 en cours.** Le serveur et l'app tournent : on parle à Pol (à la voix sur mobile, macOS et web ; au clavier sur Linux et Windows), il confie le code à Claude Code sur ta machine, répond à sa place selon le réglage d'autonomie et te transmet ce qui demande ton accord.

## Lancer la v1

Prérequis : Python 3.11+ avec [uv](https://docs.astral.sh/uv/), Flutter, Docker, [Hermes Agent](https://hermes-agent.nousresearch.com/) avec un fournisseur de modèle, et [Claude Code](https://claude.com/claude-code) installé et connecté (`/login`) sur la machine du serveur : les tâches confiées à Claude passent par cette connexion.

```bash
# 1. Le cerveau : un profil Hermes « pol », isolé du tien (une seule fois)
hermes profile create pol --clone
: > ~/.hermes/profiles/pol/memories/MEMORY.md; : > ~/.hermes/profiles/pol/memories/USER.md
hermes -p pol config set terminal.backend docker      # son petit ordinateur
hermes -p pol config set gateway.standalone true
printf 'API_SERVER_ENABLED=true\nAPI_SERVER_PORT=8643\nAPI_SERVER_KEY=%s\n' "$(openssl rand -hex 24)" >> ~/.hermes/profiles/pol/.env
# server/.env : HERMES_URL=http://127.0.0.1:8643 et HERMES_API_KEY=<la même clé>
hermes -p pol mcp add pol --command "$(command -v uv)" --env POL_API=http://127.0.0.1:8000 \
  --args --directory "$PWD/server" run --quiet python -m pol.mcp_server
# Personnalité : ~/.hermes/profiles/pol/SOUL.md

# 2. Hermes de Pol et serveur (dossiers ouverts à Pol : POL_ROOTS, Documents et Bureau par défaut)
hermes -p pol gateway run &
cd server && uv sync && uv run uvicorn --factory pol.api:build --port 8000 --env-file .env

# App (autre terminal)
cd app
flutter run -d chrome     # ou macos, android, ios… ; --dart-define=POL_SERVER=http://mon-mac:8000
```

Tests : `cd server && uv run pytest` et `cd app && flutter test`.

## Refaire le détourage de l'avatar

```bash
python -m venv .venv && . .venv/bin/activate
pip install -r tools/requirements.txt
python tools/detourage.py assets/avatar/sources assets/avatar/detoure
```

## Licence

[MIT](LICENSE)
