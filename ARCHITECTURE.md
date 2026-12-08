Atlas SQL, Lexis+ &
wdlexis+ - l'atelier du langage Lexis+<br/>
© 2026 Jean‑Marc "jihem"Quéré, sonaliwan.fr<br/>
SIRET 13033319800013<br/>
Distribué sous licence CC BY‑NC‑SA 4.0.<br/>

Les utilisations commerciales ne sont pas couvertes par cette licence.<br/>
Pour obtenir une autorisation d'utilisation commerciale,<br/>
contactez l'auteur : metalab (at) sonaliwan.fr.<br/>

[![](atlassql.png)]()

# Atlas SQL — architecture

## 1. Vue d'ensemble

```
            +------------------------ Interface (wdgui) -------------------------+
            | explorateur · fil d'Ariane · 15 vues · éditeur · propriétés · file |
            +---------------^-------------------------------+--------------------+
                 vues lisent| (SQL)                commandes| (travaux)
            +---------------+---------------+  +------------v-------------------+
            |   Modèle : entrepôt DuckDB    |<-+ Contrôleur : file + 3..10      |
            |   <projet>/atlas.duckdb       |  | agents (sessions DuckDB)       |
            +---------------^---------------+  +------------+-------------------+
                            | écrit                         | exécute
            +---------------+-------------------------------v--------------------+
            | Services / moteurs : extraction, analyse T-SQL, résolution,        |
            | dictionnaire, types, duplications, performances, patrimoine,       |
            | refactoring, interception, assistant                               |
            +---------------^----------------------------------------------------+
                            | ATTACH (TYPE mssql, READ_ONLY) · odbc_query · fichiers .sql
                    SQL Server (n serveurs, n bases)
```

Principes :

- **Tout est local.** Les métadonnées extraites, les résultats d'analyse, la file, le journal,
  les favoris et les espaces de travail vivent dans une seule base DuckDB par projet. Les
  vues ne font que des requêtes SQL sur cette base, elles n'appellent jamais SQL Server.
- **Extraire une fois, analyser hors ligne.** Les serveurs ne sont interrogés que par les
  travaux d'extraction, en lecture seule, avec une limite de concurrence par serveur.
- **Ensembliste.** Les traitements lourds (tokenisation, résolution, duplication, métriques)
  sont écrits en SQL DuckDB. Lexis orchestre et ne boucle pas sur des caractères.

## 2. Organisation des modules (fichiers `.prg`)

