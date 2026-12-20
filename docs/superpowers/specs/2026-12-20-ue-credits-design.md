# Crédits ECTS sur l'UE : design court (2026-12-20)

## Intention

Pendant la préparation du plan de blocus, l'utilisateur veut voir quelles UE pèsent le plus de
crédits, pour consacrer plus de révisions à leurs examens. Seulement une information affichée :
pas d'objectif d'heures, pas de comparaison temps étudié / temps prévu (écartées par l'utilisateur).

## Approches envisagées (où afficher les crédits)

1. **Écran Cours seulement** : la ligne de l'UE montre « 5 ECTS ». **Choisie par l'utilisateur.**
2. Aussi sur chaque examen du Planning (« Thermo · 5 ECTS ») : plus pratique en planifiant, mais à
   l'étroit sur la grille du téléphone.
3. L'option 2 plus une liste des examens à venir triés par crédits : nouveau panneau à l'écran.

## Design

- **Modèle** : `UE.credits`, `int?` (null = non renseigné). JSON tolérant : absent, non numérique
  ou ≤ 0 → null ; arrondi à l'entier ; borné à 1–60 (*choix de l'assistant*). Champ `credits` écrit
  dans `toJson`. Le format de données reste en version 4 (champ facultatif ; les anciennes
  versions l'ignorent, voir « Synchro » ci-dessous).
- **Synchro** : la fusion se fait par entité (`updatedAt` le plus récent gagne) : rien à ajouter
  dans `merge.dart`, ni pour les tombstones ou `normalize()`. Un test vérifie qu'un `credits` modifié
  survit à la fusion. Un appareil resté sur une ancienne version qui modifie l'UE renverrait l'UE
  sans le champ ; tous les appareils de l'utilisateur sont mis à jour ensemble, risque accepté
  (*choix de l'assistant*).
- **Écriture** : `DataStore.setUECredits(id, int? credits)` via `_edit` (estampille `updatedAt`).
- **Interface (écran Cours)** : nouvelle entrée « Crédits… » dans le menu ⋯ de l'UE, après
  « Renommer ». Boîte de saisie numérique (chiffres seulement), pré-remplie ; vide = retirer les
  crédits. La ligne de l'UE affiche « 5 ECTS » en texte discret à côté du badge de quadri
  (*emplacement exact : choix de l'assistant*, selon ce que `_tile` permet).

- **Total par dossier** (demandé à l'approbation) : la ligne d'un dossier affiche « 30 ECTS », la
  somme des crédits des UE **affichées** sous lui (lui et ses sous-dossiers, UE non archivées et
  visibles avec le filtre de quadri en cours : avec le filtre Q1, le total des UE de Q1)
  (*choix de l'assistant*). Rien n'est affiché si le total vaut 0. Calcul pur dans `lib/core/`,
  testé.

## Hors champ

Total par quadri hors dossier, crédits sur les cours, répartition examen/labos, affichage
dans le Planning ou les Stats.
