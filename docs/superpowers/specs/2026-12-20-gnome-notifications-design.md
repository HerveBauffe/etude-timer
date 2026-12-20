# Notifications GNOME : doublon et empilement — design court (2026-12-20)

## Intention

Sous GNOME, chaque fin de phase produit deux notifications, et elles s'accumulent dans la liste
au lieu d'être regroupées sous Étude Timer. L'utilisateur veut une seule notification, qui reste
dans la liste, sans que la fenêtre de l'appli vienne au premier plan (cela casse le travail en cours).

## Cause

- `AppController._alert` appelle `alerts.notify` (notify-send) **et** `window.bringToFront()`.
  GNOME refuse le focus à une fenêtre en arrière-plan et publie à la place sa propre notification
  « « Étude Timer » est prêt » : c'est le doublon.
- `notify-send` est appelé sans l'indice `desktop-entry` : GNOME ne peut pas rattacher la
  notification à l'appli, donc pas de regroupement, et chaque nouvelle s'ajoute aux précédentes.

## Approches

1. `notify-send` avec l'indice `desktop-entry` et `--replace-id` : essayée puis **abandonnée**.
   GNOME ne remplace une notification que pour la connexion D-Bus qui l'a créée (chaque
   `notify-send` est un processus neuf), et GNOME 51 masque une notification dont l'indice
   `desktop-entry` désigne une autre appli que l'expéditeur.
2. Paquet `desktop_notifications` (connexion D-Bus persistante) : écartée par l'utilisateur, pas
   de paquet pour les seules notifications Linux.
3. **Retenue :** le lanceur natif Linux (`linux/runner/my_application.cc`) envoie la notification
   lui-même (`g_application_send_notification`), via un canal `etude_timer/notify`.

## Design

- Canal `etude_timer/notify`, méthode `show` (`title`, `body`) : `GNotification` de priorité
  `URGENT`, identifiant fixe `phase`. GNOME la range sous Étude Timer, la suivante remplace la
  précédente, la bannière reste à l'écran jusqu'à ce qu'on la ferme (choix de l'utilisateur :
  signal persistant sans ramener l'appli devant). Vaut pour toutes les alertes de fin de phase.
- `AlertService.notify` (Linux) appelle ce canal ; s'il manque (ancien lanceur), repli sur
  `notify-send --app-name=Étude Timer --urgency=critical`, sans indice `desktop-entry`.
- `AppController._alert` : plus d'appel à `bringToFront` sous Linux (GNOME refusait le focus et
  publiait « « Étude Timer » est prêt » en double). Windows garde la mise au premier plan (pas de
  notification système là-bas). Android inchangé.
- Le message dans la fenêtre (`_messages`) est inchangé.

## Hors champ

Notifications Windows natives ; actions dans la notification.

## Vérification

Tests unitaires (canal natif, repli notify-send, hors Linux) ; essai réel sous GNOME 51 fait le
2026-12-20 : une seule notification, rangée sous Étude Timer, la fin de pause remplace la fin de
bloc, la fenêtre reste derrière.
