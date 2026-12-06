&& CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
&& Atlas SQL : catalogue des règles (annexe A1 étendue) et moteurs de détection.
&&
&& Chaque règle a un identifiant, un module, une catégorie (Lecture, Écriture, Stockage,
&& Concurrence, Fiabilité, Sécurité, Maintenance, Modernisation), une PORTÉE et un domaine
&& de versions de SQL Server :
&&   ligne      la ligne elle-même peut être réécrite pour aller plus vite (marque ▲ orange)
&&   structure  le code peut être simplifié ou restructuré (marque ◆ violette)
&&   externe    une action hors du code : index, table préparatoire, type de colonne,
&&              compression, statistiques… (marque ■ cyan)
&& Les versions : 10 = 2008, 11 = 2012, 12 = 2014, 13 = 2016, 14 = 2017, 15 = 2019,
&& 16 = 2022, 17 = 2025. Une règle n'est signalée que si la version cible (réglage
&& « version_sql », ou version détectée de la source) est dans son domaine.
&&
&& Sources : documentation Microsoft (Learn : guides de conception des index, des requêtes,
&& des transactions et du verrouillage, fonctionnalités obsolètes, Intelligent Query
&& Processing, compression, columnstore, tables temporelles) et usages éprouvés des
&& équipes d'exploitation (traitements par lots, tables préparatoires, conventions).

&&
&& Catalogue : {id, module, catégorie, portée, niveau, vmin, vmax, message, correction}
&&

