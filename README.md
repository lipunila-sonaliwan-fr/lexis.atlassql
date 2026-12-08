Atlas SQL, Lexis+ &
wdlexis+ - l'atelier du langage Lexis+<br/>
© 2026 Jean‑Marc "jihem"Quéré, sonaliwan.fr<br/>
SIRET 13033319800013<br/>
Distribué sous licence CC BY‑NC‑SA 4.0.<br/>

Les utilisations commerciales ne sont pas couvertes par cette licence.<br/>
Pour obtenir une autorisation d'utilisation commerciale,<br/>
contactez l'auteur : metalab (at) sonaliwan.fr.<br/>

[![](atlassql.png)]()

# Atlas SQL — cartographie, analyse et outillage du patrimoine SQL Server

Atlas SQL est un atelier écrit en **Lexis+** (wdlexis+) qui inventorie un ou plusieurs serveurs
SQL Server, analyse tout le code T-SQL et permet de comprendre, documenter, déboguer et
refactoriser le patrimoine. Toutes les données sont stockées **localement**, dans une base
**DuckDB** propre à chaque projet (`<projet>/atlas.duckdb`).

## Lancer

```
wdlexis+ exemples/atlassql/principal.prg [dossier_projet]
```

- Sans argument, le projet est `~/AtlasSQL`. **Fichier › Nouveau projet… / Ouvrir un projet…** change de dossier.
- Options : `--demo` ajoute la démonstration et lance la campagne ; `--ouvrir NOM` ouvre le code
  d'un objet au démarrage (`principal.prg ~/AtlasSQL --demo --ouvrir SP_EMISSION_FACTURE`).
- Pour essayer sans serveur : **Sources › Ajouter la démonstration**, puis **▶ Analyser** (F5).
  La démonstration simule 3 serveurs (SRV-ERP avec les bases ERP et REF, SRV-COMPTA, SRV-DWH),
  avec environ 40 modules réalistes, des jobs, des serveurs liés, des synonymes, des statistiques
  d'exécution, des plans et des appels capturés.

## Déclarer une vraie source

**+ Source** ouvre la fiche de connexion :

| Genre | Accès | Remarques |
|---|---|---|
| SQL Server (mssql) | extension DuckDB `mssql` (`ATTACH … (TYPE mssql, READ_ONLY)`) | installée automatiquement à la première connexion |
| ODBC | extension `nanodbc` (`odbc_query`) | utilise un DSN ou une chaîne ODBC |
| Dossier de scripts | fichiers `.sql` | analyse hors ligne (dépôt Git, export SSMS…) |
| Démonstration | données simulées | aucun réseau |