| Module | Rôle (MVC) | Contenu principal |
|---|---|---|
| `principal.prg` | Vue + amorçage | fenêtre, menus, barre d'outils, explorateur, fil d'Ariane, navigation (historique, favoris), recherche, fiche des propriétés |
| `vues.prg` | Vues | accueil, carte, dépendances, dictionnaire, types, flux, doublons, SQL dynamique, perfs, patrimoine, constats |
| `editeur.prg` | Vue + service | éditeur T-SQL, synoptique, arbre, analyse en direct, débogueur symbolique, refactoring |
| `ssms.prg` | Vue + service | fonctions SSMS de l'éditeur : base de travail, analyse de syntaxe, plan d'exécution estimé graphique, commenter, casse, rechercher / remplacer, scripts de l'objet, hiérarchie d'appels, références, IntelliSense des alias |
| `modele_visuel.prg` | Moteur | AtlasSQL.AST / Parser : modèle visuel d'un script (arbre de nœuds), analyse T-SQL → modèle, génération modèle → T-SQL, sources et cibles d'une requête |
| `concepteur.prg` | Vue + contrôleur | AtlasSQL.VisualDesigner / Workflow / Pipeline / BusinessDesigner : palette, diagramme SQL, vue métier, T-SQL, propriétés, synchronisation |
| `interception.prg` | Vue + service | capture XE, import, simulation, rejeu, export des appels |
| `assistant.prg` | Service | moteur de questions-réponses (règles et entrepôt), modèle GGUF local ou API compatible OpenAI |
| `menus.prg` | Contrôleur | menus, exports CSV et Markdown, projets, espaces de travail, aide |
| `agents.prg` | Contrôleur | file d'attente, dépendances entre travaux, ordonnanceur, agents, panneau de suivi |
| `sources.prg` | Service | connexions, secrets, extraction T-SQL, normalisation, planification d'une campagne |
| `sqlanalyse.prg` | Moteur | lexer (regex DuckDB), découpage en instructions, AST, références, variables, SQL dynamique, jointures, règles, constats |
| `dependances.prg` | Moteur | résolution des noms (serveurs liés, synonymes, OPENQUERY, FK, déclencheurs), relations, impact transitif, flux |
| `analyses.prg` | Moteurs | dictionnaire intelligent, types métier, duplications, performances, patrimoine |
| `entrepot.prg` | Modèle | schéma DuckDB, accès (`RQ`, `RV`, `INSERER_LIGNES`), réglages, utilitaires de présentation |
| `demo.prg` | Données | système d'information simulé (3 serveurs, 4 bases, environ 40 modules, jobs, statistiques, captures) |
| `regles.prg` | Moteur + vue | catalogue de 114 règles (portée, catégorie, versions), détections étendues par instruction et par module, règles de conception sur le schéma (travail `conception`), vue *Règles* |
| `estimation.prg` | Moteur | statistiques des tables (entrepôt + indications), sélectivité, cardinalités, chemins d'accès (seek, lookup, point de bascule, scan), jointures, regroupements, coûts ; collecte des entropies (travail `collecte`) ; boîte des indications |
| `tsqlmoteur.prg` | Moteur | compilation des instructions en programme à sauts ; évaluateur d'expressions T-SQL (Pratt, logique à trois valeurs, valeurs symboliques, conversions, ~120 fonctions) |
| `debogueur.prg` | Moteur | session de débogage : cadres d'appel, exécution de chaque instruction, erreurs et TRY/CATCH, transactions, curseurs, tables temporaires, EXEC et SQL dynamique, instantanés |
| `debogueur_ui.prg` | Vue | onglet Débogueur : commandes, grille d'état modifiable, volumétrie, indications, historique (rejeu), sortie, pile, scénarios |
| `scenarios.prg` | Moteur | énumération des chemins, coût par chemin, classement, valeurs d'exemple |
| `instrumentation.prg` | Service | génération de la procédure temporaire instrumentée, exécution (travail `debogage`), pilotage et lecture de la trace |
| `bibliotheque.prg` | Vue + données | lecture de `bibliotheque.md` (+ `bibliotheque_perso.md`), recherche, insertion dans l'éditeur |
| `dispositions.prg` | Contrôleur | registre des outils, zones, fenêtres indépendantes, dispositions nommées et prédéfinies |
| `activite.prg` | Service + vue | charge du serveur (DMV ou simulation), disponibilité des objets, mode connecté / hors connexion, vue *Administration* |
| `historique.prg` | Service + vue | journal des actions (annuler / rétablir), versions du code |
| `notes.prg` | Service + vue | notes Markdown contextuelles et arbre global |

## 3. Modèle de données (DuckDB)

### 3.1 Zone d'extraction (`ext_*`) : le brut, par source

| Table | Contenu |
|---|---|
| `sources` | serveurs déclarés : genre, hôte, base, authentification, options, limite, dernière analyse |
| `ext_objets` | tables, vues, procédures, fonctions, déclencheurs, synonymes, séquences, types, serveurs liés, contraintes, index ; définition et taille |
| `ext_colonnes` | colonnes : type, longueur, nullabilité, identité, calcul, défaut, PK, FK |
| `ext_dependances` | dépendances déclarées par SQL Server (`sys.sql_expression_dependencies`) |
| `ext_stats` | statistiques d'exécution (`sys.dm_exec_*_stats`) et plans XML |
| `ext_index_manquants` | DMV des index manquants |
| `ext_jobs` | jobs SQL Agent, étapes, commandes, horaires, durées |
| `ext_profils` | profilage des colonnes (distincts, nuls, exemples) |

