# Décisions

## Produit

- **Grand public, la voix d'abord.** L'usage principal est l'appel : on parle à Pol, il répond à voix haute.
- **Appel dans l'app.** WebRTC entre l'app et le serveur, sans opérateur ni numéro de téléphone.
- **Tâches récurrentes à la voix.** « Fais-en une tâche hebdomadaire » crée une tâche visible dans l'onglet Tâches.
- **Connexions au fil de l'eau.** Pol propose de connecter un service (Gmail, Agenda, WhatsApp…) quand une demande en a besoin, avec le droit minimal (lecture seule par défaut).
- **Valider avant d'agir.** Paiements, envois de mails et réservations demandent une confirmation, activée par défaut.
- **Avatar.** Singe polaire au visage en cœur, 5 variantes au choix dans les Réglages.
- **Thèmes.** Sombre avec primary rose (#F4AFB4), clair avec primary vert (#1F7A4D), en rôles de couleur Material 3.
- **Interface : Material Design 3 strict.**
  - Espacements sur une grille de 4 dp, marges d'écran de 16 dp.
  - Arrondis de l'échelle M3 uniquement : 4, 8, 12, 16, 28 dp et plein.
  - Typographie à l'échelle M3 : Space Grotesk pour les titres (headline, title large), Inter pour le reste.
  - Composants M3 standard : barre de navigation 80 dp, top app bar 64 dp, chips 32 dp, boutons pleins, interrupteur, bouton segmenté.
  - Icône de l'appel : `audio-lines` (Lucide), pas de combiné téléphonique.
- **Nom.** Pol.
- **Pol organise, les autres font.** Pol est un compagnon à la Jarvis : on lui dit ce qu'on veut en langage naturel et il s'en occupe. Il répond lui-même aux questions simples, mais son vrai rôle est de répartir le travail entre outils et autres agents (Claude, Codex, Gemini…), de suivre où ils en sont et d'en rendre compte. Exemple : « va voir où Claude en est sur le codage du projet X ».
- **Ce qu'il sait faire.** Répondre, générer des documents, retrouver des fichiers sur l'ordinateur (Finder), se connecter à Gmail, Drive, Microsoft 365, Telegram, etc.

## Orchestration (proposition, à valider)

- **Deux vitesses.** Pendant l'appel, Pol répond vite avec un modèle rapide. Tout ce qui prend plus de quelques secondes est confié à un autre agent : Pol le dit (« je lance Claude dessus, je te préviens quand c'est fini ») et ne fait jamais attendre l'appel.
- **Les tâches confiées vont dans l'onglet Tâches.** On y voit pour chacune l'agent, l'état et le dernier point d'étape. Quand c'est fini, Pol envoie une notification, ou rappelle si on le lui a demandé.
- **Un relais sur l'ordinateur.** Le Finder et les agents de code qui tournent en local (Claude Code, Codex…) ne sont pas visibles depuis le cloud. Un petit programme installé sur la machine et relié par Tailscale fait le lien : il cherche les fichiers et pilote les agents locaux.
- **Protocoles standards plutôt que du sur-mesure.**
  - Services (Gmail, Drive, Microsoft, Telegram…) : MCP.
  - Agents de code locaux : Agent Client Protocol (ACP), qui permet de lancer une session, lui parler et lire son avancement.
  - Agents distants : A2A.
  - Le support de chacun par Hermes Agent et par les agents visés reste à vérifier.
- **Réglage « Répondre aux agents à ma place ».** Ce n'est pas la température du modèle : il fixe à quel point Pol répond seul aux questions que lui pose un agent. Trois niveaux :
  - « Jamais » : Pol te transmet chaque question ;
  - « Si évident » (par défaut) : Pol répond quand il connaît ta réponse, sinon il te demande ;
  - « Toujours » : Pol décide seul, sauf ce qui demande ta validation.
- **Lien vers la conversation avec l'agent.** Chaque tâche confiée a un lien « Ouvrir la conversation » vers l'échange complet entre Pol et l'agent. Les réponses que Pol a données seul y sont signalées, pour que tu puisses les vérifier ou les corriger.
- **Affichage des conversations.** Les demandes (les tiennes, ou celles que Pol fait pour toi) restent en texte brut, dans une bulle. Les réponses des agents ne sont pas des bulles : elles sont mises en page sur toute la largeur, à partir du markdown, avec titres, listes, code et équations.
- **Mêmes garde-fous pour les agents délégués.** Un agent lancé par Pol hérite de la règle « valider avant d'agir » : pas de push, d'envoi ni de paiement sans accord.