Authentification : SQL Server (utilisateur et **mot de passe**, saisis dans la fiche), Windows
(SSPI / Kerberos) ou Entra ID (nom d'un secret DuckDB `azure` dans le champ utilisateur).
**Tester** essaie la connexion avec ce qui est saisi, sans rien enregistrer ; un échec affiche le
message du serveur et une piste (certificat, identifiants, port, extension).
Si la négociation TLS échoue, **Tester** essaie aussi les autres réglages de chiffrement
(certificat accepté, puis connexion non chiffrée), coche celui qui fonctionne et le signale ; il
reste à **Enregistrer**. Un serveur qui impose le chiffrement strict (TDS 8.0, *Force Strict
Encryption* de SQL Server 2022/2025) peut ne pas être accepté par l'extension : désactivez cette
option côté serveur ou utilisez le genre ODBC (ODBC Driver 18).

Options :
- *Faire confiance au certificat* (`TrustServerCertificate`) : nécessaire avec un certificat
  auto-signé, ce qui est le cas par défaut de SQL Server 2022 et 2025 (cochée par défaut).
- *Chiffrer la connexion* (`Encrypt`, cochée par défaut).
- *Profiler les colonnes* : nombre de valeurs distinctes et de nuls, exemples.
- *Statistiques d'exécution* : DMV et plans en cache.

La connexion est toujours attachée en lecture seule (`READ_ONLY`). Le mot de passe est gardé en
mémoire pour la session ; si *Mémoriser sur ce poste* est coché, il est aussi chiffré, avec une clé
propre au poste, dans `~/.atlassql-secrets.json`. Il n'est jamais écrit dans la base du projet.
En modification, laisser le champ vide conserve le mot de passe mémorisé.

Droits SQL Server conseillés : `VIEW DEFINITION`, `VIEW SERVER STATE` (statistiques) et lecture
de `msdb` (jobs). Atlas n'écrit **jamais** dans les bases analysées. La seule exception est le
rejeu d'un appel capturé : il s'exécute dans une transaction annulée (`ROLLBACK`), et seulement
après confirmation.

## La file d'attente et les agents

Une campagne d'analyse est découpée en **travaux** :

1. inventaire ;
2. extractions (objets, colonnes, modules, dépendances, statistiques, index manquants, jobs, profils) ;
3. normalisation ;
4. lots d'analyse du code ;
5. résolution des dépendances ;
6. dictionnaire et types métier ;
7. duplications et performances ;
8. patrimoine.

Les travaux sont placés dans une file avec leurs **dépendances**. Ils sont exécutés en parallèle par
**3 à 10 agents**, réglés par le curseur du panneau *File d'attente*. Chaque agent possède sa propre
connexion DuckDB. Une limite **par serveur** (1 à 10) évite de surcharger une même instance
SQL Server : un serveur de production peut être limité à 1 ou 2 requêtes simultanées pendant
que le reste avance.

Commandes de la file :

- **Pause** : les travaux en cours se terminent, aucun autre ne démarre.
- **Arrêter** : interrompt les requêtes en cours.
- **Relancer** : remet en file les travaux en erreur ou annulés.
- **Priorité** et **Annuler** : agissent sur le travail sélectionné.
- **Nettoyer** : retire les travaux terminés de la liste.

Un double-clic sur un travail affiche son détail. La chronologie (Gantt) montre l'occupation de
chaque agent. Les réglages sont conservés dans `~/.atlassql.json`.

## Nouveautés de cette version

| Domaine | Ce qui change |
|---|---|
| **Concepteur visuel** (vue *Visuel*, bouton ⇄ *Visuel* de l'éditeur) | conception **bidirectionnelle code ⇄ diagramme** : le même script est montré en **diagramme** (au choix dans la liste : organigramme *Workflow* des instructions, *Pipeline* du flux de données — sources → jointures → WHERE → GROUP BY → HAVING → SELECT → ORDER BY → cible —, ou **vue métier** : Client, Commande, Facture, Paiement… lus, créés, modifiés, supprimés, et leurs liens) et, en dessous, en **T-SQL** modifiable. Palette de 53 nœuds à icônes (sources, requêtes, jointures, filtres, agrégations, contrôle, transactions, erreurs, variables, administration, métier) et **panneau de propriétés** ; toute modification d'une vue met à jour les deux autres et, si le script vient de l'éditeur, le document de l'éditeur. Voir plus bas. |
| **Fonctions SSMS de l'éditeur** (deuxième barre de *Code*) | base de travail, **analyse de syntaxe** (Ctrl+F5, onglet *Messages*), **plan d'exécution estimé graphique** (Ctrl+L, onglet *Plan d'exécution* : Index Seek / Scan, Key Lookup, Nested Loops, Hash Match, tri, agrégat, lignes et pages par opérateur), commenter / décommenter, retrait, casse, rechercher / remplacer (Ctrl+H), **scripts de l'objet** (CREATE, ALTER, DROP, SELECT TOP (1000), INSERT, UPDATE, DELETE, EXECUTE), **hiérarchie d'appels**, **références**, IntelliSense des **alias** (`c.` propose les colonnes de la table désignée par `c`). Menu **Requête**. |
| **Règles** (vue *Règles*) | 114 règles (27 de l'annexe A.1 + 87 nouvelles) couvrant lecture, écriture, stockage, concurrence, fiabilité, sécurité, maintenance et modernisation, chacune avec sa **portée** (ligne, structure, action externe) et les **versions de SQL Server** concernées (2008 à 2025). La version cible se choisit dans la vue ; les règles se désactivent une à une (mémorisé). Les règles de conception (tas, clé cluster GUID, FK non indexée, index en double, types inadaptés, compression, columnstore, partitionnement, statistiques anciennes…) sont évaluées par le nouveau travail *conception* de la campagne. |
| **Marges de l'éditeur** | chaque ligne améliorable est signalée dans la marge : ◆ violet = simplifier la **structure**, ▲ orange = **performance** de la ligne, ■ cyan = **action externe** (index, table préparatoire, type, compression…), ▬ vert = **note**, ● gris = volume estimé pendant le débogage. Survol : le détail ; clic : la fiche (correction, versions, exemple de la bibliothèque). À gauche du code, le **diagramme de structure** (blocs, conditions, boucles, TRY/CATCH, CASE). |
| **Débogueur** | refondu (voir plus bas) : exécution symbolique de **tout** le T-SQL, volumétrie au fil de l'eau, valeurs modifiables, retour arrière, « placer ici », rejeu, scénarios classés par coût, mode **instrumenté** en temps réel sur le serveur sans modifier la procédure pour les autres sessions. |
| **Bibliothèque SQL** (vue *Bibliothèque*, bouton 📚 de l'éditeur) | 149 fiches : CTE (récursives, dédoublonnage), compteurs et séries, tableaux croisés (PIVOT statique, dynamique, cross-tab, UNPIVOT), fenêtrage, îlots et lacunes, pagination, chaînes, dates, JSON/XML, DML (MERGE, OUTPUT, lots, BULK INSERT), transactions et erreurs, programmation, conception, performance, administration, sécurité, options et obsolescences. Recherche par sujet ou instruction ; **insertion de l'exemple au curseur**. Vos fiches : `bibliotheque_perso.md` dans le projet. |
| **Disposition** (menu *Fenêtres*) | chaque outil (vues, pages du panneau de gauche, du bas, onglets de l'éditeur comme le *Débogueur*) se place à **gauche, au centre, à droite, en bas, à droite du code ou dans une fenêtre indépendante**. Dispositions **nommées** (enregistrer, rappeler) et prédéfinies (Développeur SQL, DBA, Débogage, Cartographie) ; la dernière est restaurée au démarrage. |
| **Charge du serveur** | barre d'état et page *Activité* : sessions, requêtes actives, sessions bloquées, CPU, attente dominante (avec son interprétation) et **disponibilité de l'objet** consulté ou édité (verrou Sch-M/X d'une autre session). Mesurée par les DMV en mode connecté, simulée hors connexion. |
| **Administration** (vue *Admin*) | sessions et requêtes, courbe de charge, statistiques d'attente commentées, espace par table, index (doublons, FK non indexées, manquants, fragmentation et usage en mode connecté), jobs, sauvegardes. |
| **Journal des actions** (page *Actions*) | toute action qui modifie Atlas est historisée ; **annuler / rétablir** pour les actions réversibles (indications, règles, notes, dispositions, versions du code). **Versions du code** : une version à chaque enregistrement et au plus une par minute pendant la frappe ; comparer, restaurer. |
| **Notes** (page *Notes*, bouton ✎ Note) | notes Markdown sur un serveur, une base, un schéma, un objet, une ligne de code ou un script ; affichées dans leur contexte (avec les notes des niveaux supérieurs) et dans un arbre global serveur › base › schéma › objet. |
| **Hors connexion / connecté** | Atlas travaille entièrement sur son entrepôt local ; *Outils › Mode connecté / hors connexion* (global) et *Admin › Connecté / hors connexion* (par source) décident quand les serveurs sont interrogés (activité, verrous, mode instrumenté, fragmentation, histogrammes). |

## Le concepteur visuel

La vue **Visuel** fait d'Atlas un atelier de conception T-SQL où le code, la logique SQL et le
métier sont **trois représentations synchronisées du même script** :

```
            T-SQL  ⇄  modèle (arbre des instructions)  ⇄  diagramme SQL (Workflow / Pipeline)
                                       ⇅
                                   vue métier
```

| Zone | Rôle |
|---|---|
| **Palette** (à gauche) | nœuds par catégorie, chacun avec son icône : *Sources* (🗄 table, 👁 vue, ⚙ procédure, ƒ fonction), *Requêtes* (🔍 SELECT, ✚ INSERT, ✏ UPDATE, ✖ DELETE, ⟳ MERGE), *Jointures* (⊗ INNER, ⊕ LEFT, ⊖ RIGHT, ⊛ FULL, ⇄ CROSS), *Filtres* (⌕ WHERE, 🗂 GROUP BY, 📊 HAVING, ↕ ORDER BY), *Agrégations* (∑ SUM, # COUNT, μ AVG, ▲ MAX, ▼ MIN), *Contrôle* (◇ IF, ◈ CASE, ↺ WHILE, ⟲ CURSOR LOOP, ⟳ FOREACH, ⏎ RETURN), *Transactions* (🔒 BEGIN, ✔ COMMIT, ⛔ ROLLBACK, ⚑ SAVEPOINT), *Erreurs* (🛡 TRY / CATCH, ⚡ THROW, RAISERROR, 📋 journalisation, 🛈 PRINT), *Variables* (📦 déclaration, ✎ affectation, 🏷 paramètre), *Administration* (options de session, table temporaire, WAITFOR, SQL libre), *Métier* (☺ Client, 📦 Produit, 🗒 Commande, 🗎 Facture, 💳 Paiement, ⛟ Livraison, 🏭 Fournisseur, 📈 Stock). Double-clic ou **✚ Insérer** ; la liste au-dessus choisit où : après ou avant la sélection, dans le premier ou le second bloc d'un nœud composé (vrai / faux, corps, TRY / CATCH), **en englobant la sélection** (un IF, un WHILE ou un TRY autour d'une instruction existante), ou à la fin. |
| **Diagramme SQL** | *Workflow* : organigramme de la procédure (Début avec ses paramètres, instructions, IF avec ses branches vrai / faux, CASE à plusieurs branches, boucles avec leur retour, TRY et son CATCH, Fin). *Pipeline* : flux de données de la requête sélectionnée (ou de toutes), à la manière d'un concepteur de requêtes : tables et vues, jointures avec leur condition, WHERE, GROUP BY et ses agrégats, HAVING, colonnes, ORDER BY, table alimentée. Clic : sélection (le code et les propriétés suivent) ; Suppr : suppression ; tirer un lien d'une instruction vers une autre la place juste après ; ☰ *Détails* affiche les clauses dans les nœuds. |
| **Vue métier** (troisième choix de la liste, à la place du diagramme SQL) | les objets métier (dictionnaire d'Atlas, à défaut le nom de la table) que le script **lit, crée, modifie, supprime ou fusionne**, reliés quand ils sont joints (« lié à ») ou quand l'un alimente l'autre (y compris à travers les tables temporaires). Tirer un lien entre deux objets ajoute la **jointure** à la requête sélectionnée, ou crée la requête qui les joint ; les objets ajoutés depuis la palette s'enchaînent, et **☺ Générer depuis le métier** écrit la requête Client → Commande → Facture → Paiement, conditions tirées des **clés étrangères** de l'entrepôt. |
| **T-SQL** | le code, modifiable : 0,5 s après la frappe, le diagramme, la vue métier et les propriétés sont redessinés ; le curseur sélectionne le nœud de sa ligne. |
| **Propriétés** (à droite) | les propriétés du nœud (colonnes, FROM, jointures, WHERE, GROUP BY, HAVING, ORDER BY, TOP, DISTINCT, INTO, CTE, cible, SET, MERGE, condition, curseur, variables, message, commentaire…) ; une ligne par élément dans la valeur détaillée, **✔ Appliquer** régénère le T-SQL. Sur le nœud *Début* : nom, paramètres et options de la procédure (un script devient une procédure en lui donnant un nom). |

**⇣ Depuis l'éditeur** (ou ⇄ *Visuel* dans l'éditeur, menu *Requête*) lie le concepteur au
document de l'éditeur : chaque modification est reportée des deux côtés. **⇡ Vers l'éditeur**
renvoie le script. Le T-SQL régénéré est mis en forme (une clause par ligne, quatre espaces par
niveau) ; les commentaires placés entre les instructions sont conservés, une instruction non
reconnue l'est telle quelle (nœud ≡ SQL). Les 77 modules de la démonstration se relisent à
l'identique après régénération.

## Le débogueur

Onglet **Débogueur** à droite du code (⧉ Fenêtre pour le mettre sur un second écran).

- **▶** démarre (paramètres : valeurs saisies dans la grille avant le départ, sinon le dernier
  appel capturé, sinon les valeurs par défaut), **Pas** (F10), **Détaillé** (F11 : entre dans la
  procédure appelée ou dans le **SQL dynamique**, dont le texte construit est affiché), **Sortir**,
  **◀** pas arrière, **→ Curseur**, **⇢ Placer ici** (l'instruction suivante devient celle du
  curseur : sauter ou rejouer une partie), **⏩** continuer jusqu'au point d'arrêt (F9),
  **⇄** inverser la dernière décision IF/WHILE et rejouer, **■** arrêter.
- **Grille d'état** : paramètres, variables, `@@ROWCOUNT`, `@@ERROR`, `@@TRANCOUNT`,
  `@@FETCH_STATUS`, `@@IDENTITY`, `ERROR_MESSAGE()`, options de session, tables temporaires
  et variables table (lignes, colonnes, index), curseurs. **Double-clic sur une valeur pour la
  modifier** (expression T-SQL acceptée : `DATEADD(DAY, -1, GETDATE())`). Une valeur venue des
  tables est **symbolique** (`⟨EMAIL⟩`), avec une estimation quand elle existe (`COUNT(*) ≈ 309`)
  qui sert à décider des IF et des WHILE (« sur estimation »).
- **Volumétrie** : pour chaque instruction, les tables lues et la **nature du parcours**
  (Clustered Index Seek, Index Seek + Key Lookup, point de bascule vers un balayage, Table Scan
  d'un tas…), l'**emplacement des conditions** (prédicat de recherche dans tel index, résiduel,
  jointure, HAVING) avec leur sélectivité, les **colonnes manipulées** par table, les lignes
  lues / gardées / jointes / regroupées / écrites, les pages et une durée indicative ; les
  cumuls depuis le début, l'**extrapolation** des itérations non simulées des curseurs et des
  boucles, et les instructions les plus coûteuses. Les estimations reposent sur les lignes de
  chaque table, les valeurs distinctes, les nuls et l'**entropie** des colonnes (profilage ou
  histogrammes collectés par le travail *collecte*), les index et leur nature, selon le modèle
  de l'estimateur de SQL Server de la version cible.
- **Indications** : volumes des tables et des colonnes rencontrées ; saisissez une valeur (par
  exemple le nombre de lignes de production) : elle est **mémorisée** dans le projet et
  prioritaire sur l'entrepôt (également dans *Outils › Indications de volumétrie…*).
- **Historique** : chaque pas et sa conséquence ; **double-clic** pour revenir à l'état d'avant
  ce pas, modifier des valeurs, puis rejouer. **Sortie** : PRINT, RAISERROR, erreurs, jeux de
  résultats, SQL dynamique construit. **Pile** : procédures en cours.
- **Instructions** : SELECT (affectation, jeu de résultats, INTO), INSERT/UPDATE/DELETE/MERGE
  (y compris TOP des traitements par lots, OUTPUT), WITH, DECLARE (variables, TABLE, CURSOR),
  SET (variables, opérateurs composés, options de session, isolation), IF/ELSE, WHILE/BREAK/
  CONTINUE, GOTO, RETURN, BEGIN/END, TRY/CATCH, THROW, RAISERROR (avec substitution `%s %d`),
  BEGIN TRAN/COMMIT/ROLLBACK/SAVE, OPEN/FETCH/CLOSE/DEALLOCATE, EXEC (procédures, code retour,
  OUTPUT, sp_executesql, EXEC(@sql)), PRINT, WAITFOR, USE, CREATE/DROP/TRUNCATE de tables
  temporaires et d'index ; les autres instructions (DDL permanent, DBCC, BACKUP, GRANT,
  Service Broker…) sont décrites sans effet simulé. Environ 120 fonctions intégrées sont
  calculées (chaînes, dates, conversions avec styles, mathématiques, JSON, erreurs…), avec la
  logique à trois valeurs et les conversions implicites de SQL Server.
- **Complexité et scénarios** : au-dessus de la grille, le nombre de chemins possibles et une
  liste des **scénarios classés du plus coûteux au moins coûteux** (indice de performance,
  durée estimée, pages, décisions). Choisir un scénario **surligne son chemin** dans le code et
  détaille ses instructions les plus coûteuses ; **▶ Scénario** débogue ce chemin avec des
  **valeurs d'exemple** qui y mènent et ses décisions imposées.
- **Mode instrumenté** (liste sous la barre) : Atlas génère une **copie instrumentée** de la
  procédure sous la forme d'une procédure **temporaire** `#atlas_<nom>` de sa propre session,
  l'exécute sur le serveur et la pilote pas à pas (trace dans `##atlas_t_…`, ordres dans
  `##atlas_c_…`, valeurs modifiées dans `##atlas_v_…`). La procédure réelle n'est pas
  modifiée : **les autres sessions ne sont pas affectées**. Les écritures sont réelles : à
  utiliser sur une base de test. **Script instrumenté…** montre le T-SQL généré.

## L'interface

- **Panneau de gauche** : six pages (déplaçables comme tous les outils), choisies dans la liste
  en haut du panneau ; ◀ et ▶ passent à la page précédente ou suivante (en boucle).
  - *Objets* : serveurs › bases › schémas › genres › objets, chargés à la demande ; jobs SQL
    Agent et serveurs liés au niveau du serveur. Repères : ◆ critique, 🔒 données personnelles,
    ∅ inutilisé ou obsolète.
  - *Chercher* : objets, colonnes, objets métier, texte du code.
  - *Favoris* (Ctrl+D) et *Récents*.
  - *Propriétés* : la fiche de l'objet courant. Ses liens ouvrent le code, les dépendances,
    l'impact et la cartographie.
  - *Notes* : notes de l'élément courant et arbre de toutes les notes.

  Deux boutons, au début de la barre d'outils, pilotent ce panneau :
  - **<<** le masque et laisse toute la largeur aux vues ; le bouton devient **>>**, qui le
    réaffiche à la largeur qu'il avait (le séparateur garde sa position).
  - **⧉** l'ouvre dans une fenêtre séparée (second écran) ; l'espace de gauche est alors libéré.
    Fermer cette fenêtre, ou cliquer **⧈** ou **>>**, remet les pages à gauche.

  L'état masqué et la largeur sont retrouvés à la prochaine ouverture.
- **Barre d'outils** (une seule ligne, sous les menus) : panneau, campagne, recherche, navigation, puis le **fil d'Ariane** serveur › base › schéma › objet (chaque niveau ouvre sa cartographie) et l'état de la file.
- **Vues** (centre), choisies de la même façon : ◀ liste ▶ au-dessus de la vue (avec sa position, ex. 6 / 19) :

  | Onglet | Contenu |
  |---|---|
  | Accueil | indicateurs, graphiques, objets à risque, synthèse |
  | Carte | vues globale, serveur, base, schéma et objet ; voisinage entrant / sortant sur 1, 2, 4 niveaux ou tous ; « Isoler » l'élément sélectionné ; nœuds déplaçables (positions mémorisées) ; « Trouver sur la carte » ; zoom, disposition, fenêtre dédiée (second écran) ; milliers d'objets |
  | Dépendances | qui lit, écrit, supprime, met à jour, appelle ; impact transitif |
  | Dictionnaire | objets métier, familles, sensibilité, RGPD, descriptions ; export Markdown |
  | Types | types métier déduits (CODE_CLIENT…) et incohérences de types SQL |
  | Code | éditeur T-SQL ; à droite du code, une liste ◀ ▶ comme pour les vues : synoptique, arbre syntaxique, analyse, dépendances, débogueur, résultats, messages, plan d'exécution ; deuxième barre « SSMS » |
  | Visuel | concepteur visuel : palette, diagramme (Workflow / Pipeline / vue métier), T-SQL, propriétés |
  | Flux | vues flux, Sankey (volumes), pipeline et temporelle (jobs) |
  | Doublons | code identique ou voisin, jointures et règles répétées ; proposition de mutualisation |
  | Dynamique | SQL dynamique reconstruit, variantes et valeurs observées |
  | Perfs | statistiques, opérateurs coûteux, index manquants, script de corrections |
  | Patrimoine | dette, couplage, cohésion, complexité, maintenabilité ; classements |
  | Refacto | renommer, extraire, découper, fusionner, avec impact et aperçu avant/après |
  | Captures | interception des appels : capture XE, import, simulation, rejeu, export |
  | Assistant | questions en français sur le patrimoine (moteur de règles, ou modèle local ou distant) |
  | Constats | tous les diagnostics, filtrables par module et par niveau |
  | Règles | catalogue des 114 règles, version cible, filtres, activation, fiche et constats |
  | Bibliothèque | 149 fiches de code SQL Server commentées, recherche, insertion dans l'éditeur |
  | Admin | activité, attentes, espace, index, jobs, sauvegardes du serveur choisi |

- **Bas** : *File d'attente*, *Console*, *Journal*, *Actions* (journal des actions, annuler /
  rétablir, versions du code) et *Activité* (charge du serveur courant).
- **Droite** : zone d'accueil des outils que vous y placez (invisible quand elle est vide).
- **Barre d'état** : messages, file, entrepôt, et **charge du serveur** de l'objet courant avec
  la disponibilité de l'objet.

L'interface utilise la densité compacte de wdgui (marges et hauteurs réduites, boutons plats ajustés
à leur libellé) pour laisser le maximum de place aux données.
- **Dispositions** : menu **Fenêtres** (outils et disposition, déplacement de l'outil courant,
  dispositions prédéfinies et nommées). La disposition, la vue et l'objet courant sont
  enregistrés sous un nom ; la dernière disposition est restaurée au démarrage.

Raccourcis :

| Touche | Action |
|---|---|
| F5 | analyser |
| Ctrl+F | rechercher |
| Ctrl+D | favori |
| Alt+← / Alt+→ | historique |
| F12 | aller à la définition (éditeur) |
| F9 / F10 / F11 | point d'arrêt / pas / pas détaillé (débogueur) |
| + / - / 0 | carte : zoom avant, arrière, tout voir (la molette zoome autour du pointeur) |

### La carte avec des milliers d'objets

- **Voisinage** : en vue objet, choisissez la profondeur (1, 2, 4 niveaux ou tous) et le sens :
  **← Entrants** (ce qui utilise l'objet), **→ Sortants** (ce qu'il utilise) ou les deux.
  Sur les autres vues, cochez **Isoler** : seul le voisinage de l'élément sélectionné reste
  affiché ; un double-clic isole un autre élément.
- **Réorganiser** : glissez un élément ; sa place est mémorisée pour cette vue (dans
  `atlas.duckdb`) et retrouvée à la prochaine ouverture. **Disposer** oublie ces positions.
- **Trouver sur la carte** : tapez une partie du nom puis Entrée (Entrée à nouveau : suivant) ;
  l'élément est centré et devient l'objet courant.
- **⧉ Fenêtre** : la carte passe dans sa propre fenêtre (second écran) et suit l'objet courant ;
  **⧈ Ramener**, ou fermer la fenêtre, la remet dans l'onglet.
- Au-delà de `carto_max` objets (réglage, 2 500 par défaut) la carte garde les plus proches et
  le signale sous le graphe, avec le nombre d'éléments, de liens et le temps de construction.

## Limites connues

Elles sont présentées honnêtement dans `ARCHITECTURE.md` (§ 9). En bref :

- Le débogueur symbolique **estime** les volumes : ce qui vient des tables est symbolique
  (avec une estimation) ; le mode instrumenté, qui exécute réellement sur le serveur, n'a pas pu
  être validé contre une instance (seule la génération du script l'a été). Les fonctions ne
  peuvent pas être instrumentées.
- Le rejeu passe par une transaction annulée.
- L'accès réel à SQL Server repose sur l'extension DuckDB `mssql`. Il n'a pas pu être testé contre
  une vraie instance dans l'environnement de développement : seule la démonstration a été validée
  de bout en bout.
- L'analyseur T-SQL est tolérant mais n'est pas un compilateur complet de la grammaire.
- Les outils se placent dans des zones (gauche, centre, droite, bas, éditeur, fenêtre) : pas
  de glisser-déposer libre des onglets ; pas de repli du code dans l'éditeur.

### Encore une chose !
Un p'tit geste qui peut - grandement - nous aider... \[La caféïne c'est important pour une équipe de neuro-atypiques : TSA, TDAH, TAG, HPI et/ou THPI (membres de **mensa.fr** et de **triplenine.org**).\]

[![Buy Me a Coffee](buymeacoffe-fre.png)](https://buymeacoffee.com/sonaliwan.fr)
