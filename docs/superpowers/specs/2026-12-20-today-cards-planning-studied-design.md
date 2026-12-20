# Cartes du minuteur, temps étudié dans le Planning, espacement des Stats : design (2026-12-20)

Point B de `docs/superpowers/handoff-2026-12-20.md`. Appli de référence montrée par l'utilisateur :
Blocus Tracker (https://www.blocus-tracker.com/). Maquettes validées dans le compagnon visuel
(`.superpowers/brainstorm/…/content/`, non versionné) : `cards.html` (option B), `day-pile.html`,
`planning.html` (option B).

## Intention

L'utilisateur garde son appli parce qu'elle ne montre que le minuteur et l'essentiel. Mais les trois
cartes sous le minuteur (galets, série, prochain examen) disent mal **quoi faire, quand**, et ne
donnent pas assez envie de s'y mettre ; elles s'adaptent mal à la largeur. Le Planning (vue mois)
est surtout fait de cases vides. Il veut aussi **voir quels cours il a étudiés quel jour et
combien de temps**, ce qui n'existe aujourd'hui que cours par cours (⋯ → Historique).

Il étudie en blocs Pomodoro souvent interrompus ; un galet = un bloc lui donne envie de faire « un
bloc de plus » (à garder : un galet par heure a été refusé pour cette raison).

## Objectifs

1. Écran minuteur : trois cartes plus grandes et plus claires, la première répond à « quoi
   maintenant ? » (la révision prévue aujourd'hui).
2. Carte semaine : les galets d'**aujourd'hui** (petit tas), plus de bocal de 48 galets minuscules.
3. Planning : les jours passés et aujourd'hui montrent le temps étudié, par cours.
4. Stats : corriger l'espace nul entre les titres de section et leurs boutons.

## Non-objectifs / anti-objectifs

- Aucun widget en plus sur l'écran minuteur : même emplacement, trois cartes. Une page encombrée
  serait un échec même si tout fonctionne.
- Pas de galets alignés en ligne ni de galets par jour de la semaine (refusés). Pas de règle « bats
  ton meilleur jour » (proposée puis retirée par l'utilisateur).
- Pas de social, de niveaux, de mascotte, de blocage d'applis (présents dans la référence, hors
  sujet).
- Aucune donnée nouvelle stockée, rien à changer dans la synchro : tout est calculé à partir des
  séances (`Session`) et du planning (`PlanItem`) existants.
- Pas d'animation continue sur l'écran minuteur (contrainte de `CLAUDE.md`).

## Approches envisagées

Cartes (maquette `cards.html`) :
- A. Les trois mêmes cartes, plus claires (grand chiffre + une ligne d'action).
- **B. « Aujourd'hui » en tête : une carte large (révision du jour) et deux petites (semaine,
  examen). Choisie par l'utilisateur.**
- C. Galets empilés par jour de la semaine + carte du jour. Refusée (galets par jour).

Galets de la carte semaine (maquettes `week-card.html`, `day-pile.html`) : petit bocal, anneau,
tas, barre sans galets ; l'utilisateur a choisi **le tas**, limité aux galets d'aujourd'hui.

Planning (maquette `planning.html`) :
- A. Lignes « étudié » sous le plan, total près de la date.
- **B. Les révisions se remplissent de la couleur du cours, lignes pour les cours non prévus,
  total en coin, fond un peu plus clair les jours chargés. Choisie par l'utilisateur.**
- C. Barre de couleurs en bas de chaque jour.

Où montrer « quoi, quand, combien » : dans le Planning (choisi) plutôt qu'une liste « séances du
jour » sur l'écran minuteur (encombrement) ou un journal dans les Stats (loin du plan).

Construction : une seule voie raisonnable. Calculs purs et testés dans `lib/core/`, dessin dans
`lib/ui/`, comme le reste de l'appli.

## Design

### 1. Calculs (`lib/core/`, sans Flutter, testés)

Toutes les fonctions prennent les séances de travail déjà filtrées par cours visibles
(`workSessions(data, courseIds: c.visibleIds)`), comme `weeklyPebbles` aujourd'hui.

**Temps par cours et par jour** : `Map<String, int> secondsByCourseOn(sessions, dateKey)` (id de
cours → secondes de travail ce jour-là). Les pauses ne comptent jamais (seulement
`SessionKind.work`).

**Galets du jour** (nouveau, à côté de `weeklyPebbles` dans `motivation.dart`) :
- `done` : galets gagnés aujourd'hui = galets de la semaine maintenant − galets de la semaine
  calculés sans les séances d'aujourd'hui (même règle « blocs complets par cours sur la semaine »
  que `weeklyPebbles`, pour que la semaine et le jour ne se contredisent jamais) (*choix de
  l'assistant*). Le lundi, « sans aujourd'hui » = 0. Les couleurs : les cours des galets ajoutés.
- `toPace` : blocs encore à faire aujourd'hui pour rester dans le rythme = `blocksToStayOnPace`
  existant.
- `cap` = `ceil(1,3 × objectif hebdo en blocs / 7)` (objectif 20 h, blocs de 25 min → 48 blocs →
  9). Décidé par l'utilisateur.
- Galets en pointillés affichés : `dashed = min(toPace, max(0, cap − done))`. Si `dashed == 0`
  (dans le rythme, ou plafond atteint), **un** galet en pointillés « Un de plus ? » reste au sommet.
- Le texte garde le vrai nombre : « Encore 12 blocs pour tenir tes 20 h » même si le tas n'en
  dessine que 9.

**Révision du jour** (carte large) : parmi les révisions d'aujourd'hui (pas les examens), dans
l'ordre de `plansOn`, la première non cochée qui a reçu du temps aujourd'hui, sinon la première non
cochée (relecture finale) ; s'il n'y en a pas, la dernière cochée (affichée
faite). Nombre d'autres révisions du jour pour « +N » (*choix de l'assistant*).

**Remplissage des révisions** (Planning et carte du jour) : pour un jour et un cours, le temps
étudié ce jour-là sur ce cours est réparti sur les révisions de ce cours ce jour-là
(*choix de l'assistant*) :
- d'abord les révisions **non cochées** avec estimation, dans l'ordre d'affichage, chacune jusqu'à
  son estimation ;
- puis, s'il reste du temps, la première révision **non cochée sans estimation** le prend en
  entier (corrigé à la relecture finale : sinon une révision cochée estimée prenait le temps et la
  carte du jour affichait « 0 min faites ») ;
- sinon les révisions cochées avec estimation, de la même façon ;
- le surplus va à la dernière révision servie (de préférence une non cochée) ;
- les parts additionnent toujours exactement le temps du cours ce jour-là (jamais compté deux
  fois), donc les libellés des puces s'additionnent au total du coin.
Une révision sans estimation affiche son temps sans barre de remplissage. Le temps sur des cours sans révision ce jour-là donne des lignes
« cours non prévus ». Résultat pur : par jour, `List<(PlanItem, int seconds)>` + `List<(courseId,
int seconds)>` + total.

**Teinte du jour** : niveau tiré de `heatLevel(minutes)` existant (mêmes seuils que la carte de
chaleur des Stats).

### 2. Écran minuteur (`widgets/motivation_cards.dart`, `layout.dart`)

Disposition B, même emplacement qu'aujourd'hui. **Hauteur des cartes variable** (décidé par
l'utilisateur) : 112 dp comme aujourd'hui (elles tiennent bien dans la fenêtre par défaut), et
elles grandissent jusqu'à **150 dp** quand la fenêtre est plus haute. Règle : la hauteur en plus
n'est donnée aux cartes qu'une fois le disque à sa taille maximale (`kDiscMax` = 420) ;
`cartes = 112 + clamp(hauteur restante, 0, 38)`. Les seuils actuels de `timerLayoutFor` (quand
afficher les cartes, `kDiscMinWithCards`) restent calculés avec la rangée de 128 : rien ne change
dans les petites fenêtres, en particulier avec 3 repères ouverts. `TimerLayout` gagne un champ
`cardsHeight` (hauteur de la rangée, marge comprise). À 112 dp, le contenu doit tenir : sous
130 dp, les petites étiquettes en capitales (« AUJOURD'HUI », « PROCHAIN EXAMEN ») disparaissent
et la ligne secondaire de la carte du jour aussi si nécessaire (*choix de l'assistant*).
Largeurs : carte du jour `flex` 1,6, semaine et examen 1 et 1 (*choix de l'assistant*, comme la
maquette). Le texte prend la largeur disponible (plus de largeur fixe qui coupe « 15 galets
sur… » trop tôt) ; `maxLines` + ellipse seulement en dernier recours.

**Carte du jour** (large, en premier) :
- Avec une révision prévue : étiquette « AUJOURD'HUI », titre de la révision précédé de la
  pastille du cours, ligne « Cours · prévu 6 h », barre de remplissage (temps de ce cours
  aujourd'hui / estimation, même calcul que le Planning), ligne « 1 h 10 faites » + « minimum du
  jour atteint ✓ » quand la série du jour est acquise, « +1 » s'il y a d'autres révisions.
  Bouton ▶ : sélectionne le cours (comme le ▶ de la carte examen aujourd'hui ; désactivé pendant
  une session, `c.busy`). Révision cochée : titre barré, ▶ toujours là.
- Sans révision prévue : « Rien de prévu aujourd'hui », le temps étudié aujourd'hui par cours
  (« ● Signals 1 h 10 », au plus 2 lignes puis « +N »), et un bouton « Planifier » qui ouvre la
  boîte « nouvelle révision » du Planning pour aujourd'hui (validé par l'utilisateur pour éviter
  de dupliquer la carte examen).

**Carte semaine** : le tas de galets du jour (dessiné en `CustomPaint`, comme `_JarPainter` :
rangées qui rétrécissent vers le haut, légère rotation déterministe ; les galets diminuent si le
tas est grand, jamais sous ~60 % de leur taille), puis « 3 galets » en titre, « Encore 2 blocs
pour tenir tes 20 h » ou « Dans le rythme. Un de plus ? », et une ligne « Semaine : 23 sur 48 ·
🔥 6 j » (série actuelle ; l'emoji est indicatif, une icône peut le remplacer). Les 7 points de la
série disparaissent (*choix de l'assistant* : la série tient en un chiffre ; le détail reste dans
les Stats).

**Carte examen** : étiquette « PROCHAIN EXAMEN », grand nombre de jours (« 15 jours », « demain »,
« aujourd'hui »), nom de l'examen avec la pastille du cours, barre temps révisé / prévu
(`ExamProgress` existant). Le ▶ actuel passe sur la carte du jour quand une révision est prévue ;
sans révision, la carte examen garde son ▶ (*choix de l'assistant*). Absente s'il n'y a pas
d'examen : les deux autres cartes se partagent la place.

**Téléphone** : liste horizontale comme aujourd'hui, dans l'ordre jour, semaine, examen ; hauteur
fixe de 100 dp comme aujourd'hui (*choix de l'assistant*), donc en version compacte (sans
étiquettes en capitales).

### 2 bis. Place gagnée autour du disque (`layout.dart`, `screens/timer_screen.dart`)

Validé par l'utilisateur après la remarque sur l'espace vide sous la barre du haut :
- **Marge du disque** : la bague n'occupe qu'environ 88 % de la boîte carrée du disque (rayon
  178 + trait 7 sur 210, à l'échelle 420). La mise en page ne réserve plus que la hauteur utile,
  `discSize × kDiscFootprint` avec `kDiscFootprint = 376 / 420` (bague + 3 dp de chaque côté) ; le
  disque est dessiné à sa taille dans cet espace, la marge déborde sans rien recouvrir (les
  « planètes » à ±45° et l'ombre restent dans la zone). Le disque est donc plus grand pour la même
  fenêtre. Les seuils (`kDiscMinWithCards`, `kDiscMin`, `kDiscMax`) restent exprimés en taille de
  disque ; un disque un peu plus petit qu'aujourd'hui dans le pire cas (≈ 6 dp) est accepté.
- **Ligne vide des repères** : sans cours choisi, la ligne « + repère » n'est plus réservée sous
  l'en-tête (elle était vide). Le disque change déjà de taille selon le nombre de repères ; il
  change aussi quand on choisit un cours. La phrase « Choisis un cours dans la liste pour
  commencer » (dans l'en-tête) ne bouge pas.
- La place gagnée va d'abord au disque (jusqu'à 420), puis aux cartes (jusqu'à 150), selon la règle
  de la section 2.

### 3. Planning (`screens/planning_screen.dart`)

Vue mois au bureau, pour les jours **passés et aujourd'hui** (les jours futurs ne changent pas) :
- Une révision prévue se remplit de la couleur de son cours (fond de la puce, opacité ~0,3) selon
  le remplissage calculé ; son libellé devient « Titre · 3 h 10 / 6 h ». Sans estimation :
  « Titre · 3 h 10 ». Cochée : barrée comme aujourd'hui.
- Sous les puces, une ligne par cours étudié sans révision ce jour-là : pastille, nom court du
  cours, temps aligné à droite. La limite actuelle (3 éléments puis « +N autres ») compte les puces
  et ces lignes ensemble.
- Le total du jour en coin, à droite du numéro, en police de titre (« 2 h », « 30 min »).
- Fond de la case selon le niveau de `heatLevel` (aucun temps = fond actuel ; 3 niveaux plus
  clairs, couleurs dans `GaletColors`, pas de hex hors de `theme.dart`).
- Le glisser-déposer, la mise en évidence d'un examen (`_dimmed`) et les clics restent tels quels.

Vue semaine : sous les cartes du jour, les mêmes lignes « cours non prévus » et le total du jour ;
les cartes de révision affichent le même remplissage (*choix de l'assistant*).

Téléphone (vue mois compacte) : les cases restent telles quelles ; la liste du jour choisi sous le
calendrier reçoit le remplissage des révisions, les lignes de cours étudiés et le total
(*choix de l'assistant*).

### 4. Stats (`screens/stats_screen.dart`)

Le `Wrap` du titre de section n'a pas de largeur imposée, donc `WrapAlignment.spaceBetween` ne sert
à rien et le bouton colle au titre. Lui donner toute la largeur (par exemple `SizedBox(width:
double.infinity)` autour, ou une `Row` avec `Spacer` qui passe sur deux lignes en dessous d'une
largeur), et garder un espace minimal de 12 dp entre titre et bouton quand ils sont sur la même
ligne. Concerne « Temps par cours », « Minutes étudiées par jour », « Détail mensuel » et « Temps
par blocus ».

## Laissé au constructeur

Tailles exactes des polices, marges internes, couleurs précises des niveaux de teinte (dans
`GaletColors`), forme exacte du tas tant qu'il reste lisible, découpage en commits. Tests : calculs
de `lib/core` (galets du jour avec plafond, remplissage avec deux révisions du même cours, révision
sans estimation, lundi, séances d'autres semaines ignorées), `timerLayoutFor` avec la nouvelle
hauteur, tests de widgets des cartes (avec et sans révision, sans examen) et d'une case du Planning.