## Technique

- **Moteur d'agent.** Hermes Agent (Nous Research, MIT).
- **Transcription.** AssemblyAI en streaming.
- **Hébergement.**
  - Sur l'appareil de l'utilisateur, relié par Tailscale (`tsnet`, enrôlement automatique), gratuit ;
  - ou sur notre cloud / VPS, facturé au prix coûtant + 30 %.
- **Modèles d'IA.** API gérée par nous avec un modèle par défaut ; marketplace pour en brancher d'autres.
- **Navigateur.** Obscura (headless, CDP) envisagé ; Chromium isolé en repli pour les sites qui le bloquent.
- **Licence.** MIT.

## v1 : ce qui est fait, ce qui diffère

- **App** : Flutter, une seule base pour mobile et PC (Material 3 natif). Barre de navigation sous 840 dp, barre latérale au-delà.
- **Serveur** : Python (FastAPI, SQLite), dans `server/`.
- **Cerveau** : Hermes Agent, profil « pol » isolé du Hermes personnel, joint par son API (`/v1/responses`, une conversation par appel). Terminal dans un conteneur Docker persistant, mémoire durable. Les outils de Pol (confier une tâche, état des tâches, chercher un fichier) lui sont servis par MCP (`pol/mcp_server.py`). C'est aussi Hermes qui lit les questions des agents pour la règle d'autonomie : il répond avec ce qu'il sait de l'utilisateur.
- **Modèle pendant le dev** : FreeLLMAPI (modèles gratuits, routage « auto »). Lent (35 à 45 s par appel au pire) et inégal : à remplacer avant les vrais appels vocaux. Un abonnement Claude Pro/Max ne peut pas servir ici (interdit hors des outils officiels d'Anthropic).
- **Claude Code** tourne avec la connexion de l'utilisateur (son abonnement). Pol retire `ANTHROPIC_API_KEY` de son environnement pour qu'il ne bascule jamais sur une facturation à l'usage.
- **Agents** : Claude Code seulement, piloté par sa CLI (`claude -p --output-format json`, reprise avec `--resume`). Le `git push` est bloqué tant que l'utilisateur n'a pas cliqué « Autoriser ». ACP et les autres agents viendront ensuite.
- **Voix** : reconnaissance et synthèse de l'appareil (pas encore WebRTC ni AssemblyAI). Pas de voix sur Linux ni Windows : l'appel passe au clavier.
- **Pas encore** (écart à corriger, voir plus bas) : Tailscale, voix LiveKit + AssemblyAI, connecteurs Gmail, Drive, Microsoft et Telegram, tâches récurrentes, offre cloud, mot d'activation. Le choix d'avatar n'est pas encore enregistré.
- **Version de Flutter** : la machine de dev a Flutter 3.24 ; `gpt_markdown` est figé en 1.0.6 et `flutter_math_fork` en 0.7.3, les versions suivantes exigeant un Flutter plus récent.

## À rattraper dans la v1 (décidé dès le départ, pas encore branché)

- **Les deux modes d'hébergement**, comme prévu dans « Technique » : chez l'utilisateur, relié par Tailscale (`tsnet`, enrôlement automatique), gratuit ; ou chez nous, facturé au prix coûtant + 30 %.
- ~~Cerveau : Hermes Agent~~ et ~~nos outils dans Hermes par MCP~~ : branchés le 2026-12-09 (voir plus haut).
- **Voix : LiveKit Agents + AssemblyAI.** Universal-3.x Pro écoute et détecte la fin de la phrase ; AssemblyAI-TTS-1 parle, avec une voix française à choisir à l'oreille. Le serveur LiveKit tourne en local pour commencer.
- **Telegram** passera par la passerelle de messagerie d'Hermes.

## Questions ouvertes

- Vérification de la marque « Pol » (IPI, EUIPO) et du nom de domaine.
- Confusion possible Pol / Paul à l'oral si on ajoute un mot d'activation.
- Coût réel par minute d'appel (transcription + LLM + synthèse vocale) et prix de l'offre cloud.
- Synthèse vocale : fournisseur à choisir.
- Conformité nLPD / RGPD : où sont stockés transcriptions et jetons d'accès.
- Animation de l'avatar.
- Déclenchement « Dis Siri » : un mot d'activation toujours à l'écoute n'est pas possible sur iPhone pour une app tierce. Pistes : raccourci Siri (« Dis Siri, appelle Pol »), bouton Action, widget.
- Accès à distance aux sessions d'un agent de code : lancées par Pol seulement, ou aussi celles ouvertes à la main dans un terminal ?
