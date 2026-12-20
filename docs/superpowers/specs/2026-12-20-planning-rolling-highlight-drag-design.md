# Planning : vue glissante, mise en évidence d'un examen, glisser-déposer — design court (2026-12-20)

## Intention

Planifier d'avance sans perdre de place : voir toujours la semaine passée et les trois à venir
(pas les semaines écoulées du mois), retrouver d'un coup d'œil les révisions préparant un examen,
et réorganiser ses révisions en les déplaçant à la main.

## Décisions (validées par l'utilisateur)

### Vue « Mois » : fenêtre glissante + mois complets

- Par défaut : 5 lignes, du lundi de la semaine passée au dimanche de la 3ᵉ semaine suivante
  (aujourd'hui dimanche 20/12/2026 → 7 déc. – 10 janv.). Fonction pure `rollingWeeks(today)` dans
  `lib/core/planning.dart`.
- Flèches depuis la vue glissante : › ouvre le mois complet suivant (janvier), ‹ le mois complet
  courant (décembre) ; ensuite un mois par clic. « Aujourd'hui » est le seul retour à la vue
  glissante.
- Titre : « 7 déc. – 10 janv. » en vue glissante, « Janvier 2027 » en mois complet.
- Téléphone (grille compacte à pastilles + liste du jour) : même règle ; jour choisi par défaut :
  aujourd'hui en vue glissante.
- Vue « Semaine » : inchangée.

### Mise en évidence d'un examen

- Toucher un examen active la mise en évidence de son **cours** : les révisions de ce cours gardent
  leur couleur avec un contour, tout le reste s'estompe, l'examen reste marqué. Retoucher l'examen
  (ou toucher un autre examen : bascule sur celui-ci) ou une case vide (hors création) désactive.
- Choix du constructeur : toucher une case vide pendant la mise en évidence la désactive seulement
  (ne crée pas de révision) ; sans mise en évidence, le comportement actuel (créer) reste.
- Édition d'un examen : appui long ou clic droit (comme les révisions).
- Vaut dans les trois vues (mois, compacte, semaine).

### Glisser-déposer (révisions seulement)

- Bureau : glisser à la souris (`Draggable`) ; clic droit = édition.
- Téléphone : appui long soulève la révision (`LongPressDraggable`) ; déposée sur un autre jour,
  elle y est déplacée ; relâchée sur son propre jour ou hors cible, l'édition s'ouvre (comme
  l'appui long d'aujourd'hui).
- La case survolée s'éclaire pendant le glissement.
- Déplacement : `DataStore.movePlan(id, date)` (passe par `_edit` → `updatedAt`, synchronisé et
  fusionné comme toute modification ; ne touche à rien d'autre).
- Les examens ne se déplacent pas (gérés par l'import ECAM).

## Approches

Une seule raisonnable : `Draggable` / `LongPressDraggable` / `DragTarget` de Flutter, sans paquet.
Un geste maison (pointeurs bruts) n'apporterait rien ; un paquet de calendrier remplacerait des vues
existantes qui conviennent.

## Hors champ

Nouveau champ de donnée, lien révision ↔ examen précis, déplacement d'examens.

## Contraintes

Pas de couleur hexadécimale hors `theme.dart` ; chaînes en français ; pas d'animation continue.