### 3.2 Référentiel normalisé

| Table | Contenu |
|---|---|
| `objets` | un objet par ligne : id, clé `serveur.base.schéma.nom`, genre, parent, définition, volumétrie |
| `colonnes` | colonnes enrichies du profilage |
| `refs_brutes` | références trouvées dans le code (1 à 4 parties, nature, ligne, SQL) avant résolution |
| `dependances` | graphe orienté résolu : de → vers, nature (SELECT, INSERT, UPDATE, DELETE, MERGE, EXEC, APPEL, FK, DECLENCHEUR, SYNONYME…), inter-base, inter-serveur, fréquence, volume moyen et maximal, complexité |
| `instructions` | instructions de chaque module : lignes, genre, phase, profondeur, texte normalisé, empreinte, tables |
| `ast` | arbre syntaxique simplifié (blocs, contrôles, requêtes) |
| `variables` | paramètres, variables, tables temporaires, variables tables, curseurs, CTE |
| `sql_dynamique`, `dyn_variantes` | SQL dynamique reconstitué et historique de ses variantes |
| `jointures`, `regles` | jointures et règles de gestion (CASE, IF, contrôles) normalisées |
| `stats_requetes`, `index_manquants` | performances rattachées aux objets |
| `diagnostics` | constats de tous les moteurs : module, règle, niveau, message, suggestion, correctif, ligne |
| `dico_tables`, `dico_colonnes` | dictionnaire intelligent : objet métier, famille, nature, sensibilité, RGPD, descriptions |
| `types_metier` | types métier déduits et variantes de types SQL |
| `duplications` | groupes de doublons : genre, similarité, extrait, proposition |
| `metriques` | patrimoine : lignes, complexité, couplage entrant et sortant, cohésion, dette, maintenabilité, réutilisation, classe, score |
| `captures` | appels interceptés : texte, paramètres JSON, durée, lignes, application |
| `indications` | volumes saisis par l'utilisateur (lignes d'une table, distincts ou sélectivité d'une colonne, itérations d'une boucle), prioritaires sur l'entrepôt |
| `entropies` | lignes, distincts et entropie par colonne (histogrammes `sys.dm_db_stats_histogram` en mode connecté, profilage sinon) |
| `notes` | notes Markdown : clé de l'élément (serveur, base, schéma, objet, ligne, script), texte, dates |
| `actions` | journal des actions : genre, libellé, état avant / après (JSON), annulée |
| `versions_code` | versions successives du code édité (clé de l'objet ou du script) |
| `activite`, `activite_verrous` | mesures de charge par serveur et verrous des objets consultés |

### 3.3 Fonctionnement de l'atelier

| Table | Contenu |
|---|---|
| `travaux` | historique de la file : genre, cible, priorité, état, agent, dates, durée, message |
| `journal` | événements |
| `favoris`, `espaces` | navigation et espaces de travail |
| `meta` | indicateurs globaux (version du schéma, % de duplication, dette totale) |

## 4. File d'attente et agents (contrôleur)

- Un **travail** contient : `genre`, `libelle`, `cible`, `source_id`, `serveur`, `priorite`,
  `apres` (dépendances) et des paramètres. `AJOUTER_TRAVAIL` le place dans la file en mémoire
  (`file.travaux`) et le journalise dans `travaux`.
- `PLANIFIER` construit le graphe d'une campagne :
  - inventaire → extractions → normalisation ;
  - normalisation → lots d'analyse → résolution ;
  - dictionnaire → types ;
  - résolution → duplications et performances ;
  - tout le reste → patrimoine.
- `DISPATCHER` est une minuterie de 300 ms. Elle démarre les agents (au plus `reglages.agents`),
  détecte la fin d'un lot et rafraîchit le panneau.
- `PRENDRE_TRAVAIL` choisit le travail prêt de plus haute priorité, à condition que le serveur
  ciblé ait moins de `reglages.parserveur` travaux en cours.
- Chaque agent est un fil (`AGENT_FIL`) avec sa propre `sessionsql()`. Les requêtes DuckDB
  libèrent le verrou de l'interpréteur, donc les agents travaillent réellement en parallèle.
- `PROGRES(t, p, msg)` publie l'avancement et lève une erreur si le travail a été annulé.
  `interromprebase` coupe une requête en cours.
- Genres de travaux : `inventaire`, `extraction`, `normalisation`, `analyse`, `resolution`,
  `dictionnaire`, `types`, `duplications`, `performances`, `patrimoine`, `profilage`,
  `captures`, `rejeu`.

## 5. Services et moteurs

### 5.1 Extraction (`sources.prg`)

- `ATTACHER` attache une source (mssql : `ATTACH '<chaîne>' AS srcN (TYPE mssql, READ_ONLY)` ;
  ODBC : `odbc_query`).
- `TSQL(genre)` donne les requêtes catalogue paramétrées par base (`{B}`).
- `EXTRAIRE` exécute la requête, puis insère le résultat en masse avec
  `insert … by name select unnest(from_json(?, …))`.
- `NORMALISER` transforme `ext_*` en référentiel (objets, colonnes, jobs rattachés à la base de
  leurs étapes, statistiques, index manquants) et découpe le code en lots d'analyse.

### 5.2 Analyse T-SQL (`sqlanalyse.prg`)

| Fonction | Rôle |
|---|---|
| `SQL_JETONS(s, texte)` | lexer par expression régulière DuckDB : chaînes, identifiants, variables, mots-clés, nombres, opérateurs, avec n° de ligne |
| `INSTRUCTIONS(toks)` | découpage en instructions (règles de continuation T-SQL, BEGIN/END, IF/ELSE, TRY/CATCH) |
| `ANALYSER_JETONS(toks, ctx)` → `R` | `instructions`, `ast`, `refs`, `vars`, `dyn`, `jointures`, `regles`, `diag`, `complexite`, `params`, `phases` |
| `REFERENCES_INSTR` | noms à 1 à 4 parties, alias, OPENQUERY et OPENROWSET, fonctions, tables temporaires, INSERTED/DELETED |
| `AFFECTATIONS`, `DYNAMIQUE_EXEC` | reconstitution du SQL dynamique (concaténations, `sp_executesql`, paramètres) |
| `PHASE_INSTR` | phases logiques : Initialisation, Déclarations, Contrôles, Chargement, Transformation, Écriture, Nettoyage, Retour |
| `CONSTATS` | SELECT *, UPDATE/DELETE sans WHERE, fonction sur colonne filtrée, LIKE '%…', NOT IN, NOLOCK, @@IDENTITY, GOTO, curseurs, injection, transaction sans TRY, WAITFOR, ROWCOUNT, boucles |
| `FORMATER_SQL` | mise en forme |

Le même moteur sert à l'analyse en masse (lots, agents) et à l'éditeur (analyse différée à
chaque frappe).

### 5.3 Dépendances et cartographie (`dependances.prg`, `vues.prg`)

- `RESOUDRE` résout en SQL. Il tient compte du contexte serveur, base et schéma, des serveurs
  liés vers leur cible, des synonymes (relation directe plus « via synonyme »), d'OPENQUERY, des
  FK, des déclencheurs et des dépendances du catalogue. Il calcule fréquence et volumes à partir
  des statistiques. Les noms non résolus deviennent des constats.
- `RELATIONS(id, sens, question)` répond à qui lit, qui écrit, qui supprime, qui met à jour et
  qui appelle. `IMPACT_TRANSITIF` utilise une CTE récursive. `IMPACT_COLONNE` et `FLUX` donnent
  les chaînes table → traitement → table.
- La cartographie a cinq niveaux : global (serveurs et liens inter-serveurs), serveur (bases),
  base (schémas), schéma (objets) et objet. Elle offre zoom, ajustement, disposition automatique,
  recentrage, historique et fenêtre détachable.
- **Vue objet** : voisinage orienté sur 1, 2, 4 niveaux ou tous, en entrants (ce qui utilise
  l'objet), sortants (ce qu'il utilise) ou les deux. Une seule requête récursive parcourt l'amont
  et l'aval séparément, à travers les genres affichés, et se limite aux `carto_max` objets les plus
  proches (réglage, 2 500 par défaut).
- **Isoler** : sur toutes les vues, n'affiche que le voisinage de l'élément sélectionné (mêmes
  niveaux et sens), calculé dans le diagramme lui-même (`d:filtrer`) ; double-clic : isoler un
  autre élément.
- **Grands graphes** : nœuds et liens sont préparés en Lexis puis envoyés en deux appels
  (`d:noeuds(liste)`, `d:liens(liste)`), sans dessin intermédiaire (`d:suspendre`) ; les colonnes
  des tables sont lues en une requête, et omises au-delà de 300 objets. Le diagramme ne dessine
  que ce qui est visible et simplifie le dessin à faible zoom.
- **Positions** : un nœud déplacé à la souris garde sa place dans cette vue (table
  `carto_positions`, clé de vue : niveau, objet, niveaux, sens, genres) ; « Disposer » les oublie.
- **Fenêtre** : le contenu de l'onglet Carte part dans sa propre fenêtre (second écran) et y reste
  actif ; il suit l'objet courant ; fermer la fenêtre le ramène.

### 5.4 Dictionnaire intelligent et types métier (`analyses.prg`)

- Le dictionnaire s'appuie sur un **glossaire** (abréviations → mots, familles, sensibilités),
  surchargeable par `<projet>/glossaire.json`. Les noms sont découpés en mots (`MOTS_NOM`) pour
  en déduire l'objet métier, la famille, la nature (référentiel, transactionnelle, historique,
  temporaire, technique, archive), la sensibilité et la catégorie RGPD.