fonction CATALOGUE_REGLES()
retourner { ;
  && --- règles d'origine (A1) -------------------------------------------------------------
  {"SELECT_ETOILE", "analyse", "Lecture", "ligne", "opportunite", 0, 99, "SELECT * : toutes les colonnes sont lues", "Lister les colonnes utiles (moins d'E/S, index couvrants possibles, résistance aux évolutions du schéma)"}, ;
  {"SANS_WHERE", "analyse", "Fiabilité", "ligne", "critique", 0, 99, "UPDATE ou DELETE sans WHERE", "Vérifier l'intention ; sinon un filtre explicite, ou TRUNCATE TABLE (journalisation minimale) pour vider une table"}, ;
  {"FONCTION_FILTRE", "analyse", "Lecture", "ligne", "important", 0, 99, "Fonction sur une colonne filtrée : l'index ne peut pas être utilisé (prédicat non SARGable)", "Réécrire en intervalle (col >= @debut AND col < @fin) ou indexer une colonne calculée persistante"}, ;
  {"LIKE_DEBUT", "analyse", "Lecture", "ligne", "important", 0, 99, "LIKE '%…' : balayage complet (pas de recherche dans l'index)", "Recherche en texte intégral (CONTAINS), préfixe connu, ou colonne inversée indexée"}, ;
  {"NOT_IN", "analyse", "Fiabilité", "ligne", "important", 0, 99, "NOT IN (SELECT …) : un seul NULL vide le résultat ; plan souvent coûteux", "Remplacer par NOT EXISTS corrélé (anti-semi-jointure)"}, ;
  {"NOLOCK", "analyse", "Concurrence", "ligne", "important", 0, 99, "NOLOCK / READ UNCOMMITTED : lectures sales, lignes manquantes ou lues deux fois", "Activer READ_COMMITTED_SNAPSHOT sur la base (lecteurs non bloqués, données cohérentes)"}, ;
  {"IDENTITY", "analyse", "Fiabilité", "ligne", "important", 0, 99, "@@IDENTITY peut renvoyer l'identité créée par un déclencheur", "SCOPE_IDENTITY() pour une ligne, OUTPUT INSERTED.id pour plusieurs"}, ;
  {"GOTO", "analyse", "Maintenance", "structure", "opportunite", 0, 99, "GOTO : flot de contrôle difficile à suivre", "Structurer en blocs IF / WHILE / TRY…CATCH ; RETURN pour sortir"}, ;
  {"CURSEUR", "analyse", "Lecture", "structure", "important", 0, 99, "Curseur : traitement ligne à ligne", "Réécrire en ensembliste (UPDATE … FROM, INSERT … SELECT, MERGE, fonctions de fenêtrage) ; à défaut LOCAL FAST_FORWARD"}, ;
  {"INJECTION", "analyse", "Sécurité", "ligne", "critique", 0, 99, "SQL dynamique concaténé avec des variables : risque d'injection SQL", "sp_executesql avec paramètres typés ; QUOTENAME() pour les noms d'objets"}, ;
  {"TRANSACTION_SANS_TRY", "analyse", "Fiabilité", "structure", "important", 0, 99, "Transaction ouverte hors d'un bloc TRY…CATCH", "SET XACT_ABORT ON ; BEGIN TRY … COMMIT … END TRY BEGIN CATCH IF @@TRANCOUNT > 0 ROLLBACK ; THROW ; END CATCH"}, ;
  {"WAITFOR", "analyse", "Concurrence", "structure", "opportunite", 0, 99, "WAITFOR : attente active dans le code (verrous et sessions retenus)", "Planifier par SQL Agent, Service Broker ou une file applicative"}, ;
  {"ROWCOUNT", "analyse", "Modernisation", "ligne", "opportunite", 0, 99, "SET ROWCOUNT est obsolète pour INSERT, UPDATE et DELETE", "TOP (n) dans l'instruction"}, ;
  {"BOUCLE", "analyse", "Lecture", "structure", "opportunite", 0, 99, "Boucle WHILE : vérifier qu'un traitement ensembliste n'est pas possible", "Une requête ensembliste, ou des lots (DELETE TOP (n) … WHILE @@ROWCOUNT > 0)"}, ;
  {"REF_INTROUVABLE", "dependances", "Fiabilité", "ligne", "important", 0, 99, "Référence sans objet correspondant", "Objet supprimé, base non analysée ou nom dynamique : vérifier"}, ;
  {"RGPD_SENSIBLE", "dictionnaire", "Sécurité", "externe", "important", 0, 99, "Table à données personnelles", "Registre des traitements, durée de conservation, droits d'accès, pseudonymisation, Always Encrypted / masquage dynamique"}, ;
  {"TYPE_INCOHERENT", "types", "Stockage", "externe", "important", 0, 99, "Même donnée, types SQL différents (conversions implicites dans les jointures)", "Aligner les types ; type utilisateur commun"}, ;
  {"NOMMAGE_INCOHERENT", "types", "Maintenance", "externe", "opportunite", 0, 99, "Plusieurs noms pour une même donnée", "Convention de nommage unique"}, ;
  {"DUPLICATION", "duplications", "Maintenance", "structure", "important", 0, 99, "Instructions dupliquées ou voisines", "Vue, fonction table en ligne ou procédure commune"}, ;
  {"TABLE_SCAN", "performances", "Lecture", "externe", "important", 0, 99, "Balayage coûteux dans le plan d'exécution", "Index couvrant ; prédicats SARGables"}, ;
  {"JOINTURE_COUTEUSE", "performances", "Lecture", "externe", "important", 0, 99, "Jointure par hachage coûteuse", "Index sur les colonnes de jointure ; filtrer avant de joindre ; statistiques à jour"}, ;
  {"INDEX_MANQUANT", "performances", "Lecture", "externe", "important", 0, 99, "Index suggéré par SQL Server", "CREATE INDEX fourni (vérifier les index existants et le coût en écriture)"}, ;
  {"JOINTURE_SANS_INDEX", "performances", "Lecture", "externe", "opportunite", 0, 99, "Colonne de jointure non indexée", "CREATE INDEX sur la colonne de jointure"}, ;
  {"CURSEUR_INUTILE", "performances", "Lecture", "structure", "important", 0, 99, "Curseur fréquemment exécuté", "Réécriture ensembliste"}, ;
  {"FILTRAGE_TARDIF", "performances", "Lecture", "ligne", "important", 0, 99, "Filtre non SARGable fréquemment exécuté", "Réécrire le prédicat"}, ;
  {"COMPLEXITE", "patrimoine", "Maintenance", "structure", "opportunite", 0, 99, "Complexité cyclomatique élevée", "Découper par phases (une procédure par phase du synoptique)"}, ;
  {"INUTILISE", "patrimoine", "Maintenance", "externe", "opportunite", 0, 99, "Objet sans utilisateur ni exécution", "Vérifier puis archiver"}, ;
  && --- lecture : requêtes ------------------------------------------------------------------
  {"FONCTION_SCALAIRE", "analyse", "Lecture", "ligne", "important", 0, 99, "Fonction scalaire utilisateur appelée pour chaque ligne", "Fonction table en ligne (CROSS APPLY) ou expression directe ; en 2019+, vérifier l'inlining (sys.sql_modules.is_inlineable)"}, ;
  {"OU_COLONNES", "analyse", "Lecture", "ligne", "opportunite", 0, 99, "OR entre colonnes différentes dans le filtre : recherche d'index impossible", "Réécrire en UNION ALL de deux requêtes indexables (ou index sur chaque colonne + union d'index)"}, ;
  {"PARAMETRE_OPTIONNEL", "analyse", "Lecture", "ligne", "important", 0, 99, "Filtre « fourre-tout » (@p IS NULL OR col = @p) : un seul plan pour tous les cas, souvent un balayage", "OPTION (RECOMPILE) sur la requête, ou SQL dynamique paramétré qui n'ajoute que les filtres utiles"}, ;
  {"CONVERSION_IMPLICITE", "analyse", "Lecture", "ligne", "important", 0, 99, "Conversion implicite : littéral Unicode N'…' comparé à une colonne varchar (balayage)", "Littéral du même type que la colonne ('…' sans N), ou paramètre typé varchar"}, ;
  {"DISTINCT_GROUP_BY", "analyse", "Lecture", "structure", "opportunite", 0, 99, "DISTINCT et GROUP BY ensemble : double tri inutile", "Garder GROUP BY seul"}, ;
  {"UNION_SANS_ALL", "analyse", "Lecture", "ligne", "opportunite", 0, 99, "UNION élimine les doublons (tri ou hachage)", "UNION ALL si les ensembles sont disjoints ou si les doublons sont acceptables"}, ;
  {"TOP_SANS_ORDER", "analyse", "Fiabilité", "ligne", "important", 0, 99, "TOP sans ORDER BY : lignes renvoyées imprévisibles", "Ajouter un ORDER BY déterministe (clé unique en dernier critère)"}, ;
  {"COUNT_POUR_EXISTS", "analyse", "Lecture", "ligne", "important", 0, 99, "COUNT(*) pour tester une existence : toutes les lignes sont comptées", "IF EXISTS (SELECT 1 FROM … WHERE …) : arrêt à la première ligne"}, ;
  {"RECOMPILE_PROCEDURE", "analyse", "Lecture", "ligne", "opportunite", 0, 99, "WITH RECOMPILE sur la procédure : compilation à chaque appel (CPU)", "OPTION (RECOMPILE) sur la seule requête sensible aux paramètres"}, ;
  {"INDICATION_FORCEE", "analyse", "Maintenance", "ligne", "opportunite", 0, 99, "Indication de requête forcée (INDEX, FORCESEEK, LOOP/HASH/MERGE JOIN, FORCE ORDER)", "Préférer des statistiques à jour et des index adaptés ; documenter, ou utiliser Query Store (plan forcé) en 2016+"}, ;
  {"VARIABLE_TABLE_VOLUME", "analyse", "Lecture", "externe", "important", 0, 14, "Variable table jointe ou filtrée : estimée à 1 ligne avant SQL Server 2019 (plan inadapté)", "Table temporaire #t (statistiques, index) au-delà de quelques centaines de lignes, ou OPTION (RECOMPILE)"}, ;
  {"VARIABLE_TABLE_VOLUME19", "analyse", "Lecture", "externe", "opportunite", 15, 99, "Variable table : compilation différée (2019+), mais ni statistiques ni index secondaires", "Table temporaire #t pour les gros volumes ; index en ligne (INDEX ix … ) dans la déclaration"}, ;
  {"FONCTION_TABLE_MULTI", "analyse", "Lecture", "structure", "important", 0, 99, "Fonction table multi-instructions (RETURNS @t TABLE) : estimation fixe, exécution ligne à ligne", "Fonction table en ligne (RETURNS TABLE AS RETURN SELECT …) ; exécution entrelacée en 2017+ seulement"}, ;
  {"JOINTURE_ANCIENNE", "analyse", "Modernisation", "ligne", "critique", 0, 99, "Jointure externe *= / =* : syntaxe retirée (erreur depuis 2012)", "LEFT / RIGHT OUTER JOIN … ON"}, ;
  {"PRODUIT_CARTESIEN", "analyse", "Lecture", "ligne", "important", 0, 99, "Tables séparées par des virgules dans le FROM : jointure implicite, risque de produit cartésien", "JOIN … ON explicite (lisible, impossible d'oublier la condition)"}, ;
  {"CALCUL_SUR_COLONNE", "analyse", "Lecture", "ligne", "important", 0, 99, "Calcul sur une colonne filtrée (col + 1 = @x, col * 2 > …) : prédicat non SARGable", "Déplacer le calcul du côté de la valeur (col = @x - 1)"}, ;
  {"NEGATION_FILTRE", "analyse", "Lecture", "ligne", "opportunite", 0, 99, "Filtre en négation (<>, NOT LIKE) : peu sélectif, rarement indexable", "Filtrer sur les valeurs voulues (IN, intervalle), index filtré si la valeur exclue est majoritaire"}, ;
  {"COMPTAGE_TOTAL", "analyse", "Lecture", "ligne", "opportunite", 0, 99, "COUNT(*) d'une table entière : lecture complète", "sys.dm_db_partition_stats (nombre de lignes instantané) si une valeur approchée suffit"}, ;
  {"CTE_MULTI_REFERENCE", "analyse", "Lecture", "structure", "important", 0, 99, "CTE référencée plusieurs fois : elle est recalculée à chaque référence", "Matérialiser dans une table temporaire indexée"}, ;
  {"RECURSION_SANS_LIMITE", "analyse", "Fiabilité", "ligne", "opportunite", 0, 99, "CTE récursive sans OPTION (MAXRECURSION n)", "Fixer une limite explicite adaptée aux données (100 par défaut)"}, ;
  {"CONCAT_XML_PATH", "analyse", "Modernisation", "ligne", "opportunite", 14, 99, "Concaténation par FOR XML PATH + STUFF", "STRING_AGG(col, ', ') WITHIN GROUP (ORDER BY …) (2017+)"}, ;
  {"DECOUPAGE_MAISON", "analyse", "Modernisation", "ligne", "opportunite", 13, 99, "Découpage de chaîne maison (XML, boucle CHARINDEX)", "STRING_SPLIT (2016+ ; argument ordinal en 2022+) ou OPENJSON"}, ;
  {"PAGINATION_ROW_NUMBER", "analyse", "Modernisation", "structure", "opportunite", 11, 99, "Pagination par ROW_NUMBER() BETWEEN", "ORDER BY … OFFSET @n ROWS FETCH NEXT @t ROWS ONLY (2012+) ; pagination par clé (WHERE id > @dernier) pour les grands volumes"}, ;
  {"GREATEST_LEAST", "analyse", "Modernisation", "ligne", "opportunite", 16, 99, "CASE WHEN a > b THEN a ELSE b END", "GREATEST(a, b) / LEAST(a, b) (2022+)"}, ;
  {"TRIM_IMBRIQUE", "analyse", "Modernisation", "ligne", "opportunite", 14, 99, "LTRIM(RTRIM(…))", "TRIM(…) (2017+)"}, ;
  {"DROP_SI_EXISTE", "analyse", "Modernisation", "ligne", "opportunite", 13, 99, "IF OBJECT_ID(…) IS NOT NULL DROP …", "DROP TABLE IF EXISTS … (2016+)"}, ;
  {"CREATE_OR_ALTER", "analyse", "Modernisation", "structure", "opportunite", 13, 99, "Suppression puis recréation d'un module (droits perdus)", "CREATE OR ALTER PROCEDURE / FUNCTION / VIEW / TRIGGER (2016 SP1+)"}, ;
  {"FORMAT_LENT", "analyse", "Lecture", "ligne", "important", 11, 99, "FORMAT() (CLR) : jusqu'à 10 à 50 fois plus lent que CONVERT sur de gros volumes", "CONVERT(varchar, valeur, style) ou fonctions de date ; FORMAT seulement pour l'affichage de quelques lignes"}, ;
  {"COMPTE_DISTINCT_APPROCHE", "analyse", "Lecture", "ligne", "opportunite", 15, 99, "COUNT(DISTINCT …) sur un grand volume analytique", "APPROX_COUNT_DISTINCT (2019+ ; erreur < 2 %, beaucoup moins de mémoire)"}, ;
  {"SERIE_GENEREE", "analyse", "Modernisation", "structure", "opportunite", 16, 99, "Boucle de génération de nombres ou de dates", "GENERATE_SERIES(début, fin[, pas]) (2022+) ; DATE_BUCKET pour regrouper par période"}, ;
  {"THROW_PLUTOT", "analyse", "Modernisation", "ligne", "opportunite", 11, 99, "RAISERROR pour lever une erreur", "THROW (2012+) : relance l'erreur d'origine dans CATCH, interrompt toujours le lot"}, ;
  {"ISNUMERIC", "analyse", "Fiabilité", "ligne", "important", 11, 99, "ISNUMERIC accepte '$', '1e5', '.', '-' : conversions qui échouent ensuite", "TRY_CONVERT / TRY_CAST (2012+)"}, ;
  {"MAX_PLUS_UN", "analyse", "Concurrence", "externe", "critique", 0, 99, "Numérotation par MAX(…) + 1 : doublons dès que deux sessions travaillent en même temps", "IDENTITY ou SEQUENCE (NEXT VALUE FOR)"}, ;
  {"FIN_DE_MOIS", "analyse", "Modernisation", "ligne", "opportunite", 11, 99, "Calcul de fin de mois par DATEADD imbriqués", "EOMONTH(date) (2012+)"}, ;
  {"VARIABLE_MULTI_LIGNES", "analyse", "Fiabilité", "ligne", "important", 0, 99, "SELECT @v = colonne FROM … sans agrégat ni TOP 1 : valeur de la dernière ligne lue (arbitraire)", "TOP (1) avec ORDER BY, ou agrégat (MAX, SUM…)"}, ;
  {"COMPARAISON_NULL", "analyse", "Fiabilité", "ligne", "critique", 0, 99, "Comparaison = NULL / <> NULL : toujours inconnue (jamais vraie)", "IS NULL / IS NOT NULL"}, ;
  {"BETWEEN_DATES", "analyse", "Fiabilité", "ligne", "opportunite", 0, 99, "BETWEEN sur des dates avec heure : la dernière journée est tronquée ou comptée deux fois", "col >= @debut AND col < @fin_exclue"}, ;
  {"DATE_AMBIGUE", "analyse", "Fiabilité", "ligne", "important", 0, 99, "Date littérale dépendante de la langue de session ('01/02/2024')", "Format ISO sans séparateur 'AAAAMMJJ' ou 'AAAA-MM-JJTHH:MM:SS'"}, ;
  {"ORDER_BY_NUMERO", "analyse", "Maintenance", "ligne", "opportunite", 0, 99, "ORDER BY par numéro de colonne : fragile si la liste change", "ORDER BY nom de colonne ou alias"}, ;
  {"ECHANTILLON_NEWID", "analyse", "Lecture", "ligne", "important", 0, 99, "ORDER BY NEWID() : toute la table est triée pour tirer quelques lignes", "TABLESAMPLE (n PERCENT) ou filtre sur un hachage (ABS(CHECKSUM(NEWID())) % 100 < n)"}, ;
  {"SCHEMA_ABSENT", "analyse", "Lecture", "ligne", "opportunite", 0, 99, "Objet non qualifié par son schéma : résolution du nom à chaque exécution, plans moins partagés", "Toujours préfixer : dbo.Table, vente.Procédure"}, ;
  {"LIEN_SERVEUR_JOINTURE", "analyse", "Lecture", "externe", "important", 0, 99, "Jointure sur un objet d'un serveur lié : les lignes distantes sont souvent toutes rapatriées", "OPENQUERY pour filtrer côté distant, ou table préparatoire chargée par un job"}, ;
  {"EXEC_SANS_PARAMETRES", "analyse", "Lecture", "ligne", "opportunite", 0, 99, "EXEC(@sql) : un plan par texte (cache pollué, recompilations)", "sp_executesql avec paramètres : plan réutilisé"}, ;
  {"PRINT", "analyse", "Maintenance", "ligne", "info", 0, 99, "PRINT dans du code de production", "Journaliser dans une table de traces, ou supprimer"}, ;
  {"CURSEUR_GLOBAL", "analyse", "Concurrence", "ligne", "opportunite", 0, 99, "Curseur sans LOCAL : global à la connexion", "DECLARE c CURSOR LOCAL FAST_FORWARD FOR …"}, ;
  {"OPTIONS_OBSOLETES", "analyse", "Modernisation", "ligne", "important", 0, 99, "SET ANSI_NULLS OFF / QUOTED_IDENTIFIER OFF : obsolètes, empêchent les index filtrés et les vues indexées", "Laisser ces options à ON"}, ;
  {"SYNTAXE_OBSOLETE", "analyse", "Modernisation", "ligne", "important", 0, 99, "Syntaxe obsolète ou retirée (GROUP BY ALL, COMPUTE, FASTFIRSTROW, ::fn_, text/ntext/image, timestamp…)", "Voir « Fonctionnalités obsolètes » de la version cible et la syntaxe de remplacement"}, ;
  {"SP_PREFIXE", "analyse", "Lecture", "ligne", "opportunite", 0, 99, "Procédure préfixée sp_ : SQL Server la cherche d'abord dans master", "Autre préfixe (usp_, ou aucun) et schéma explicite"}, ;
  {"SELECT_INTO_PERMANENT", "analyse", "Concurrence", "ligne", "opportunite", 0, 99, "SELECT … INTO une table permanente dans un traitement : verrous de schéma, structure implicite", "CREATE TABLE explicite puis INSERT … SELECT (WITH (TABLOCK) pour la journalisation minimale)"}, ;
  && --- écriture --------------------------------------------------------------------------
  {"NOCOUNT_ABSENT", "analyse", "Écriture", "structure", "opportunite", 0, 99, "Procédure sans SET NOCOUNT ON : un message « n lignes affectées » par instruction", "SET NOCOUNT ON en tête de procédure (moins d'allers-retours réseau)"}, ;
  {"XACT_ABORT_ABSENT", "analyse", "Fiabilité", "structure", "important", 0, 99, "Transaction sans SET XACT_ABORT ON : une erreur d'exécution peut laisser la transaction ouverte", "SET XACT_ABORT ON en tête de procédure"}, ;
  {"TRANSACTION_LONGUE", "analyse", "Concurrence", "structure", "important", 0, 99, "Transaction contenant une boucle, une attente ou un appel distant : verrous tenus longtemps", "Réduire la portée de la transaction ; préparer les données avant, valider par lots"}, ;
  {"ECRITURE_MASSIVE", "analyse", "Écriture", "structure", "important", 0, 99, "UPDATE / DELETE d'une grande table en une seule instruction : escalade de verrous, journal saturé", "Traiter par lots : WHILE 1 = 1 BEGIN DELETE TOP (5000) … IF @@ROWCOUNT < 5000 BREAK END"}, ;
  {"INSERT_SANS_COLONNES", "analyse", "Maintenance", "ligne", "important", 0, 99, "INSERT sans liste de colonnes : casse dès que la table évolue", "INSERT INTO t (col1, col2, …) …"}, ;
  {"MERGE_CONCURRENCE", "analyse", "Concurrence", "ligne", "opportunite", 0, 99, "MERGE en upsert concurrent : doublons ou violations de clé possibles", "MERGE … WITH (HOLDLOCK), ou UPDATE puis INSERT … WHERE NOT EXISTS dans une transaction"}, ;
  {"DECLENCHEUR_MONOLIGNE", "analyse", "Fiabilité", "ligne", "critique", 0, 99, "Déclencheur qui lit INSERTED / DELETED dans une variable : il suppose une seule ligne modifiée", "Traiter INSERTED / DELETED comme des ensembles (jointures)"}, ;
  {"SCOPE_IDENTITY_MULTI", "analyse", "Fiabilité", "ligne", "opportunite", 0, 99, "SCOPE_IDENTITY() après un INSERT … SELECT de plusieurs lignes : seule la dernière identité", "OUTPUT INSERTED.id INTO @ids"}, ;
  {"ECRITURE_EN_BOUCLE", "analyse", "Écriture", "structure", "important", 0, 99, "INSERT / UPDATE / DELETE dans une boucle : une instruction (et une écriture de journal) par ligne", "Une instruction ensembliste ; par lots si le volume est grand"}, ;
  {"ROLLBACK_SANS_TRANCOUNT", "analyse", "Fiabilité", "ligne", "important", 0, 99, "ROLLBACK dans CATCH sans tester @@TRANCOUNT (ou XACT_STATE())", "IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION"}, ;
  {"CATCH_VIDE", "analyse", "Fiabilité", "structure", "critique", 0, 99, "Bloc CATCH vide : l'erreur est avalée", "Journaliser puis relancer (THROW)"}, ;
  {"ERREUR_NON_RELANCEE", "analyse", "Fiabilité", "structure", "important", 0, 99, "CATCH sans THROW ni RAISERROR : l'appelant croit que tout s'est bien passé", "THROW ; après la journalisation et le ROLLBACK"}, ;
  {"ISOLATION_SERIALIZABLE", "analyse", "Concurrence", "ligne", "important", 0, 99, "Niveau d'isolement SERIALIZABLE / REPEATABLE READ : verrous d'étendue, blocages", "READ COMMITTED SNAPSHOT ou SNAPSHOT ; SERIALIZABLE seulement sur la portion qui l'exige"}, ;
  {"TABLE_TEMP_SANS_INDEX", "analyse", "Lecture", "externe", "opportunite", 0, 99, "Table temporaire alimentée puis jointe sans clé ni index", "CREATE TABLE #t (… PRIMARY KEY …) ou CREATE INDEX après chargement"}, ;
  {"TABLE_PREPARATOIRE", "analyse", "Lecture", "externe", "opportunite", 0, 99, "Même requête lourde répétée dans le traitement", "Table préparatoire (#temp ou table de travail) calculée une fois, indexée, puis réutilisée"}, ;
  && --- stockage et conception (schéma) ----------------------------------------------------
  {"TAS", "conception", "Stockage", "externe", "important", 0, 99, "Table sans index cluster (tas) : enregistrements déplacés, balayages, espace mal récupéré", "Index cluster étroit, unique, croissant (IDENTITY, SEQUENCE, date + id)"}, ;
  {"PK_ABSENTE", "conception", "Fiabilité", "externe", "important", 0, 99, "Table sans clé primaire", "PRIMARY KEY (unicité garantie, jointures et réplication)"}, ;
  {"CLE_GUID_CLUSTER", "conception", "Stockage", "externe", "important", 0, 99, "Clé cluster uniqueidentifier : insertions aléatoires, fragmentation, index secondaires élargis (16 octets)", "Clé cluster IDENTITY / SEQUENCE et GUID en index non cluster, ou NEWSEQUENTIALID()"}, ;
  {"CLE_CLUSTER_LARGE", "conception", "Stockage", "externe", "opportunite", 0, 99, "Clé cluster large (texte ou plusieurs colonnes) : recopiée dans chaque index non cluster", "Clé de substitution étroite (int / bigint)"}, ;
  {"TYPES_OBSOLETES", "conception", "Stockage", "externe", "important", 0, 99, "Type text / ntext / image obsolète", "varchar(max) / nvarchar(max) / varbinary(max)"}, ;
  {"MAX_POUR_CODE", "conception", "Stockage", "externe", "opportunite", 0, 99, "Colonne (n)varchar(max) pour une donnée courte (code, libellé, nom) : pas indexable, mémoire d'exécution surestimée", "Longueur adaptée (varchar(50)…)"}, ;
  {"NVARCHAR_CODE", "conception", "Stockage", "externe", "opportunite", 0, 99, "nvarchar pour un code ou un identifiant ASCII : deux fois plus de place", "varchar ; en 2019+, collation UTF-8 (_UTF8) pour du texte majoritairement latin"}, ;
  {"FLOAT_MONTANT", "conception", "Stockage", "externe", "critique", 0, 99, "float / real pour un montant : erreurs d'arrondi", "decimal(p, s) (ex. decimal(19, 4))"}, ;
  {"MONEY_TYPE", "conception", "Stockage", "externe", "opportunite", 0, 99, "Type money : arrondis dans les divisions et multiplications", "decimal(19, 4)"}, ;
  {"DATETIME_ANCIEN", "conception", "Stockage", "externe", "opportunite", 0, 99, "datetime (8 octets, précision 3,33 ms)", "datetime2(0…3) (6 à 7 octets, précision choisie) ou date si l'heure ne sert pas"}, ;
  {"CHAR_LONG", "conception", "Stockage", "externe", "opportunite", 0, 99, "char(n) long pour une donnée de longueur variable : espace perdu, RTRIM partout", "varchar(n)"}, ;
  {"FK_SANS_INDEX", "conception", "Lecture", "externe", "important", 0, 99, "Clé étrangère sans index : jointures et suppressions en cascade par balayage", "CREATE INDEX sur la colonne de la clé étrangère"}, ;
  {"INDEX_DOUBLON", "conception", "Écriture", "externe", "important", 0, 99, "Index en double (mêmes colonnes clés)", "Supprimer le doublon : chaque index coûte à chaque écriture"}, ;
  {"INDEX_REDONDANT", "conception", "Écriture", "externe", "opportunite", 0, 99, "Index dont les colonnes sont le début d'un autre index", "Supprimer l'index le plus court (l'autre le remplace), en vérifiant les colonnes incluses"}, ;
  {"TROP_INDEX", "conception", "Écriture", "externe", "opportunite", 0, 99, "Beaucoup d'index non cluster sur une table transactionnelle : écritures ralenties", "Fusionner les index proches, supprimer les inutilisés (sys.dm_db_index_usage_stats)"}, ;
  {"COMPRESSION", "conception", "Stockage", "externe", "opportunite", 13, 99, "Grande table non compressée", "Compression PAGE (ou ROW) : moins d'E/S et de mémoire ; toutes éditions depuis 2016 SP1 ; estimer avec sp_estimate_data_compression_savings"}, ;
  {"COLUMNSTORE", "conception", "Stockage", "externe", "opportunite", 13, 99, "Grande table de faits / d'historique en stockage par lignes", "Index columnstore cluster (compression ×10, mode batch) ; en 2019+, mode batch aussi sur rowstore"}, ;
  {"PARTITIONNEMENT", "conception", "Stockage", "externe", "opportunite", 13, 99, "Très grande table non partitionnée : maintenance et purge coûteuses", "Partitionner par date (purge par SWITCH / TRUNCATE … WITH (PARTITIONS)) ; toutes éditions depuis 2016 SP1"}, ;
  {"STATISTIQUES_ANCIENNES", "conception", "Lecture", "externe", "important", 0, 99, "Statistiques anciennes : estimations fausses, plans inadaptés", "UPDATE STATISTICS … (WITH FULLSCAN sur les colonnes clés) ; AUTO_UPDATE_STATISTICS_ASYNC ; plan de maintenance"}, ;
  {"HISTORIQUE_MANUEL", "conception", "Maintenance", "externe", "opportunite", 13, 99, "Table d'historique alimentée à la main (déclencheur, procédure)", "Table temporelle versionnée par le système (2016+) : FOR SYSTEM_TIME AS OF"}, ;
  {"IDENTITE_SATURATION", "conception", "Fiabilité", "externe", "critique", 0, 99, "Identité int proche de la saturation (2 147 483 647)", "Passer en bigint (planifier la migration)"}, ;
  {"VUE_IMBRIQUEE", "conception", "Lecture", "structure", "opportunite", 0, 99, "Vue construite sur des vues (plusieurs niveaux) : plans complexes, colonnes inutiles", "Aplatir : une vue sur les tables, ou une fonction table en ligne"}, ;
  {"SELECT_ETOILE_VUE", "conception", "Maintenance", "structure", "important", 0, 99, "Vue en SELECT * : les colonnes sont figées à la création", "Lister les colonnes ; WITH SCHEMABINDING"}}

