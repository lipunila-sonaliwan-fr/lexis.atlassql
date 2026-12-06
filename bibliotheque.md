# Requêtes (SELECT)

## SELECT : forme générale et ordre logique d'évaluation
@id SELECT_BASE @mots SELECT, FROM, WHERE, GROUP BY, HAVING, ORDER BY, ordre logique @version 2000
Une requête est évaluée dans cet ordre logique : **FROM** (et jointures) → **WHERE** → **GROUP BY** → **HAVING** → **SELECT** → **DISTINCT** → **ORDER BY** → **TOP / OFFSET**. D'où deux conséquences pratiques : un alias défini dans le SELECT n'est utilisable que dans l'ORDER BY, et un filtre qui peut s'écrire dans le WHERE ne doit pas attendre le HAVING (il réduirait les lignes avant le regroupement).

Bonnes pratiques : lister les colonnes (jamais `SELECT *` dans du code applicatif : colonnes inutiles lues, index couvrants impossibles, rupture si la table évolue), préfixer les colonnes par l'alias de table, qualifier les objets par leur schéma (`dbo.`).

```sql
SELECT c.ID_CLIENT, c.NOM, COUNT(*) AS NB_COMMANDES, SUM(f.MONTANT_TTC) AS CA
FROM vente.CLIENT AS c
JOIN vente.FACTURE AS f ON f.ID_CLIENT = c.ID_CLIENT
WHERE f.DATE_FACTURE >= '20260101' AND f.DATE_FACTURE < '20270101'
GROUP BY c.ID_CLIENT, c.NOM
HAVING SUM(f.MONTANT_TTC) > 10000
ORDER BY CA DESC;
```

## WHERE : conditions SARGables (utilisables par un index)
@id SARGABLE @mots WHERE, SARGable, index seek, prédicat, fonction sur colonne @version 2000 @regles CALCUL_SUR_COLONNE, FONCTION_FILTRE, CONVERSION_IMPLICITE
Une condition est **SARGable** quand l'optimiseur peut chercher directement dans un index (Index Seek) : la colonne doit apparaître **nue** d'un côté de l'opérateur. Toute fonction, calcul ou conversion appliqué à la colonne oblige à lire toutes les lignes (Index Scan) puis à calculer pour chacune.

| Non SARGable | SARGable |
|---|---|
| `YEAR(D) = 2026` | `D >= '20260101' AND D < '20270101'` |
| `MONTANT * 1.2 > 100` | `MONTANT > 100 / 1.2` |
| `LEFT(CODE, 3) = 'ABC'` | `CODE LIKE 'ABC%'` |
| `ISNULL(STATUT, 'X') = 'X'` | `(STATUT = 'X' OR STATUT IS NULL)` |
| `CODE_NVARCHAR = @varchar` sur colonne varchar | paramètre du même type que la colonne |

```sql
-- Avant : balayage de toutes les factures
SELECT ID_FACTURE FROM vente.FACTURE WHERE YEAR(DATE_FACTURE) = 2026 AND MONTH(DATE_FACTURE) = 3;
-- Après : recherche dans IX_FACTURE_DATE
SELECT ID_FACTURE FROM vente.FACTURE WHERE DATE_FACTURE >= '20260301' AND DATE_FACTURE < '20260401';
```

