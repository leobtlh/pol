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

## Technique

- **Moteur d'agent.** Hermes Agent (Nous Research, MIT).
- **Transcription.** AssemblyAI en streaming.
- **Hébergement.**
  - Sur l'appareil de l'utilisateur, relié par Tailscale (`tsnet`, enrôlement automatique), gratuit ;
  - ou sur notre cloud / VPS, facturé au prix coûtant + 30 %.
- **Modèles d'IA.** API gérée par nous avec un modèle par défaut ; marketplace pour en brancher d'autres.
- **Navigateur.** Obscura (headless, CDP) envisagé ; Chromium isolé en repli pour les sites qui le bloquent.
- **Licence.** MIT.

## Questions ouvertes

- Vérification de la marque « Pol » (IPI, EUIPO) et du nom de domaine.
- Confusion possible Pol / Paul à l'oral si on ajoute un mot d'activation.
- Coût réel par minute d'appel (transcription + LLM + synthèse vocale) et prix de l'offre cloud.
- Synthèse vocale : fournisseur à choisir.
- Conformité nLPD / RGPD : où sont stockés transcriptions et jetons d'accès.
- Animation de l'avatar.