&&
&& Accès au catalogue
&&

fonction REGLES_INDEX()
  globale regles_idx
  si regles_idx = nul
    regles_idx = {}
    pour chaque c dans CATALOGUE_REGLES()
      regles_idx[c[1]] = {id = c[1], module = c[2], categorie = c[3], portee = c[4], niveau = c[5], vmin = c[6], vmax = c[7], ;
                          message = c[8], correction = c[9]}
    suivant
  finsi
retourner regles_idx

fonction REGLE(id)
retourner REGLES_INDEX()[majuscule(id)]

fonction VERSION_CIBLE()
  locale v = CHAMP_OU(reglages, "version_sql", nul)
retourner sisinon(v = nul, 16, v)

fonction VERSION_LIBELLE(v)
  locale t = {"2008", "2012", "2014", "2016", "2017", "2019", "2022", "2025"}
  si v >= 10 et v <= 17
    retourner "SQL Server " + t[v - 9]
  finsi
retourner "toutes versions"

fonction REGLE_ACTIVE(r)
  si r = nul
    retourner faux
  finsi
  locale v = VERSION_CIBLE()
  si v < r.vmin ou v > r.vmax
    retourner faux
  finsi
  si reglages <> nul et reglages.regles_off <> nul
    pour chaque x dans reglages.regles_off
      si x = r.id
        retourner faux
      finsi
    suivant
  finsi
retourner vrai

fonction PORTEE_REGLE(id)
  locale r = REGLE(id)
retourner CHAMP_OU(r, "portee", "ligne")

procedure CONSTAT_R(R, id, ligne, detail)
  && constat d'après le catalogue (niveau, message, correction), sans doublon sur la ligne
  locale rg = REGLE(id)
  si non REGLE_ACTIVE(rg)
    retourner
  finsi
  pour chaque x dans R.diag
    si x.regle = rg.id et x.ligne = ligne
      retourner
    finsi
  suivant
  inserer(R.diag, {regle = rg.id, niveau = rg.niveau, ligne = ligne, ;
                   message = rg.message + sisinon(detail = nul ou detail = "", "", " — " + detail), suggestion = rg.correction})
retourner

&&
&& Détection dans une instruction (appelée par CONSTATS)
&&

fonction PROFONDEURS(toks)
  && profondeur de parenthèses de chaque jeton (avant le jeton)
  locale p = {}
  locale d = 0
  pour chaque j dans toks
    si j.o = ")"
      d = max(0, d - 1)
    finsi
    inserer(p, d)
    si j.o = "("
      d += 1
    finsi
  suivant
retourner p

fonction CHERCHER_MOT(toks, mot, debut)
  pour i = debut a #toks
    si toks[i].u = mot et toks[i].k = "W"
      retourner i
    finsi
  suivant
retourner 0

fonction COLONNE_FILTREE(toks, i)
  && le jeton i commence-t-il une référence de colonne (a, a.b, [a]) ?
  si i > #toks
    retourner faux
  finsi
  locale j = toks[i]
retourner (j.k = "W" ou j.k = "I") et MOTS_RESERVES()[j.u] = nul