## ORDER BY, TOP et WITH TIES
@id TOP @mots TOP, WITH TIES, PERCENT, ORDER BY, premiers @version 2005 @regles TOP_SANS_ORDER
`TOP (n)` sans `ORDER BY` renvoie n lignes **quelconques** (l'ordre dépend du plan, il peut changer d'une exécution à l'autre). `WITH TIES` ajoute les ex æquo de la dernière ligne ; `PERCENT` exprime n en pourcentage. Toujours parenthéser l'argument (`TOP (@n)` accepte une variable).

```sql
-- Les 10 meilleurs clients, ex æquo compris
SELECT TOP (10) WITH TIES ID_CLIENT, SUM(MONTANT_TTC) AS CA
FROM vente.FACTURE
GROUP BY ID_CLIENT
ORDER BY CA DESC;
```

## Pagination : OFFSET / FETCH et pagination par clé
@id PAGINATION @mots OFFSET, FETCH, pagination, keyset, seek method, page @version 2012 @regles PAGINATION_ROW_NUMBER
`OFFSET … ROWS FETCH NEXT … ROWS ONLY` (2012+) remplace les constructions à base de ROW_NUMBER(). Attention : pour la page 1 000, le serveur lit et jette les 999 pages précédentes. Pour les listes longues, la **pagination par clé** (keyset) reprend après la dernière clé vue : coût constant quelle que soit la page.

```sql
-- Pagination classique
SELECT ID_ARTICLE, LIBELLE FROM stock.ARTICLE
ORDER BY LIBELLE, ID_ARTICLE
OFFSET (@Page - 1) * @Taille ROWS FETCH NEXT @Taille ROWS ONLY;

-- Pagination par clé : page suivante après (@DernierLibelle, @DernierId)
SELECT TOP (@Taille) ID_ARTICLE, LIBELLE FROM stock.ARTICLE
WHERE LIBELLE > @DernierLibelle OR (LIBELLE = @DernierLibelle AND ID_ARTICLE > @DernierId)
ORDER BY LIBELLE, ID_ARTICLE;
```

## DISTINCT ou GROUP BY
@id DISTINCT @mots DISTINCT, doublons, GROUP BY @version 2000 @regles DISTINCT_GROUP_BY
`DISTINCT` supprime les lignes identiques du résultat ; il coûte un tri ou un hachage. Un DISTINCT « pour corriger » des doublons cache souvent une jointure incorrecte (une jointure 1-n non voulue) : mieux vaut corriger la jointure ou utiliser `EXISTS`. `DISTINCT` combiné à `GROUP BY` est redondant.

```sql
-- Clients ayant au moins une facture : EXISTS plutôt que JOIN + DISTINCT
SELECT c.ID_CLIENT, c.NOM
FROM vente.CLIENT c
WHERE EXISTS (SELECT 1 FROM vente.FACTURE f WHERE f.ID_CLIENT = c.ID_CLIENT);
```

## GROUP BY, HAVING et agrégats
@id GROUP_BY @mots GROUP BY, HAVING, COUNT, SUM, AVG, MIN, MAX, COUNT_BIG, agrégat @version 2000
Les fonctions d'agrégat ignorent les NULL (sauf `COUNT(*)`). `COUNT(col)` compte les valeurs non nulles, `COUNT(DISTINCT col)` les valeurs différentes. `AVG` d'une colonne entière renvoie un entier : convertir (`AVG(1.0 * QTE)`). `HAVING` filtre les groupes, après agrégation.

```sql
SELECT ID_ARTICLE, COUNT(*) AS NB_MVT, SUM(QTE) AS QTE_TOTALE, AVG(1.0 * QTE) AS QTE_MOY
FROM stock.MOUVEMENT
WHERE DATE_MVT >= DATEADD(MONTH, -3, CAST(GETDATE() AS date))
GROUP BY ID_ARTICLE
HAVING COUNT(*) >= 10;
```

## ROLLUP, CUBE, GROUPING SETS : sous-totaux
@id GROUPING_SETS @mots ROLLUP, CUBE, GROUPING SETS, GROUPING, GROUPING_ID, sous-total, total général @version 2008
`GROUP BY ROLLUP (a, b)` produit les groupes (a, b), (a) et le total général ; `CUBE` toutes les combinaisons ; `GROUPING SETS` exactement les combinaisons listées. `GROUPING(col)` vaut 1 sur les lignes de sous-total (pour les distinguer d'un vrai NULL).

```sql
SELECT CASE WHEN GROUPING(YEAR(DATE_FACTURE)) = 1 THEN 'Total' ELSE CAST(YEAR(DATE_FACTURE) AS varchar(4)) END AS ANNEE,
       CASE WHEN GROUPING(STATUT) = 1 THEN 'Tous' ELSE STATUT END AS STATUT,
       SUM(MONTANT_TTC) AS CA
FROM vente.FACTURE
GROUP BY ROLLUP (YEAR(DATE_FACTURE), STATUT)
ORDER BY GROUPING(YEAR(DATE_FACTURE)), ANNEE, GROUPING(STATUT), STATUT;
```

## Jointures : INNER, LEFT, RIGHT, FULL, CROSS
@id JOINTURES @mots JOIN, INNER JOIN, LEFT JOIN, RIGHT JOIN, FULL OUTER JOIN, CROSS JOIN, jointure externe @version 2000 @regles JOINTURE_ANCIENNE, PRODUIT_CARTESIEN
- **INNER JOIN** : lignes qui ont une correspondance des deux côtés.
- **LEFT JOIN** : toutes les lignes de gauche, NULL à droite sans correspondance. Piège : un filtre sur la table de droite placé dans le **WHERE** transforme la jointure en jointure interne ; le placer dans le **ON**.
- **FULL JOIN** : réconciliation de deux sources.
- **CROSS JOIN** : produit cartésien, voulu seulement pour générer des combinaisons (calendrier × articles).
La syntaxe ancienne (`FROM a, b WHERE a.x = b.x`, `*=`) est à proscrire.

```sql
-- Articles et leur stock éventuel au dépôt 1 : le filtre du dépôt va dans le ON
SELECT a.ID_ARTICLE, a.LIBELLE, s.QTE
FROM stock.ARTICLE a
LEFT JOIN stock.STOCK s ON s.ID_ARTICLE = a.ID_ARTICLE AND s.ID_DEPOT = 1;

-- Écarts entre deux inventaires
SELECT COALESCE(x.ID_ARTICLE, y.ID_ARTICLE) AS ID_ARTICLE, x.QTE AS QTE_THEORIQUE, y.QTE AS QTE_COMPTEE
FROM #theorique x FULL JOIN #compte y ON y.ID_ARTICLE = x.ID_ARTICLE
WHERE x.QTE IS NULL OR y.QTE IS NULL OR x.QTE <> y.QTE;
```

## CROSS APPLY et OUTER APPLY
@id APPLY @mots CROSS APPLY, OUTER APPLY, APPLY, fonction table, top n par groupe, sous-requête corrélée @version 2005
`APPLY` évalue une expression de table **pour chaque ligne** de gauche, avec accès à ses colonnes : idéal pour « les n dernières lignes de chaque groupe », appeler une fonction table en ligne, ou « dépivoter » avec `VALUES`. `OUTER APPLY` garde les lignes de gauche sans résultat (comme LEFT JOIN). Avec un index sur (clé de groupe, ordre), chaque appel est une recherche courte.

```sql
-- Les 3 dernières factures de chaque client
SELECT c.ID_CLIENT, c.NOM, d.ID_FACTURE, d.DATE_FACTURE
FROM vente.CLIENT c
CROSS APPLY (SELECT TOP (3) f.ID_FACTURE, f.DATE_FACTURE
             FROM vente.FACTURE f
             WHERE f.ID_CLIENT = c.ID_CLIENT
             ORDER BY f.DATE_FACTURE DESC) AS d;
```

## Sous-requêtes, EXISTS, IN et le piège de NOT IN
@id EXISTS @mots EXISTS, NOT EXISTS, IN, NOT IN, sous-requête, semi-jointure, anti-jointure, NULL @version 2000 @regles COUNT_POUR_EXISTS
`EXISTS` s'arrête à la première ligne trouvée : c'est la bonne façon de tester une existence (pas `COUNT(*) > 0`). **Piège** : `NOT IN (sous-requête)` renvoie **aucune ligne** si la sous-requête contient un seul NULL (logique à trois valeurs). Préférer `NOT EXISTS`.

```sql
-- Articles jamais mouvementés
SELECT a.ID_ARTICLE FROM stock.ARTICLE a
WHERE NOT EXISTS (SELECT 1 FROM stock.MOUVEMENT m WHERE m.ID_ARTICLE = a.ID_ARTICLE);

-- Test d'existence dans une procédure
IF EXISTS (SELECT 1 FROM vente.COMMANDE WHERE STATUT = 'BLOQUEE' AND ID_CLIENT = @Client)
    THROW 50010, N'Client bloqué', 1;
```

## UNION, UNION ALL, EXCEPT, INTERSECT
@id ENSEMBLES @mots UNION, UNION ALL, EXCEPT, INTERSECT, opérations ensemblistes @version 2005 @regles UNION_SANS_ALL
`UNION` élimine les doublons (tri ou hachage coûteux) ; `UNION ALL` concatène simplement — à utiliser dès que les parties sont disjointes. `EXCEPT` renvoie les lignes de la première requête absentes de la seconde, `INTERSECT` les lignes communes ; ces deux opérateurs comparent les NULL comme égaux (pratique pour comparer deux tables).

```sql
-- Lignes modifiées entre deux chargements (NULL comparés correctement)
SELECT ID, NOM, ADRESSE FROM #nouveau
EXCEPT
SELECT ID, NOM, ADRESSE FROM ref.CLIENT;
```

## CASE : expressions conditionnelles
@id CASE @mots CASE, WHEN, THEN, ELSE, END, IIF, CHOOSE, conditionnel @version 2000
`CASE WHEN cond THEN v … ELSE v END` (forme recherchée) ou `CASE expr WHEN valeur THEN …` (forme simple). Les branches sont évaluées dans l'ordre, la première vraie l'emporte ; sans ELSE, le résultat est NULL. `IIF(c, a, b)` et `CHOOSE(i, a, b, c)` (2012+) sont des raccourcis. Le type du résultat est celui de plus haute priorité parmi les branches.

```sql
SELECT ID_FACTURE,
       CASE WHEN DATE_ECHEANCE >= CAST(GETDATE() AS date) THEN 'À échoir'
            WHEN DATEDIFF(DAY, DATE_ECHEANCE, GETDATE()) <= 30 THEN 'Retard < 30 j'
            ELSE 'Retard > 30 j' END AS TRANCHE,
       IIF(MONTANT_TTC > 10000, 'Grosse', 'Normale') AS TAILLE
FROM vente.FACTURE WHERE STATUT = 'EMISE';
```

## NULL : ISNULL, COALESCE, NULLIF, IS [NOT] NULL
@id NULL @mots NULL, ISNULL, COALESCE, NULLIF, IS NULL, IS NOT NULL, logique à trois valeurs @version 2000 @regles COMPARAISON_NULL
NULL signifie « inconnu » : `x = NULL` n'est jamais vrai (résultat inconnu), il faut `x IS NULL`. `ISNULL(a, b)` prend le type de a (risque de troncature) ; `COALESCE(a, b, c)` est standard, prend le type de plus haute priorité, accepte n arguments. `NULLIF(a, b)` renvoie NULL si a = b : utile contre la division par zéro.

```sql
SELECT ID_CLIENT,
       COALESCE(TEL_MOBILE, TEL_FIXE, N'(aucun)') AS TELEPHONE,
       CA / NULLIF(NB_COMMANDES, 0) AS PANIER_MOYEN
FROM rapport.SYNTHESE_CLIENT
WHERE DATE_RELANCE IS NULL;
```

## Constructeur de table VALUES
@id VALUES @mots VALUES, table de valeurs, constructeur, liste @version 2008
`VALUES` construit une table en ligne : insertion de plusieurs lignes, table de correspondance ponctuelle, jointure sur une liste de paramètres.

```sql
SELECT f.ID_FACTURE, f.STATUT, s.LIBELLE
FROM vente.FACTURE f
JOIN (VALUES ('EMISE', N'Émise'), ('PAYEE', N'Payée'), ('ANNULEE', N'Annulée')) AS s(CODE, LIBELLE)
  ON s.CODE = f.STATUT;
```

## TABLESAMPLE et échantillons
@id ECHANTILLON @mots TABLESAMPLE, NEWID, échantillon, aléatoire @version 2005 @regles ECHANTILLON_NEWID
`ORDER BY NEWID()` trie toute la table pour en tirer quelques lignes : coûteux. `TABLESAMPLE (n PERCENT)` lit des pages au hasard (approximatif mais très rapide) ; pour un tirage plus uniforme sur une grosse table, filtrer sur une fonction de hachage de la clé.

```sql
-- Environ 1 % des mouvements, sans tri
SELECT * FROM stock.MOUVEMENT TABLESAMPLE (1 PERCENT);
-- Tirage déterministe reproductible
SELECT ID_MVT FROM stock.MOUVEMENT WHERE ABS(CHECKSUM(ID_MVT)) % 100 = 7;
```

# Expressions de table communes (CTE)

## CTE simple et CTE multiples
@id CTE @mots WITH, CTE, expression de table commune, lisibilité @version 2005 @regles CTE_MULTI_REFERENCE
Une CTE nomme une requête pour la réutiliser dans l'instruction qui suit : lisibilité, découpage par étapes. Elle n'est **pas matérialisée** : référencée deux fois, elle est calculée deux fois ; dans ce cas, une table temporaire indexée peut être préférable. L'instruction précédente doit se terminer par `;`.

```sql
WITH ventes AS (
    SELECT ID_CLIENT, SUM(MONTANT_TTC) AS CA
    FROM vente.FACTURE WHERE DATE_FACTURE >= '20260101'
    GROUP BY ID_CLIENT
), classes AS (
    SELECT ID_CLIENT, CA, NTILE(4) OVER (ORDER BY CA DESC) AS QUARTILE FROM ventes
)
SELECT c.NOM, k.CA, k.QUARTILE
FROM classes k JOIN vente.CLIENT c ON c.ID_CLIENT = k.ID_CLIENT
WHERE k.QUARTILE = 1;
```

## CTE récursive : hiérarchie (nomenclature, organigramme)
@id CTE_RECURSIVE @mots CTE récursive, hiérarchie, arbre, UNION ALL, MAXRECURSION, organigramme, nomenclature @version 2005 @regles RECURSION_SANS_LIMITE
Une CTE récursive comprend un **membre d'ancrage** (les racines) puis, après `UNION ALL`, un **membre récursif** qui référence la CTE. Le niveau et le chemin se calculent au passage. Par défaut la récursion s'arrête en erreur au-delà de 100 niveaux : `OPTION (MAXRECURSION n)` (0 = illimité, à éviter sans garde-fou contre les cycles).

```sql
WITH arbre AS (
    SELECT ID, ID_PARENT, LIBELLE, 0 AS NIVEAU, CAST(LIBELLE AS nvarchar(4000)) AS CHEMIN
    FROM ref.CATEGORIE WHERE ID_PARENT IS NULL
    UNION ALL
    SELECT c.ID, c.ID_PARENT, c.LIBELLE, a.NIVEAU + 1, CAST(a.CHEMIN + N' › ' + c.LIBELLE AS nvarchar(4000))
    FROM ref.CATEGORIE c JOIN arbre a ON c.ID_PARENT = a.ID
    WHERE a.NIVEAU < 20                       -- garde-fou contre les cycles
)
SELECT REPLICATE(N'  ', NIVEAU) + LIBELLE AS ARBORESCENCE, CHEMIN
FROM arbre ORDER BY CHEMIN
OPTION (MAXRECURSION 50);
```

## CTE pour supprimer les doublons
@id DEDOUBLONNER @mots doublons, dédoublonnage, ROW_NUMBER, DELETE, CTE @version 2005
On numérote les lignes de chaque groupe de doublons avec `ROW_NUMBER()`, puis on supprime **à travers la CTE** celles de rang > 1. L'ordre de la fenêtre décide de la ligne gardée.

```sql
WITH d AS (
    SELECT ROW_NUMBER() OVER (PARTITION BY EMAIL ORDER BY DATE_CREATION DESC, ID_CLIENT DESC) AS RN
    FROM ref.CONTACT
)
DELETE FROM d WHERE RN > 1;
```

# Fonctions de fenêtrage

## ROW_NUMBER, RANK, DENSE_RANK, NTILE
@id RANG @mots ROW_NUMBER, RANK, DENSE_RANK, NTILE, OVER, PARTITION BY, classement @version 2005
`OVER (PARTITION BY … ORDER BY …)` calcule sur une fenêtre de lignes sans les regrouper. `ROW_NUMBER` numérote sans ex æquo, `RANK` laisse des trous après les ex æquo (1, 1, 3), `DENSE_RANK` non (1, 1, 2), `NTILE(n)` répartit en n groupes égaux. Un index sur (PARTITION BY, ORDER BY) évite le tri.

```sql
SELECT ID_CLIENT, ID_FACTURE, MONTANT_TTC,
       ROW_NUMBER() OVER (PARTITION BY ID_CLIENT ORDER BY MONTANT_TTC DESC) AS RN,
       RANK()       OVER (ORDER BY MONTANT_TTC DESC) AS RANG_GLOBAL,
       DENSE_RANK() OVER (ORDER BY MONTANT_TTC DESC) AS RANG_DENSE
FROM vente.FACTURE;
```

## Top N par groupe
@id TOP_N_GROUPE @mots top n par groupe, ROW_NUMBER, CROSS APPLY, premier de chaque groupe @version 2005
Deux méthodes : `ROW_NUMBER()` puis filtre sur le rang (une lecture de la table, bon quand les groupes sont nombreux et petits) ; `CROSS APPLY … TOP (n)` (une recherche d'index par groupe, excellent quand il y a peu de groupes et de gros volumes par groupe).

```sql
WITH r AS (
    SELECT ID_ARTICLE, ID_DEPOT, DATE_MVT, QTE,
           ROW_NUMBER() OVER (PARTITION BY ID_ARTICLE ORDER BY DATE_MVT DESC) AS RN
    FROM stock.MOUVEMENT
)
SELECT ID_ARTICLE, ID_DEPOT, DATE_MVT, QTE FROM r WHERE RN = 1;   -- dernier mouvement par article
```

## LAG, LEAD : ligne précédente et suivante
@id LAG_LEAD @mots LAG, LEAD, précédent, suivant, écart, variation @version 2012
`LAG(col, n, défaut)` lit la valeur n lignes avant dans la fenêtre, `LEAD` n lignes après : variations, délais entre événements, détection de changements d'état — sans auto-jointure.

```sql
SELECT ID_CLIENT, DATE_FACTURE, MONTANT_TTC,
       MONTANT_TTC - LAG(MONTANT_TTC, 1, 0) OVER (PARTITION BY ID_CLIENT ORDER BY DATE_FACTURE) AS VARIATION,
       DATEDIFF(DAY, DATE_FACTURE, LEAD(DATE_FACTURE) OVER (PARTITION BY ID_CLIENT ORDER BY DATE_FACTURE)) AS JOURS_AVANT_SUIVANTE
FROM vente.FACTURE;
```

## Cumuls et moyennes mobiles (ROWS BETWEEN)
@id CUMUL @mots cumul, running total, moyenne mobile, ROWS BETWEEN, RANGE, UNBOUNDED PRECEDING @version 2012
`SUM(x) OVER (ORDER BY d ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW)` donne un cumul. Préciser **ROWS** : le cadre par défaut avec ORDER BY est `RANGE`, plus lent (table de travail sur disque) et différent en cas d'ex æquo. Moyenne mobile sur 7 lignes : `ROWS BETWEEN 6 PRECEDING AND CURRENT ROW`.

```sql
SELECT JOUR, CA,
       SUM(CA) OVER (ORDER BY JOUR ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS CA_CUMULE,
       AVG(CA) OVER (ORDER BY JOUR ROWS BETWEEN 6 PRECEDING AND CURRENT ROW) AS MOYENNE_7J
FROM rapport.CA_JOUR;
```

## FIRST_VALUE, LAST_VALUE, PERCENTILE_CONT
@id FIRST_VALUE @mots FIRST_VALUE, LAST_VALUE, PERCENTILE_CONT, PERCENTILE_DISC, médiane, CUME_DIST, PERCENT_RANK @version 2012
`LAST_VALUE` exige un cadre explicite (`ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING`), sinon il renvoie la ligne courante. `PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY x) OVER (PARTITION BY …)` calcule une médiane.

```sql
SELECT DISTINCT ID_DEPOT,
       PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY QTE) OVER (PARTITION BY ID_DEPOT) AS MEDIANE_QTE,
       FIRST_VALUE(DATE_MVT) OVER (PARTITION BY ID_DEPOT ORDER BY DATE_MVT) AS PREMIER_MVT
FROM stock.MOUVEMENT;
```

## Îlots et lacunes (gaps and islands)
@id ILOTS @mots îlots, lacunes, gaps and islands, séquences consécutives, périodes continues @version 2005
Pour regrouper des valeurs consécutives (jours de présence, numéros qui se suivent), la différence entre la valeur et son rang est constante dans un même îlot.

```sql
WITH j AS (
    SELECT ID_EMPLOYE, JOUR,
           DATEADD(DAY, -ROW_NUMBER() OVER (PARTITION BY ID_EMPLOYE ORDER BY JOUR), JOUR) AS GROUPE
    FROM rh.PRESENCE
)
SELECT ID_EMPLOYE, MIN(JOUR) AS DEBUT, MAX(JOUR) AS FIN, COUNT(*) AS NB_JOURS
FROM j GROUP BY ID_EMPLOYE, GROUPE
ORDER BY ID_EMPLOYE, DEBUT;
```

## Clause WINDOW (fenêtres nommées)
@id WINDOW @mots WINDOW, fenêtre nommée, OVER @version 2022
SQL Server 2022 permet de nommer une fenêtre et de la réutiliser : moins de répétitions, moins d'erreurs.

```sql
SELECT ID_CLIENT, DATE_FACTURE, MONTANT_TTC,
       SUM(MONTANT_TTC) OVER w AS CUMUL,
       COUNT(*) OVER w AS RANG
FROM vente.FACTURE
WINDOW w AS (PARTITION BY ID_CLIENT ORDER BY DATE_FACTURE ROWS UNBOUNDED PRECEDING);
```

# Compteurs, séries et numérotation

## Table de nombres (tally) sans boucle
@id TALLY @mots table de nombres, tally, compteur, série, génération de lignes, sans boucle @version 2005 @regles ECRITURE_EN_BOUCLE, SERIE_GENEREE
Générer n lignes par une requête est des centaines de fois plus rapide qu'une boucle WHILE. Le motif des CTE en cascade (10 × 10 × 10…) produit jusqu'à des millions de nombres sans lire de table.

```sql
WITH e1(n) AS (SELECT 1 FROM (VALUES (1),(1),(1),(1),(1),(1),(1),(1),(1),(1)) v(n)),   -- 10
     e2(n) AS (SELECT 1 FROM e1 a CROSS JOIN e1 b),                                       -- 100
     e4(n) AS (SELECT 1 FROM e2 a CROSS JOIN e2 b),                                       -- 10 000
     nombres(n) AS (SELECT TOP (@N) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) FROM e4 a CROSS JOIN e2 b)
SELECT n FROM nombres;
```

## GENERATE_SERIES
@id GENERATE_SERIES @mots GENERATE_SERIES, série, compteur, nombres @version 2022 @regles SERIE_GENEREE
`GENERATE_SERIES(début, fin [, pas])` (2022, niveau de compatibilité 160) renvoie la colonne `value` : la manière la plus simple de générer une suite.

```sql
SELECT DATEADD(DAY, value, '20260101') AS JOUR
FROM GENERATE_SERIES(0, 364);
```

## Table calendrier
@id CALENDRIER @mots calendrier, jours ouvrés, dimension date, semaine ISO, jours fériés @version 2008
Une table calendrier persistée (une ligne par jour, attributs précalculés : année, mois, semaine ISO, jour ouvré, férié) simplifie les rapports et rend les filtres SARGables.

```sql
CREATE TABLE ref.CALENDRIER (
    JOUR date NOT NULL CONSTRAINT PK_CALENDRIER PRIMARY KEY,
    ANNEE smallint NOT NULL, MOIS tinyint NOT NULL, SEMAINE_ISO tinyint NOT NULL,
    JOUR_SEMAINE tinyint NOT NULL, OUVRE bit NOT NULL, FERIE bit NOT NULL DEFAULT 0
);
WITH n AS (SELECT TOP (3653) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS i FROM sys.all_objects a CROSS JOIN sys.all_objects b)
INSERT ref.CALENDRIER (JOUR, ANNEE, MOIS, SEMAINE_ISO, JOUR_SEMAINE, OUVRE)
SELECT d, YEAR(d), MONTH(d), DATEPART(ISO_WEEK, d), (DATEPART(WEEKDAY, d) + @@DATEFIRST - 2) % 7 + 1,
       CASE WHEN (DATEPART(WEEKDAY, d) + @@DATEFIRST - 2) % 7 + 1 <= 5 THEN 1 ELSE 0 END
FROM n CROSS APPLY (SELECT DATEADD(DAY, i, '20200101')) x(d);
```

## IDENTITY, SCOPE_IDENTITY et OUTPUT
@id IDENTITY @mots IDENTITY, SCOPE_IDENTITY, @@IDENTITY, IDENT_CURRENT, clé générée, OUTPUT @version 2005 @regles SCOPE_IDENTITY_MULTI, MAX_PLUS_UN
`SCOPE_IDENTITY()` renvoie la dernière identité générée **dans la portée courante** (pas celle d'un déclencheur, contrairement à `@@IDENTITY`). Pour une insertion multiligne, seule la clause `OUTPUT` restitue toutes les clés. Ne jamais calculer `MAX(ID) + 1` : deux sessions obtiennent la même valeur.

```sql
DECLARE @ids TABLE (ID_COMMANDE int, REF varchar(20));
INSERT vente.COMMANDE (ID_CLIENT, REF_EXTERNE, DATE_COMMANDE)
OUTPUT inserted.ID_COMMANDE, inserted.REF_EXTERNE INTO @ids
SELECT ID_CLIENT, REF, GETDATE() FROM #import;
SELECT * FROM @ids;
```

## SEQUENCE et NEXT VALUE FOR
@id SEQUENCE @mots SEQUENCE, NEXT VALUE FOR, sp_sequence_get_range, compteur partagé, numérotation @version 2012
Une séquence est un compteur indépendant des tables : numéros partagés entre plusieurs tables, numéro connu avant l'insertion, plages réservées (`sp_sequence_get_range`). `CACHE` améliore les performances (des trous possibles après un redémarrage).

```sql
CREATE SEQUENCE vente.SEQ_FACTURE AS int START WITH 1 INCREMENT BY 1 CACHE 50;
DECLARE @num int = NEXT VALUE FOR vente.SEQ_FACTURE;
INSERT vente.FACTURE (NUMERO, ID_CLIENT, DATE_FACTURE) VALUES (@num, @Client, GETDATE());
```

## Compteur métier sans doublon (concurrence)
@id COMPTEUR @mots compteur, numérotation métier, chrono, UPDATE OUTPUT, concurrence, UPDLOCK @version 2005 @regles MAX_PLUS_UN
Pour un compteur métier par clé (numéro de facture par société et par année), une seule instruction `UPDATE … SET @v = COMPTEUR = COMPTEUR + 1` lit et incrémente atomiquement : aucun doublon possible, verrou très court.

```sql
DECLARE @numero int;
UPDATE ref.COMPTEUR WITH (ROWLOCK)
SET @numero = VALEUR = VALEUR + 1
WHERE CODE = 'FACTURE' AND ANNEE = YEAR(GETDATE());
IF @@ROWCOUNT = 0
    THROW 50020, N'Compteur FACTURE absent pour l''année', 1;
```

# Tableaux croisés (PIVOT)

## PIVOT statique
@id PIVOT @mots PIVOT, tableau croisé, colonnes, rotation @version 2005
`PIVOT` transforme des valeurs de lignes en colonnes. La liste des colonnes est fixe ; la requête source ne doit contenir que les colonnes utiles (les autres deviennent des clés de regroupement implicites).

```sql
SELECT ID_CLIENT, [1] AS JANV, [2] AS FEVR, [3] AS MARS
FROM (SELECT ID_CLIENT, MONTH(DATE_FACTURE) AS MOIS, MONTANT_TTC
      FROM vente.FACTURE WHERE DATE_FACTURE >= '20260101' AND DATE_FACTURE < '20260401') AS s
PIVOT (SUM(MONTANT_TTC) FOR MOIS IN ([1], [2], [3])) AS p;
```

## Agrégation conditionnelle (cross-tab)
@id CROSSTAB @mots cross-tab, agrégation conditionnelle, SUM CASE, tableau croisé @version 2000
Souvent plus lisible et plus souple que PIVOT : plusieurs agrégats, plusieurs critères, totaux en une passe.

```sql
SELECT ID_DEPOT,
       SUM(CASE WHEN SENS = 'E' THEN QTE ELSE 0 END) AS ENTREES,
       SUM(CASE WHEN SENS = 'S' THEN QTE ELSE 0 END) AS SORTIES,
       COUNT(CASE WHEN QTE > 1000 THEN 1 END) AS GROS_MOUVEMENTS
FROM stock.MOUVEMENT
GROUP BY ID_DEPOT;
```

## PIVOT dynamique
@id PIVOT_DYNAMIQUE @mots PIVOT dynamique, colonnes variables, STRING_AGG, QUOTENAME, sp_executesql @version 2017 @regles INJECTION
Quand les colonnes ne sont connues qu'à l'exécution, on construit la liste avec `STRING_AGG` (2017+, `FOR XML PATH` avant) et `QUOTENAME` (protection contre l'injection), puis on exécute avec `sp_executesql`.

```sql
DECLARE @cols nvarchar(max), @sql nvarchar(max);
SELECT @cols = STRING_AGG(QUOTENAME(CODE_DEPOT), N', ') WITHIN GROUP (ORDER BY CODE_DEPOT)
FROM ref.DEPOT WHERE ACTIF = 1;
SET @sql = N'SELECT ID_ARTICLE, ' + @cols + N'
FROM (SELECT s.ID_ARTICLE, d.CODE_DEPOT, s.QTE FROM stock.STOCK s JOIN ref.DEPOT d ON d.ID_DEPOT = s.ID_DEPOT) x
PIVOT (SUM(QTE) FOR CODE_DEPOT IN (' + @cols + N')) p;';
EXEC sys.sp_executesql @sql;
```

## UNPIVOT et CROSS APPLY VALUES
@id UNPIVOT @mots UNPIVOT, dépivoter, colonnes en lignes, CROSS APPLY VALUES @version 2008
`UNPIVOT` transforme des colonnes en lignes mais **élimine les NULL** ; `CROSS APPLY (VALUES …)` fait la même chose en gardant les NULL et permet plusieurs colonnes à la fois.

```sql
SELECT b.ID_BUDGET, v.MOIS, v.MONTANT
FROM fin.BUDGET b
CROSS APPLY (VALUES (1, b.M01), (2, b.M02), (3, b.M03), (4, b.M04)) AS v(MOIS, MONTANT);
```

# Chaînes de caractères

## STRING_AGG : concaténer les valeurs d'un groupe
@id STRING_AGG @mots STRING_AGG, concaténation, liste séparée, WITHIN GROUP @version 2017 @regles CONCAT_XML_PATH
`STRING_AGG(expr, séparateur) WITHIN GROUP (ORDER BY …)` concatène les valeurs d'un groupe. Pour dépasser 8 000 octets, convertir l'expression en `nvarchar(max)`. Avant 2017 : `STUFF((SELECT ',' + x … FOR XML PATH(''), TYPE).value('.', 'nvarchar(max)'), 1, 1, '')`.

```sql
SELECT c.ID_COMMANDE,
       STRING_AGG(CAST(a.LIBELLE AS nvarchar(max)), N', ') WITHIN GROUP (ORDER BY a.LIBELLE) AS ARTICLES
FROM vente.LIGNE_COMMANDE c JOIN stock.ARTICLE a ON a.ID_ARTICLE = c.ID_ARTICLE
GROUP BY c.ID_COMMANDE;
```

## Concaténation avec FOR XML PATH (avant 2017)
@id XML_PATH @mots FOR XML PATH, STUFF, concaténation, compatibilité @version 2005 @regles CONCAT_XML_PATH
Technique historique de concaténation ; `TYPE` et `.value()` évitent l'encodage des caractères spéciaux (&amp;, &lt;).

```sql
SELECT c.ID_CLIENT,
       STUFF((SELECT N', ' + t.NUMERO FROM ref.TELEPHONE t WHERE t.ID_CLIENT = c.ID_CLIENT ORDER BY t.NUMERO
              FOR XML PATH(''), TYPE).value('.', 'nvarchar(max)'), 1, 2, N'') AS TELEPHONES
FROM vente.CLIENT c;
```

## STRING_SPLIT : découper une liste
@id STRING_SPLIT @mots STRING_SPLIT, découper, liste, CSV, ordinal, paramètre liste @version 2016 @regles DECOUPAGE_MAISON
`STRING_SPLIT(chaîne, séparateur)` renvoie une ligne par élément (colonne `value`). L'argument `enable_ordinal` (2022) ajoute la position (`ordinal`). Une fonction de découpage maison (boucle ou récursion) est bien plus lente. Pour des listes de paramètres, un paramètre table (TVP) est encore préférable.

```sql
DECLARE @liste varchar(max) = '12,45,78';
SELECT a.ID_ARTICLE, a.LIBELLE
FROM stock.ARTICLE a
JOIN STRING_SPLIT(@liste, ',') s ON a.ID_ARTICLE = TRY_CAST(s.value AS int);
-- 2022 : position
SELECT value, ordinal FROM STRING_SPLIT('a;b;c', ';', 1);
```

## CONCAT, CONCAT_WS et +
@id CONCAT @mots CONCAT, CONCAT_WS, +, concaténation, NULL @version 2012
Avec `+`, un seul NULL rend tout le résultat NULL. `CONCAT` traite NULL comme une chaîne vide ; `CONCAT_WS(séparateur, …)` (2017) ignore les NULL et n'ajoute pas de séparateur en trop.

```sql
SELECT CONCAT_WS(N' ', CIVILITE, PRENOM, NOM) AS NOM_COMPLET,
       CONCAT(CP, N' ', VILLE) AS LOCALITE
FROM vente.CLIENT;
```

## TRIM, LTRIM, RTRIM, TRANSLATE, REPLACE
@id TRIM @mots TRIM, LTRIM, RTRIM, TRANSLATE, REPLACE, nettoyage @version 2017 @regles TRIM_IMBRIQUE
`TRIM` (2017) retire les espaces (ou les caractères indiqués) aux deux extrémités ; 2022 ajoute `LTRIM(x, caractères)`. `TRANSLATE(x, 'abc', 'xyz')` remplace caractère par caractère en un appel (plutôt que des REPLACE imbriqués).

```sql
SELECT TRIM(CODE) AS CODE_PROPRE,
       TRANSLATE(TELEPHONE, '.-/', '   ') AS TEL_ESPACES,
       REPLACE(TRANSLATE(TELEPHONE, '.-/', '   '), ' ', '') AS TEL_COMPACT
FROM ref.CONTACT;
```

## LIKE, PATINDEX et motifs
@id LIKE @mots LIKE, PATINDEX, motif, joker, %, _, [], ESCAPE, recherche texte @version 2000 @regles LIKE_DEBUT
`%` = n caractères, `_` = un caractère, `[a-c]` = un caractère de l'intervalle, `[^0-9]` = tout sauf un chiffre. `LIKE 'abc%'` utilise un index ; `LIKE '%abc'` lit tout (envisager une colonne inversée ou la recherche en texte intégral). `ESCAPE` permet de chercher un % littéral.

```sql
SELECT CODE FROM stock.ARTICLE WHERE CODE LIKE 'AB[0-9][0-9]%';
SELECT REMISE FROM vente.LIGNE WHERE LIBELLE LIKE '%10!%%' ESCAPE '!';
SELECT PATINDEX('%[0-9]%', 'Réf ABX42') AS POSITION_PREMIER_CHIFFRE;   -- 8
```

## CHARINDEX, SUBSTRING, LEFT, RIGHT, LEN
@id SOUS_CHAINES @mots CHARINDEX, SUBSTRING, LEFT, RIGHT, LEN, DATALENGTH, extraction @version 2000
`LEN` ignore les espaces de fin, `DATALENGTH` compte les octets (2 par caractère en nvarchar). `CHARINDEX(cherché, texte [, début])` renvoie 0 si absent.

```sql
SELECT EMAIL,
       LEFT(EMAIL, CHARINDEX('@', EMAIL) - 1) AS UTILISATEUR,
       SUBSTRING(EMAIL, CHARINDEX('@', EMAIL) + 1, LEN(EMAIL)) AS DOMAINE
FROM ref.CONTACT WHERE CHARINDEX('@', EMAIL) > 0;
```

## FORMAT ou CONVERT
@id FORMAT @mots FORMAT, CONVERT, style, mise en forme, culture @version 2012 @regles FORMAT_LENT
`FORMAT` (2012) s'appuie sur le CLR .NET : souple (cultures, motifs) mais 10 à 50 fois plus lent que `CONVERT` avec un style. À réserver à quelques lignes ; pour des volumes, `CONVERT(varchar, d, 103)` (jj/mm/aaaa), `112` (aaaammjj), `120` (ODBC).

```sql
SELECT CONVERT(char(10), DATE_FACTURE, 103) AS DATE_FR,
       CONVERT(char(8), DATE_FACTURE, 112) AS DATE_ISO,
       FORMAT(MONTANT_TTC, 'N2', 'fr-FR') AS MONTANT_AFFICHE      -- quelques lignes seulement
FROM vente.FACTURE WHERE ID_FACTURE = @Id;
```

## REPLICATE, RIGHT : compléter par des zéros
@id PADDING @mots REPLICATE, zéros, complétion, padding, numéro formaté @version 2000
```sql
SELECT RIGHT(REPLICATE('0', 8) + CAST(ID_CLIENT AS varchar(8)), 8) AS CODE_8,
       'FA' + CAST(YEAR(DATE_FACTURE) AS char(4)) + RIGHT('000000' + CAST(NUMERO AS varchar(6)), 6) AS NUMERO_FACTURE
FROM vente.FACTURE;
```

## QUOTENAME et noms d'objets dynamiques
@id QUOTENAME @mots QUOTENAME, crochets, injection, nom d'objet, SQL dynamique @version 2005 @regles INJECTION
`QUOTENAME(nom)` entoure de crochets en doublant les `]` : indispensable pour insérer un nom d'objet (impossible à paramétrer) dans du SQL dynamique. `QUOTENAME(valeur, '''')` produit un littéral chaîne correctement échappé.

```sql
DECLARE @table sysname = N'CLIENT', @sql nvarchar(max);
IF OBJECT_ID(N'vente.' + QUOTENAME(@table)) IS NULL THROW 50030, N'Table inconnue', 1;
SET @sql = N'SELECT COUNT_BIG(*) FROM vente.' + QUOTENAME(@table) + N';';
EXEC sys.sp_executesql @sql;
```

## COLLATE : comparaisons sensibles ou non à la casse et aux accents
@id COLLATE @mots COLLATE, classement, casse, accents, CI, CS, AI, AS @version 2000
Le classement de la colonne décide des comparaisons et des tris. `COLLATE` le change dans une expression (attention : appliqué à la colonne, il empêche l'utilisation de l'index). Utile pour un contrôle sensible à la casse ou pour joindre des colonnes de classements différents.

```sql
SELECT NOM FROM vente.CLIENT WHERE NOM COLLATE French_CI_AI = N'helene';     -- Hélène, HELENE…
SELECT CODE FROM ref.PARAM WHERE CODE = 'Mode' COLLATE Latin1_General_CS_AS;  -- casse exacte
```

# Dates et heures

## Types de date et plages semi-ouvertes
@id DATES @mots date, datetime, datetime2, smalldatetime, time, datetimeoffset, plage, BETWEEN, semi-ouverte @version 2008 @regles BETWEEN_DATES, DATETIME_ANCIEN, DATE_AMBIGUE
Préférer `date` (3 octets) quand l'heure est inutile, `datetime2(n)` pour un horodatage (précision choisie, 6 à 8 octets) ; `datetime` arrondit au 1/300 s. Filtrer une période par **plage semi-ouverte** `>= début AND < lendemain_de_fin` : `BETWEEN '2026-03-01' AND '2026-03-31'` oublie la journée du 31 après minuit. Écrire les littéraux au format `'AAAAMMJJ'` (indépendant de la langue).

```sql
SELECT ID_FACTURE FROM vente.FACTURE
WHERE DATE_FACTURE >= '20260301' AND DATE_FACTURE < '20260401';
```

## DATEADD, DATEDIFF, DATEPART, DATENAME
@id DATEADD @mots DATEADD, DATEDIFF, DATEDIFF_BIG, DATEPART, DATENAME, YEAR, MONTH, DAY, calcul de dates @version 2000
`DATEDIFF(MONTH, a, b)` compte les **frontières** franchies (31/01 → 01/02 = 1 mois). `DATEDIFF_BIG` (2016) évite le dépassement en millisecondes. Début du mois : `DATEADD(MONTH, DATEDIFF(MONTH, 0, d), 0)` ou `DATETRUNC(MONTH, d)` (2022).

```sql
SELECT DATEADD(DAY, 30, DATE_FACTURE) AS ECHEANCE_30J,
       DATEDIFF(DAY, DATE_FACTURE, DATE_PAIEMENT) AS DELAI_PAIEMENT,
       DATEADD(MONTH, DATEDIFF(MONTH, 0, DATE_FACTURE), 0) AS DEBUT_DE_MOIS,
       DATENAME(WEEKDAY, DATE_FACTURE) AS JOUR
FROM vente.FACTURE;
```

## EOMONTH, DATEFROMPARTS, DATETRUNC, DATE_BUCKET
@id EOMONTH @mots EOMONTH, fin de mois, DATEFROMPARTS, DATETRUNC, DATE_BUCKET, tranche de temps @version 2012 @regles FIN_DE_MOIS
`EOMONTH(d [, décalage])` (2012) donne le dernier jour du mois ; `DATEFROMPARTS(a, m, j)` construit une date ; `DATETRUNC(partie, d)` (2022) tronque ; `DATE_BUCKET(partie, n, d)` (2022) range dans des tranches régulières (par 15 minutes…).

```sql
SELECT EOMONTH(GETDATE()) AS FIN_MOIS, EOMONTH(GETDATE(), -1) AS FIN_MOIS_PRECEDENT,
       DATEFROMPARTS(YEAR(GETDATE()), 1, 1) AS DEBUT_ANNEE;
-- 2022 : mesures regroupées par tranches de 15 minutes
SELECT DATE_BUCKET(MINUTE, 15, HORODATAGE) AS TRANCHE, AVG(VALEUR) AS MOYENNE
FROM mesure.CAPTEUR GROUP BY DATE_BUCKET(MINUTE, 15, HORODATAGE);
```

## AT TIME ZONE et fuseaux horaires
@id FUSEAUX @mots AT TIME ZONE, datetimeoffset, fuseau horaire, UTC, heure d'été, SYSDATETIMEOFFSET @version 2016
Stocker en UTC (`SYSUTCDATETIME()`), convertir à l'affichage avec `AT TIME ZONE` (2016) qui gère l'heure d'été (liste dans `sys.time_zone_info`).

```sql
SELECT HORODATAGE_UTC,
       HORODATAGE_UTC AT TIME ZONE 'UTC' AT TIME ZONE 'Romance Standard Time' AS HEURE_PARIS
FROM journal.EVENEMENT;
```

## Semaine ISO et jour de la semaine indépendant de DATEFIRST
@id SEMAINE_ISO @mots ISO_WEEK, semaine ISO, DATEFIRST, jour de la semaine, lundi @version 2008
`DATEPART(ISO_WEEK, d)` suit la norme ISO 8601 (semaine du jeudi). `DATEPART(WEEKDAY, d)` dépend de `SET DATEFIRST` (donc de la langue de la connexion) : la formule `(DATEPART(WEEKDAY, d) + @@DATEFIRST - 2) % 7 + 1` donne toujours lundi = 1.

```sql
SELECT d, DATEPART(ISO_WEEK, d) AS SEMAINE_ISO, (DATEPART(WEEKDAY, d) + @@DATEFIRST - 2) % 7 + 1 AS JOUR_LUNDI_1
FROM (VALUES (CAST('20261231' AS date)), ('20270101')) v(d);
```

# JSON et XML

## OPENJSON : lire du JSON
@id OPENJSON @mots OPENJSON, JSON, WITH, lecture JSON, tableau JSON @version 2016
`OPENJSON(json) WITH (colonne type '$.chemin', …)` transforme un document JSON en table typée (niveau de compatibilité 130+). `AS JSON` garde un sous-objet tel quel pour un second OPENJSON.

```sql
DECLARE @j nvarchar(max) = N'{"client": 42, "lignes": [{"article": 7, "qte": 3}, {"article": 9, "qte": 1}]}';
SELECT JSON_VALUE(@j, '$.client') AS CLIENT, l.ARTICLE, l.QTE
FROM OPENJSON(@j, '$.lignes') WITH (ARTICLE int '$.article', QTE int '$.qte') AS l;
```

## FOR JSON : produire du JSON
@id FOR_JSON @mots FOR JSON, PATH, AUTO, INCLUDE_NULL_VALUES, WITHOUT_ARRAY_WRAPPER, JSON @version 2016
`FOR JSON PATH` construit le JSON d'après les alias (`'client.nom'` crée un objet imbriqué) ; une sous-requête `FOR JSON PATH` produit un tableau imbriqué.

```sql
SELECT c.ID_CLIENT AS id, c.NOM AS [client.nom],
       (SELECT f.ID_FACTURE AS id, f.MONTANT_TTC AS montant FROM vente.FACTURE f
        WHERE f.ID_CLIENT = c.ID_CLIENT FOR JSON PATH) AS factures
FROM vente.CLIENT c WHERE c.ID_CLIENT = @Id
FOR JSON PATH, WITHOUT_ARRAY_WRAPPER;
```

## JSON_VALUE, JSON_QUERY, JSON_MODIFY, ISJSON, JSON_OBJECT
@id JSON_FONCTIONS @mots JSON_VALUE, JSON_QUERY, JSON_MODIFY, ISJSON, JSON_OBJECT, JSON_ARRAY, JSON_PATH_EXISTS @version 2016
`JSON_VALUE` extrait un scalaire, `JSON_QUERY` un objet ou tableau, `JSON_MODIFY` modifie, `ISJSON` valide. 2022 ajoute `JSON_OBJECT`, `JSON_ARRAY`, `JSON_PATH_EXISTS`. Une colonne calculée sur `JSON_VALUE` peut être indexée.

```sql
ALTER TABLE ref.PARAMETRE ADD MODE AS JSON_VALUE(CONFIG, '$.mode');
CREATE INDEX IX_PARAMETRE_MODE ON ref.PARAMETRE (MODE);
UPDATE ref.PARAMETRE SET CONFIG = JSON_MODIFY(CONFIG, '$.mode', 'batch') WHERE ID = @Id AND ISJSON(CONFIG) = 1;
```

## XML : nodes(), value(), FOR XML
@id XML @mots XML, nodes, value, query, exist, FOR XML, XQuery @version 2005
Les méthodes du type `xml` : `nodes()` éclate en lignes, `value()` extrait un scalaire typé, `exist()` teste (utilisable dans WHERE), `query()` renvoie un fragment. Les index XML accélèrent les gros documents.

```sql
DECLARE @x xml = N'<cmd client="42"><l art="7" qte="3"/><l art="9" qte="1"/></cmd>';
SELECT @x.value('(/cmd/@client)[1]', 'int') AS CLIENT,
       n.l.value('@art', 'int') AS ARTICLE, n.l.value('@qte', 'int') AS QTE
FROM @x.nodes('/cmd/l') AS n(l);
```

# Écritures (DML)

## INSERT : VALUES, SELECT, EXEC, colonnes explicites
@id INSERT @mots INSERT, INSERT INTO, VALUES, INSERT SELECT, INSERT EXEC, DEFAULT VALUES @version 2008 @regles INSERT_SANS_COLONNES
Toujours lister les colonnes cibles : l'instruction résiste aux ajouts de colonnes. `INSERT … VALUES (…), (…)` insère jusqu'à 1 000 lignes ; `INSERT … SELECT` pour des volumes ; `INSERT … EXEC` récupère le résultat d'une procédure (une seule par chaîne d'appels, pas d'imbrication).

```sql
INSERT INTO ref.DEPOT (CODE_DEPOT, LIBELLE, ACTIF)
VALUES ('NTE', N'Nantes', 1), ('LYS', N'Lyon', 1);

INSERT INTO rapport.CA_JOUR (JOUR, CA)
SELECT CAST(DATE_FACTURE AS date), SUM(MONTANT_TTC)
FROM vente.FACTURE WHERE DATE_FACTURE >= @Debut GROUP BY CAST(DATE_FACTURE AS date);
```

## SELECT INTO : créer et remplir une table
@id SELECT_INTO @mots SELECT INTO, création de table, journalisation minimale, table temporaire @version 2000 @regles SELECT_INTO_PERMANENT
`SELECT … INTO #t FROM …` crée la table et la remplit en une opération peu journalisée (et parallèle depuis 2014) : idéal pour les tables temporaires de travail. Pour une table permanente, préférer un `CREATE TABLE` explicite (types, contraintes, index maîtrisés).

```sql
SELECT f.ID_CLIENT, SUM(f.MONTANT_TTC) AS CA
INTO #ca_client
FROM vente.FACTURE f WHERE f.DATE_FACTURE >= '20260101'
GROUP BY f.ID_CLIENT;
CREATE UNIQUE CLUSTERED INDEX CX ON #ca_client (ID_CLIENT);
```

## UPDATE avec jointure
@id UPDATE @mots UPDATE, UPDATE FROM, jointure, mise à jour ensembliste @version 2005 @regles SANS_WHERE, ECRITURE_EN_BOUCLE
`UPDATE alias SET … FROM table alias JOIN …` met à jour à partir d'autres tables en une instruction. Si la jointure ramène plusieurs lignes pour une même cible, la valeur retenue est imprévisible : agréger d'abord.

```sql
UPDATE s SET s.QTE = s.QTE + m.TOTAL, s.DATE_MAJ = SYSDATETIME()
FROM stock.STOCK AS s
JOIN (SELECT ID_ARTICLE, ID_DEPOT, SUM(QTE) AS TOTAL
      FROM stock.MOUVEMENT WHERE TRAITE = 0 GROUP BY ID_ARTICLE, ID_DEPOT) AS m
  ON m.ID_ARTICLE = s.ID_ARTICLE AND m.ID_DEPOT = s.ID_DEPOT;
```

## DELETE avec jointure et TRUNCATE
@id DELETE @mots DELETE, DELETE FROM, TRUNCATE TABLE, purge, jointure @version 2005 @regles SANS_WHERE
`DELETE` journalise chaque ligne et déclenche les déclencheurs ; `TRUNCATE TABLE` désalloue les pages (journalisation minimale, réinitialise l'IDENTITY, impossible si la table est référencée par une clé étrangère).

```sql
DELETE m
FROM stock.MOUVEMENT AS m
JOIN stock.ARTICLE AS a ON a.ID_ARTICLE = m.ID_ARTICLE
WHERE a.OBSOLETE = 1 AND m.DATE_MVT < DATEADD(YEAR, -5, GETDATE());

TRUNCATE TABLE travail.IMPORT_TEMP;
```

## Traitement par lots (purge, mise à jour massive)
@id PAR_LOTS @mots lots, batch, DELETE TOP, purge, escalade de verrous, journal @version 2005 @regles ECRITURE_MASSIVE, TRANSACTION_LONGUE
Supprimer ou modifier des millions de lignes en une instruction gonfle le journal, bloque la table (escalade au-delà de ~5 000 verrous) et pénalise les autres sessions. Traiter par lots de quelques milliers, chacun dans sa propre transaction.

```sql
DECLARE @n int = 1;
WHILE @n > 0
BEGIN
    DELETE TOP (5000) FROM journal.TRACE WHERE HORODATAGE < DATEADD(MONTH, -6, SYSDATETIME());
    SET @n = @@ROWCOUNT;
    -- laisser respirer le serveur et le journal
    IF @n > 0 WAITFOR DELAY '00:00:00.200';
END;
```

## MERGE : synchroniser une table
@id MERGE @mots MERGE, upsert, synchronisation, WHEN MATCHED, WHEN NOT MATCHED, HOLDLOCK, OUTPUT $action @version 2008 @regles MERGE_CONCURRENCE
`MERGE` insère, met à jour et supprime en une instruction d'après une source. Précautions : terminer par `;`, ajouter `WITH (HOLDLOCK)` sur la cible en cas d'accès concurrents (sinon violations de clé possibles), éviter les conditions complexes dans `WHEN MATCHED AND …`. Pour un simple « insérer sinon mettre à jour », la paire UPDATE puis INSERT est souvent plus prévisible.

```sql
MERGE ref.ARTICLE WITH (HOLDLOCK) AS c
USING #import_articles AS s ON c.CODE = s.CODE
WHEN MATCHED AND (c.LIBELLE <> s.LIBELLE OR c.PRIX <> s.PRIX)
    THEN UPDATE SET c.LIBELLE = s.LIBELLE, c.PRIX = s.PRIX
WHEN NOT MATCHED BY TARGET
    THEN INSERT (CODE, LIBELLE, PRIX) VALUES (s.CODE, s.LIBELLE, s.PRIX)
WHEN NOT MATCHED BY SOURCE AND c.ACTIF = 1
    THEN UPDATE SET c.ACTIF = 0
OUTPUT $action, inserted.CODE;
```

## Upsert sans MERGE (concurrence maîtrisée)
@id UPSERT @mots upsert, insérer sinon mettre à jour, UPDLOCK, SERIALIZABLE, concurrence @version 2005
Le motif sûr en concurrence : `UPDATE` avec `UPDLOCK, SERIALIZABLE` (verrou de plage), puis `INSERT` si rien n'a été mis à jour, dans une même transaction.

```sql
SET XACT_ABORT ON;
BEGIN TRANSACTION;
UPDATE ref.PREFERENCE WITH (UPDLOCK, SERIALIZABLE) SET VALEUR = @Valeur WHERE ID_UTILISATEUR = @Id AND CLE = @Cle;
IF @@ROWCOUNT = 0
    INSERT ref.PREFERENCE (ID_UTILISATEUR, CLE, VALEUR) VALUES (@Id, @Cle, @Valeur);
COMMIT TRANSACTION;
```

## OUTPUT : récupérer les lignes modifiées
@id OUTPUT @mots OUTPUT, inserted, deleted, OUTPUT INTO, audit, archivage @version 2005
La clause `OUTPUT` (INSERT, UPDATE, DELETE, MERGE) renvoie ou insère les valeurs avant (`deleted`) et après (`inserted`) : archivage en une passe, audit, récupération des clés générées.

```sql
-- Archive et purge en une seule instruction
DELETE FROM vente.COMMANDE
OUTPUT deleted.ID_COMMANDE, deleted.ID_CLIENT, deleted.DATE_COMMANDE, SYSDATETIME()
  INTO archive.COMMANDE (ID_COMMANDE, ID_CLIENT, DATE_COMMANDE, DATE_ARCHIVAGE)
WHERE STATUT = 'SOLDEE' AND DATE_COMMANDE < '20200101';
```

## BULK INSERT et OPENROWSET(BULK)
@id BULK_INSERT @mots BULK INSERT, OPENROWSET, import CSV, chargement massif, FORMAT CSV, TABLOCK @version 2017
`BULK INSERT` charge un fichier (accessible par le service SQL Server) ; `FORMAT = 'CSV'` (2017) gère les guillemets. Avec `TABLOCK` sur un tas ou une table vide, en mode de récupération SIMPLE ou BULK_LOGGED, la journalisation est minimale.

```sql
BULK INSERT travail.IMPORT_ARTICLES
FROM 'D:\Echanges\articles.csv'
WITH (FORMAT = 'CSV', FIRSTROW = 2, FIELDTERMINATOR = ';', CODEPAGE = '65001', TABLOCK);

SELECT * FROM OPENROWSET(BULK 'D:\Echanges\articles.csv', FORMAT = 'CSV', FIRSTROW = 2,
                         FORMATFILE = 'D:\Echanges\articles.fmt') AS f;
```

# Transactions et gestion des erreurs

## Modèle de procédure : TRY … CATCH, transaction, XACT_ABORT
@id TRY_CATCH @mots TRY, CATCH, BEGIN TRY, BEGIN CATCH, THROW, XACT_ABORT, transaction, gestion d'erreur, modèle @version 2012 @regles XACT_ABORT_ABSENT, CATCH_VIDE, ERREUR_NON_RELANCEE, ROLLBACK_SANS_TRANCOUNT
Le modèle recommandé : `SET XACT_ABORT ON` (toute erreur annule la transaction, y compris les dépassements de délai côté client), transaction dans le TRY, dans le CATCH annulation si `@@TRANCOUNT > 0` puis `THROW;` pour relancer l'erreur d'origine (numéro, message, ligne). Un CATCH qui « avale » l'erreur cache les incidents.

```sql
CREATE OR ALTER PROCEDURE vente.VALIDER_COMMANDE @IdCommande int
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    BEGIN TRY
        BEGIN TRANSACTION;
        UPDATE vente.COMMANDE SET STATUT = 'VALIDEE' WHERE ID_COMMANDE = @IdCommande AND STATUT = 'SAISIE';
        IF @@ROWCOUNT = 0 THROW 50001, N'Commande introuvable ou déjà validée', 1;
        INSERT stock.RESERVATION (ID_ARTICLE, QTE, ID_COMMANDE)
        SELECT ID_ARTICLE, QTE, ID_COMMANDE FROM vente.LIGNE_COMMANDE WHERE ID_COMMANDE = @IdCommande;
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
```

## THROW et RAISERROR
@id THROW @mots THROW, RAISERROR, erreur utilisateur, sévérité, message, NOWAIT @version 2012 @regles THROW_PLUTOT
`THROW numéro (≥ 50000), message, état` (2012) lève une erreur de sévérité 16 et interrompt le lot ; sans argument, dans un CATCH, il relance l'erreur courante. `RAISERROR` reste utile pour les messages informatifs immédiats (`sévérité 0 … WITH NOWAIT`, suivi d'avancement) et le formatage `%s`, `%d`. L'instruction qui précède THROW doit finir par `;`.

```sql
IF @Qte <= 0
    THROW 50002, N'La quantité doit être positive', 1;

DECLARE @msg nvarchar(200) = FORMATMESSAGE(N'Lot %d traité : %d lignes', @Lot, @Lignes);
RAISERROR(@msg, 0, 1) WITH NOWAIT;      -- message immédiat, sans erreur
```

## Fonctions d'erreur et XACT_STATE
@id ERREURS_FONCTIONS @mots ERROR_MESSAGE, ERROR_NUMBER, ERROR_LINE, ERROR_PROCEDURE, ERROR_SEVERITY, ERROR_STATE, XACT_STATE, @@ERROR, journalisation @version 2005
Dans un CATCH, `ERROR_*()` décrivent l'erreur. `XACT_STATE()` : 1 = transaction valide (validable), -1 = transaction condamnée (seul ROLLBACK est possible), 0 = aucune. `@@ERROR` est remis à zéro par chaque instruction (même un IF) : le lire immédiatement ou ne plus l'utiliser.

```sql
BEGIN CATCH
    DECLARE @etat int = XACT_STATE();
    IF @etat <> 0 ROLLBACK TRANSACTION;
    INSERT journal.ERREUR (QUAND, NUMERO, MESSAGE_, LIGNE, PROCEDURE_)
    VALUES (SYSDATETIME(), ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), ERROR_PROCEDURE());
    THROW;
END CATCH;
```

## BEGIN TRAN, COMMIT, ROLLBACK, SAVE TRANSACTION
@id TRANSACTIONS @mots BEGIN TRANSACTION, COMMIT, ROLLBACK, SAVE TRANSACTION, @@TRANCOUNT, transaction imbriquée, point de sauvegarde @version 2000 @regles TRANSACTION_LONGUE, ROLLBACK_SANS_TRANCOUNT
Il n'y a pas de vraie transaction imbriquée : un `COMMIT` interne décrémente seulement `@@TRANCOUNT`, un `ROLLBACK` (sans nom) annule **tout**. `SAVE TRANSACTION nom` + `ROLLBACK TRANSACTION nom` annule une partie seulement. Garder les transactions courtes : aucune interaction utilisateur, aucun appel externe, pas de boucle longue à l'intérieur.

```sql
BEGIN TRANSACTION;
INSERT vente.COMMANDE (ID_CLIENT, DATE_COMMANDE) VALUES (@Client, SYSDATETIME());
SAVE TRANSACTION avant_options;
BEGIN TRY
    EXEC vente.AJOUTER_OPTIONS @Client;
END TRY
BEGIN CATCH
    IF XACT_STATE() = 1 ROLLBACK TRANSACTION avant_options;   -- options abandonnées, commande gardée
END CATCH;
COMMIT TRANSACTION;
```

## Niveaux d'isolation, SNAPSHOT et RCSI
@id ISOLATION @mots SET TRANSACTION ISOLATION LEVEL, READ COMMITTED, READ UNCOMMITTED, REPEATABLE READ, SERIALIZABLE, SNAPSHOT, RCSI, READ_COMMITTED_SNAPSHOT, NOLOCK @version 2005 @regles ISOLATION_SERIALIZABLE, NOLOCK
`READ COMMITTED` (défaut) bloque les lecteurs derrière les écrivains. Avec `READ_COMMITTED_SNAPSHOT ON` (RCSI, option de base), les lectures voient la dernière version validée sans attendre (versions dans tempdb) : la réponse saine aux blocages, au lieu de `NOLOCK`/`READ UNCOMMITTED` qui lisent des données non validées, en double ou manquantes. `SNAPSHOT` donne une image cohérente de toute la transaction ; `SERIALIZABLE` verrouille des plages (risque d'interblocages).

```sql
ALTER DATABASE GESTION SET READ_COMMITTED_SNAPSHOT ON WITH ROLLBACK IMMEDIATE;   -- une fois, en maintenance
ALTER DATABASE GESTION SET ALLOW_SNAPSHOT_ISOLATION ON;

SET TRANSACTION ISOLATION LEVEL SNAPSHOT;
BEGIN TRANSACTION;
SELECT SUM(QTE) FROM stock.STOCK;          -- image cohérente pendant toute la transaction
SELECT COUNT(*) FROM stock.MOUVEMENT;
COMMIT TRANSACTION;
```

## Indications de verrouillage : UPDLOCK, READPAST, ROWLOCK
@id VERROUS @mots UPDLOCK, HOLDLOCK, READPAST, ROWLOCK, TABLOCK, NOLOCK, file d'attente, verrou @version 2005 @regles INDICATION_FORCEE
`UPDLOCK` lit en réservant la ligne pour une mise à jour (évite les interblocages lecture puis écriture) ; `READPAST` saute les lignes verrouillées : avec `UPDLOCK`, il réalise une **file de travail** consommée par plusieurs processus en parallèle sans attente.

```sql
-- Prendre le prochain travail libre (plusieurs consommateurs en parallèle)
WITH prochain AS (
    SELECT TOP (1) * FROM travail.FILE WITH (UPDLOCK, READPAST, ROWLOCK)
    WHERE ETAT = 'ATTENTE' ORDER BY PRIORITE, ID
)
UPDATE prochain SET ETAT = 'EN_COURS', DEBUT = SYSDATETIME()
OUTPUT inserted.ID, inserted.PARAMETRES;
```

## sp_getapplock : verrou applicatif
@id APPLOCK @mots sp_getapplock, sp_releaseapplock, verrou applicatif, exclusion mutuelle, sérialisation @version 2005
Pour qu'un traitement ne tourne qu'une fois à la fois (calcul de clôture, import), un verrou applicatif nommé est plus sûr qu'une table « drapeau ».

```sql
BEGIN TRANSACTION;
DECLARE @r int;
EXEC @r = sys.sp_getapplock @Resource = N'CLOTURE_MENSUELLE', @LockMode = N'Exclusive', @LockOwner = N'Transaction', @LockTimeout = 0;
IF @r < 0
BEGIN
    ROLLBACK TRANSACTION;
    THROW 50040, N'Clôture déjà en cours', 1;
END;
EXEC fin.CLOTURER @Mois;
COMMIT TRANSACTION;          -- libère le verrou
```

## Reprise automatique après un interblocage (deadlock)
@id DEADLOCK @mots deadlock, interblocage, 1205, nouvelle tentative, retry @version 2012
L'erreur 1205 désigne une victime d'interblocage : la transaction peut être rejouée. On limite le nombre de tentatives et on attend un peu entre deux essais. Réduire d'abord les causes : ordre d'accès identique aux tables, index sur les filtres, transactions courtes, RCSI.

```sql
DECLARE @essai int = 1;
WHILE @essai <= 3
BEGIN
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC stock.TRANSFERER @De = 1, @Vers = 2, @Article = 7, @Qte = 10;
        COMMIT TRANSACTION;
        BREAK;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        IF ERROR_NUMBER() <> 1205 OR @essai = 3 THROW;
        SET @essai += 1;
        WAITFOR DELAY '00:00:00.300';
    END CATCH;
END;
```

# Programmation T-SQL

## DECLARE, SET et SELECT pour les variables
@id VARIABLES @mots DECLARE, SET, SELECT @variable, variable, affectation, initialisation @version 2008 @regles VARIABLE_MULTI_LIGNES
`DECLARE @v type = valeur` (2008) déclare et initialise. `SET` affecte une valeur et échoue si la sous-requête renvoie plusieurs lignes ; `SELECT @v = col FROM …` affecte plusieurs variables en une lecture mais, si la requête renvoie plusieurs lignes, garde **la dernière** (sans erreur), et si elle n'en renvoie **aucune**, laisse la variable **inchangée**.

```sql
DECLARE @Client int = 42, @Nom nvarchar(100), @Ca decimal(18, 2) = 0;
SELECT @Nom = NOM FROM vente.CLIENT WHERE ID_CLIENT = @Client;      -- une ligne attendue (clé)
SET @Ca = (SELECT SUM(MONTANT_TTC) FROM vente.FACTURE WHERE ID_CLIENT = @Client);
SET @Ca += 100;                                                      -- opérateurs composés += -= *= /=
```

## IF … ELSE, BEGIN … END
@id IF @mots IF, ELSE, BEGIN, END, condition, bloc @version 2000
`IF` ne contrôle que l'instruction suivante : un bloc de plusieurs instructions doit être entouré de `BEGIN … END` (sinon la seconde instruction s'exécute toujours). Une condition peut être une expression booléenne ou `EXISTS (…)`.

```sql
IF NOT EXISTS (SELECT 1 FROM vente.CLIENT WHERE ID_CLIENT = @Client)
BEGIN
    INSERT vente.CLIENT (ID_CLIENT, NOM) VALUES (@Client, @Nom);
    PRINT N'Client créé';
END
ELSE IF @Nom IS NOT NULL
    UPDATE vente.CLIENT SET NOM = @Nom WHERE ID_CLIENT = @Client;
```

## WHILE, BREAK, CONTINUE
@id WHILE @mots WHILE, BREAK, CONTINUE, boucle, itération @version 2000 @regles ECRITURE_EN_BOUCLE
Les boucles servent à découper un traitement en lots ou à piloter des étapes, pas à traiter des lignes une à une (une instruction ensembliste est presque toujours plus rapide). `BREAK` sort, `CONTINUE` passe à l'itération suivante.

```sql
DECLARE @annee int = 2020;
WHILE @annee <= YEAR(GETDATE())
BEGIN
    IF EXISTS (SELECT 1 FROM rapport.CLOTURE WHERE ANNEE = @annee) BEGIN SET @annee += 1; CONTINUE; END;
    EXEC rapport.CALCULER_ANNEE @annee;
    SET @annee += 1;
END;
```

## GOTO, RETURN, WAITFOR
@id GOTO_RETURN @mots GOTO, RETURN, WAITFOR, DELAY, TIME, étiquette, code retour @version 2000
`RETURN [entier]` quitte la procédure (code retour lisible par `EXEC @rc = …`). `GOTO etiquette` saute à une étiquette du même lot (à réserver à une sortie commune de nettoyage). `WAITFOR DELAY 'hh:mm:ss'` attend une durée, `WAITFOR TIME 'hh:mm'` une heure.

```sql
CREATE OR ALTER PROCEDURE outil.ATTENDRE_FICHIER @Chemin nvarchar(260)
AS
BEGIN
    DECLARE @essais int = 0, @existe int;
    WHILE @essais < 30
    BEGIN
        EXEC master.dbo.xp_fileexist @Chemin, @existe OUTPUT;
        IF @existe = 1 RETURN 0;
        SET @essais += 1;
        WAITFOR DELAY '00:00:10';
    END;
    RETURN 1;   -- délai dépassé
END;
```

## PRINT et messages d'avancement
@id PRINT @mots PRINT, message, avancement, RAISERROR NOWAIT @version 2000 @regles PRINT
`PRINT` envoie un message au client à la fin du lot (mis en tampon) ; pour un suivi en temps réel, `RAISERROR(msg, 0, 1) WITH NOWAIT`. En production, préférer une table de journal.

```sql
DECLARE @i int = 0;
WHILE @i < 5
BEGIN
    SET @i += 1;
    RAISERROR(N'Étape %d / 5', 0, 1, @i) WITH NOWAIT;
    WAITFOR DELAY '00:00:01';
END;
```

## Curseur (LOCAL FAST_FORWARD) et alternative ensembliste
@id CURSEUR @mots CURSOR, DECLARE CURSOR, OPEN, FETCH, CLOSE, DEALLOCATE, @@FETCH_STATUS, LOCAL, FAST_FORWARD @version 2005 @regles CURSEUR, CURSEUR_GLOBAL
Un curseur traite les lignes une à une : à réserver aux traitements réellement séquentiels (appel d'une procédure par ligne, envoi de courriels). Le déclarer `LOCAL FAST_FORWARD` (lecture seule, avant seulement, portée de la procédure). Le plus souvent, une instruction ensembliste fait le même travail cent fois plus vite.

```sql
DECLARE @id int, @mail nvarchar(200);
DECLARE c CURSOR LOCAL FAST_FORWARD FOR
    SELECT ID_CLIENT, EMAIL FROM vente.CLIENT WHERE RELANCE = 1;
OPEN c;
FETCH NEXT FROM c INTO @id, @mail;
WHILE @@FETCH_STATUS = 0
BEGIN
    EXEC outil.ENVOYER_RELANCE @id, @mail;
    FETCH NEXT FROM c INTO @id, @mail;
END;
CLOSE c;
DEALLOCATE c;
-- Équivalent ensembliste quand il ne s'agit que de données :
UPDATE vente.CLIENT SET RELANCE = 0, DATE_RELANCE = SYSDATETIME() WHERE RELANCE = 1;
```

## Tables temporaires et variables table
@id TEMPORAIRES @mots table temporaire, #table, ##table, variable table, @table, tempdb, statistiques @version 2005 @regles VARIABLE_TABLE_VOLUME, VARIABLE_TABLE_VOLUME19, TABLE_TEMP_SANS_INDEX, TABLE_PREPARATOIRE
- `#t` : table de la session (ou de la procédure qui la crée), avec **statistiques** et index ; idéale pour des résultats intermédiaires de plus de quelques centaines de lignes.
- `@t` : variable table, sans statistiques (estimée à 1 ligne avant 2019 ; « compilation différée » en 2019+), non concernée par un ROLLBACK ; bien pour de petits volumes.
- `##t` : table temporaire globale, visible de toutes les sessions.
Indexer une table temporaire **après** l'avoir remplie (ou déclarer la clé primaire dans le CREATE).

```sql
CREATE TABLE #commandes (ID_COMMANDE int NOT NULL PRIMARY KEY, ID_CLIENT int NOT NULL, MONTANT decimal(18, 2));
INSERT #commandes SELECT ID_COMMANDE, ID_CLIENT, MONTANT FROM vente.COMMANDE WHERE STATUT = 'A_FACTURER';
CREATE INDEX IX_CLIENT ON #commandes (ID_CLIENT);

DECLARE @ids TABLE (ID int PRIMARY KEY);
INSERT @ids VALUES (1), (2), (3);
```

## Paramètre table (TVP)
@id TVP @mots paramètre table, TVP, TYPE AS TABLE, READONLY, liste de paramètres @version 2008 @regles DECOUPAGE_MAISON
Un type table permet de passer un ensemble de lignes à une procédure (depuis .NET, Java, Python…) : typé, indexable, sans découpage de chaîne.

```sql
CREATE TYPE vente.LISTE_ARTICLES AS TABLE (ID_ARTICLE int NOT NULL PRIMARY KEY, QTE int NOT NULL);
GO
CREATE OR ALTER PROCEDURE vente.AJOUTER_LIGNES @IdCommande int, @Lignes vente.LISTE_ARTICLES READONLY
AS
BEGIN
    SET NOCOUNT ON;
    INSERT vente.LIGNE_COMMANDE (ID_COMMANDE, ID_ARTICLE, QTE)
    SELECT @IdCommande, ID_ARTICLE, QTE FROM @Lignes;
END;
```

## Procédure stockée : modèle complet
@id PROCEDURE @mots CREATE PROCEDURE, CREATE OR ALTER, paramètres, OUTPUT, SET NOCOUNT ON, procédure stockée @version 2016 @regles NOCOUNT_ABSENT, SP_PREFIXE, CREATE_OR_ALTER, SCHEMA_ABSENT
Points clés : `CREATE OR ALTER` (2016 SP1) conserve les droits ; `SET NOCOUNT ON` supprime les messages « n lignes » ; ne pas préfixer par `sp_` (recherché d'abord dans master) ; qualifier les objets par leur schéma ; paramètres `OUTPUT` pour renvoyer des valeurs ; code retour 0 = succès.

```sql
CREATE OR ALTER PROCEDURE vente.CREER_COMMANDE
    @IdClient int,
    @Lignes vente.LISTE_ARTICLES READONLY,
    @IdCommande int OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    BEGIN TRANSACTION;
    INSERT vente.COMMANDE (ID_CLIENT, DATE_COMMANDE, STATUT) VALUES (@IdClient, SYSDATETIME(), 'SAISIE');
    SET @IdCommande = SCOPE_IDENTITY();
    INSERT vente.LIGNE_COMMANDE (ID_COMMANDE, ID_ARTICLE, QTE) SELECT @IdCommande, ID_ARTICLE, QTE FROM @Lignes;
    COMMIT TRANSACTION;
    RETURN 0;
END;
GO
DECLARE @l vente.LISTE_ARTICLES, @id int;
INSERT @l VALUES (7, 3), (9, 1);
EXEC vente.CREER_COMMANDE @IdClient = 42, @Lignes = @l, @IdCommande = @id OUTPUT;
```

## EXEC : appels, paramètres nommés, code retour, WITH RESULT SETS
@id EXEC @mots EXEC, EXECUTE, paramètres nommés, OUTPUT, code retour, WITH RESULT SETS, RECOMPILE @version 2012 @regles EXEC_SANS_PARAMETRES
Nommer les paramètres (`@Client = 42`) rend l'appel robuste à l'ajout de paramètres. `EXEC @rc = proc` récupère le code retour ; `WITH RESULT SETS` (2012) impose la forme du jeu de résultats.

```sql
DECLARE @rc int, @id int;
EXEC @rc = vente.CREER_CLIENT @Nom = N'Dupont', @Ville = N'Nantes', @IdClient = @id OUTPUT;
IF @rc <> 0 THROW 50050, N'Création du client impossible', 1;
EXEC rapport.TOP_CLIENTS @Annee = 2026 WITH RESULT SETS ((ID int, NOM nvarchar(100), CA decimal(18, 2)));
```

## SQL dynamique sûr : sp_executesql
@id SQL_DYNAMIQUE @mots SQL dynamique, sp_executesql, EXEC(), injection SQL, paramétrage, plan réutilisé @version 2005 @regles INJECTION
Les **valeurs** passent en paramètres de `sp_executesql` (pas de concaténation : ni injection, ni plan compilé pour chaque valeur) ; les **noms** d'objets ou de colonnes, impossibles à paramétrer, sont contrôlés (liste blanche, `OBJECT_ID`) puis protégés par `QUOTENAME`. Le SQL dynamique est utile pour les recherches multicritères : on n'ajoute que les conditions renseignées, chaque combinaison a son plan optimal.

```sql
DECLARE @sql nvarchar(max) = N'SELECT ID_CLIENT, NOM, VILLE FROM vente.CLIENT WHERE 1 = 1';
IF @Nom   IS NOT NULL SET @sql += N' AND NOM LIKE @Nom + N''%''';
IF @Ville IS NOT NULL SET @sql += N' AND VILLE = @Ville';
IF @Tri IN (N'NOM', N'VILLE') SET @sql += N' ORDER BY ' + QUOTENAME(@Tri);
EXEC sys.sp_executesql @sql, N'@Nom nvarchar(100), @Ville nvarchar(100)', @Nom = @Nom, @Ville = @Ville;
```

## Recherche multicritère : paramètres optionnels
@id PARAMETRES_OPTIONNELS @mots paramètre optionnel, catch-all, OR IS NULL, OPTION RECOMPILE, recherche multicritère @version 2008 @regles PARAMETRE_OPTIONNEL, RECOMPILE_PROCEDURE
La forme `WHERE (@p IS NULL OR COL = @p)` produit un plan unique médiocre (balayage). Deux remèdes : `OPTION (RECOMPILE)` sur l'instruction (plan adapté aux valeurs à chaque appel, coût de compilation) ou SQL dynamique paramétré (un plan par combinaison de critères, réutilisé).

```sql
SELECT ID_COMMANDE, ID_CLIENT, DATE_COMMANDE
FROM vente.COMMANDE
WHERE (@Client IS NULL OR ID_CLIENT = @Client)
  AND (@Statut IS NULL OR STATUT = @Statut)
  AND (@Depuis IS NULL OR DATE_COMMANDE >= @Depuis)
OPTION (RECOMPILE);
```

## Fonctions : scalaire, table en ligne, table multi-instructions
@id FONCTIONS @mots CREATE FUNCTION, fonction scalaire, fonction table en ligne, inline TVF, multi-statement, RETURNS TABLE, SCHEMABINDING, inlining @version 2019 @regles FONCTION_SCALAIRE, FONCTION_TABLE_MULTI
- Fonction **scalaire** appelée sur chaque ligne : avant 2019, exécutée ligne à ligne, elle empêche le parallélisme et cache son coût dans les plans. 2019 peut l'« inliner » si elle s'y prête.
- Fonction **table en ligne** (`RETURNS TABLE AS RETURN (SELECT …)`) : une vue paramétrée, développée dans la requête appelante ; c'est la forme à privilégier.
- Fonction table **multi-instructions** : estimée à 1 ou 100 lignes (selon la version), sans statistiques ; à éviter sur des volumes.

```sql
-- À privilégier : fonction table en ligne
CREATE OR ALTER FUNCTION vente.CA_CLIENT (@IdClient int, @Depuis date)
RETURNS TABLE WITH SCHEMABINDING
AS RETURN
    SELECT SUM(MONTANT_TTC) AS CA, COUNT_BIG(*) AS NB
    FROM vente.FACTURE WHERE ID_CLIENT = @IdClient AND DATE_FACTURE >= @Depuis;
GO
SELECT c.ID_CLIENT, c.NOM, x.CA FROM vente.CLIENT c CROSS APPLY vente.CA_CLIENT(c.ID_CLIENT, '20260101') x;
```

## Vues et vues indexées
@id VUES @mots CREATE VIEW, vue, vue indexée, SCHEMABINDING, index cluster unique, NOEXPAND @version 2005 @regles VUE_IMBRIQUEE, SELECT_ETOILE_VUE
Une vue nomme une requête (sécurité, simplification) ; des vues empilées sur des vues compliquent les plans et lisent des tables inutiles. Une **vue indexée** (SCHEMABINDING + index cluster unique) matérialise le résultat (agrégats précalculés), maintenu à chaque écriture ; `WITH (NOEXPAND)` force son usage hors édition Enterprise.

```sql
CREATE OR ALTER VIEW rapport.V_CA_CLIENT WITH SCHEMABINDING
AS
SELECT ID_CLIENT, SUM(MONTANT_TTC) AS CA, COUNT_BIG(*) AS NB
FROM vente.FACTURE GROUP BY ID_CLIENT;
GO
CREATE UNIQUE CLUSTERED INDEX CX_V_CA_CLIENT ON rapport.V_CA_CLIENT (ID_CLIENT);
SELECT CA FROM rapport.V_CA_CLIENT WITH (NOEXPAND) WHERE ID_CLIENT = 42;
```

## Déclencheurs ensemblistes (inserted, deleted)
@id DECLENCHEURS @mots CREATE TRIGGER, déclencheur, trigger, AFTER, INSTEAD OF, inserted, deleted, UPDATE(), audit @version 2005 @regles DECLENCHEUR_MONOLIGNE
Un déclencheur s'exécute **une fois par instruction**, quel que soit le nombre de lignes : `inserted` et `deleted` contiennent toutes les lignes concernées. Écrire `SELECT @id = id FROM inserted` est un bogue dès qu'on modifie plusieurs lignes. Garder le code court (il allonge la transaction de l'appelant).

```sql
CREATE OR ALTER TRIGGER vente.TR_FACTURE_AUDIT ON vente.FACTURE
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT UPDATE(MONTANT_TTC) RETURN;
    INSERT audit.FACTURE_MONTANT (ID_FACTURE, ANCIEN, NOUVEAU, QUAND, PAR)
    SELECT i.ID_FACTURE, d.MONTANT_TTC, i.MONTANT_TTC, SYSDATETIME(), ORIGINAL_LOGIN()
    FROM inserted i JOIN deleted d ON d.ID_FACTURE = i.ID_FACTURE
    WHERE i.MONTANT_TTC <> d.MONTANT_TTC;
END;
```

## SYNONYM, EXECUTE AS et signature de modules
@id SYNONYMES @mots SYNONYM, CREATE SYNONYM, EXECUTE AS, OWNER, signature, certificat, chaînage de propriété @version 2005
Un synonyme découple le code du nom réel d'un objet (autre base, serveur lié). `EXECUTE AS OWNER` exécute un module avec les droits de son propriétaire (accorder EXECUTE seulement) ; la signature par certificat est l'alternative la plus fine.

```sql
CREATE SYNONYM dbo.CLIENT_COMPTA FOR COMPTA.dbo.TIERS;
SELECT TOP (10) * FROM dbo.CLIENT_COMPTA;

CREATE OR ALTER PROCEDURE outil.VIDER_IMPORT WITH EXECUTE AS OWNER
AS TRUNCATE TABLE travail.IMPORT;    -- l'appelant n'a besoin que d'EXECUTE
```

# Conception des tables (DDL)

## CREATE TABLE : types et contraintes
@id CREATE_TABLE @mots CREATE TABLE, PRIMARY KEY, FOREIGN KEY, UNIQUE, CHECK, DEFAULT, NOT NULL, contrainte, types @version 2016 @regles PK_ABSENTE, FLOAT_MONTANT, MONEY_TYPE, NVARCHAR_CODE, MAX_POUR_CODE, CHAR_LONG, TYPES_OBSOLETES
Choisir le **plus petit type exact** : `int`/`bigint` pour les identifiants, `decimal(p, s)` pour les montants (pas `float`, pas `money`), `date` sans heure, `varchar` pour des codes ASCII (moitié moins de place que `nvarchar`), `nvarchar` pour les libellés internationaux, jamais `(max)` pour un code. Nommer les contraintes ; déclarer `NOT NULL` ce qui l'est (meilleurs plans) ; une clé primaire sur chaque table.

```sql
CREATE TABLE vente.FACTURE (
    ID_FACTURE    int IDENTITY(1, 1) NOT NULL CONSTRAINT PK_FACTURE PRIMARY KEY CLUSTERED,
    NUMERO        varchar(20) NOT NULL CONSTRAINT UX_FACTURE_NUMERO UNIQUE,
    ID_CLIENT     int NOT NULL CONSTRAINT FK_FACTURE_CLIENT REFERENCES vente.CLIENT (ID_CLIENT),
    DATE_FACTURE  date NOT NULL CONSTRAINT DF_FACTURE_DATE DEFAULT (CAST(GETDATE() AS date)),
    MONTANT_HT    decimal(18, 2) NOT NULL CONSTRAINT CK_FACTURE_MONTANT CHECK (MONTANT_HT >= 0),
    STATUT        varchar(10) NOT NULL CONSTRAINT CK_FACTURE_STATUT CHECK (STATUT IN ('EMISE', 'PAYEE', 'ANNULEE')),
    COMMENTAIRE   nvarchar(500) NULL
);
CREATE INDEX IX_FACTURE_CLIENT ON vente.FACTURE (ID_CLIENT) INCLUDE (DATE_FACTURE, MONTANT_HT);   -- clé étrangère indexée
```

## Clé cluster : étroite, unique, croissante
@id CLE_CLUSTER @mots index cluster, clé cluster, GUID, NEWSEQUENTIALID, fragmentation, OPTIMIZE_FOR_SEQUENTIAL_KEY @version 2019 @regles CLE_GUID_CLUSTER, CLE_CLUSTER_LARGE, TAS
La clé cluster est recopiée dans **chaque** index non cluster : elle doit être étroite (int, bigint), unique, stable et croissante. Un `uniqueidentifier` aléatoire (`NEWID()`) en clé cluster fragmente la table à chaque insertion ; préférer `NEWSEQUENTIALID()` ou un entier, et garder le GUID en index non cluster. Une table sans index cluster (tas) souffre de pointeurs de transfert et de balayages. 2019 : `OPTIMIZE_FOR_SEQUENTIAL_KEY = ON` réduit la contention d'insertion en fin d'index.

```sql
CREATE TABLE journal.EVENEMENT (
    ID bigint IDENTITY NOT NULL,
    ID_EXTERNE uniqueidentifier NOT NULL CONSTRAINT DF_EVT_GUID DEFAULT NEWSEQUENTIALID(),
    HORODATAGE datetime2(3) NOT NULL,
    CONSTRAINT PK_EVENEMENT PRIMARY KEY CLUSTERED (ID) WITH (OPTIMIZE_FOR_SEQUENTIAL_KEY = ON)
);
CREATE UNIQUE INDEX UX_EVENEMENT_EXTERNE ON journal.EVENEMENT (ID_EXTERNE);
```

## Index couvrant (INCLUDE) et index filtré
@id INDEX_COUVRANT @mots CREATE INDEX, INCLUDE, index couvrant, index filtré, WHERE, key lookup, index non cluster @version 2008 @regles INDEX_MANQUANT, FK_SANS_INDEX
Ordre des colonnes de clé : d'abord les colonnes en **égalité**, puis celle en **inégalité** (plage), puis celles du tri. Les colonnes seulement **lues** vont dans `INCLUDE` : l'index « couvre » la requête, sans aller lire la table (Key Lookup). Un index **filtré** (`WHERE STATUT = 'A_TRAITER'`) indexe une petite partie d'une grosse table : petit, très sélectif, peu coûteux à maintenir.

```sql
-- SELECT DATE_COMMANDE, MONTANT FROM vente.COMMANDE WHERE ID_CLIENT = @c AND DATE_COMMANDE >= @d ORDER BY DATE_COMMANDE
CREATE INDEX IX_COMMANDE_CLIENT_DATE ON vente.COMMANDE (ID_CLIENT, DATE_COMMANDE) INCLUDE (MONTANT);
-- Petite file de travail au sein d'une grosse table
CREATE INDEX IX_COMMANDE_A_TRAITER ON vente.COMMANDE (DATE_COMMANDE) WHERE STATUT = 'A_TRAITER';
```

## Index redondants et index inutilisés
@id INDEX_DOUBLON @mots index redondant, index en double, index inutilisé, dm_db_index_usage_stats, DROP INDEX @version 2005 @regles INDEX_DOUBLON, INDEX_REDONDANT, TROP_INDEX
Un index dont la clé est le préfixe d'un autre (`(A)` et `(A, B)`) est généralement redondant ; chaque index ralentit les écritures et occupe de la mémoire. Avant de supprimer, vérifier l'usage depuis le dernier redémarrage (`sys.dm_db_index_usage_stats`) et les index uniques (contraintes).

```sql
SELECT OBJECT_NAME(i.object_id) AS TABLE_NOM, i.name AS INDEX_NOM,
       u.user_seeks, u.user_scans, u.user_lookups, u.user_updates
FROM sys.indexes i
LEFT JOIN sys.dm_db_index_usage_stats u ON u.object_id = i.object_id AND u.index_id = i.index_id AND u.database_id = DB_ID()
WHERE i.index_id > 1 AND OBJECTPROPERTY(i.object_id, 'IsUserTable') = 1 AND i.is_unique = 0
ORDER BY ISNULL(u.user_seeks + u.user_scans + u.user_lookups, 0), u.user_updates DESC;
```

## Colonnes calculées et persistées
@id COLONNE_CALCULEE @mots colonne calculée, PERSISTED, index sur expression, AS @version 2005 @regles CALCUL_SUR_COLONNE
Une expression souvent filtrée (année, code nettoyé, valeur JSON) devient une colonne calculée **indexable** : le filtre redevient SARGable sans changer l'application. `PERSISTED` stocke la valeur (exigé si l'expression n'est pas précise, ex. float).

```sql
ALTER TABLE vente.CLIENT ADD CODE_POSTAL_DEPT AS LEFT(CODE_POSTAL, 2) PERSISTED;
CREATE INDEX IX_CLIENT_DEPT ON vente.CLIENT (CODE_POSTAL_DEPT);
SELECT COUNT(*) FROM vente.CLIENT WHERE LEFT(CODE_POSTAL, 2) = '44';   -- l'optimiseur utilise l'index
```

## ALTER TABLE : colonnes et contraintes
@id ALTER_TABLE @mots ALTER TABLE, ADD, ALTER COLUMN, DROP COLUMN, WITH CHECK, NOCHECK, contrainte de confiance @version 2012
Ajouter une colonne `NOT NULL` avec `DEFAULT` est instantané depuis 2012 (Enterprise) ; modifier un type réécrit la table. Une contrainte réactivée `WITH NOCHECK` n'est plus « de confiance » (`is_not_trusted = 1`) : l'optimiseur ne peut plus s'en servir — la revalider `WITH CHECK`.

```sql
ALTER TABLE vente.CLIENT ADD SEGMENT varchar(10) NOT NULL CONSTRAINT DF_CLIENT_SEGMENT DEFAULT ('STANDARD');
ALTER TABLE vente.CLIENT ALTER COLUMN NOM nvarchar(150) NOT NULL;
ALTER TABLE vente.FACTURE WITH CHECK CHECK CONSTRAINT FK_FACTURE_CLIENT;
SELECT name, is_not_trusted FROM sys.foreign_keys WHERE is_not_trusted = 1;
```

## DROP … IF EXISTS et CREATE OR ALTER
@id DROP_IF_EXISTS @mots DROP IF EXISTS, CREATE OR ALTER, déploiement, script idempotent @version 2016 @regles DROP_SI_EXISTE, CREATE_OR_ALTER
Scripts de déploiement rejouables : `DROP TABLE IF EXISTS` (2016) remplace les tests `IF OBJECT_ID(…) IS NOT NULL` ; `CREATE OR ALTER` (2016 SP1) pour les modules conserve droits et identifiant (contrairement à DROP + CREATE).

```sql
DROP TABLE IF EXISTS #travail;
DROP INDEX IF EXISTS IX_ANCIEN ON vente.COMMANDE;
CREATE OR ALTER VIEW rapport.V_CLIENTS_ACTIFS AS SELECT ID_CLIENT, NOM FROM vente.CLIENT WHERE ACTIF = 1;
```

## Tables temporelles (historique automatique)
@id TEMPORELLE @mots table temporelle, SYSTEM_VERSIONING, FOR SYSTEM_TIME, historique, AS OF, PERIOD @version 2016 @regles HISTORIQUE_MANUEL
Une table temporelle tient elle-même l'historique de chaque ligne (table d'historique, périodes de validité) : plus besoin de déclencheurs d'historisation. `FOR SYSTEM_TIME AS OF` interroge l'état à une date.

```sql
CREATE TABLE ref.TARIF (
    ID_ARTICLE int NOT NULL PRIMARY KEY,
    PRIX decimal(18, 2) NOT NULL,
    VALIDE_DEPUIS datetime2 GENERATED ALWAYS AS ROW START NOT NULL,
    VALIDE_JUSQUA datetime2 GENERATED ALWAYS AS ROW END NOT NULL,
    PERIOD FOR SYSTEM_TIME (VALIDE_DEPUIS, VALIDE_JUSQUA)
) WITH (SYSTEM_VERSIONING = ON (HISTORY_TABLE = ref.TARIF_HISTO));
SELECT PRIX FROM ref.TARIF FOR SYSTEM_TIME AS OF '2026-01-01' WHERE ID_ARTICLE = 7;
```

## Compression de données (ROW, PAGE)
@id COMPRESSION @mots compression, DATA_COMPRESSION, ROW, PAGE, sp_estimate_data_compression_savings, stockage @version 2016 @regles COMPRESSION
La compression PAGE réduit souvent l'espace de 50 à 80 % et les lectures disque d'autant, contre un peu de CPU : excellente pour les grandes tables surtout lues. Toutes éditions depuis 2016 SP1. Estimer d'abord le gain.

```sql
EXEC sys.sp_estimate_data_compression_savings @schema_name = 'stock', @object_name = 'MOUVEMENT', @index_id = NULL, @partition_number = NULL, @data_compression = 'PAGE';
ALTER TABLE stock.MOUVEMENT REBUILD WITH (DATA_COMPRESSION = PAGE, ONLINE = ON);
```

## Index COLUMNSTORE pour l'analytique
@id COLUMNSTORE @mots columnstore, index columnstore, analytique, batch mode, entrepôt, agrégations @version 2016 @regles COLUMNSTORE
Un index columnstore stocke par colonne, compressé (souvent 10×), et exécute les agrégations en **mode batch** : les requêtes analytiques sur des millions de lignes deviennent 10 à 100 fois plus rapides. Index cluster columnstore pour une table de faits ; index columnstore **non cluster** pour faire de l'analytique sur une table transactionnelle (2016+).

```sql
CREATE CLUSTERED COLUMNSTORE INDEX CCI_VENTE_FAIT ON dwh.VENTE_FAIT;
-- Sur une table OLTP : analytique sans copier les données
CREATE NONCLUSTERED COLUMNSTORE INDEX NCCI_MOUVEMENT ON stock.MOUVEMENT (ID_ARTICLE, ID_DEPOT, DATE_MVT, QTE);
```

## Partitionnement (purge et archivage instantanés)
@id PARTITIONNEMENT @mots partitionnement, PARTITION FUNCTION, PARTITION SCHEME, SWITCH, TRUNCATE PARTITION, purge, fenêtre glissante @version 2016 @regles PARTITIONNEMENT
Le partitionnement sert d'abord la **gestion** : purger un mois entier par `TRUNCATE TABLE … WITH (PARTITIONS (n))` (2016) ou `SWITCH` est instantané. Il n'accélère les requêtes que si elles filtrent sur la colonne de partition (élimination de partitions).

```sql
CREATE PARTITION FUNCTION PF_MOIS (date) AS RANGE RIGHT FOR VALUES ('20260101', '20260201', '20260301');
CREATE PARTITION SCHEME PS_MOIS AS PARTITION PF_MOIS ALL TO ([PRIMARY]);
CREATE TABLE journal.TRACE (ID bigint IDENTITY, JOUR date NOT NULL, MESSAGE_ nvarchar(400),
    CONSTRAINT PK_TRACE PRIMARY KEY (JOUR, ID)) ON PS_MOIS (JOUR);
TRUNCATE TABLE journal.TRACE WITH (PARTITIONS (1));     -- purge du plus ancien mois
```

## Statistiques : création, mise à jour, lecture
@id STATISTIQUES @mots statistiques, UPDATE STATISTICS, CREATE STATISTICS, DBCC SHOW_STATISTICS, histogramme, FULLSCAN, dm_db_stats_properties @version 2016 @regles STATISTIQUES_ANCIENNES
L'optimiseur estime les volumes d'après les histogrammes (200 marches au plus). Des statistiques anciennes ou échantillonnées trop faiblement donnent de mauvaises estimations (mauvais ordre de jointure, mémoire insuffisante, Key Lookup en masse). Les mettre à jour après un chargement massif ; `sys.dm_db_stats_properties` indique l'âge et le nombre de modifications.

```sql
SELECT OBJECT_NAME(s.object_id) AS TABLE_NOM, s.name, sp.last_updated, sp.rows, sp.modification_counter
FROM sys.stats s CROSS APPLY sys.dm_db_stats_properties(s.object_id, s.stats_id) sp
WHERE OBJECTPROPERTY(s.object_id, 'IsUserTable') = 1 ORDER BY sp.modification_counter DESC;

UPDATE STATISTICS vente.FACTURE WITH FULLSCAN;
DBCC SHOW_STATISTICS ('vente.FACTURE', IX_FACTURE_DATE) WITH HISTOGRAM;
```

# Performance

## Mesurer : STATISTICS IO / TIME et plan d'exécution
@id MESURER @mots SET STATISTICS IO, SET STATISTICS TIME, plan d'exécution, SHOWPLAN, lectures logiques, mesure @version 2005
On compare des versions d'une requête sur les **lectures logiques** (pages lues en mémoire, stables d'une exécution à l'autre) plus que sur la durée. Le plan réel (`SET STATISTICS XML ON` ou Ctrl+M dans SSMS) montre les écarts entre lignes estimées et réelles.

```sql
SET STATISTICS IO, TIME ON;
SELECT COUNT(*) FROM vente.FACTURE WHERE DATE_FACTURE >= '20260101';
SET STATISTICS IO, TIME OFF;
-- Messages : Table 'FACTURE'. Scan count 1, logical reads 412 …  CPU time = 15 ms, elapsed time = 18 ms.
```

## Query Store : historique des requêtes et des plans
@id QUERY_STORE @mots Query Store, régression de plan, forcer un plan, sp_query_store_force_plan, sys.query_store @version 2016
Query Store conserve les plans et les statistiques d'exécution de chaque requête : on retrouve une régression (nouveau plan plus lent) et on force l'ancien plan. Activé par défaut à partir de 2022 pour les nouvelles bases.

```sql
ALTER DATABASE GESTION SET QUERY_STORE = ON (OPERATION_MODE = READ_WRITE, QUERY_CAPTURE_MODE = AUTO);
SELECT TOP (20) q.query_id, t.query_sql_text, SUM(rs.count_executions) AS NB, AVG(rs.avg_duration) / 1000 AS MS_MOYENNES
FROM sys.query_store_query q
JOIN sys.query_store_query_text t ON t.query_text_id = q.query_text_id
JOIN sys.query_store_plan p ON p.query_id = q.query_id
JOIN sys.query_store_runtime_stats rs ON rs.plan_id = p.plan_id
GROUP BY q.query_id, t.query_sql_text ORDER BY SUM(rs.avg_duration * rs.count_executions) DESC;
-- EXEC sys.sp_query_store_force_plan @query_id = 42, @plan_id = 7;
```

## Reniflage de paramètres (parameter sniffing)
@id SNIFFING @mots parameter sniffing, reniflage de paramètres, OPTIMIZE FOR, RECOMPILE, plan instable, PSP @version 2008 @regles RECOMPILE_PROCEDURE
Le plan d'une procédure est compilé pour les valeurs du premier appel : excellent pour un client à 10 factures, désastreux pour celui qui en a 100 000 (ou l'inverse). Remèdes ciblés : `OPTION (RECOMPILE)` sur l'instruction sensible, `OPTIMIZE FOR (@p UNKNOWN)` (plan moyen), découpage en sous-procédures, ou l'optimisation des plans sensibles aux paramètres (PSP, 2022, niveau 160).

```sql
SELECT ID_FACTURE, MONTANT_TTC FROM vente.FACTURE
WHERE ID_CLIENT = @Client
OPTION (OPTIMIZE FOR (@Client UNKNOWN));
```

## Conversions implicites
@id CONVERSIONS @mots conversion implicite, CONVERT_IMPLICIT, type de paramètre, nvarchar, varchar, priorité des types @version 2005 @regles CONVERSION_IMPLICITE
Comparer une colonne `varchar` à un paramètre `nvarchar` (ou un `int` à une chaîne) oblige SQL Server à convertir la **colonne** (priorité des types) : l'index n'est plus utilisable en recherche (avertissement `CONVERT_IMPLICIT` dans le plan). Déclarer les variables et paramètres exactement du type de la colonne ; côté application, typer les paramètres (longueur comprise).

```sql
-- CODE est varchar(20) : paramètre varchar, pas nvarchar
DECLARE @Code varchar(20) = 'AB1234';
SELECT ID_ARTICLE FROM stock.ARTICLE WHERE CODE = @Code;
```

## EXISTS plutôt que COUNT, TOP 1 plutôt que MAX inutile
@id EXISTS_COUNT @mots EXISTS, COUNT, test d'existence, court-circuit @version 2000 @regles COUNT_POUR_EXISTS, COMPTAGE_TOTAL
`IF (SELECT COUNT(*) FROM …) > 0` compte toutes les lignes ; `IF EXISTS (…)` s'arrête à la première. De même, ne pas compter le total d'une grosse table à chaque page affichée : `sys.dm_db_partition_stats` donne le nombre de lignes instantanément.

```sql
IF EXISTS (SELECT 1 FROM stock.MOUVEMENT WHERE ID_ARTICLE = @Article AND TRAITE = 0)
    EXEC stock.TRAITER_ARTICLE @Article;
-- Nombre de lignes d'une table sans la lire
SELECT SUM(row_count) FROM sys.dm_db_partition_stats WHERE object_id = OBJECT_ID('stock.MOUVEMENT') AND index_id IN (0, 1);
```

## OR sur plusieurs colonnes : UNION ALL
@id OU_COLONNES @mots OR, UNION ALL, index, balayage, réécriture @version 2005 @regles OU_COLONNES
`WHERE A = @x OR B = @y` sur deux colonnes indexées séparément conduit souvent à un balayage. La réécriture en `UNION` (ou `UNION ALL` + exclusion des doublons) permet deux recherches d'index.

```sql
SELECT ID_CLIENT, NOM FROM vente.CLIENT WHERE EMAIL = @Email
UNION
SELECT ID_CLIENT, NOM FROM vente.CLIENT WHERE TELEPHONE = @Tel;
```

## Indications de requête : MAXDOP, RECOMPILE, USE HINT
@id HINTS @mots OPTION, MAXDOP, RECOMPILE, USE HINT, FORCE ORDER, LOOP JOIN, HASH JOIN, indications @version 2016 @regles INDICATION_FORCEE
Les indications figent un choix de l'optimiseur : à réserver aux cas mesurés et documentés (elles survivent mal aux évolutions des données). `USE HINT` (2016 SP1) active des comportements nommés sans droits d'administration.

```sql
SELECT ID_DEPOT, SUM(QTE) FROM stock.MOUVEMENT GROUP BY ID_DEPOT
OPTION (MAXDOP 4, USE HINT ('ENABLE_QUERY_OPTIMIZER_HOTFIXES'));
```

## Table préparatoire plutôt qu'une requête géante
@id PREPARATOIRE @mots table préparatoire, découper, table temporaire, estimation, requête complexe @version 2005 @regles TABLE_PREPARATOIRE, CTE_MULTI_REFERENCE
Une requête de 15 jointures avec des estimations fausses donne un plan imprévisible. Matérialiser un résultat intermédiaire réduit (table temporaire **indexée**, avec statistiques) redonne à l'optimiseur des volumes exacts pour la suite.

```sql
SELECT f.ID_CLIENT, SUM(f.MONTANT_TTC) AS CA
INTO #ca FROM vente.FACTURE f WHERE f.DATE_FACTURE >= @Debut GROUP BY f.ID_CLIENT;
CREATE UNIQUE CLUSTERED INDEX CX ON #ca (ID_CLIENT);
SELECT c.NOM, x.CA, r.REGION FROM #ca x
JOIN vente.CLIENT c ON c.ID_CLIENT = x.ID_CLIENT
JOIN ref.REGION r ON r.CODE = c.CODE_REGION;
```

## Fonctions scalaires : inlining (2019) ou réécriture
@id FONCTION_SCALAIRE @mots fonction scalaire, inlining, TSQL_SCALAR_UDF_INLINING, réécriture, APPLY @version 2019 @regles FONCTION_SCALAIRE
Une fonction scalaire appelée sur un million de lignes s'exécute un million de fois (et interdit le parallélisme avant 2019). Vérifier `sys.sql_modules.is_inlineable` ; sinon, réécrire en fonction table en ligne appelée par `CROSS APPLY`, ou intégrer l'expression.

```sql
SELECT OBJECT_NAME(object_id) AS FONCTION, is_inlineable
FROM sys.sql_modules WHERE OBJECTPROPERTY(object_id, 'IsScalarFunction') = 1;
```

## COUNT(DISTINCT) approximatif
@id APPROX_COUNT @mots APPROX_COUNT_DISTINCT, APPROX_PERCENTILE_CONT, approximation, grand volume @version 2019 @regles COMPTE_DISTINCT_APPROCHE
Sur des centaines de millions de lignes, `APPROX_COUNT_DISTINCT` (2019) donne le nombre de valeurs distinctes à 2 % près avec très peu de mémoire.

```sql
SELECT ID_DEPOT, APPROX_COUNT_DISTINCT(ID_ARTICLE) AS ARTICLES_DIFFERENTS
FROM stock.MOUVEMENT GROUP BY ID_DEPOT;
```

## GREATEST, LEAST et IS DISTINCT FROM
@id GREATEST @mots GREATEST, LEAST, IS DISTINCT FROM, IS NOT DISTINCT FROM, comparaison NULL @version 2022 @regles GREATEST_LEAST, COMPARAISON_NULL
2022 : `GREATEST`/`LEAST` remplacent les CASE imbriqués ; `IS [NOT] DISTINCT FROM` compare en traitant deux NULL comme égaux (détection de changements).

```sql
SELECT ID_ARTICLE, GREATEST(DATE_ENTREE, DATE_SORTIE, DATE_INVENTAIRE) AS DERNIER_EVENEMENT
FROM stock.SUIVI;
UPDATE c SET c.TEL = s.TEL FROM ref.CONTACT c JOIN #source s ON s.ID = c.ID
WHERE c.TEL IS DISTINCT FROM s.TEL;
```

# Administration (DBA)

## Sessions, requêtes en cours et blocages
@id DMV_SESSIONS @mots dm_exec_sessions, dm_exec_requests, blocage, blocking_session_id, sp_who2, activité @version 2008
Les DMV donnent l'activité instantanée : qui exécute quoi, depuis combien de temps, en attente de quoi, bloqué par qui.

```sql
SELECT r.session_id, s.login_name, DB_NAME(r.database_id) AS BASE, r.status, r.command, r.wait_type,
       r.wait_time, r.blocking_session_id, r.cpu_time, r.logical_reads, r.total_elapsed_time,
       SUBSTRING(t.text, r.statement_start_offset / 2 + 1,
                 (CASE r.statement_end_offset WHEN -1 THEN DATALENGTH(t.text) ELSE r.statement_end_offset END - r.statement_start_offset) / 2 + 1) AS INSTRUCTION
FROM sys.dm_exec_requests r
JOIN sys.dm_exec_sessions s ON s.session_id = r.session_id
CROSS APPLY sys.dm_exec_sql_text(r.sql_handle) t
WHERE s.is_user_process = 1 AND r.session_id <> @@SPID
ORDER BY r.total_elapsed_time DESC;
```

## Chaîne de blocage (tête de blocage)
@id BLOCAGES @mots blocage, chaîne de blocage, tête de blocage, LCK_M, verrou, KILL @version 2008
La session qui bloque les autres sans être elle-même bloquée est la « tête » : souvent une transaction restée ouverte (application qui n'a pas validé).

```sql
WITH b AS (
    SELECT session_id, blocking_session_id FROM sys.dm_exec_requests WHERE blocking_session_id > 0
)
SELECT DISTINCT b.blocking_session_id AS TETE, s.login_name, s.host_name, s.program_name, s.open_transaction_count,
       t.text AS DERNIERE_REQUETE
FROM b JOIN sys.dm_exec_sessions s ON s.session_id = b.blocking_session_id
JOIN sys.dm_exec_connections c ON c.session_id = s.session_id
CROSS APPLY sys.dm_exec_sql_text(c.most_recent_sql_handle) t
WHERE b.blocking_session_id NOT IN (SELECT session_id FROM b);
-- KILL 63;   -- en dernier recours, après analyse
```

## Statistiques d'attente (wait stats)
@id ATTENTES @mots wait stats, dm_os_wait_stats, PAGEIOLATCH, CXPACKET, WRITELOG, LCK_M, diagnostic @version 2008
Les attentes cumulées depuis le démarrage disent **où** le serveur passe son temps : disque (PAGEIOLATCH), parallélisme (CXPACKET/CXCONSUMER), journal (WRITELOG), verrous (LCK_M_*), CPU (SOS_SCHEDULER_YIELD). Comparer deux instantanés pour une période donnée.

```sql
SELECT TOP (15) wait_type, wait_time_ms / 1000 AS SECONDES, waiting_tasks_count,
       100.0 * wait_time_ms / SUM(wait_time_ms) OVER () AS POURCENT
FROM sys.dm_os_wait_stats
WHERE wait_type NOT LIKE 'SLEEP%' AND wait_type NOT LIKE 'BROKER%' AND wait_type NOT LIKE 'XE%'
  AND wait_type NOT IN ('WAITFOR', 'LAZYWRITER_SLEEP', 'SQLTRACE_BUFFER_FLUSH', 'CHECKPOINT_QUEUE', 'REQUEST_FOR_DEADLOCK_SEARCH', 'LOGMGR_QUEUE', 'DIRTY_PAGE_POLL')
ORDER BY wait_time_ms DESC;
```

## Requêtes les plus coûteuses (cache des plans)
@id TOP_REQUETES @mots dm_exec_query_stats, requêtes coûteuses, cache des plans, CPU, lectures @version 2008
```sql
SELECT TOP (20) qs.execution_count, qs.total_worker_time / 1000 AS CPU_MS, qs.total_logical_reads AS LECTURES,
       qs.total_elapsed_time / qs.execution_count / 1000 AS MS_PAR_EXEC, OBJECT_NAME(t.objectid, t.dbid) AS OBJET,
       SUBSTRING(t.text, qs.statement_start_offset / 2 + 1, 400) AS EXTRAIT
FROM sys.dm_exec_query_stats qs CROSS APPLY sys.dm_exec_sql_text(qs.sql_handle) t
ORDER BY qs.total_logical_reads DESC;
```

## Index manquants suggérés par l'optimiseur
@id INDEX_MANQUANTS @mots index manquant, dm_db_missing_index_details, suggestion, CREATE INDEX @version 2008 @regles INDEX_MANQUANT
Les suggestions sont un point de départ, pas un ordre : les regrouper (plusieurs suggestions voisines = un seul index), vérifier l'ordre des colonnes, ne pas inclure la moitié de la table.

```sql
SELECT TOP (20) d.statement AS TABLE_NOM, d.equality_columns, d.inequality_columns, d.included_columns,
       s.user_seeks, s.avg_user_impact, s.user_seeks * s.avg_total_user_cost * s.avg_user_impact AS SCORE
FROM sys.dm_db_missing_index_details d
JOIN sys.dm_db_missing_index_groups g ON g.index_handle = d.index_handle
JOIN sys.dm_db_missing_index_group_stats s ON s.group_handle = g.index_group_handle
WHERE d.database_id = DB_ID() ORDER BY SCORE DESC;
```

## Maintenance des index : REBUILD, REORGANIZE
@id MAINTENANCE_INDEX @mots ALTER INDEX, REBUILD, REORGANIZE, fragmentation, dm_db_index_physical_stats, ONLINE, RESUMABLE @version 2017
Règle usuelle : réorganiser entre 10 et 30 % de fragmentation, reconstruire au-delà (index de plus de 1 000 pages). `ONLINE = ON` (Enterprise) évite le blocage ; `RESUMABLE = ON` (2017) permet de suspendre et reprendre. Sur stockage SSD, la fragmentation compte moins que la densité des pages et les statistiques à jour.

```sql
SELECT OBJECT_NAME(ps.object_id) AS TABLE_NOM, i.name, ps.avg_fragmentation_in_percent, ps.page_count
FROM sys.dm_db_index_physical_stats(DB_ID(), NULL, NULL, NULL, 'LIMITED') ps
JOIN sys.indexes i ON i.object_id = ps.object_id AND i.index_id = ps.index_id
WHERE ps.page_count > 1000 AND ps.avg_fragmentation_in_percent > 10;

ALTER INDEX IX_FACTURE_DATE ON vente.FACTURE REBUILD WITH (ONLINE = ON, RESUMABLE = ON, MAX_DURATION = 60 MINUTES);
ALTER INDEX ALL ON stock.MOUVEMENT REORGANIZE;
```

## Espace occupé par table et par base
@id ESPACE @mots espace, taille, sp_spaceused, dm_db_partition_stats, fichiers, journal, tempdb @version 2008
```sql
SELECT s.name + '.' + t.name AS TABLE_NOM, SUM(CASE WHEN p.index_id IN (0, 1) THEN p.row_count END) AS LIGNES,
       SUM(p.reserved_page_count) * 8 / 1024 AS RESERVE_MO, SUM(p.used_page_count) * 8 / 1024 AS UTILISE_MO
FROM sys.dm_db_partition_stats p JOIN sys.tables t ON t.object_id = p.object_id JOIN sys.schemas s ON s.schema_id = t.schema_id
GROUP BY s.name, t.name ORDER BY RESERVE_MO DESC;

SELECT name, type_desc, size * 8 / 1024 AS TAILLE_MO, FILEPROPERTY(name, 'SpaceUsed') * 8 / 1024 AS UTILISE_MO FROM sys.database_files;
```

## Sauvegardes : complète, différentielle, journal
@id SAUVEGARDE @mots BACKUP DATABASE, BACKUP LOG, DIFFERENTIAL, COMPRESSION, CHECKSUM, mode de récupération, FULL, SIMPLE @version 2008
En mode de récupération FULL, sans sauvegarde du **journal**, celui-ci grossit indéfiniment. Stratégie classique : complète hebdomadaire, différentielle quotidienne, journal toutes les 15 minutes ; toujours `CHECKSUM` et `COMPRESSION` ; tester les restaurations.

```sql
BACKUP DATABASE GESTION TO DISK = N'E:\Sauvegardes\GESTION_FULL.bak' WITH COMPRESSION, CHECKSUM, INIT;
BACKUP DATABASE GESTION TO DISK = N'E:\Sauvegardes\GESTION_DIFF.bak' WITH DIFFERENTIAL, COMPRESSION, CHECKSUM, INIT;
BACKUP LOG GESTION TO DISK = N'E:\Sauvegardes\GESTION_LOG.trn' WITH COMPRESSION, CHECKSUM;
-- Dernières sauvegardes
SELECT database_name, type, MAX(backup_finish_date) FROM msdb.dbo.backupset GROUP BY database_name, type;
```

## Restauration à un instant (point-in-time)
@id RESTAURATION @mots RESTORE DATABASE, RESTORE LOG, STOPAT, NORECOVERY, RECOVERY, WITH MOVE, VERIFYONLY @version 2008
```sql
RESTORE VERIFYONLY FROM DISK = N'E:\Sauvegardes\GESTION_FULL.bak' WITH CHECKSUM;
RESTORE DATABASE GESTION_TEST FROM DISK = N'E:\Sauvegardes\GESTION_FULL.bak'
    WITH MOVE 'GESTION' TO 'F:\Data\GESTION_TEST.mdf', MOVE 'GESTION_log' TO 'G:\Log\GESTION_TEST.ldf', NORECOVERY, REPLACE;
RESTORE LOG GESTION_TEST FROM DISK = N'E:\Sauvegardes\GESTION_LOG.trn' WITH STOPAT = '2026-03-14T10:42:00', RECOVERY;
```

## Intégrité : DBCC CHECKDB
@id CHECKDB @mots DBCC CHECKDB, intégrité, corruption, PHYSICAL_ONLY, DATA_PURITY @version 2005
À planifier chaque semaine (ou sur une copie restaurée) : une corruption détectée tôt se répare par restauration sans perte. `PHYSICAL_ONLY` pour une vérification rapide des très grosses bases.

```sql
DBCC CHECKDB (GESTION) WITH NO_INFOMSGS, ALL_ERRORMSGS;
DBCC CHECKDB (GESTION) WITH PHYSICAL_ONLY, NO_INFOMSGS;
```

## Configuration du serveur : sp_configure, MAXDOP, mémoire
@id CONFIGURATION @mots sp_configure, max server memory, MAXDOP, cost threshold for parallelism, optimize for ad hoc workloads, RECONFIGURE @version 2008
Réglages de base à revoir sur toute nouvelle instance : mémoire maximale (laisser de la place au système), MAXDOP (souvent 8 au plus, nombre de cœurs par nœud NUMA), seuil de parallélisme (50 plutôt que 5), optimisation des charges ad hoc.

```sql
EXEC sys.sp_configure 'show advanced options', 1; RECONFIGURE;
EXEC sys.sp_configure 'max server memory (MB)', 57344; RECONFIGURE;
EXEC sys.sp_configure 'cost threshold for parallelism', 50; RECONFIGURE;
EXEC sys.sp_configure 'optimize for ad hoc workloads', 1; RECONFIGURE;
ALTER DATABASE SCOPED CONFIGURATION SET MAXDOP = 8;
```

## Connexions, utilisateurs, rôles et droits
@id SECURITE_DROITS @mots CREATE LOGIN, CREATE USER, GRANT, REVOKE, DENY, rôle, ALTER ROLE, schéma, moindre privilège @version 2012
Principe du moindre privilège : l'application n'a que `EXECUTE` sur un schéma de procédures (pas de droits sur les tables) ; les droits passent par des rôles, pas par des utilisateurs nominatifs ; `DENY` l'emporte sur `GRANT`.

```sql
CREATE LOGIN app_erp WITH PASSWORD = N'…à générer…', CHECK_POLICY = ON;
CREATE USER app_erp FOR LOGIN app_erp WITH DEFAULT_SCHEMA = vente;
CREATE ROLE role_appli;
GRANT EXECUTE ON SCHEMA::vente TO role_appli;
DENY DELETE ON SCHEMA::audit TO role_appli;
ALTER ROLE role_appli ADD MEMBER app_erp;
```

## Travaux SQL Agent (msdb)
@id JOBS @mots SQL Agent, job, sp_add_job, sp_start_job, msdb, sysjobhistory, planification @version 2008
```sql
SELECT j.name, h.run_date, h.run_time, h.run_duration, CASE h.run_status WHEN 1 THEN 'OK' WHEN 0 THEN 'ÉCHEC' ELSE 'AUTRE' END AS ETAT, h.message
FROM msdb.dbo.sysjobs j JOIN msdb.dbo.sysjobhistory h ON h.job_id = j.job_id AND h.step_id = 0
WHERE h.run_date >= CONVERT(int, CONVERT(char(8), DATEADD(DAY, -7, GETDATE()), 112))
ORDER BY h.run_date DESC, h.run_time DESC;
EXEC msdb.dbo.sp_start_job @job_name = N'Purge journal';
```

## Extended Events : capturer les requêtes lentes
@id XEVENTS @mots Extended Events, CREATE EVENT SESSION, sql_statement_completed, rpc_completed, requêtes lentes, trace @version 2012
Les Extended Events remplacent le Profiler (trace SQL, obsolète) : capture légère, filtrée côté serveur.

```sql
CREATE EVENT SESSION atlas_lentes ON SERVER
ADD EVENT sqlserver.rpc_completed (ACTION (sqlserver.sql_text, sqlserver.database_name) WHERE duration > 1000000),
ADD EVENT sqlserver.sql_batch_completed (ACTION (sqlserver.sql_text, sqlserver.database_name) WHERE duration > 1000000)
ADD TARGET package0.event_file (SET filename = N'atlas_lentes.xel', max_file_size = 100)
WITH (STARTUP_STATE = OFF);
ALTER EVENT SESSION atlas_lentes ON SERVER STATE = START;
```

## Serveurs liés et OPENQUERY
@id SERVEURS_LIES @mots serveur lié, linked server, OPENQUERY, sp_addlinkedserver, requête distribuée @version 2005 @regles LIEN_SERVEUR_JOINTURE
Joindre une table locale à une table distante par son nom en quatre parties rapatrie souvent toute la table distante. `OPENQUERY` fait exécuter la requête **sur le serveur distant** : on ne rapatrie que le résultat, à mettre dans une table temporaire avant de joindre.

```sql
SELECT * INTO #tiers
FROM OPENQUERY(SRV_COMPTA, 'SELECT ID_TIERS, RAISON_SOCIALE FROM COMPTA.dbo.TIERS WHERE ACTIF = 1');
SELECT c.ID_CLIENT, t.RAISON_SOCIALE FROM vente.CLIENT c JOIN #tiers t ON t.ID_TIERS = c.ID_TIERS;
```

## tempdb : configuration et suivi
@id TEMPDB @mots tempdb, fichiers, contention, PAGELATCH, version store, dm_db_file_space_usage @version 2016
Plusieurs fichiers de données de même taille (1 par cœur jusqu'à 8), croissance fixe ; surveiller l'espace du magasin de versions (RCSI, SNAPSHOT) et des objets internes (tris, hachages).

```sql
SELECT SUM(user_object_reserved_page_count) * 8 / 1024 AS OBJETS_UTILISATEUR_MO,
       SUM(internal_object_reserved_page_count) * 8 / 1024 AS OBJETS_INTERNES_MO,
       SUM(version_store_reserved_page_count) * 8 / 1024 AS VERSIONS_MO,
       SUM(unallocated_extent_page_count) * 8 / 1024 AS LIBRE_MO
FROM tempdb.sys.dm_db_file_space_usage;
```

# Sécurité des données

## Injection SQL : la prévenir
@id INJECTION @mots injection SQL, sp_executesql, paramètres, QUOTENAME, EXEC, sécurité @version 2005 @regles INJECTION
Jamais de valeur saisie concaténée dans du SQL : paramètres de `sp_executesql` pour les valeurs, liste blanche + `QUOTENAME` pour les noms. Exécuter le SQL dynamique avec un compte aux droits minimaux.

```sql
-- Dangereux : SET @sql = 'SELECT * FROM vente.CLIENT WHERE NOM = ''' + @Nom + '''';
DECLARE @sql nvarchar(max) = N'SELECT ID_CLIENT, NOM FROM vente.CLIENT WHERE NOM = @Nom';
EXEC sys.sp_executesql @sql, N'@Nom nvarchar(100)', @Nom = @Nom;
```

## Sécurité au niveau des lignes (RLS)
@id RLS @mots Row-Level Security, sécurité au niveau des lignes, SECURITY POLICY, prédicat de filtre, SESSION_CONTEXT @version 2016
Une politique de sécurité filtre automatiquement les lignes visibles selon l'utilisateur (ou une valeur de `SESSION_CONTEXT` posée par l'application), sans modifier les requêtes.

```sql
CREATE FUNCTION secu.FN_FILTRE_SOCIETE (@Societe int) RETURNS TABLE WITH SCHEMABINDING
AS RETURN SELECT 1 AS OK WHERE @Societe = CAST(SESSION_CONTEXT(N'societe') AS int);
GO
CREATE SECURITY POLICY secu.POLITIQUE_SOCIETE
ADD FILTER PREDICATE secu.FN_FILTRE_SOCIETE(ID_SOCIETE) ON vente.FACTURE WITH (STATE = ON);
EXEC sys.sp_set_session_context @key = N'societe', @value = 3;
```

## Masquage dynamique des données
@id MASQUAGE @mots Dynamic Data Masking, MASKED WITH, masquage, UNMASK, données personnelles @version 2016
Le masquage cache une partie des valeurs aux utilisateurs sans droit `UNMASK` (affichage seulement : ce n'est pas du chiffrement).

```sql
ALTER TABLE vente.CLIENT ALTER COLUMN EMAIL ADD MASKED WITH (FUNCTION = 'email()');
ALTER TABLE vente.CLIENT ALTER COLUMN TELEPHONE ADD MASKED WITH (FUNCTION = 'partial(0, "XX XX XX ", 2)');
GRANT UNMASK TO role_service_client;
```

## Chiffrement : TDE, Always Encrypted, sauvegardes chiffrées
@id CHIFFREMENT @mots TDE, Transparent Data Encryption, Always Encrypted, chiffrement, certificat, ENCRYPTION, sauvegarde chiffrée @version 2016
TDE chiffre les fichiers et sauvegardes au repos (transparent pour l'application) ; Always Encrypted chiffre côté client (le serveur ne voit jamais la valeur en clair) ; les sauvegardes peuvent être chiffrées séparément. Sauvegarder certificats et clés, sinon restauration impossible.

```sql
USE master;
CREATE MASTER KEY ENCRYPTION BY PASSWORD = N'…';
CREATE CERTIFICATE CERT_TDE WITH SUBJECT = N'TDE GESTION';
BACKUP CERTIFICATE CERT_TDE TO FILE = N'E:\Cles\CERT_TDE.cer' WITH PRIVATE KEY (FILE = N'E:\Cles\CERT_TDE.pvk', ENCRYPTION BY PASSWORD = N'…');
USE GESTION;
CREATE DATABASE ENCRYPTION KEY WITH ALGORITHM = AES_256 ENCRYPTION BY SERVER CERTIFICATE CERT_TDE;
ALTER DATABASE GESTION SET ENCRYPTION ON;
```

# Options de session et obsolescences

## SET NOCOUNT, XACT_ABORT, ANSI_NULLS, QUOTED_IDENTIFIER
@id OPTIONS_SESSION @mots SET NOCOUNT, SET XACT_ABORT, SET ANSI_NULLS, SET QUOTED_IDENTIFIER, SET ARITHABORT, options de session @version 2005 @regles NOCOUNT_ABSENT, XACT_ABORT_ABSENT, OPTIONS_OBSOLETES
`ANSI_NULLS` et `QUOTED_IDENTIFIER` doivent être ON (exigés par les index filtrés, vues indexées, colonnes calculées indexées) ; ils sont mémorisés **à la création** du module. `ARITHABORT` différent entre l'application et SSMS explique souvent « lent dans l'appli, rapide dans SSMS » (plans différents en cache).

```sql
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
CREATE OR ALTER PROCEDURE outil.EXEMPLE AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SELECT 1;
END;
```

## Syntaxes et types obsolètes à remplacer
@id OBSOLETES @mots obsolète, text, ntext, image, timestamp, *=, SET ROWCOUNT, sp_dboption, RAISERROR ancien, déprécié @version 2005 @regles TYPES_OBSOLETES, SYNTAXE_OBSOLETE, OPTIONS_OBSOLETES
| Obsolète | Remplacer par |
|---|---|
| `text`, `ntext`, `image` | `varchar(max)`, `nvarchar(max)`, `varbinary(max)` |
| `*=`, `=*` | `LEFT JOIN`, `RIGHT JOIN` |
| `SET ROWCOUNT n` avant une écriture | `TOP (n)` |
| `timestamp` | `rowversion` |
| `RAISERROR 50000 'msg'` (ancienne forme) | `THROW` ou `RAISERROR('msg', 16, 1)` |
| `GROUP BY ALL`, `COMPUTE` | requêtes séparées, `GROUPING SETS` |
| Trace SQL / Profiler | Extended Events |

```sql
ALTER TABLE doc.PIECE ALTER COLUMN CONTENU varbinary(max);
ALTER TABLE doc.NOTE ALTER COLUMN TEXTE nvarchar(max);
UPDATE doc.NOTE SET TEXTE = TEXTE;   -- réécrit les valeurs dans le nouveau format (hors ligne)
```

## Nombres : ISNUMERIC, TRY_CAST, TRY_CONVERT
@id TRY_CAST @mots ISNUMERIC, TRY_CAST, TRY_CONVERT, TRY_PARSE, validation, conversion @version 2012 @regles ISNUMERIC
`ISNUMERIC` accepte '$', '-', '1e5', ',' … puis la conversion échoue. `TRY_CAST(x AS int)` renvoie NULL au lieu d'une erreur : validation et conversion en une seule étape.

```sql
SELECT LIGNE, VALEUR_BRUTE FROM travail.IMPORT WHERE TRY_CAST(VALEUR_BRUTE AS decimal(18, 2)) IS NULL AND VALEUR_BRUTE IS NOT NULL;
SELECT TRY_CONVERT(date, '31/12/2026', 103) AS D;   -- NULL si invalide
```

## ORDER BY par position, littéraux de date ambigus
@id ORDRE_POSITION @mots ORDER BY 1, position, littéral de date, format de date, SET DATEFORMAT @version 2005 @regles ORDER_BY_NUMERO, DATE_AMBIGUE
`ORDER BY 2` dépend de l'ordre des colonnes du SELECT : une colonne ajoutée change le tri. `'01/02/2026'` vaut 1er février ou 2 janvier selon la langue de la connexion : écrire `'20260201'` ou `'2026-02-01T00:00:00'`.

```sql
SELECT ID_CLIENT, NOM, VILLE FROM vente.CLIENT ORDER BY VILLE, NOM;
SELECT COUNT(*) FROM vente.FACTURE WHERE DATE_FACTURE >= '20260201';
```

# Autres instructions T-SQL

## USE, GO et lots
@id USE_GO @mots USE, GO, lot, batch, séparateur @version 2000
`USE base` change la base courante. `GO` n'est pas du T-SQL : c'est le séparateur de lots des outils clients (SSMS, sqlcmd) ; les variables ne survivent pas d'un lot à l'autre, et `CREATE PROCEDURE/VIEW/FUNCTION/TRIGGER` doit être la première instruction de son lot. `GO n` répète le lot n fois.

```sql
USE GESTION;
GO
CREATE OR ALTER VIEW rapport.V_TEST AS SELECT 1 AS UN;
GO
INSERT travail.ESSAI DEFAULT VALUES;
GO 100
```

## CREATE SCHEMA et organisation des objets
@id SCHEMAS @mots CREATE SCHEMA, schéma, ALTER SCHEMA TRANSFER, organisation, sécurité @version 2005 @regles SCHEMA_ABSENT
Les schémas regroupent les objets par domaine (vente, stock, ref, rapport, travail) et portent les droits (`GRANT EXECUTE ON SCHEMA::vente`). Toujours qualifier les noms : résolution plus rapide, plans partagés entre utilisateurs.

```sql
CREATE SCHEMA rapport AUTHORIZATION dbo;
ALTER SCHEMA rapport TRANSFER dbo.V_CA_CLIENT;
```

## ALTER DATABASE : niveau de compatibilité et options
@id ALTER_DATABASE @mots ALTER DATABASE, COMPATIBILITY_LEVEL, niveau de compatibilité, options de base, AUTO_UPDATE_STATISTICS_ASYNC, RECOVERY @version 2016
Le niveau de compatibilité active les comportements récents de l'optimiseur (130 = 2016, 140 = 2017, 150 = 2019, 160 = 2022 : estimateur de cardinalité, inlining des fonctions, compilation différée des variables table, PSP…). Le monter après tests, avec Query Store activé pour détecter les régressions.

```sql
SELECT name, compatibility_level, recovery_model_desc, is_read_committed_snapshot_on FROM sys.databases;
ALTER DATABASE GESTION SET COMPATIBILITY_LEVEL = 160;
ALTER DATABASE GESTION SET AUTO_UPDATE_STATISTICS_ASYNC ON;
ALTER DATABASE GESTION SET RECOVERY FULL;
```

## CREATE TYPE (type alias)
@id CREATE_TYPE @mots CREATE TYPE, type utilisateur, type alias, domaine @version 2005
Un type alias normalise un domaine (montant, code client) dans tout le modèle ; il ne peut plus être modifié une fois utilisé : réserver aux définitions stables.

```sql
CREATE TYPE dbo.MONTANT FROM decimal(18, 2) NOT NULL;
CREATE TYPE dbo.CODE_CLIENT FROM varchar(10) NOT NULL;
```

## sp_rename : renommer un objet ou une colonne
@id RENOMMER @mots sp_rename, renommer, colonne, objet, index @version 2005
Renommer ne met pas à jour le code qui référence l'objet : vérifier les dépendances (`sys.sql_expression_dependencies` ou l'analyse d'impact d'Atlas) avant.

```sql
EXEC sys.sp_rename N'vente.CLIENT.TEL', N'TELEPHONE', N'COLUMN';
EXEC sys.sp_rename N'vente.IX_ANCIEN', N'IX_CLIENT_VILLE', N'INDEX';
SELECT OBJECT_NAME(referencing_id) AS QUI FROM sys.sql_expression_dependencies WHERE referenced_entity_name = N'CLIENT';
```

## ENABLE / DISABLE TRIGGER, contraintes et index
@id DESACTIVER @mots DISABLE TRIGGER, ENABLE TRIGGER, NOCHECK CONSTRAINT, ALTER INDEX DISABLE, chargement @version 2005
Pendant un chargement massif contrôlé, désactiver déclencheurs et index non cluster puis les réactiver (reconstruction) peut diviser la durée ; ne pas oublier de revalider les contraintes `WITH CHECK`.

```sql
DISABLE TRIGGER vente.TR_FACTURE_AUDIT ON vente.FACTURE;
ALTER INDEX IX_FACTURE_CLIENT ON vente.FACTURE DISABLE;
-- … chargement …
ALTER INDEX IX_FACTURE_CLIENT ON vente.FACTURE REBUILD;
ENABLE TRIGGER vente.TR_FACTURE_AUDIT ON vente.FACTURE;
```

## CHECKPOINT, KILL, DBCC (diagnostic)
@id DIVERS_ADMIN @mots CHECKPOINT, KILL, DBCC FREEPROCCACHE, DBCC DROPCLEANBUFFERS, DBCC SQLPERF, DBCC INPUTBUFFER, DBCC OPENTRAN @version 2008
`DBCC OPENTRAN` montre la plus ancienne transaction ouverte, `DBCC SQLPERF(LOGSPACE)` le remplissage des journaux, `sys.dm_exec_input_buffer` la dernière commande d'une session. `DBCC FREEPROCCACHE` et `DROPCLEANBUFFERS` vident les caches : réservé aux tests de performance, jamais en production.

```sql
DBCC OPENTRAN (GESTION);
DBCC SQLPERF (LOGSPACE);
SELECT event_info FROM sys.dm_exec_input_buffer(63, NULL);
-- Base de test uniquement :
CHECKPOINT; DBCC DROPCLEANBUFFERS;
```

## Recherche en texte intégral : CONTAINS, FREETEXT
@id FULLTEXT @mots CREATE FULLTEXT INDEX, CONTAINS, FREETEXT, CONTAINSTABLE, recherche plein texte, LIKE %mot% @version 2008 @regles LIKE_DEBUT
Pour chercher des mots dans de longs textes, un index de texte intégral remplace `LIKE '%mot%'` (qui lit toute la table) : recherche de mots, préfixes, formes fléchies, proximité.

```sql
CREATE FULLTEXT CATALOG FT_DOC AS DEFAULT;
CREATE FULLTEXT INDEX ON doc.ARTICLE (TITRE, CORPS LANGUAGE 1036) KEY INDEX PK_ARTICLE;
SELECT ID_ARTICLE, TITRE FROM doc.ARTICLE WHERE CONTAINS((TITRE, CORPS), N'"facturation*" NEAR client');
```

## OPENXML (ancien) et sp_xml_preparedocument
@id OPENXML @mots OPENXML, sp_xml_preparedocument, sp_xml_removedocument, XML ancien @version 2000 @regles SYNTAXE_OBSOLETE
Ancienne façon d'éclater du XML ; chaque document préparé occupe de la mémoire jusqu'à `sp_xml_removedocument`. Préférer les méthodes `nodes()`/`value()` du type xml.

```sql
DECLARE @h int, @x nvarchar(max) = N'<r><l id="1"/><l id="2"/></r>';
EXEC sys.sp_xml_preparedocument @h OUTPUT, @x;
SELECT id FROM OPENXML(@h, '/r/l', 1) WITH (id int);
EXEC sys.sp_xml_removedocument @h;
```

## OPENROWSET, OPENDATASOURCE, tables externes
@id OPENROWSET @mots OPENROWSET, OPENDATASOURCE, ad hoc, PolyBase, CREATE EXTERNAL TABLE, fichier Parquet @version 2019
Requêtes ponctuelles vers une autre source sans serveur lié (`Ad Hoc Distributed Queries` à activer) ; PolyBase (2019+) et les tables externes interrogent des fichiers (CSV, Parquet en 2022) ou d'autres SGBD comme des tables.

```sql
SELECT * FROM OPENROWSET('MSOLEDBSQL', 'Server=SRV-COMPTA;Trusted_Connection=yes;', 'SELECT TOP (10) * FROM COMPTA.dbo.TIERS');
```

## Service Broker : SEND, RECEIVE, conversations
@id SERVICE_BROKER @mots Service Broker, SEND, RECEIVE, BEGIN DIALOG, END CONVERSATION, file de messages, asynchrone @version 2005
Messagerie transactionnelle intégrée : déclencher un traitement asynchrone (calcul, envoi) sans allonger la transaction de l'utilisateur.

```sql
DECLARE @h uniqueidentifier;
BEGIN DIALOG CONVERSATION @h FROM SERVICE [//atlas/demandeur] TO SERVICE '//atlas/calcul' ON CONTRACT [//atlas/contrat] WITH ENCRYPTION = OFF;
SEND ON CONVERSATION @h MESSAGE TYPE [//atlas/demande] (N'<calcul client="42"/>');
-- côté traitement :
WAITFOR (RECEIVE TOP (1) conversation_handle, message_body FROM dbo.FILE_CALCUL), TIMEOUT 5000;
```

## Tables graphe : MATCH
@id GRAPHE @mots table graphe, AS NODE, AS EDGE, MATCH, SHORTEST_PATH, relations @version 2017
Tables de nœuds et d'arêtes (2017) pour les relations complexes ; `MATCH` exprime les chemins, `SHORTEST_PATH` (2019) le plus court chemin.

```sql
CREATE TABLE graphe.PERSONNE (ID int PRIMARY KEY, NOM nvarchar(100)) AS NODE;
CREATE TABLE graphe.CONNAIT AS EDGE;
SELECT p2.NOM FROM graphe.PERSONNE p1, graphe.CONNAIT c, graphe.PERSONNE p2
WHERE MATCH(p1-(c)->p2) AND p1.NOM = N'Alice';
```

## Tables registre (ledger)
@id LEDGER @mots ledger, registre, inviolabilité, APPEND_ONLY, LEDGER = ON, audit @version 2022
Une table ledger (2022) garantit cryptographiquement que les lignes n'ont pas été altérées a posteriori (audit, conformité) ; `APPEND_ONLY` interdit modifications et suppressions.

```sql
CREATE TABLE audit.OPERATION (ID bigint IDENTITY PRIMARY KEY, QUAND datetime2 NOT NULL, QUOI nvarchar(400) NOT NULL)
WITH (LEDGER = ON (APPEND_ONLY = ON));
EXEC sys.sp_verify_database_ledger_from_digest_storage;
```

## Transactions distribuées
@id DISTRIBUEE @mots BEGIN DISTRIBUTED TRANSACTION, MSDTC, transaction distribuée, serveur lié @version 2005
Une transaction qui écrit sur deux serveurs passe par MSDTC (validation en deux phases) : plus lente et plus fragile ; préférer quand c'est possible une file de messages ou une réplication.

```sql
SET XACT_ABORT ON;
BEGIN DISTRIBUTED TRANSACTION;
UPDATE vente.FACTURE SET EXPORTEE = 1 WHERE ID_FACTURE = @Id;
INSERT SRV_COMPTA.COMPTA.dbo.ECRITURE (REF, MONTANT) VALUES (@Ref, @Montant);
COMMIT TRANSACTION;
```