- Les types métier regroupent les colonnes par concept normalisé (`CODE_CLI`, `CLI_CODE`… →
  `TYPE_CODE_CLIENT`) et signalent les types SQL divergents.

### 5.5 Duplications, performances, patrimoine (`analyses.prg`)

- **Duplications** : empreintes identiques, similarité de Jaccard sur trigrammes de jetons,
  jointures et règles répétées. Pour chaque groupe, une proposition de mutualisation.
- **Performances** : balayages, jointures coûteuses (opérateurs du plan), index manquants avec
  `CREATE INDEX`, jointures sans index. Les constats de l'analyse sont reclassés.
- **Patrimoine** : complexité cyclomatique, couplage (entrant et sortant), cohésion, dette (en
  minutes), maintenabilité de 0 à 100, réutilisation, score de risque. Classes : *Critique*,
  *Sensible*, *Obsolète*, *Inutilisé*, *À refactoriser*.

### 5.5 bis Concepteur visuel bidirectionnel (`modele_visuel.prg`, `concepteur.prg`)

- **Une seule référence : le code.** `MV_ANALYSER(texte)` réutilise le découpage en
  instructions de l'analyseur (`JETONS_TEXTE`, `INSTRUCTIONS`) et construit l'arbre : blocs
  BEGIN … END, IF / ELSE (une chaîne ELSE IF devient un nœud CASE), WHILE, TRY / CATCH, boucle
  sur curseur (DECLARE + OPEN + FETCH + WHILE @@FETCH_STATUS + CLOSE + DEALLOCATE → un nœud
  CURSOR, ou FOREACH s'il est FAST_FORWARD), requêtes découpées en clauses au niveau 0
  (parenthèses et CASE … END compris), en-tête de procédure (paramètres, options).
  `MV_GENERER(M)` réécrit le T-SQL. Le diagramme et le panneau de propriétés modifient le
  modèle, qui est régénéré **puis relu** : diagramme, vue métier et code restent l'image exacte
  les uns des autres. Les chemins (`corps.3/alors.1`) gardent la sélection d'une relecture à
  l'autre. Un nouveau nœud de la palette est écrit en T-SQL puis relu : il n'y a qu'un analyseur.
- **Vues** : `ui.diagramme` pour le Workflow (couches de haut en bas, retours de boucle tracés
  après la disposition), le Pipeline (de gauche à droite) et la vue métier ; objets métier tirés
  de `dico_tables.objet_metier`, conditions de jointure de `colonnes.fk_vers`, puis des colonnes
  de même nom.
- **Synchronisation avec l'éditeur** : `ANALYSE_EDITEUR` appelle `CV_EDITEUR_MODIFIE` ; le
  concepteur lié réécrit le document de l'éditeur après chacune de ses modifications.
- **Plan d'exécution graphique** (`ssms.prg`) : `ESTIMER_INSTRUCTION` (estimation.prg) fournit
  accès, jointures et étapes ; chaque opérateur devient un nœud avec ses lignes, ses pages et
  sa part du coût.

### 5.6 Éditeur, débogueur, refactoring (`editeur.prg`, `debogueur*.prg`, `tsqlmoteur.prg`, `estimation.prg`, `scenarios.prg`, `instrumentation.prg`)

- **Éditeur** : coloration T-SQL, complétion des noms de l'entrepôt, diagnostics soulignés,
  extraits, mise en forme, renommage, aller à la définition (F12), exécution en lecture seule
  sur la source. Le **synoptique** (diagramme des phases) et l'**arbre** sont synchronisés avec
  le curseur.
- **Marges** : `ed:marques` (natif, `codeeditor.nim`) affiche les constats selon la portée de
  leur règle (structure, ligne, externe), les notes et les volumes estimés du débogueur ;
  `ed:surlignes` surligne le chemin d'un scénario. Le diagramme de structure SQL (`sqlCsd`)
  est calculé par l'éditeur natif.
- **Débogueur** : les instructions brutes de l'analyseur (`R.brutes`) sont compilées en un
  **programme linéaire** (étapes INSTR, SI, TANTQUE, SAUT, ESSAI, FINESSAI, CAPTURE,
  FINCAPTURE, RETOUR) : définir l'instruction suivante revient à changer le compteur de
  programme du cadre courant. Avant chaque pas, un **instantané JSON** de l'état mutable (cadres,
  variables, tables temporaires, curseurs, compteurs système, gestionnaires d'erreur, cumuls)
  est empilé : pas arrière, retour à un pas de l'historique et inversion d'une décision
  restaurent un instantané. L'évaluateur (Pratt) applique les priorités, la logique à trois
  valeurs, la priorité des types et les conversions de SQL Server ; les valeurs issues des
  tables sont des **symboles** `{sym, est}`. Chaque instruction de données passe par
  `ESTIMER_INSTRUCTION` (estimation.prg), qui reproduit le raisonnement de l'optimiseur :
  sélectivités (1/distincts, 2^-entropie, intervalles 30 %, BETWEEN 9 %, LIKE préfixe, IS NULL
  d'après les nuls), combinaison par indépendance (avant 2014) ou *exponential backoff* (CE 120+),
  choix de l'index (colonnes de tête SARGables, couverture, point de bascule des Key Lookup),
  cardinalité des équi-jointures, algorithme probable (Nested Loops / Hash Match), GROUP BY,
  DISTINCT, TOP, tris, écritures (structures à maintenir, escalade de verrous).
- **Scénarios** : parcours en profondeur du programme (IF : 2 branches ; WHILE : 0 ou k
  itérations, k = lignes du curseur ; TRY : sans erreur ou erreur → CATCH), coût cumulé avec
  multiplicateur de boucle, procédures appelées comptées par leur chemin le plus coûteux ;
  300 chemins au plus. Les valeurs d'exemple sont déduites des conditions atomiques sur les
  paramètres (`@p = 'X'`, `@p IS NULL`, `@p > 10`, IN, LIKE).
- **Mode instrumenté** : `DIN_GENERER` reproduit la structure (BEGIN/END, IF/ELSE entourés de
  BEGIN … END, WHILE avec trace à chaque itération, TRY/CATCH) et insère avant chaque instruction
  la trace, l'attente de l'ordre (`WAITFOR DELAY` borné par un délai) et l'application des
  valeurs modifiées ; `@@ROWCOUNT`/`@@ERROR` sont capturés après chaque instruction et les
  lectures du code d'origine remplacées. Le script crée une procédure temporaire de session
  (`#atlas_<nom>`, et des procédures appelées) via `EXEC(N'CREATE PROCEDURE …')`, l'exécute
  dans un travail `debogage` (`mssql_exec`) et la supprime ; l'interface lit la trace par
  `mssql_scan` et écrit les ordres par `mssql_exec` sur une autre connexion.
- **Refactoring** : renommer (objet ou colonne), extraire une procédure, découper par phases,
  fusionner des doublons. L'impact est calculé sur tout le patrimoine et un aperçu avant/après
  précède la génération du script.

### 5.7 Interception (`interception.prg`)

- Le script de **session Extended Events** (`rpc_completed` et `sql_batch_completed`) s'installe
  côté serveur sans modifier les clients.
- L'**import** lit les événements via la source ou un fichier. Le texte et les paramètres sont
  extraits en JSON.
- **Simuler** ouvre le débogueur avec les paramètres, modifiables. **Rejouer** passe par un
  travail `rejeu` dans `BEGIN TRAN … ROLLBACK`, après confirmation (simulé en démonstration).
  **Exporter** produit un CSV.

### 5.8 Assistant (`assistant.prg`)

- Un moteur de règles répond sans modèle à : qui lit, écrit ou appelle ; RGPD ; inutilisés ;
  inter-serveurs ; SQL dynamique ; types ; « combien » ; impact ; anomalies ; optimise ;
  refactorise ; documente ; explique ; résume.
- Un modèle optionnel peut être branché : GGUF local (paquet `llm`) ou API HTTP compatible
  OpenAI. Il reçoit un contexte construit depuis l'entrepôt (fiche, dépendances, constats).

## 6. Interface : écrans

| Zone | Composants | Comportement |
|---|---|---|
| Barre d'outils | << / >> et ⧉ (panneau de gauche), + Source, ▶ Analyser, File, recherche, ◀ ▶, ☆, Recentrer, Code, Impact, fil d'Ariane (serveur › base › schéma › objet), indicateur de file | une seule ligne de boutons plats ; chaque niveau du fil ouvre sa cartographie |
| Gauche | onglets Objets, Chercher, Favoris, Récents, Propriétés (fiche Markdown), Notes | visible, masqué (le séparateur garde sa position) ou détaché dans sa fenêtre ; à la fermeture de celle-ci, il revient à gauche |
| Centre | 18 onglets de vues | une vue suit l'objet courant quand elle est affichée |
| Droite | outils déplacés | n'apparaît (séparateur `sepd`) que si elle contient un outil |
| Bas | File d'attente, Console, Journal, Actions, Activité | curseur de 3 à 10 agents, limite par serveur, grille, cartes des agents, Gantt ; journal des actions ; charge |

**Disposition** (`dispositions.prg`) : chaque page est enregistrée comme outil
(`OUTIL_ENREGISTRER(nom, page, zone)`) ; une page (conteneur à légende) se déplace d'un
contrôle d'onglets à l'autre ou dans une fenêtre par `zone:ajouter(page)`. Les listes
ordonnées par zone donnent l'index d'onglet (`VOIR_OUTIL`, `OUTIL_ACTIF`) : le code ne
manipule plus d'index de vue en dur. L'état (`DISPOSITION_ETAT`) est un JSON (zone de chaque
outil, ordre, outil actif par zone, séparateurs, panneau) mémorisé dans les réglages à la
fermeture et dans la table `espaces` pour les dispositions nommées.

L'**objet courant** est l'unique point de synchronisation. `ALLER_OBJET` met à jour
l'historique, le fil d'Ariane, la fiche et la vue active. Les vues lourdes ne sont recalculées
qu'à l'activation de leur onglet (`VUE_ACTIVEE`). Les séparateurs, le thème, la police et le
nombre d'agents sont persistés dans `~/.atlassql.json`.

Le panneau de gauche vit dans un conteneur hôte, premier volet du séparateur central, lui-même
placé dans le conteneur « centre ». Le **masquer** (ou le détacher) déplace les vues dans « centre »
et cache le séparateur : aucune barre inutile ne reste à l'écran, et le séparateur, conservé,
retrouve sa position quand les vues y reviennent. Le **détacher** déplace le contrôle d'onglets
(`fenpanneau:ajouter(gauche)`) dans une nouvelle fenêtre ; à sa fermeture, `hote:ajouter(gauche)`
le ramène. wdgui libère alors les textures mises en cache par l'ancienne fenêtre avant le
premier rendu dans la nouvelle.

## 7. Performances

- La tokenisation passe par `regexp_extract_all` dans DuckDB : environ 40 000 jetons en 0,3 s.
- Les insertions se font en masse par lots de 400 lignes via `unnest(from_json(…))`.
- La démonstration complète (37 travaux, 4 agents) s'exécute en environ 5 s.
- Les agents ont des sessions DuckDB indépendantes. Comme l'interpréteur Lexis est sérialisé,
  le parallélisme vient des requêtes SQL, qui portent l'essentiel du travail.

## 8. Plan de livraison incrémental

| Étape | Contenu | État |
|---|---|---|
| **MVP** | inventaire mssql/ODBC/scripts, entrepôt DuckDB, file et agents, analyse T-SQL, dépendances, explorateur, recherche, fiche, carte | livré |
| **V1** | dictionnaire, types métier, flux, SQL dynamique, perfs, constats, exports | livré |
| **V2** | éditeur avancé, synoptique, débogueur symbolique, refactoring avec aperçu, duplications, patrimoine | livré |
| **V3** | interception XE, simulation, rejeu transactionnel, assistant (règles plus LLM optionnel), espaces de travail, fenêtres détachables | livré (rejeu réel à valider sur serveur) |
| **V4** | 114 règles par version, marges et diagramme de structure, débogueur complet (volumétrie, rejeu, scénarios, mode instrumenté), bibliothèque, dispositions, charge et administration, journal des actions, versions du code, notes | livré (mode instrumenté à valider sur serveur) |
| **Enterprise** | analyse incrémentale (diff des définitions), multi-utilisateur (entrepôt partagé ou export Parquet), historisation des campagnes, connecteurs SSIS/SSRS/ADF, lignage colonne à colonne complet, exécution réelle pas à pas, intégration CI (constats en échec de build), plugins de règles | à faire |

## 9. Limites (état actuel)

- **Débogueur** : le mode symbolique estime (il ne lit pas les données) ; le mode instrumenté
  exécute réellement mais n'a pas pu être validé contre une instance ; les fonctions ne sont
  pas instrumentables ; les instructions d'administration sont décrites sans effet simulé.
- **Rejeu** : il passe par une transaction annulée. Les effets hors transaction (envoi de
  mails, appels externes, séquences, `IDENTITY`) ne sont pas annulés.
- **Analyseur** : il est tolérant, sans grammaire T-SQL complète. Les constructions rares (XML
  DML, CLR, certaines options de requête) sont traitées comme du texte.
- **Tests** : l'accès SQL Server réel (extension `mssql`) n'a pas été testé contre une instance
  dans l'environnement de développement. La démonstration, l'analyse, la file et l'interface
  ont été testées.
- **Interface** : placement par zones (pas de glisser-déposer libre des onglets), pas de repli
  du code, pas de sélection multiple dans le diagramme. Les onglets trop nombreux sont abrégés par « … ».

### Encore une chose !
Un p'tit geste qui peut - grandement - nous aider... \[La caféïne c'est important pour une équipe de neuro-atypiques : TSA, TDAH, TAG, HPI et/ou THPI (membres de **mensa.fr** et de **triplenine.org**).\]

[![Buy Me a Coffee](buymeacoffe-fre.png)](https://buymeacoffee.com/sonaliwan.fr)