procedure CONSTATS_ETENDUS(R, etat, ins, info)
  locale toks = ins.toks
  locale n = #toks
  locale kw = ins.kw
  si n = 0
    retourner
  finsi
  locale dp = PROFONDEURS(toks)
  locale dansfiltre = faux
  locale aorder = CHERCHER_MOT(toks, "ORDER", 1) > 0
  locale agroup = CHERCHER_MOT(toks, "GROUP", 1) > 0
  pour i = 1 a n
    locale j = toks[i]
    locale u = j.u
    locale prv = sisinon(i > 1, toks[max(1, i - 1)].u, "")
    locale suiv = sisinon(i < n, toks[min(n, i + 1)], nul)
    locale suiv2 = sisinon(i + 1 < n, toks[min(n, i + 2)], nul)
    si j.k = "W" et (u = "WHERE" ou u = "ON" ou u = "HAVING")
      dansfiltre = vrai
    sinonsi j.k = "W" et (u = "GROUP" ou u = "ORDER" ou u = "UNION" ou u = "SELECT" ou u = "FROM")
      dansfiltre = faux
    finsi
    && --- comparaisons avec NULL
    si (j.o = "=" ou j.o = "<>" ou j.o = "!=") et suiv <> nul et suiv.u = "NULL" et prv <> "SET" ;
       et non (kw = "SET" et i = 3) et non (kw = "UPDATE" et non dansfiltre) et non (kw = "DECLARE")
      si dansfiltre ou kw = "IF" ou kw = "WHILE"
        CONSTAT_R(R, "COMPARAISON_NULL", j.l, "")
      finsi
    finsi
    && --- jointure ancienne *= / =*
    si (j.o = "*" et suiv <> nul et suiv.o = "=" et dansfiltre) ou (j.o = "=" et suiv <> nul et suiv.o = "*" et dansfiltre)
      CONSTAT_R(R, "JOINTURE_ANCIENNE", j.l, "")
    finsi
    && --- paramètre optionnel : @p IS NULL OR …
    si j.k = "V" et suiv <> nul et suiv.u = "IS" et suiv2 <> nul et suiv2.u = "NULL" et i + 3 <= n et toks[i + 3].u = "OR" et dansfiltre
      CONSTAT_R(R, "PARAMETRE_OPTIONNEL", j.l, j.o)
    finsi
    && --- OR entre colonnes différentes au niveau 0 du WHERE
    si u = "OR" et dansfiltre et dp[i] = 0 et i > 3 et i + 2 <= n
      locale g = toks[i - 3]
      locale d = toks[i + 1]
      si COLONNE_FILTREE(toks, i + 1) et (toks[i - 2].o = "=" ou toks[i - 2].o = ".") et d.k <> "V"
        locale cg = sisinon(toks[i - 2].o = "=", toks[i - 3].u, "")
        si cg <> "" et cg <> d.u et toks[i - 3].k <> "V" et toks[i - 1].k <> "W"
          CONSTAT_R(R, "OU_COLONNES", j.l, cg + " OR " + d.u)
        finsi
      finsi
    finsi
    && --- conversion implicite N'…' (comparaison avec une colonne)
    si j.k = "S" et commencepar(j.o, "N'") et dansfiltre et i > 2 et (toks[i - 1].o = "=" ou toks[i - 1].u = "LIKE" ou toks[i - 1].u = "IN")
      locale col = toks[i - 2]
      si (col.k = "W" ou col.k = "I") et TYPE_COLONNE_TEXTE(R, etat, col.u) = "varchar"
        CONSTAT_R(R, "CONVERSION_IMPLICITE", j.l, col.o + " = " + COURT(j.o, 30))
      finsi
    finsi
    && --- calcul sur colonne filtrée : col + 1 = …
    si dansfiltre et (j.o = "+" ou j.o = "-" ou j.o = "*" ou j.o = "/") et i > 1 et i + 2 <= n
      si COLONNE_FILTREE(toks, i - 1) et (toks[i + 1].k = "N" ou toks[i + 1].k = "V") ;
         et (toks[i + 2].o = "=" ou toks[i + 2].o = ">" ou toks[i + 2].o = "<" ou toks[i + 2].o = ">=" ou toks[i + 2].o = "<=")
        si i < 3 ou (toks[i - 2].o <> "=" et toks[i - 2].o <> ">" et toks[i - 2].o <> "<" et toks[i - 2].o <> "(")
          CONSTAT_R(R, "CALCUL_SUR_COLONNE", j.l, toks[i - 1].o + " " + j.o + " " + toks[i + 1].o)
        finsi
      finsi
    finsi
    && --- négation
    si dansfiltre et dp[i] = 0 et (j.o = "<>" ou j.o = "!=" ou (u = "NOT" et suiv <> nul et suiv.u = "LIKE")) et (suiv = nul ou suiv.u <> "NULL")
      CONSTAT_R(R, "NEGATION_FILTRE", j.l, "")
    finsi
    && --- BETWEEN sur des dates
    si u = "BETWEEN" et i > 1 et ("DATE" $ toks[i - 1].u ou "JOUR" $ toks[i - 1].u ou "DT" $ toks[i - 1].u)
      CONSTAT_R(R, "BETWEEN_DATES", j.l, toks[i - 1].o)
    finsi
    && --- date littérale ambiguë 'jj/mm/aaaa'
    si j.k = "S" et #j.o >= 10 et #j.o <= 14
      locale v = VALEUR_CHAINE(j.o)
      si #v >= 8 et souschaine(v, 3, 1) = "/" ou (#v >= 8 et souschaine(v, 3, 1) = "-" et souschaine(v, 6, 1) = "-")
        CONSTAT_R(R, "DATE_AMBIGUE", j.l, j.o)
      finsi
    finsi
    && --- fonctions et syntaxes
    si j.k = "W" et suiv <> nul et suiv.o = "("
      faire cas
      cas u = "FORMAT" et (kw = "SELECT" ou kw = "INSERT" ou kw = "UPDATE" ou kw = "WITH")
        CONSTAT_R(R, "FORMAT_LENT", j.l, "")
      cas u = "ISNUMERIC"
        CONSTAT_R(R, "ISNUMERIC", j.l, "")
      cas u = "LTRIM" et suiv2 <> nul et suiv2.u = "RTRIM" ou u = "RTRIM" et suiv2 <> nul et suiv2.u = "LTRIM"
        CONSTAT_R(R, "TRIM_IMBRIQUE", j.l, "")
      cas u = "OBJECT_ID" et prv = "IF"
        && IF OBJECT_ID(…) IS NOT NULL DROP …
        si CHERCHER_MOT(toks, "DROP", i) > 0 ou kw = "IF"
          CONSTAT_R(R, "DROP_SI_EXISTE", j.l, "")
        finsi
      cas u = "COUNT" et i + 3 <= n et toks[i + 2].u = "DISTINCT"
        si VERSION_CIBLE() >= 15
          CONSTAT_R(R, "COMPTE_DISTINCT_APPROCHE", j.l, "")
        finsi
      cas u = "DATEADD" et CHERCHER_MOT(toks, "DATEADD", i + 1) > 0 et CHERCHER_MOT(toks, "DATEDIFF", i + 1) > 0
        CONSTAT_R(R, "FIN_DE_MOIS", j.l, "")
      cas u = "STUFF" et CHERCHER_MOT(toks, "XML", i) > 0 et CHERCHER_MOT(toks, "PATH", i) > 0
        CONSTAT_R(R, "CONCAT_XML_PATH", j.l, "")
      cas u = "ROW_NUMBER" et CHERCHER_MOT(toks, "BETWEEN", i) > 0
        CONSTAT_R(R, "PAGINATION_ROW_NUMBER", j.l, "")
      cas u = "NEWID" et prv = "BY"
        CONSTAT_R(R, "ECHANTILLON_NEWID", j.l, "")
      cas u = "MAX" et i + 4 <= n
        && SELECT @x = MAX(col) + 1 / ISNULL(MAX(col), 0) + 1
        locale fin_ = i + 1
        locale dq = 0
        tantque fin_ <= n
          si toks[fin_].o = "("
            dq += 1
          sinonsi toks[fin_].o = ")"
            dq -= 1
            si dq = 0
              sortir
            finsi
          finsi
          fin_ += 1
        fintantque
        locale k2 = fin_ + 1
        si k2 <= n et toks[k2].o = ")"
          k2 += 1
        finsi
        si k2 + 1 <= n et toks[k2].o = "+" et toks[k2 + 1].o = "1"
          CONSTAT_R(R, "MAX_PLUS_UN", j.l, "")
        finsi
      fincas
    finsi
    && --- GREATEST / LEAST : CASE WHEN a > b THEN a ELSE b END
    si u = "CASE" et i + 9 <= n et toks[i + 1].u = "WHEN" et (toks[i + 3].o = ">" ou toks[i + 3].o = "<") ;
       et toks[i + 5].u = "THEN" et toks[i + 7].u = "ELSE" et toks[i + 9].u = "END" ;
       et toks[i + 6].u = toks[i + 2].u et toks[i + 8].u = toks[i + 4].u
      CONSTAT_R(R, "GREATEST_LEAST", j.l, "")
    finsi
    && --- indications forcées
    si j.k = "W" et (u = "FORCESEEK" ou u = "FORCESCAN" ou (u = "INDEX" et prv = "(" et i > 2 et toks[i - 2].u = "WITH") ;
                     ou (u = "FORCE" et suiv <> nul et suiv.u = "ORDER") ;
                     ou ((u = "LOOP" ou u = "HASH" ou u = "MERGE") et suiv <> nul et suiv.u = "JOIN" et kw <> "MERGE"))
      CONSTAT_R(R, "INDICATION_FORCEE", j.l, u)
    finsi
    && --- syntaxes obsolètes
    si (u = "ALL" et prv = "BY" et i > 2 et toks[i - 2].u = "GROUP") ou u = "COMPUTE" ou u = "FASTFIRSTROW" ;
       ou (j.o = "::" ) ou ((u = "TEXT" ou u = "NTEXT" ou u = "IMAGE") et (kw = "DECLARE" ou kw = "CREATE" ou kw = "ALTER")) ;
       ou (u = "TIMESTAMP" et (kw = "CREATE" ou kw = "ALTER") et j.k = "W")
      CONSTAT_R(R, "SYNTAXE_OBSOLETE", j.l, sisinon(j.o = "::", "::fn_…", u))
    finsi
    && --- SET ANSI_NULLS OFF / QUOTED_IDENTIFIER OFF
    si kw = "SET" et (u = "ANSI_NULLS" ou u = "QUOTED_IDENTIFIER" ou u = "ANSI_PADDING") et suiv <> nul et suiv.u = "OFF"
      CONSTAT_R(R, "OPTIONS_OBSOLETES", j.l, u + " OFF")
    finsi
    && --- isolement
    si u = "ISOLATION" et i + 2 <= n et (toks[i + 2].u = "SERIALIZABLE" ou (toks[i + 2].u = "REPEATABLE"))
      CONSTAT_R(R, "ISOLATION_SERIALIZABLE", j.l, toks[i + 2].u)
    finsi
    si j.k = "W" et (u = "HOLDLOCK" ou u = "SERIALIZABLE") et prv = "(" et kw <> "MERGE"
      CONSTAT_R(R, "ISOLATION_SERIALIZABLE", j.l, u)
    finsi
    && --- noms à 4 parties dans une jointure (serveur lié)
    si (u = "FROM" ou u = "JOIN") et i + 1 <= n
      locale nm = LIRE_NOM(toks, i + 1)
      si nm <> nul et #nm.parties = 4 et (u = "JOIN" ou CHERCHER_MOT(toks, "JOIN", i) > 0)
        CONSTAT_R(R, "LIEN_SERVEUR_JOINTURE", j.l, nm.texte)
      finsi
      && objet non qualifié par son schéma (tables permanentes)
      si nm <> nul et #nm.parties = 1 et non EST_TEMP(nm.texte) et etat.ctes[majuscule(nm.texte)] = nul ;
         et MOTS_RESERVES()[majuscule(nm.texte)] = nul et (nm.fin + 1 > n ou toks[nm.fin + 1].o <> "(")
        CONSTAT_R(R, "SCHEMA_ABSENT", j.l, nm.texte)
      finsi
    finsi
    && --- produit cartésien : FROM a, b (virgule au niveau 0 entre deux tables)
    si u = "FROM" et dp[i] = 0
      locale k = i + 1
      locale nm2 = LIRE_NOM(toks, k)
      si nm2 <> nul
        k = nm2.fin + 1
        si k <= n et toks[k].u = "AS"
          k += 1
        finsi
        si k <= n et toks[k].k = "W" et MOTS_RESERVES()[toks[k].u] = nul
          k += 1
        finsi
        si k + 1 <= n et toks[k].o = "," et dp[k] = dp[i] et LIRE_NOM(toks, k + 1) <> nul et toks[k + 1].u <> "SELECT"
          CONSTAT_R(R, "PRODUIT_CARTESIEN", j.l, "")
        finsi
      finsi
    finsi
    && --- fonction scalaire utilisateur dans une requête
    si (j.k = "W" ou j.k = "I") et i + 3 <= n et toks[i + 1].o = "." et toks[i + 3].o = "(" et dp[i] >= 0 ;
       et (kw = "SELECT" ou kw = "UPDATE" ou kw = "INSERT" ou kw = "WITH" ou kw = "DELETE") ;
       et prv <> "FROM" et prv <> "JOIN" et prv <> "APPLY" et prv <> "INTO" et prv <> "EXEC" et prv <> "EXECUTE" ;
       et (u = "DBO" ou commencepar(toks[i + 2].u, "FN") ou commencepar(toks[i + 2].u, "UFN") ou commencepar(toks[i + 2].u, "F_"))
      si EST_FONCTION_SCALAIRE(toks[i + 2].u)
        CONSTAT_R(R, "FONCTION_SCALAIRE", j.l, j.o + "." + toks[i + 2].o + sisinon(VERSION_CIBLE() >= 15, " (2019+ : peut être « inlinée » si elle est simple)", ""))
      finsi
    finsi
  suivant
  && --- au niveau de l'instruction
  si kw = "SELECT" ou kw = "WITH" ou kw = "INSERT"
    locale itop = CHERCHER_MOT(toks, "TOP", 1)
    si itop > 0 et dp[itop] = 0 et non aorder et non (kw = "SELECT" et n >= 3 et toks[2].k = "V") ;
       et CHERCHER_MOT(toks, "EXISTS", 1) = 0 et non ("MAX" $ majuscule(TEXTE_TOKS(toks, itop, min(n, itop + 4))))
      CONSTAT_R(R, "TOP_SANS_ORDER", toks[itop].l, "")
    finsi
    locale idis = CHERCHER_MOT(toks, "DISTINCT", 1)
    si idis > 0 et agroup et dp[idis] = 0
      CONSTAT_R(R, "DISTINCT_GROUP_BY", toks[idis].l, "")
    finsi
    pour i = 1 a n - 1
      si toks[i].u = "UNION" et toks[i + 1].u <> "ALL"
        CONSTAT_R(R, "UNION_SANS_ALL", toks[i].l, "")
      finsi
    suivant
    && ORDER BY 1, 2
    locale iord = CHERCHER_MOT(toks, "ORDER", 1)
    si iord > 0 et iord + 2 <= n et toks[iord + 1].u = "BY" et toks[iord + 2].k = "N" et dp[iord] = 0
      CONSTAT_R(R, "ORDER_BY_NUMERO", toks[iord].l, "")
    finsi
    && SELECT COUNT(*) FROM t sans WHERE
    si kw = "SELECT" et n <= 9 et CHERCHER_MOT(toks, "COUNT", 1) > 0 et CHERCHER_MOT(toks, "WHERE", 1) = 0 ;
       et CHERCHER_MOT(toks, "JOIN", 1) = 0 et CHERCHER_MOT(toks, "GROUP", 1) = 0
      CONSTAT_R(R, "COMPTAGE_TOTAL", ins.l1, "")
    finsi
    && SELECT @v = col FROM t sans agrégat ni TOP
    si kw = "SELECT" et n >= 4 et toks[2].k = "V" et toks[3].o = "=" et CHERCHER_MOT(toks, "FROM", 1) > 0 ;
       et CHERCHER_MOT(toks, "TOP", 1) = 0
      locale agg = faux
      pour chaque x dans toks
        si x.u = "MAX" ou x.u = "MIN" ou x.u = "SUM" ou x.u = "COUNT" ou x.u = "AVG" ou x.u = "COUNT_BIG" ou x.u = "STRING_AGG"
          agg = vrai
        finsi
      suivant
      si non agg et CHERCHER_MOT(toks, "WHERE", 1) = 0 ou (non agg et etat.declencheur et ("INSERTED" $ majuscule(TEXTE_TOKS(toks, 1, n)) ou "DELETED" $ majuscule(TEXTE_TOKS(toks, 1, n))))
        si etat.declencheur
          CONSTAT_R(R, "DECLENCHEUR_MONOLIGNE", ins.l1, "")
        sinon
          CONSTAT_R(R, "VARIABLE_MULTI_LIGNES", ins.l1, toks[2].o)
        finsi
      finsi
    finsi
  finsi
  && --- IF (SELECT COUNT(*) …) > 0
  si (kw = "IF" ou kw = "WHILE") et n > 6
    pour i = 2 a n - 3
      si toks[i].o = "(" et toks[i + 1].u = "SELECT" et (toks[i + 2].u = "COUNT" ou toks[i + 2].u = "COUNT_BIG")
        CONSTAT_R(R, "COUNT_POUR_EXISTS", ins.l1, "")
        sortir
      finsi
    suivant
  finsi
  && --- INSERT sans liste de colonnes
  si kw = "INSERT" et n >= 4
    locale k = 2
    si toks[k].u = "INTO"
      k += 1
    finsi
    locale nm = LIRE_NOM(toks, k)
    si nm <> nul et nm.fin + 1 <= n
      locale apres = toks[nm.fin + 1]
      si (apres.u = "VALUES" ou apres.u = "SELECT" ou apres.u = "EXEC" ou apres.u = "EXECUTE") et non commencepar(nm.texte, "@")
        CONSTAT_R(R, "INSERT_SANS_COLONNES", ins.l1, nm.texte)
      finsi
    finsi
  finsi
  && --- MERGE sans HOLDLOCK
  si kw = "MERGE" et CHERCHER_MOT(toks, "HOLDLOCK", 1) = 0 et CHERCHER_MOT(toks, "SERIALIZABLE", 1) = 0 ;
     et CHERCHER_MOT(toks, "INSERT", 1) > 0 et CHERCHER_MOT(toks, "UPDATE", 1) > 0
    CONSTAT_R(R, "MERGE_CONCURRENCE", ins.l1, "")
  finsi
  && --- SCOPE_IDENTITY après un INSERT … SELECT
  si (kw = "SET" ou kw = "SELECT") et "SCOPE_IDENTITY" $ majuscule(TEXTE_TOKS(toks, 1, min(n, 12))) et etat.dernier_insert_select
    CONSTAT_R(R, "SCOPE_IDENTITY_MULTI", ins.l1, "")
  finsi
  etat.dernier_insert_select = kw = "INSERT" et CHERCHER_MOT(toks, "SELECT", 1) > 0 et CHERCHER_MOT(toks, "VALUES", 1) = 0
  && --- EXEC(@sql) sans paramètres
  si (kw = "EXEC" ou kw = "EXECUTE") et n >= 2 et (toks[2].o = "(" ou (toks[2].k = "V" et (n = 2 ou toks[3].o <> "="))) ;
     et non (n >= 3 et toks[2].k = "V" et toks[3].o = "=")
    CONSTAT_R(R, "EXEC_SANS_PARAMETRES", ins.l1, "")
  finsi
  && --- PRINT
  si kw = "PRINT"
    CONSTAT_R(R, "PRINT", ins.l1, "")
  finsi
  && --- RAISERROR → THROW (gravité >= 11 seulement : les messages d'information restent)
  si kw = "RAISERROR"
    locale grav = 16
    pour i = 2 a n - 1
      si toks[i].o = "," et toks[i + 1].k = "N"
        grav = nombre(toks[i + 1].o)
        sortir
      finsi
    suivant
    si grav >= 11
      CONSTAT_R(R, "THROW_PLUTOT", ins.l1, "")
    finsi
  finsi
  && --- curseur sans LOCAL
  si kw = "DECLARE" et CHERCHER_MOT(toks, "CURSOR", 1) > 0 et CHERCHER_MOT(toks, "LOCAL", 1) = 0
    CONSTAT_R(R, "CURSEUR_GLOBAL", ins.l1, "")
  finsi
  && --- variable table : jointure / filtre (estimation)
  si (kw = "SELECT" ou kw = "UPDATE" ou kw = "DELETE" ou kw = "INSERT" ou kw = "WITH") et CHERCHER_MOT(toks, "JOIN", 1) > 0
    pour chaque j dans toks
      si j.k = "V" et etat.temps[j.u] <> nul
        CONSTAT_R(R, sisinon(VERSION_CIBLE() >= 15, "VARIABLE_TABLE_VOLUME19", "VARIABLE_TABLE_VOLUME"), j.l, j.o)
        sortir
      finsi
    suivant
  finsi
  && --- SELECT … INTO table permanente
  si kw = "SELECT"
    locale iin = CHERCHER_MOT(toks, "INTO", 1)
    si iin > 0 et iin + 1 <= n et dp[iin] = 0
      locale cible = LIRE_NOM(toks, iin + 1)
      si cible <> nul et non EST_TEMP(cible.texte)
        CONSTAT_R(R, "SELECT_INTO_PERMANENT", ins.l1, cible.texte)
      finsi
    finsi
  finsi
  && --- ROLLBACK dans CATCH sans test de @@TRANCOUNT
  si kw = "ROLLBACK" et etat.dans_catch > 0 et non etat.test_trancount
    CONSTAT_R(R, "ROLLBACK_SANS_TRANCOUNT", ins.l1, "")
  finsi
  si kw = "IF" et ("@@TRANCOUNT" $ majuscule(TEXTE_TOKS(toks, 1, n)) ou "XACT_STATE" $ majuscule(TEXTE_TOKS(toks, 1, n)))
    etat.test_trancount = vrai
  finsi
  && --- écritures dans une boucle, écritures massives
  si kw = "INSERT" ou kw = "UPDATE" ou kw = "DELETE" ou kw = "MERGE"
    si etat.boucles > 0 et non info.temp
      CONSTAT_R(R, "ECRITURE_EN_BOUCLE", ins.l1, kw + sisinon(info.cible = "", "", " " + info.cible))
    finsi
    si (kw = "UPDATE" ou kw = "DELETE") et non info.temp et info.cible <> "" et CHERCHER_MOT(toks, "TOP", 1) = 0
      locale nl = LIGNES_TABLE(info.cible)
      si nl <> nul et nl >= 1000000
        CONSTAT_R(R, "ECRITURE_MASSIVE", ins.l1, info.cible + " (" + NB(nl) + " lignes)")
      finsi
    finsi
  finsi
  && --- requêtes répétées : même texte normalisé (table préparatoire)
  si (kw = "SELECT" ou kw = "WITH") et n > 25
    locale norm = NORMALISE_INSTR(ins)
    si etat.normes = nul
      etat.normes = {}
    finsi
    si etat.normes[norm] <> nul
      CONSTAT_R(R, "TABLE_PREPARATOIRE", ins.l1, "déjà à la ligne " + etat.normes[norm])
    sinon
      etat.normes[norm] = ins.l1
    finsi
  finsi
  && --- table temporaire jointe sans index (suivi : créée, alimentée, puis jointe)
  si kw = "CREATE" et n >= 3 et toks[2].u = "TABLE" et commencepar(toks[3].o, "#")
    si CHERCHER_MOT(toks, "PRIMARY", 1) = 0 et CHERCHER_MOT(toks, "INDEX", 1) = 0 et CHERCHER_MOT(toks, "UNIQUE", 1) = 0
      etat.temps_sans_index[majuscule(toks[3].o)] = toks[3].l
    finsi
  finsi
  si kw = "CREATE" et CHERCHER_MOT(toks, "INDEX", 1) > 0
    pour chaque j dans toks
      si commencepar(j.o, "#")
        etat.temps_sans_index[majuscule(j.o)] = nul
      finsi
    suivant
  finsi
  si CHERCHER_MOT(toks, "JOIN", 1) > 0
    pour chaque j dans toks
      si commencepar(j.o, "#") et etat.temps_sans_index[majuscule(j.o)] <> nul
        CONSTAT_R(R, "TABLE_TEMP_SANS_INDEX", etat.temps_sans_index[majuscule(j.o)], j.o + " (jointe ligne " + j.l + ")")
        etat.temps_sans_index[majuscule(j.o)] = nul
      finsi
    suivant
  finsi
retourner

&&
&& Détection à l'échelle du module (après la dernière instruction)
&&

procedure CONSTATS_MODULE(R, etat, instrs)
  && en-tête : sp_, WITH RECOMPILE, fonction multi-instructions
  si R.entete <> nul
    locale toks = R.entete.toks
    locale n = #toks
    locale k = 2
    si n >= 3 et toks[2].u = "OR"
      k = 4
    finsi
    locale genre = sisinon(k <= n, toks[k].u, "")
    locale nm = LIRE_NOM(toks, k + 1)
    si (genre = "PROC" ou genre = "PROCEDURE") et nm <> nul
      si commencepar(minuscule(nm.parties[#nm.parties]), "sp_")
        CONSTAT_R(R, "SP_PREFIXE", toks[1].l, nm.texte)
      finsi
      pour i = 1 a n - 1
        si toks[i].u = "WITH" et toks[i + 1].u = "RECOMPILE"
          CONSTAT_R(R, "RECOMPILE_PROCEDURE", toks[i].l, "")
        finsi
      suivant
      && SET NOCOUNT ON / XACT_ABORT
      locale nocount = faux
      locale xact = faux
      locale tran = 0
      pour chaque ins dans instrs
        si ins.kw = "SET" et #ins.toks >= 3 et ins.toks[2].u = "NOCOUNT" et ins.toks[3].u = "ON"
          nocount = vrai
        finsi
        si ins.kw = "SET" et #ins.toks >= 3 et ins.toks[2].u = "XACT_ABORT" et ins.toks[3].u = "ON"
          xact = vrai
        finsi
        si ins.kw = "BEGIN" et #ins.toks >= 2 et (ins.toks[2].u = "TRAN" ou ins.toks[2].u = "TRANSACTION")
          si tran = 0
            tran = ins.l1
          finsi
        finsi
      suivant
      si non nocount et #instrs > 3
        CONSTAT_R(R, "NOCOUNT_ABSENT", toks[1].l, "")
      finsi
      si tran > 0 et non xact
        CONSTAT_R(R, "XACT_ABORT_ABSENT", tran, "")
      finsi
    finsi
    si genre = "FUNCTION"
      pour i = 1 a n - 2
        si toks[i].u = "RETURNS" et toks[i + 1].k = "V" et toks[i + 2].u = "TABLE"
          CONSTAT_R(R, "FONCTION_TABLE_MULTI", toks[i].l, toks[i + 1].o)
        finsi
      suivant
    finsi
  finsi
  && CTE référencées plusieurs fois, CTE récursive sans MAXRECURSION
  pour chaque ins dans instrs
    si ins.kw = "WITH"
      locale toks = ins.toks
      locale noms = {}
      pour k = 2 a #toks - 1
        si toks[k].k = "W" et (toks[k + 1].u = "AS" ou (toks[k + 1].o = "(" et k = 2)) et (k = 2 ou toks[k - 1].o = ",")
          inserer(noms, toks[k].u)
        finsi
      suivant
      pour chaque nm dans noms
        locale refs = 0
        locale recursive = faux
        pour k = 1 a #toks
          si toks[k].u = nm et k > 1 et (toks[k - 1].u = "FROM" ou toks[k - 1].u = "JOIN" ou toks[k - 1].u = "APPLY")
            refs += 1
          finsi
        suivant
        && récursive : référencée dans sa propre définition (après UNION ALL)
        locale texte_ = majuscule(TEXTE_TOKS(toks, 1, #toks))
        si "UNION ALL" $ texte_ et refs >= 1 et "JOIN " + nm $ texte_ et non ("MAXRECURSION" $ texte_)
          recursive = vrai
          CONSTAT_R(R, "RECURSION_SANS_LIMITE", ins.l1, nm)
        finsi
        si refs >= (sisinon(recursive, 3, 2))
          CONSTAT_R(R, "CTE_MULTI_REFERENCE", ins.l1, nm + " (" + refs + " références)")
        finsi
      suivant
    finsi
  suivant
  && CATCH vide ou sans relance ; transaction longue ; DROP puis CREATE d'un module
  locale i = 1
  tantque i <= #instrs
    locale ins = instrs[i]
    si ins.kw = "BEGIN" et #ins.toks >= 2 et ins.toks[2].u = "CATCH"
      locale k = i + 1
      locale relance = faux
      locale vide = vrai
      locale prof = 0
      tantque k <= #instrs
        locale x = instrs[k]
        si x.kw = "END" et #x.toks >= 2 et x.toks[2].u = "CATCH" et prof = 0
          sortir
        finsi
        si x.kw = "BEGIN" et #x.toks >= 2 et x.toks[2].u = "CATCH"
          prof += 1
        finsi
        si x.kw = "END" et #x.toks >= 2 et x.toks[2].u = "CATCH"
          prof -= 1
        finsi
        vide = faux
        si x.kw = "THROW" ou x.kw = "RAISERROR" ou x.kw = "RETURN" ou (x.kw = "EXEC" et "ERR" $ majuscule(TEXTE_TOKS(x.toks, 1, min(#x.toks, 4)))) ;
           ou (x.kw = "SET" et "ERR" $ majuscule(TEXTE_TOKS(x.toks, 1, min(#x.toks, 3))))
          relance = vrai
        finsi
        k += 1
      fintantque
      si vide
        CONSTAT_R(R, "CATCH_VIDE", ins.l1, "")
      sinonsi non relance
        CONSTAT_R(R, "ERREUR_NON_RELANCEE", ins.l1, "")
      finsi
    finsi
    si ins.kw = "BEGIN" et #ins.toks >= 2 et (ins.toks[2].u = "TRAN" ou ins.toks[2].u = "TRANSACTION")
      locale k = i + 1
      tantque k <= #instrs et non (instrs[k].kw = "COMMIT" ou instrs[k].kw = "ROLLBACK")
        locale x = instrs[k]
        si x.kw = "WHILE" ou x.kw = "WAITFOR" ou (x.kw = "FETCH")
          CONSTAT_R(R, "TRANSACTION_LONGUE", ins.l1, x.kw + " ligne " + x.l1)
          sortir
        finsi
        pour chaque j dans x.toks
          si j.u = "OPENQUERY" ou j.u = "OPENROWSET"
            CONSTAT_R(R, "TRANSACTION_LONGUE", ins.l1, "appel distant ligne " + x.l1)
          finsi
        suivant
        k += 1
      fintantque
    finsi
    si ins.kw = "DROP" et #ins.toks >= 2 et (ins.toks[2].u = "PROCEDURE" ou ins.toks[2].u = "PROC" ou ins.toks[2].u = "FUNCTION" ou ins.toks[2].u = "VIEW")
      pour k = i + 1 a min(#instrs, i + 3)
        si instrs[k].kw = "CREATE" et non (#instrs[k].toks >= 2 et instrs[k].toks[2].u = "OR")
          CONSTAT_R(R, "CREATE_OR_ALTER", ins.l1, "")
          sortir
        finsi
      suivant
    finsi
    && boucle de génération de séries : WHILE @i <= @n avec INSERT
    si ins.kw = "WHILE" et i + 1 <= #instrs
      pour k = i + 1 a min(#instrs, i + 4)
        si instrs[k].kw = "INSERT" et ("@" $ TEXTE_TOKS(instrs[k].toks, 1, #instrs[k].toks)) et "VALUES" $ majuscule(TEXTE_TOKS(instrs[k].toks, 1, #instrs[k].toks))
          CONSTAT_R(R, "SERIE_GENEREE", ins.l1, "")
          sortir
        finsi
      suivant
    finsi
    && découpage maison : CHARINDEX dans une boucle
    si ins.kw = "WHILE" et "CHARINDEX" $ majuscule(TEXTE_TOKS(ins.toks, 1, #ins.toks))
      CONSTAT_R(R, "DECOUPAGE_MAISON", ins.l1, "")
    finsi
    i += 1
  fintantque
retourner

&&
&& Aides : type d'une colonne, volumétrie, fonctions scalaires (entrepôt)
&&

fonction TYPE_COLONNE_TEXTE(R, etat, col)
  && « varchar », « nvarchar » ou "" d'après l'entrepôt (tables lues par l'instruction)
  essayer
    locale rc = RQ(nul, "select lower(type_sql) as t from colonnes where upper(nom) = ? limit 1", {majuscule(col)})
    si #rc > 0
      si commencepar(rc[1].t, "varchar") ou commencepar(rc[1].t, "char")
        retourner "varchar"
      finsi
      retourner rc[1].t
    finsi
  capturer e
  finessayer
retourner ""

fonction LIGNES_TABLE(nom)
  && nombre de lignes connu (entrepôt) ou indiqué par l'utilisateur
  essayer
    locale ind = INDICATION_TABLE(nom)
    si ind <> nul et ind.lignes <> nul
      retourner ind.lignes
    finsi
    retourner RV(nul, "select max(lignes) from objets where genre = 'TABLE' and upper(nom) = ?", {majuscule(DERNIER(nom))})
  capturer e
  finessayer
retourner nul

fonction EST_FONCTION_SCALAIRE(nom)
  && fonction de l'entrepôt sans RETURNS TABLE (ou inconnue mais nommée fn…)
  essayer
    locale r = RQ(nul, "select definition from objets where genre = 'FONCTION' and upper(nom) = ? limit 1", {majuscule(nom)})
    si #r > 0
      locale d = majuscule(sisinon(r[1].definition = nul, "", r[1].definition))
      retourner non ("RETURNS TABLE" $ d ou "RETURNS @" $ d)
    finsi
  capturer e
  finessayer
retourner commencepar(nom, "FN") ou commencepar(nom, "UFN")

&&
&& Règles de conception (schéma) : travail « conception » sur l'entrepôt
&&

procedure REGLES_SCHEMA(s, t)
  RQ(s, "delete from diagnostics where module = 'conception'", nul)
  locale actives = {}
  pour chaque k, r dans REGLES_INDEX()
    si r.module = "conception" et REGLE_ACTIVE(r)
      actives[r.id] = vrai
    finsi
  suivant
  && index : clés (liste de colonnes) et nature
  RQ(s, "create or replace temp table idx_cols as select i.id, i.serveur, i.base, i.sch, i.parent_nom as table_nom, i.nom, " + ;
        "upper(coalesce(i.detail, '')) as nature, upper(replace(replace(regexp_extract(i.definition, '\\((.*)\\)', 1), '[', ''), ']', '')) as cles " + ;
        "from objets i where i.genre = 'INDEX'", nul)
  PROGRES(t, 0.1, "Tas, clés primaires, clés cluster…")
  si actives["TAS"]
    INS_DIAG(s, "TAS", "select o.id, 'conception', 'TAS', case when coalesce(o.lignes, 0) > 1000000 then 'important' else 'opportunite' end, " + ;
                "'Table sans index cluster : ' || o.sch || '.' || o.nom || ' (' || coalesce(o.lignes, 0) || ' lignes)', ?, " + ;
                "'CREATE UNIQUE CLUSTERED INDEX CX_' || o.nom || ' ON ' || o.sch || '.' || o.nom || ' (…);', null from objets o " + ;
                "where o.genre = 'TABLE' and coalesce(o.lignes, 0) > 10000 and not exists (select 1 from idx_cols x where x.serveur = o.serveur " + ;
                "and x.base = o.base and x.sch = o.sch and x.table_nom = o.nom and x.nature like '%CLUSTERED%' and x.nature not like '%NONCLUSTERED%')")
  finsi
  si actives["PK_ABSENTE"]
    INS_DIAG(s, "PK_ABSENTE", "select o.id, 'conception', 'PK_ABSENTE', 'important', 'Table sans clé primaire : ' || o.sch || '.' || o.nom, ?, '', null " + ;
                "from objets o where o.genre = 'TABLE' and not exists (select 1 from colonnes c where c.objet_id = o.id and c.pk) " + ;
                "and o.nom not ilike 'tmp%' and o.nom not ilike '%log%'")
  finsi
  si actives["CLE_GUID_CLUSTER"]
    INS_DIAG(s, "CLE_GUID_CLUSTER", "select o.id, 'conception', 'CLE_GUID_CLUSTER', 'important', 'Clé cluster uniqueidentifier : ' || o.sch || '.' || o.nom || '.' || c.nom, ?, '', null " + ;
                "from objets o join colonnes c on c.objet_id = o.id and c.pk and lower(c.type_sql) = 'uniqueidentifier' where o.genre = 'TABLE'")
  finsi
  si actives["CLE_CLUSTER_LARGE"]
    INS_DIAG(s, "CLE_CLUSTER_LARGE", "select o.id, 'conception', 'CLE_CLUSTER_LARGE', 'opportunite', 'Clé primaire large sur ' || o.sch || '.' || o.nom || ' : ' || " + ;
                "string_agg(c.nom || ' ' || c.type_sql, ', '), ?, '', null from objets o join colonnes c on c.objet_id = o.id and c.pk " + ;
                "where o.genre = 'TABLE' group by o.id, o.sch, o.nom having count(*) >= 3 or max(case when lower(c.type_sql) like '%char(%' " + ;
                "and coalesce(c.longueur, 0) > 20 then 1 else 0 end) = 1")
  finsi
  PROGRES(t, 0.3, "Types de colonnes…")
  si actives["TYPES_OBSOLETES"]
    INS_DIAG(s, "TYPES_OBSOLETES", "select c.objet_id, 'conception', 'TYPES_OBSOLETES', 'important', 'Type ' || c.type_sql || ' obsolète : ' || c.table_nom || '.' || c.nom, ?, " + ;
                "'ALTER TABLE ' || c.sch || '.' || c.table_nom || ' ALTER COLUMN ' || c.nom || ' ' || case lower(c.type_sql) when 'text' then 'varchar(max)' " + ;
                "when 'ntext' then 'nvarchar(max)' else 'varbinary(max)' end || ';', null from colonnes c where lower(c.type_sql) in ('text', 'ntext', 'image')")
  finsi
  si actives["MAX_POUR_CODE"]
    INS_DIAG(s, "MAX_POUR_CODE", "select c.objet_id, 'conception', 'MAX_POUR_CODE', 'opportunite', c.type_sql || ' pour ' || c.table_nom || '.' || c.nom, ?, '', null " + ;
                "from colonnes c where lower(c.type_sql) like '%(max)' and regexp_matches(upper(c.nom), '(CODE|LIB|LIBELLE|NOM|PRENOM|VILLE|REF|STATUT|ETAT|TYPE|CP|TEL|EMAIL|MAIL)')")
  finsi
  si actives["NVARCHAR_CODE"]
    INS_DIAG(s, "NVARCHAR_CODE", "select c.objet_id, 'conception', 'NVARCHAR_CODE', 'opportunite', c.type_sql || ' pour un code : ' || c.table_nom || '.' || c.nom, ?, '', null " + ;
                "from colonnes c where (lower(c.type_sql) like 'nvarchar%' or lower(c.type_sql) like 'nchar%') and regexp_matches(upper(c.nom), '^(CODE|CD|ID|REF|NUM|CP|ISO)|_(CODE|CD|ID|REF|NUM)$')")
  finsi
  si actives["FLOAT_MONTANT"]
    INS_DIAG(s, "FLOAT_MONTANT", "select c.objet_id, 'conception', 'FLOAT_MONTANT', 'critique', c.type_sql || ' pour un montant : ' || c.table_nom || '.' || c.nom, ?, " + ;
                "'ALTER TABLE ' || c.sch || '.' || c.table_nom || ' ALTER COLUMN ' || c.nom || ' decimal(19, 4);', null " + ;
                "from colonnes c where lower(c.type_sql) in ('float', 'real') and regexp_matches(upper(c.nom), '(MONTANT|MT_|PRIX|TARIF|SOLDE|TOTAL|TVA|HT|TTC|COUT|REMISE|DEBIT|CREDIT)')")
  finsi
  si actives["MONEY_TYPE"]
    INS_DIAG(s, "MONEY_TYPE", "select c.objet_id, 'conception', 'MONEY_TYPE', 'opportunite', 'Type ' || c.type_sql || ' : ' || c.table_nom || '.' || c.nom, ?, '', null " + ;
                "from colonnes c where lower(c.type_sql) in ('money', 'smallmoney')")
  finsi
  si actives["DATETIME_ANCIEN"]
    INS_DIAG(s, "DATETIME_ANCIEN", "select c.objet_id, 'conception', 'DATETIME_ANCIEN', 'opportunite', 'datetime : ' || c.table_nom || '.' || c.nom || " + ;
                "case when upper(c.nom) like 'DATE%' and upper(c.nom) not like '%HEURE%' then ' (date seule ?)' else '' end, ?, '', null " + ;
                "from colonnes c join objets o on o.id = c.objet_id and o.genre = 'TABLE' where lower(c.type_sql) = 'datetime'")
  finsi
  si actives["CHAR_LONG"]
    INS_DIAG(s, "CHAR_LONG", "select c.objet_id, 'conception', 'CHAR_LONG', 'opportunite', c.type_sql || ' : ' || c.table_nom || '.' || c.nom, ?, '', null " + ;
                "from colonnes c where (lower(c.type_sql) like 'char(%' or lower(c.type_sql) like 'nchar(%') and coalesce(c.longueur, 0) > 10")
  finsi
  PROGRES(t, 0.5, "Index…")
  si actives["FK_SANS_INDEX"]
    INS_DIAG(s, "FK_SANS_INDEX", "select c.objet_id, 'conception', 'FK_SANS_INDEX', case when coalesce(o.lignes, 0) > 100000 then 'important' else 'opportunite' end, " + ;
                "'Clé étrangère ' || c.table_nom || '.' || c.nom || ' → ' || c.fk_vers || ' sans index', ?, " + ;
                "'CREATE INDEX IX_' || c.table_nom || '_' || c.nom || ' ON ' || c.sch || '.' || c.table_nom || ' (' || c.nom || ');', null " + ;
                "from colonnes c join objets o on o.id = c.objet_id where c.fk_vers is not null and c.fk_vers <> '' and not c.pk " + ;
                "and not exists (select 1 from idx_cols x where x.serveur = o.serveur and x.base = o.base and x.sch = o.sch and x.table_nom = o.nom " + ;
                "and split_part(x.cles, ',', 1) = upper(c.nom))")
  finsi
  si actives["INDEX_DOUBLON"]
    INS_DIAG(s, "INDEX_DOUBLON", "select min(o.id), 'conception', 'INDEX_DOUBLON', 'important', 'Index en double sur ' || a.sch || '.' || a.table_nom || ' : ' || a.nom || ' = ' || b.nom || ' (' || a.cles || ')', ?, " + ;
                "'DROP INDEX ' || b.nom || ' ON ' || a.sch || '.' || a.table_nom || ';', null from idx_cols a join idx_cols b on a.serveur = b.serveur and a.base = b.base " + ;
                "and a.sch = b.sch and a.table_nom = b.table_nom and a.cles = b.cles and a.nom < b.nom " + ;
                "join objets o on o.genre = 'TABLE' and o.serveur = a.serveur and o.base = a.base and o.sch = a.sch and o.nom = a.table_nom group by all")
  finsi
  si actives["INDEX_REDONDANT"]
    INS_DIAG(s, "INDEX_REDONDANT", "select min(o.id), 'conception', 'INDEX_REDONDANT', 'opportunite', 'Index ' || a.nom || ' (' || a.cles || ') couvert par ' || b.nom || ' (' || b.cles || ') sur ' || a.sch || '.' || a.table_nom, ?, " + ;
                "'DROP INDEX ' || a.nom || ' ON ' || a.sch || '.' || a.table_nom || ';  -- après vérification des colonnes incluses', null " + ;
                "from idx_cols a join idx_cols b on a.serveur = b.serveur and a.base = b.base and a.sch = b.sch and a.table_nom = b.table_nom " + ;
                "and a.nom <> b.nom and starts_with(replace(b.cles, ' ', ''), replace(a.cles, ' ', '') || ',') " + ;
                "join objets o on o.genre = 'TABLE' and o.serveur = a.serveur and o.base = a.base and o.sch = a.sch and o.nom = a.table_nom " + ;
                "where a.nature like '%NONCLUSTERED%' and a.nature not like '%UNIQUE%' and a.nom not like 'UX%' group by all")
  finsi
  si actives["TROP_INDEX"]
    INS_DIAG(s, "TROP_INDEX", "select o.id, 'conception', 'TROP_INDEX', 'opportunite', o.sch || '.' || o.nom || ' : ' || count(*) || ' index non cluster', ?, '', null " + ;
                "from objets o join idx_cols x on x.serveur = o.serveur and x.base = o.base and x.sch = o.sch and x.table_nom = o.nom and x.nature like '%NONCLUSTERED%' " + ;
                "where o.genre = 'TABLE' group by o.id, o.sch, o.nom having count(*) > 7")
  finsi
  PROGRES(t, 0.7, "Volumétrie : compression, columnstore, partitions…")
  si actives["COMPRESSION"]
    INS_DIAG(s, "COMPRESSION", "select o.id, 'conception', 'COMPRESSION', 'opportunite', o.sch || '.' || o.nom || ' : ' || round(o.taille_ko / 1048576.0, 1) || ' Go non compressés', ?, " + ;
                "'ALTER TABLE ' || o.sch || '.' || o.nom || ' REBUILD WITH (DATA_COMPRESSION = PAGE);', null from objets o where o.genre = 'TABLE' " + ;
                "and coalesce(o.taille_ko, 0) > 1048576 and coalesce(o.detail, '') not ilike '%compress%'")
  finsi
  si actives["COLUMNSTORE"]
    INS_DIAG(s, "COLUMNSTORE", "select o.id, 'conception', 'COLUMNSTORE', 'opportunite', o.sch || '.' || o.nom || ' : ' || o.lignes || ' lignes (faits / historique)', ?, " + ;
                "'CREATE CLUSTERED COLUMNSTORE INDEX CCI_' || o.nom || ' ON ' || o.sch || '.' || o.nom || ';', null from objets o where o.genre = 'TABLE' " + ;
                "and coalesce(o.lignes, 0) > 10000000 and regexp_matches(upper(o.nom), '(FAIT|FACT|HISTO|HIST|LOG|MOUVEMENT|ECRITURE|AUDIT|ARCH)')")
  finsi
  si actives["PARTITIONNEMENT"]
    INS_DIAG(s, "PARTITIONNEMENT", "select o.id, 'conception', 'PARTITIONNEMENT', 'opportunite', o.sch || '.' || o.nom || ' : ' || o.lignes || ' lignes, non partitionnée', ?, '', null " + ;
                "from objets o where o.genre = 'TABLE' and coalesce(o.lignes, 0) > 100000000 and not exists (select 1 from objets p where p.genre = 'PARTITION' " + ;
                "and p.serveur = o.serveur and p.base = o.base and p.parent_nom = o.nom)")
  finsi
  si actives["STATISTIQUES_ANCIENNES"]
    INS_DIAG(s, "STATISTIQUES_ANCIENNES", "select min(o.id), 'conception', 'STATISTIQUES_ANCIENNES', 'important', 'Statistiques de ' || o.sch || '.' || o.nom || ' mises à jour le ' || " + ;
                "strftime(max(st.modifie), '%Y-%m-%d') || ' (' || o.lignes || ' lignes)', ?, 'UPDATE STATISTICS ' || o.sch || '.' || o.nom || ' WITH FULLSCAN;', null " + ;
                "from objets st join objets o on o.genre = 'TABLE' and o.serveur = st.serveur and o.base = st.base and o.sch = st.sch and o.nom = st.parent_nom " + ;
                "where st.genre = 'STATISTIQUE' and coalesce(o.lignes, 0) > 100000 group by o.id, o.sch, o.nom, o.lignes having max(st.modifie) < now() - interval 30 day")
  finsi
  si actives["HISTORIQUE_MANUEL"]
    INS_DIAG(s, "HISTORIQUE_MANUEL", "select o.id, 'conception', 'HISTORIQUE_MANUEL', 'opportunite', 'Historique manuel : ' || o.sch || '.' || o.nom, ?, '', null " + ;
                "from objets o where o.genre = 'TABLE' and regexp_matches(upper(o.nom), '^(HISTO|HIST|H)_|_(HISTO|HIST|HISTORIQUE)$')")
  finsi
  si actives["IDENTITE_SATURATION"]
    INS_DIAG(s, "IDENTITE_SATURATION", "select o.id, 'conception', 'IDENTITE_SATURATION', 'critique', 'Identité int sur ' || o.sch || '.' || o.nom || ' : ' || o.lignes || ' lignes', ?, " + ;
                "'ALTER TABLE ' || o.sch || '.' || o.nom || ' ALTER COLUMN ' || c.nom || ' bigint NOT NULL;  -- index et FK à recréer', null " + ;
                "from objets o join colonnes c on c.objet_id = o.id and c.identite and lower(c.type_sql) = 'int' where coalesce(o.lignes, 0) > 1500000000")
  finsi
  si actives["VUE_IMBRIQUEE"]
    INS_DIAG(s, "VUE_IMBRIQUEE", "select v.id, 'conception', 'VUE_IMBRIQUEE', 'opportunite', 'Vue ' || v.sch || '.' || v.nom || ' sur ' || count(*) || ' autre(s) vue(s)', ?, '', null " + ;
                "from objets v join dependances d on d.de_id = v.id join objets w on w.id = d.vers_id and w.genre = 'VUE' where v.genre = 'VUE' group by v.id, v.sch, v.nom")
  finsi
  si actives["SELECT_ETOILE_VUE"]
    INS_DIAG(s, "SELECT_ETOILE_VUE", "select o.id, 'conception', 'SELECT_ETOILE_VUE', 'important', 'Vue en SELECT * : ' || o.sch || '.' || o.nom, ?, '', null " + ;
                "from objets o where o.genre = 'VUE' and regexp_matches(upper(o.definition), 'SELECT\\s+(TOP\\s+\\S+\\s+)?\\*')")
  finsi
  locale nb = RV(s, "select count(*) from diagnostics where module = 'conception'", nul)
  t.message = chaine(nb) + " recommandations de conception (" + VERSION_LIBELLE(VERSION_CIBLE()) + ")"
retourner

procedure INS_DIAG(s, id, select_)
  && select_ : objet_id, module, regle, niveau, message, ? (= correction du catalogue), correctif, ligne
  essayer
    RQ(s, "insert into diagnostics " + select_, {REGLE(id).correction})
  capturer e
    JOURNAL("erreur", "Règle " + id + " : " + e)
  finessayer
retourner

&&
&& Vue « Règles » : catalogue, version cible, activation, nombre de constats
&&

procedure CONSTRUIRE_REGLES(page)
  globale rgl
  rgl = {lignes = {}}
  locale haut = page:ajouter(ui.rangee())
  haut.ancrage = "haut"
  haut.marge = 3
  haut.espacement = 6
  locale l1 = haut:ajouter(ui.etiquette("Version cible"))
  rgl.version = haut:ajouter(ui.combo("SQL Server 2008", "SQL Server 2012", "SQL Server 2014", "SQL Server 2016", ;
                                      "SQL Server 2017", "SQL Server 2019", "SQL Server 2022", "SQL Server 2025"))
  rgl.version:selectionner(VERSION_CIBLE() - 9)
  rgl.version.surselection = @RGL_VERSION
  rgl.version.largeurfixe = 170
  locale l2 = haut:ajouter(ui.etiquette("Catégorie"))
  rgl.cat = haut:ajouter(ui.combo("Toutes", "Lecture", "Écriture", "Stockage", "Concurrence", "Fiabilité", "Sécurité", "Maintenance", "Modernisation"))
  rgl.cat:selectionner(1)
  rgl.cat.surselection = @RGL_REMPLIR
  locale l3 = haut:ajouter(ui.etiquette("Portée"))
  rgl.portee = haut:ajouter(ui.combo("Toutes", "ligne", "structure", "externe"))
  rgl.portee:selectionner(1)
  rgl.portee.surselection = @RGL_REMPLIR
  OUTIL(haut, "Activer / désactiver", @RGL_BASCULER, "Active ou désactive la règle choisie (mémorisé)")
  OUTIL(haut, "Réanalyser", @RGL_REANALYSER, "Relance la campagne pour appliquer les règles à tout le patrimoine")
  rgl.info = haut:ajouter(ui.etiquette(""))
  rgl.info.poids = 1
  rgl.info.couleur = "#9CA3AF"
  locale sp = page:ajouter(ui.separateur{vertical = vrai, position = 0.62})
  sp.ancrage = "centre"
  rgl.grille = GRILLE(sp, {{"actif", "✓", 30}, {"id", "Règle", 190}, {"categorie", "Catégorie", 100}, {"portee", "Portée", 80}, ;
                           {"niveau", "Niveau", 90}, {"versions", "Versions", 110}, {"n", "Constats", 70, "nombre"}, {"message", "Signification", 420}})
  FORMATS_NIVEAU(rgl.grille, "niveau")
  rgl.grille.surselection = @RGL_CHOIX
  rgl.fiche = sp:ajouter(ui.markdown("Choisissez une règle."))
  rgl.fiche.surselection = @BIB_LIEN
retourner

procedure RGL_ALLER(id)
  && sélectionne une règle (lien depuis la bibliothèque ou l'éditeur)
  rgl.cat:selectionner(1)
  rgl.portee:selectionner(1)
  RGL_REMPLIR(nul)
  pour k = 1 a #rgl.lignes
    si rgl.lignes[k] = majuscule(id)
      rgl.grille:selectionner(k)
      RGL_CHOIX(nul)
      retourner
    finsi
  suivant
retourner

procedure RGL_REMPLIR(ev)
  si rgl = nul
    retourner
  finsi
  locale cats = {"", "Lecture", "Écriture", "Stockage", "Concurrence", "Fiabilité", "Sécurité", "Maintenance", "Modernisation"}
  locale ports = {"", "ligne", "structure", "externe"}
  locale cf = cats[max(1, rgl.cat:selection())]
  locale pf = ports[max(1, rgl.portee:selection())]
  locale comptes = {}
  essayer
    pour chaque r dans RQ(nul, "select regle, count(*) as n from diagnostics group by regle", nul)
      comptes[r.regle] = r.n
    suivant
  capturer e
  finessayer
  rgl.grille:vider()
  rgl.lignes = {}
  locale nact = 0
  pour chaque c dans CATALOGUE_REGLES()
    locale r = REGLE(c[1])
    si (cf = "" ou r.categorie = cf) et (pf = "" ou r.portee = pf)
      locale act = REGLE_ACTIVE(r)
      si act
        nact += 1
      finsi
      locale vers = sisinon(r.vmin <= 10 et r.vmax >= 99, "toutes", sisinon(r.vmax >= 99, VERSION_LIBELLE(r.vmin) + "+", "≤ " + VERSION_LIBELLE(r.vmax)))
      vers = remplacertexte(vers, "SQL Server ", "")
      rgl.grille:ajouterligne(sisinon(act, "✓", ""), r.id, r.categorie, r.portee, r.niveau, vers, sisinon(comptes[r.id] = nul, 0, comptes[r.id]), r.message)
      inserer(rgl.lignes, r.id)
    finsi
  suivant
  rgl.info.libelle = #CATALOGUE_REGLES() + " règles · " + nact + " actives pour " + VERSION_LIBELLE(VERSION_CIBLE())
retourner

procedure RGL_CHOIX(ev)
  locale i = rgl.grille:selection()
  si i = nul ou i < 1 ou i > #rgl.lignes
    retourner
  finsi
  locale r = REGLE(rgl.lignes[i])
  locale md = {"### " + r.id, "", "**" + r.message + "**", "", "- Module : " + r.module, "- Catégorie : " + r.categorie, ;
               "- Portée : " + r.portee + " — " + LIBELLE_PORTEE(r.portee), "- Niveau : " + r.niveau, ;
               "- Versions : " + sisinon(r.vmin <= 10, "toutes", "à partir de " + VERSION_LIBELLE(r.vmin)) + sisinon(r.vmax < 99, " jusqu'à " + VERSION_LIBELLE(r.vmax), ""), ;
               "- État : " + sisinon(REGLE_ACTIVE(r), "active", "inactive (version ou choix)"), "", "#### Correction", "", r.correction, ""}
  locale fb = BIB_EXEMPLE_REGLE(r.id)
  si fb <> nul
    inserer(md, "**Exemple détaillé** : [" + fb.titre + "](bib:" + fb.id + ")")
    inserer(md, "")
  finsi
  locale ex = RQ(nul, "select d.message, d.ligne, o.sch || '.' || o.nom as obj from diagnostics d left join objets o on o.id = d.objet_id where d.regle = ? limit 12", {r.id})
  si #ex > 0
    inserer(md, "#### Constats dans le patrimoine")
    pour chaque x dans ex
      inserer(md, "- " + sisinon(x.obj = nul, "", "**" + x.obj + "** ") + MDCELL(x.message) + sisinon(x.ligne = nul, "", " *(l." + x.ligne + ")*"))
    suivant
  finsi
  rgl.fiche.valeur = joindre(md, car(10))
retourner

fonction LIBELLE_PORTEE(p)
  faire cas
  cas p = "ligne"
    retourner "réécrire la ligne pour gagner en performance"
  cas p = "structure"
    retourner "simplifier ou restructurer le code"
  cas p = "externe"
    retourner "action hors du code (index, table préparatoire, type, compression…)"
  fincas
retourner ""

procedure RGL_VERSION(ev)
  reglages.version_sql = rgl.version:selection() + 9
  ECRIRE_REGLAGES()
  ACTION("reglage", "Version cible : " + VERSION_LIBELLE(reglages.version_sql), "", "")
  RGL_REMPLIR(nul)
  ANALYSE_EDITEUR()
retourner

procedure RGL_BASCULER(ev)
  locale i = rgl.grille:selection()
  si i = nul ou i < 1 ou i > #rgl.lignes
    retourner
  finsi
  locale id = rgl.lignes[i]
  si reglages.regles_off = nul
    reglages.regles_off = {}
  finsi
  locale trouve = 0
  pour k = 1 a #reglages.regles_off
    si reglages.regles_off[k] = id
      trouve = k
    finsi
  suivant
  locale avant = json(reglages.regles_off)
  si trouve > 0
    retirer(reglages.regles_off, trouve)
  sinon
    inserer(reglages.regles_off, id)
  finsi
  ECRIRE_REGLAGES()
  ACTION("regle", "Règle " + id + sisinon(trouve > 0, " activée", " désactivée"), avant, json(reglages.regles_off))
  RGL_REMPLIR(nul)
  ANALYSE_EDITEUR()
retourner

procedure RGL_REANALYSER(ev)
  ANALYSER_TOUT(nul)
retourner
