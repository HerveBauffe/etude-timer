# Barre de progression dans la barre du haut de GNOME (design court)

Date : 2026-12-20. Approuvé par l'utilisateur le même jour.

## Intention

Sur son double écran, l'utilisateur garde le cours sur un écran et l'appli en arrière-plan :
l'anneau et les chiffres qui bougent chaque seconde le distraient. Il veut voir d'un coup d'œil
où il en est du bloc (un quart, la moitié, presque fini) sans rien qui bouge souvent.

## Objectifs / non-objectifs

- Objectif : une barre fine (~48 px) dans la barre du haut de GNOME, à côté de l'horloge, avec
  trois repères à ¼, ½, ¾. Redessinée **une fois par minute** au plus.
- Non-objectif : la notification Android ne change pas (l'utilisateur a renoncé au compteur à la
  minute). Rien sous Windows. Pas de clic, pas de menu, pas de texte.
- Anti-objectif : tout ce qui bouge souvent ou réveille l'appli régulièrement.

## Comportement

| État | Barre |
|------|-------|
| Bloc de travail Pomodoro | se remplit (début → objectif) |
| Bloc au-delà de l'objectif | pleine |
| En pause (Pomodoro, travail ou pause) | figée à sa position, couleur terne |
| Pause courte / longue, pause méritée du Flow | se remplit, autre couleur que le travail |
| Flow en cours de travail | rien (pas de fin à mesurer) |
| Aucun minuteur, appli fermée ou plantée | rien |

## Conception

- **Appli (Dart).** `SessionPlan` gagne la description de la barre (type travail / pause, début,
  fin, ou fraction figée en pause), calculée dans `planSession` (pur, testé). Sous Linux, un
  `SessionBackend` écrit à chaque changement de plan (début, pause, reprise, fin de phase — déjà
  le seul moment où `SessionCoordinator.sync` applique un plan) un petit fichier JSON
  `$XDG_RUNTIME_DIR/etude-timer/panel.json`, de façon atomique, avec le PID de l'appli ; il le
  supprime quand il n'y a pas de barre. `$XDG_RUNTIME_DIR` est vidé à la déconnexion : rien ne
  touche aux données ni à la synchro. Sans `$XDG_RUNTIME_DIR`, rien n'est écrit.
- **Extension GNOME Shell** `etude-timer@etudetimer.be` (JavaScript, format ESM, GNOME 51).
  Elle surveille le dossier du fichier, le relit à chaque changement, et se redessine toutes les
  60 s d'elle-même. Elle cache la barre si le fichier manque, est illisible, ou si le processus
  de son PID n'existe plus (`/proc/<pid>`) : une appli plantée ne laisse pas de barre fantôme.
- **Installation.** L'extension est copiée dans le bundle Linux. `install-desktop-entry.sh` la
  copie dans `~/.local/share/gnome-shell/extensions/` et l'active ; le RPM l'installe dans
  `/usr/share/gnome-shell/extensions/` (chaque utilisateur l'active une fois). Une déconnexion /
  reconnexion est nécessaire la première fois (Wayland).

## Approches envisagées

- **A. Extension GNOME dédiée (choisie)** : seule façon de mettre une barre dans la barre du
  haut ; aucun paquet ; coût : la liste des versions de GNOME de `metadata.json` (et parfois le
  code) est à suivre à chaque version majeure.
- **B. Icône AppIndicator** (camembert 16 px) : demande d'activer l'extension AppIndicator et un
  paquet ou du C avec une bibliothèque en plus ; l'utilisateur ne veut pas de paquet juste pour
  Linux, et une icône carrée se lit moins bien qu'une barre. Écartée.
- **Notification Android à la minute** : abandonnée par l'utilisateur (le compteur se figerait si
  Android arrête l'appli en arrière-plan).

## Laissé au constructeur

Couleurs exactes et taille de la barre dans l'extension (lisibles sur la barre sombre de GNOME) ;
nom des champs du fichier JSON.

## Tests

Dart : la barre décrite par `planSession` pour chaque état, et l'écriture / suppression du
fichier. L'extension n'a pas de tests automatiques : essai dans un GNOME imbriqué
(`gnome-shell --devkit`, paquet `mutter-devkit`) puis par l'utilisateur dans sa session.
