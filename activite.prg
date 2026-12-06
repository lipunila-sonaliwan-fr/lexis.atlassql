&& CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
&& Atlas SQL : charge du serveur, disponibilité des objets, vue Administration (DBA).
&&
&& Barre d'état : pour le serveur de l'objet courant (ou de la console) — sessions
&& utilisateur, requêtes actives, sessions bloquées, CPU — et disponibilité de l'objet
&& consulté / édité (verrous Sch-M ou X tenus par d'autres sessions = indisponible).
&& Mode connecté : DMV (sys.dm_exec_sessions, sys.dm_exec_requests, sys.dm_os_ring_buffers,
&& sys.dm_tran_locks…) lues par un travail « activite » (sans bloquer l'interface), toutes
&& les N secondes (réglage charge_intervalle). Hors connexion (démonstration) : valeurs
&& simulées, marquées « simulé ». Les mesures sont historisées (table activite) : courbe
&& de charge dans la vue Administration.

fonction TSQL_CHARGE()
retourner "SELECT (SELECT COUNT(*) FROM sys.dm_exec_sessions WHERE is_user_process = 1) AS sessions, " + ;
  "(SELECT COUNT(*) FROM sys.dm_exec_requests r JOIN sys.dm_exec_sessions s ON s.session_id = r.session_id WHERE s.is_user_process = 1) AS actives, " + ;
  "(SELECT COUNT(*) FROM sys.dm_exec_requests WHERE blocking_session_id > 0) AS bloquees, " + ;
  "(SELECT TOP (1) 100 - x.record.value('(./Record/SchedulerMonitorEvent/SystemHealth/SystemIdle)[1]', 'int') " + ;
  " FROM (SELECT CONVERT(xml, record) AS record, [timestamp] FROM sys.dm_os_ring_buffers WHERE ring_buffer_type = N'RING_BUFFER_SCHEDULER_MONITOR' " + ;
  " AND record LIKE N'%<SystemHealth>%') x ORDER BY x.[timestamp] DESC) AS cpu, " + ;
  "(SELECT CAST(100.0 * (1 - available_physical_memory_kb * 1.0 / NULLIF(total_physical_memory_kb, 0)) AS FLOAT) FROM sys.dm_os_sys_memory) AS memoire, " + ;
  "(SELECT TOP (1) wait_type FROM sys.dm_exec_requests WHERE wait_type IS NOT NULL AND session_id > 50 GROUP BY wait_type ORDER BY COUNT(*) DESC) AS attente"

fonction TSQL_SESSIONS()
retourner "SELECT s.session_id AS session, s.login_name AS connexion, s.host_name AS poste, s.program_name AS programme, " + ;
  "DB_NAME(COALESCE(r.database_id, s.database_id)) AS base, COALESCE(r.status, s.status) AS etat, r.command AS commande, " + ;
  "r.wait_type AS attente, r.wait_time AS attente_ms, r.blocking_session_id AS bloquee_par, r.cpu_time AS cpu_ms, " + ;
  "COALESCE(r.logical_reads, s.logical_reads) AS lectures, r.total_elapsed_time AS duree_ms, s.open_transaction_count AS transactions, " + ;
  "SUBSTRING(t.text, 1, 400) AS texte FROM sys.dm_exec_sessions s LEFT JOIN sys.dm_exec_requests r ON r.session_id = s.session_id " + ;
  "OUTER APPLY sys.dm_exec_sql_text(r.sql_handle) t WHERE s.is_user_process = 1 ORDER BY r.total_elapsed_time DESC"

fonction TSQL_ATTENTES()
retourner "SELECT TOP (20) wait_type AS attente, wait_time_ms AS cumul_ms, waiting_tasks_count AS nombre, signal_wait_time_ms AS signal_ms " + ;
  "FROM sys.dm_os_wait_stats WHERE wait_type NOT IN (N'SLEEP_TASK', N'BROKER_TASK_STOP', N'BROKER_TO_FLUSH', N'SQLTRACE_BUFFER_FLUSH', " + ;
  "N'CLR_AUTO_EVENT', N'CLR_MANUAL_EVENT', N'LAZYWRITER_SLEEP', N'SLEEP_SYSTEMTASK', N'WAITFOR', N'XE_TIMER_EVENT', N'XE_DISPATCHER_WAIT', " + ;
  "N'REQUEST_FOR_DEADLOCK_SEARCH', N'LOGMGR_QUEUE', N'CHECKPOINT_QUEUE', N'FT_IFTS_SCHEDULER_IDLE_WAIT', N'DIRTY_PAGE_POLL', " + ;
  "N'HADR_FILESTREAM_IOMGR_IOCOMPLETION', N'SP_SERVER_DIAGNOSTICS_SLEEP', N'QDS_PERSIST_TASK_MAIN_LOOP_SLEEP', N'QDS_ASYNC_QUEUE', " + ;
  "N'BROKER_EVENTHANDLER', N'BROKER_RECEIVE_WAITFOR', N'ONDEMAND_TASK_QUEUE', N'SOS_WORK_DISPATCHER') ORDER BY wait_time_ms DESC"

fonction TSQL_VERROUS_OBJET(base, sch, nom)
retourner "SELECT l.request_session_id AS session, l.request_mode AS mode, l.request_status AS statut, s.login_name AS connexion " + ;
  "FROM sys.dm_tran_locks l LEFT JOIN sys.dm_exec_sessions s ON s.session_id = l.request_session_id " + ;
  "WHERE l.resource_type = N'OBJECT' AND l.resource_database_id = DB_ID(N'" + DIN_ECHAPPER(base) + "') " + ;
  "AND l.resource_associated_entity_id = OBJECT_ID(N'[" + DIN_ECHAPPER(base) + "].[" + DIN_ECHAPPER(sch) + "].[" + DIN_ECHAPPER(nom) + "]') " + ;
  "AND l.request_session_id <> @@SPID"

fonction TSQL_SAUVEGARDES()
retourner "SELECT d.name AS base, d.recovery_model_desc AS mode_recuperation, " + ;
  "MAX(CASE WHEN b.type = 'D' THEN b.backup_finish_date END) AS complete, MAX(CASE WHEN b.type = 'I' THEN b.backup_finish_date END) AS differentielle, " + ;
  "MAX(CASE WHEN b.type = 'L' THEN b.backup_finish_date END) AS journal FROM sys.databases d " + ;
  "LEFT JOIN msdb.dbo.backupset b ON b.database_name = d.name WHERE d.database_id > 4 GROUP BY d.name, d.recovery_model_desc ORDER BY d.name"

fonction TSQL_FRAGMENTATION(base)
retourner "SELECT TOP (50) OBJECT_SCHEMA_NAME(ps.object_id, ps.database_id) AS sch, OBJECT_NAME(ps.object_id, ps.database_id) AS table_nom, " + ;
  "i.name AS index_nom, ps.index_type_desc AS nature, ps.avg_fragmentation_in_percent AS fragmentation, ps.page_count AS pages " + ;
  "FROM sys.dm_db_index_physical_stats(DB_ID(N'" + DIN_ECHAPPER(base) + "'), NULL, NULL, NULL, 'LIMITED') ps " + ;
  "JOIN [" + DIN_ECHAPPER(base) + "].sys.indexes i ON i.object_id = ps.object_id AND i.index_id = ps.index_id " + ;
  "WHERE ps.page_count > 500 ORDER BY ps.avg_fragmentation_in_percent DESC"

fonction TSQL_USAGE_INDEX(base)
retourner "SELECT OBJECT_SCHEMA_NAME(i.object_id, DB_ID(N'" + DIN_ECHAPPER(base) + "')) AS sch, OBJECT_NAME(i.object_id, DB_ID(N'" + DIN_ECHAPPER(base) + "')) AS table_nom, " + ;
  "i.name AS index_nom, COALESCE(u.user_seeks, 0) AS seeks, COALESCE(u.user_scans, 0) AS scans, COALESCE(u.user_lookups, 0) AS lookups, " + ;
  "COALESCE(u.user_updates, 0) AS mises_a_jour FROM [" + DIN_ECHAPPER(base) + "].sys.indexes i " + ;
  "LEFT JOIN sys.dm_db_index_usage_stats u ON u.object_id = i.object_id AND u.index_id = i.index_id AND u.database_id = DB_ID(N'" + DIN_ECHAPPER(base) + "') " + ;
  "WHERE i.index_id > 1 AND OBJECTPROPERTY(i.object_id, 'IsUserTable') = 1 ORDER BY COALESCE(u.user_seeks, 0) + COALESCE(u.user_scans, 0), COALESCE(u.user_updates, 0) DESC"

&&
&& Source d'un serveur ; mode connecté / hors connexion
&&

fonction SOURCE_SERVEUR(serveur)
  locale r = RQ(nul, "select s.* from sources s where s.actif and (upper(s.serveur) = upper(?) or exists (select 1 from objets o where o.source_id = s.id and upper(o.serveur) = upper(?))) order by s.id limit 1", ;
                {serveur, serveur})
retourner sisinon(#r = 0, nul, r[1])

fonction CONNECTE(src)
  && une source réelle, en mode connecté (réglage global et par source)
  si src = nul ou (src.genre <> "mssql" et src.genre <> "odbc")
    retourner faux
  finsi
  si reglages.mode_connecte = faux
    retourner faux
  finsi
  locale off = reglages.hors_ligne
  si off <> nul
    pour chaque x dans off
      si x = src.id
        retourner faux
      finsi
    suivant
  finsi
retourner vrai

procedure BASCULER_CONNEXION(src)
  && mode hors connexion pour une source : Atlas travaille sur l'entrepôt seul
  si reglages.hors_ligne = nul
    reglages.hors_ligne = {}
  finsi
  locale k = 0
  pour i = 1 a #reglages.hors_ligne
    si reglages.hors_ligne[i] = src.id
      k = i
    finsi
  suivant
  locale avant = json(reglages.hors_ligne)
  si k > 0
    retirer(reglages.hors_ligne, k)
  sinon
    inserer(reglages.hors_ligne, src.id)
  finsi
  ECRIRE_REGLAGES()
  ACTION("reglage", "Source " + src.nom + sisinon(k > 0, " : mode connecté", " : hors connexion"), json({hors_ligne = dejson(avant)}), json({hors_ligne = reglages.hors_ligne}))
  CHARGE_RAFRAICHIR(nul)
retourner

&&
&& Indicateur de charge (barre d'état)
&&

procedure CHARGE_INIT
  globale chg
  chg = {serveur = nul, objet = nul, derniere = nul, verrous = {}, travail = nul}
  ui.minuterie(max(2, sisinon(reglages.charge_intervalle = nul, 5, reglages.charge_intervalle)) * 1000, @CHARGE_RAFRAICHIR, vrai)
retourner

procedure CHARGE_CONTEXTE(serveur, o)
  si chg = nul
    retourner
  finsi
  locale change = chg.serveur <> serveur ou (o <> nul et (chg.objet = nul ou chg.objet.id <> o.id))
  chg.serveur = serveur
  chg.objet = o
  si change
    CHARGE_RAFRAICHIR(nul)
  finsi
retourner

fonction CHARGE_SIMULEE(serveur, quand)
  && démonstration : charge plausible, variable dans le temps, propre à chaque serveur
  locale t = sisinon(quand = nul, systeme.horloge(), quand)
  locale h = 0
  pour k = 1 a #serveur
    h = h + code(souschaine(serveur, k, 1)) * k
  suivant
  locale base = 20 + mod(h, 30)
  locale cpu = max(2, min(98, base + 18 * sin(t / 47 + h) + 9 * sin(t / 7.3)))
  locale sessions = entier(25 + mod(h, 60) + 10 * sin(t / 90 + h))
  locale actives = max(0, entier(sessions * cpu / 400))
  locale bloquees = sisinon(sin(t / 33 + h) > 0.93, 1 + mod(entier(t), 3), 0)
  locale attentes = {"PAGEIOLATCH_SH", "CXPACKET", "LCK_M_S", "WRITELOG", "SOS_SCHEDULER_YIELD", "ASYNC_NETWORK_IO"}
retourner {sessions = sessions, actives = actives, bloquees = bloquees, cpu = cpu, memoire = 61 + 6 * sin(t / 300 + h), ;
           attente = attentes[1 + mod(entier(t / 20) + h, #attentes)], simule = vrai}

procedure CHARGE_RAFRAICHIR(ev)
  si chg = nul ou chg.serveur = nul
    si lblcharge <> nul
      lblcharge.libelle = ""
    finsi
    retourner
  finsi
  locale src = SOURCE_SERVEUR(chg.serveur)
  locale m = nul
  si CONNECTE(src)
    && lecture asynchrone : un travail « activite » ; on affiche la dernière mesure connue
    si chg.travail = nul ou TRAVAIL(chg.travail) = nul ou TRAVAIL(chg.travail).etat = "termine" ou TRAVAIL(chg.travail).etat = "erreur"
      chg.travail = AJOUTER_TRAVAIL("activite", "Charge de " + chg.serveur, chg.serveur, ;
                                    {source_id = src.id, serveur = chg.serveur, priorite = 1, objet_id = sisinon(chg.objet = nul, nul, chg.objet.id)})
    finsi
    locale r = RQ(nul, "select * from activite where upper(serveur) = upper(?) order by quand desc limit 1", {chg.serveur})
    si #r > 0
      m = r[1]
    finsi
  sinon
    m = CHARGE_SIMULEE(chg.serveur)
    essayer
      && historisation (une mesure par minute au plus en simulation)
      si chg.derniere_hist = nul ou systeme.horloge() - chg.derniere_hist > 60
        chg.derniere_hist = systeme.horloge()
        RQ(nul, "insert into activite values (now(), ?, ?, ?, ?, ?, ?, ?, '')", {n = 7, chg.serveur, m.sessions, m.actives, m.bloquees, m.cpu, m.memoire, m.attente})
      finsi
    capturer e
    finessayer
  finsi
  chg.derniere = m
  && disponibilité de l'objet
  locale dispo_ = ""
  si chg.objet <> nul
    dispo_ = OBJET_DISPONIBILITE(src, chg.objet)
  finsi
  si lblcharge <> nul
    si m = nul
      lblcharge.libelle = "🖥 " + chg.serveur + " · mesure en cours…"
    sinon
      lblcharge.libelle = "🖥 " + chg.serveur + " · " + m.sessions + " sessions · " + m.actives + " actives · CPU " + arrondi(sisinon(m.cpu = nul, 0, m.cpu)) + " %" + ;
                          sisinon(m.bloquees > 0, " · ⚠ " + m.bloquees + " bloquée(s)", "") + sisinon(dispo_ = "", "", " · " + dispo_) + ;
                          sisinon(m.simule = vrai, " (simulé)", sisinon(CONNECTE(src), "", " (hors connexion)"))
      lblcharge.couleur = sisinon(m.bloquees > 0 ou "indisponible" $ dispo_, "#F87171", sisinon(sisinon(m.cpu = nul, 0, m.cpu) > 80, "#FBBF24", "#86EFAC"))
    finsi
  finsi
  && panneau du bas « Activité »
  si activ_md <> nul et m <> nul
    locale md = {"#### 🖥 " + chg.serveur + sisinon(m.simule = vrai, " — simulé (hors connexion)", sisinon(CONNECTE(src), " — mesuré (DMV)", " — hors connexion")), "", ;
                 "| Sessions | Actives | Bloquées | CPU | Mémoire | Attente dominante |", "|---:|---:|---:|---:|---:|---|", ;
                 "| " + m.sessions + " | " + m.actives + " | " + m.bloquees + " | " + arrondi(sisinon(m.cpu = nul, 0, m.cpu)) + " % | " + ;
                 arrondi(sisinon(m.memoire = nul, 0, m.memoire)) + " % | " + sisinon(m.attente = nul, "", m.attente) + " |", ""}
    si m.attente <> nul et CONSEIL_ATTENTE(m.attente) <> ""
      inserer(md, "*" + m.attente + "* : " + CONSEIL_ATTENTE(m.attente))
      inserer(md, "")
    finsi
    si dispo_ <> ""
      inserer(md, sisinon("indisponible" $ dispo_, "✖ ", "✔ ") + dispo_)
    finsi
    activ_md.valeur = joindre(md, car(10))
  finsi
  si adm <> nul et OUTIL_VISIBLE("Administration")
    ADM_ACTIVITE_MAJ()
  finsi
retourner

fonction OBJET_DISPONIBILITE(src, o)
  && « disponible » ou « indisponible (Sch-M par la session 63) »
  si o = nul ou o.genre = "INDEX" ou o.genre = "JOB"
    retourner ""
  finsi
  si CONNECTE(src)
    locale r = RQ(nul, "select * from activite_verrous where objet_id = ? order by quand desc limit 20", {o.id})
    pour chaque v dans r
      si v.mode = "Sch-M" ou v.mode = "X"
        retourner o.nom + " indisponible (" + v.mode + " par la session " + v.session + ")"
      finsi
    suivant
    retourner o.nom + " disponible"
  finsi
  && simulation : verrou de schéma rare et bref sur les grosses tables
  locale t = systeme.horloge()
  si o.lignes <> nul et o.lignes > 500000 et sin(t / 13 + o.id) > 0.97
    retourner o.nom + " indisponible (Sch-M par la session " + (60 + mod(o.id, 30)) + ", reconstruction d'index)"
  finsi
retourner o.nom + " disponible"

procedure COLLECTER_ACTIVITE(s, t)
  && travail « activite » : charge du serveur et verrous de l'objet courant (mode connecté)
  locale src = SOURCE(t.source_id)
  RQ(s, "create table if not exists activite_verrous(quand timestamp, objet_id integer, session integer, mode varchar, statut varchar, connexion varchar)", nul)
  locale r = RQ(s, "select * from " + FONCTION_SCAN(src, TSQL_CHARGE()), nul)
  si #r > 0
    locale m = r[1]
    RQ(s, "insert into activite values (now(), ?, ?, ?, ?, ?, ?, ?, '')", {n = 7, t.serveur, m.sessions, m.actives, m.bloquees, m.cpu, m.memoire, m.attente})
  finsi
  si t.params.objet_id <> nul
    locale o = RQ(s, "select * from objets where id = ?", {t.params.objet_id})
    si #o > 0
      RQ(s, "delete from activite_verrous where objet_id = ?", {o[1].id})
      RQ(s, "insert into activite_verrous select now(), ?, session, mode, statut, connexion from " + FONCTION_SCAN(src, TSQL_VERROUS_OBJET(o[1].base, o[1].sch, o[1].nom)), {o[1].id})
    finsi
  finsi
  t.message = "Charge mesurée"
retourner

&&
&& Vue Administration (DBA)
&&

procedure CONSTRUIRE_ADMINISTRATION(page)
  globale adm
  adm = {serveur = nul}
  locale haut = page:ajouter(ui.rangee())
  haut.ancrage = "haut"
  haut.marge = 2
  adm.serveurs = haut:ajouter(ui.combo({"(serveur)"}))
  adm.serveurs.largeurfixe = 200
  adm.serveurs.surselection = @ADM_SERVEUR
  OUTIL(haut, "↻ Actualiser", @ADM_ACTUALISER, "Relire l'activité (DMV en mode connecté, simulation sinon)")
  OUTIL(haut, "Connecté / hors connexion", @ADM_BASCULER, "Basculer la source du serveur entre mode connecté et hors connexion (entrepôt seul)")
  OUTIL(haut, "Fragmentation…", @ADM_FRAGMENTATION, "Fragmentation des index (sys.dm_db_index_physical_stats, mode LIMITED) — mode connecté")
  adm.info = haut:ajouter(ui.etiquette(""))
  adm.info.poids = 1
  adm.info.couleur = "#9CA3AF"
  locale ong = page:ajouter(ui.onglets())
  ong.ancrage = "centre"
  adm.onglets = ong
  locale pa = ong:ajouterpage("Activité", "bordure")
  adm.zone_graphe = pa:ajouter(ui.conteneur("bordure"))
  adm.zone_graphe.ancrage = "haut"
  adm.zone_graphe.hauteurfixe = 220
  adm.graphe = nul
  adm.sessions = GRILLE(pa, {{"session", "Session", 60, "nombre"}, {"connexion", "Connexion", 110}, {"poste", "Poste", 100}, {"base", "Base", 90}, ;
                             {"etat", "État", 80}, {"commande", "Commande", 90}, {"attente", "Attente", 120}, {"bloquee_par", "Bloquée par", 70, "nombre"}, ;
                             {"cpu_ms", "CPU ms", 70, "nombre"}, {"lectures", "Lectures", 80, "nombre"}, {"duree_ms", "Durée ms", 80, "nombre"}, {"texte", "Requête", 400}})
  adm.sessions.ancrage = "centre"
  adm.sessions:ajouterformat("bloquee_par", ">", "0", {texte = "#F87171", ligneentiere = vrai})
  locale pw = ong:ajouterpage("Attentes", "bordure")
  adm.attentes = GRILLE(pw, {{"attente", "Type d'attente", 220}, {"cumul_ms", "Cumul (ms)", 110, "nombre"}, {"nombre", "Occurrences", 100, "nombre"}, ;
                             {"signal_ms", "Signal (ms)", 100, "nombre"}, {"conseil", "Interprétation", 520}})
  adm.attentes.ancrage = "centre"
  locale pe = ong:ajouterpage("Espace", "bordure")
  adm.espace = GRILLE(pe, {{"base", "Base", 110}, {"table_nom", "Table", 220}, {"lignes", "Lignes", 110, "nombre"}, {"taille", "Taille (Mo)", 100, "nombre"}, ;
                           {"index", "Index", 60, "nombre"}, {"conseil", "Conseil", 460}})
  adm.espace.ancrage = "centre"
  locale pi = ong:ajouterpage("Index", "bordure")
  adm.index = GRILLE(pi, {{"base", "Base", 100}, {"table_nom", "Table", 180}, {"index_nom", "Index", 200}, {"info", "Usage / fragmentation", 220}, {"conseil", "Conseil", 420}})
  adm.index.ancrage = "centre"
  locale pj = ong:ajouterpage("Jobs", "bordure")
  adm.jobs = GRILLE(pj, {{"job", "Job", 260}, {"info", "Détail", 600}})
  adm.jobs.ancrage = "centre"
  locale pb = ong:ajouterpage("Sauvegardes", "bordure")
  adm.sauv = GRILLE(pb, {{"base", "Base", 160}, {"mode", "Récupération", 110}, {"complete", "Complète", 150}, {"diff", "Différentielle", 150}, {"journal", "Journal", 150}, {"conseil", "Conseil", 360}})
  adm.sauv.ancrage = "centre"
retourner

procedure ADM_REMPLIR_SERVEURS
  si adm = nul
    retourner
  finsi
  adm.serveurs:vider()
  adm.liste = {}
  pour chaque r dans RQ(nul, "select distinct serveur from objets where serveur <> '' order by 1", nul)
    adm.serveurs:ajouter(r.serveur)
    inserer(adm.liste, r.serveur)
  suivant
  si #adm.liste > 0
    adm.serveurs:selectionner(1)
    adm.serveur = adm.liste[1]
  finsi
retourner

procedure ADM_SERVEUR(ev)
  locale i = adm.serveurs:selection()
  si i <> nul et i >= 1 et i <= #adm.liste
    adm.serveur = adm.liste[i]
    ADM_ACTUALISER(nul)
  finsi
retourner

procedure ADM_BASCULER(ev)
  locale src = SOURCE_SERVEUR(adm.serveur)
  si src = nul ou (src.genre <> "mssql" et src.genre <> "odbc")
    STATUT("Ce serveur vient d'une démonstration ou de scripts : il est toujours hors connexion.")
    retourner
  finsi
  BASCULER_CONNEXION(src)
  ADM_ACTUALISER(nul)
retourner

fonction CONSEIL_ATTENTE(w)
  locale u = majuscule(sisinon(w = nul, "", w))
  faire cas
  cas commencepar(u, "PAGEIOLATCH")
    retourner "lectures disque : mémoire insuffisante ou balayages (index manquants, requêtes non SARGables)"
  cas commencepar(u, "CXPACKET") ou commencepar(u, "CXCONSUMER")
    retourner "parallélisme : vérifier MAXDOP / cost threshold for parallelism, plans déséquilibrés"
  cas commencepar(u, "LCK_M")
    retourner "verrous : transactions longues, absence d'index sur les filtres des écritures, isolation RCSI ?"
  cas commencepar(u, "WRITELOG")
    retourner "écriture du journal : disque du journal lent, transactions trop petites (validation ligne à ligne)"
  cas commencepar(u, "SOS_SCHEDULER_YIELD")
    retourner "pression CPU : requêtes coûteuses (fonctions scalaires, conversions, tris)"
  cas commencepar(u, "ASYNC_NETWORK_IO")
    retourner "le client lit lentement les résultats (traitement ligne à ligne côté application, résultats trop gros)"
  cas commencepar(u, "RESOURCE_SEMAPHORE")
    retourner "mémoire d'exécution : tris / hachages trop gros (estimations fausses, statistiques)"
  cas commencepar(u, "PAGELATCH")
    retourner "contention en mémoire : tempdb (fichiers multiples) ou insertion en fin d'index (OPTIMIZE_FOR_SEQUENTIAL_KEY 2019+)"
  cas commencepar(u, "THREADPOOL")
    retourner "plus de threads disponibles : blocages en chaîne, parallélisme excessif"
  fincas
retourner ""

procedure ADM_ACTUALISER(ev)
  si adm = nul
    retourner
  finsi
  si adm.serveur = nul
    ADM_REMPLIR_SERVEURS()
  finsi
  si adm.serveur = nul
    adm.info.libelle = "Aucun serveur : ajoutez une source ou la démonstration."
    retourner
  finsi
  locale src = SOURCE_SERVEUR(adm.serveur)
  locale co = CONNECTE(src)
  adm.info.libelle = adm.serveur + sisinon(co, " · connecté (DMV)", " · hors connexion : entrepôt et simulation")
  && sessions
  adm.sessions:vider()
  locale sess = {}
  si co
    essayer
      sess = RQ(nul, "select * from " + FONCTION_SCAN(src, TSQL_SESSIONS()), nul)
    capturer e
      adm.info.libelle = adm.info.libelle + " · DMV : " + COURT(e, 100)
    finessayer
  sinon
    sess = ADM_SESSIONS_SIMULEES(adm.serveur)
  finsi
  pour chaque x dans sess
    adm.sessions:ajouterligne(x.session, x.connexion, x.poste, x.base, x.etat, x.commande, x.attente, x.bloquee_par, x.cpu_ms, x.lectures, x.duree_ms, COURT(sisinon(x.texte = nul, "", x.texte), 300))
  suivant
  ADM_ACTIVITE_MAJ()
  && attentes
  adm.attentes:vider()
  locale w = {}
  si co
    essayer
      w = RQ(nul, "select * from " + FONCTION_SCAN(src, TSQL_ATTENTES()), nul)
    capturer e
    finessayer
  sinon
    locale k = 0
    pour chaque nm dans {"PAGEIOLATCH_SH", "CXPACKET", "LCK_M_S", "WRITELOG", "SOS_SCHEDULER_YIELD", "ASYNC_NETWORK_IO", "PAGELATCH_EX", "RESOURCE_SEMAPHORE"}
      k += 1
      inserer(w, {attente = nm, cumul_ms = entier(9800000 / k / k), nombre = entier(120000 / k), signal_ms = entier(40000 / k)})
    suivant
  finsi
  pour chaque x dans w
    adm.attentes:ajouterligne(x.attente, x.cumul_ms, x.nombre, x.signal_ms, CONSEIL_ATTENTE(x.attente))
  suivant
  && espace (entrepôt : disponible hors connexion)
  adm.espace:vider()
  pour chaque x dans RQ(nul, "select o.base, o.sch || '.' || o.nom as table_nom, o.lignes, round(coalesce(o.taille_ko, 0) / 1024.0, 1) as taille, " + ;
                             "(select count(*) from objets i where i.genre = 'INDEX' and i.serveur = o.serveur and i.base = o.base and i.sch = o.sch and i.parent_nom = o.nom) as nidx " + ;
                             "from objets o where o.genre = 'TABLE' and upper(o.serveur) = upper(?) order by o.taille_ko desc nulls last limit 200", {adm.serveur})
    locale conseil = ""
    si x.taille <> nul et x.taille > 1000 et x.nidx = 0
      conseil = "grosse table sans index : tas, balayages complets"
    sinonsi x.lignes <> nul et x.lignes > 1000000
      conseil = "compression PAGE / COLUMNSTORE si analytique ; partitionnement si purge par période"
    sinonsi x.nidx > 8
      conseil = "beaucoup d'index : coût des écritures, vérifier l'usage"
    finsi
    adm.espace:ajouterligne(x.base, x.table_nom, x.lignes, x.taille, x.nidx, conseil)
  suivant
  && index : usage (connecté) ou doublons / manquants (entrepôt)
  adm.index:vider()
  pour chaque x dans RQ(nul, "select d.niveau, d.regle, d.message, d.suggestion, o.base, o.nom from diagnostics d join objets o on o.id = d.objet_id " + ;
                             "where d.regle in ('INDEX_DOUBLON', 'INDEX_REDONDANT', 'FK_SANS_INDEX', 'TROP_INDEX', 'TAS', 'INDEX_MANQUANT') and upper(o.serveur) = upper(?) limit 300", {adm.serveur})
    adm.index:ajouterligne(x.base, x.nom, x.regle, COURT(x.message, 100), COURT(sisinon(x.suggestion = nul, "", x.suggestion), 200))
  suivant
  pour chaque x dans RQ(nul, "select base, sch || '.' || table_nom as t, egalite as colonnes_egalite, inegalite as colonnes_inegalite, inclus as colonnes_incluses, impact from index_manquants where upper(serveur) = upper(?) order by impact desc limit 50", {adm.serveur})
    adm.index:ajouterligne(x.base, x.t, "(manquant)", "impact " + arrondi(sisinon(x.impact = nul, 0, x.impact)), ;
                           "CREATE INDEX IX_" + remplacertexte(x.t, ".", "_") + " ON " + x.t + " (" + sisinon(x.colonnes_egalite = nul, "", x.colonnes_egalite) + ;
                           sisinon(x.colonnes_inegalite = nul ou x.colonnes_inegalite = "", "", ", " + x.colonnes_inegalite) + ")" + ;
                           sisinon(x.colonnes_incluses = nul ou x.colonnes_incluses = "", "", " INCLUDE (" + x.colonnes_incluses + ")"))
  suivant
  && jobs (entrepôt)
  adm.jobs:vider()
  pour chaque x dans RQ(nul, "select nom, coalesce(cible, '') as info from objets where genre = 'JOB' and upper(serveur) = upper(?) order by nom", {adm.serveur})
    adm.jobs:ajouterligne(x.nom, COURT(x.info, 300))
  suivant
  && sauvegardes
  adm.sauv:vider()
  si co
    essayer
      pour chaque x dans RQ(nul, "select * from " + FONCTION_SCAN(src, TSQL_SAUVEGARDES()), nul)
        adm.sauv:ajouterligne(x.base, x.mode_recuperation, chaine(x.complete), chaine(x.differentielle), chaine(x.journal), ;
                              sisinon(x.complete = nul, "⚠ jamais sauvegardée", sisinon(x.mode_recuperation = "FULL" et x.journal = nul, "⚠ mode FULL sans sauvegarde du journal : le journal grossit", "")))
      suivant
    capturer e
    finessayer
  sinon
    pour chaque x dans RQ(nul, "select distinct base from objets where upper(serveur) = upper(?) and base <> '' order by 1", {adm.serveur})
      adm.sauv:ajouterligne(x.base, "FULL", "(simulé) J-1 22:00", "(simulé) 12:00", "(simulé) il y a 15 min", "")
    suivant
  finsi
retourner

procedure ADM_ACTIVITE_MAJ
  && courbe : sessions et CPU des dernières mesures
  si adm = nul ou adm.serveur = nul
    retourner
  finsi
  && hors connexion : l'historique simulé de la dernière heure est complété (démonstration)
  si non CONNECTE(SOURCE_SERVEUR(adm.serveur)) et RV(nul, "select count(*) from activite where upper(serveur) = upper(?) and quand > now() - interval 1 hour", {adm.serveur}) < 10
    pour k = 60 a 1 pas -1
      locale m = CHARGE_SIMULEE(adm.serveur, systeme.horloge() - k * 60)
      RQ(nul, "insert into activite values (now() - to_minutes(?::bigint), ?, ?, ?, ?, ?, ?, ?, '')", {n = 8, k, adm.serveur, m.sessions, m.actives, m.bloquees, m.cpu, m.memoire, m.attente})
    suivant
  finsi
  locale r = RQ(nul, "select strftime(quand, '%H:%M') as h, sessions, cpu from (select * from activite where upper(serveur) = upper(?) order by quand desc limit 60) order by h", {adm.serveur})
  essayer
    && les graphes n'ont pas de « vider » : recréé à chaque mise à jour
    si adm.graphe <> nul
      adm.graphe:detruire()
    finsi
    adm.graphe = adm.zone_graphe:ajouter(ui.graphe("lignes", "Charge de " + adm.serveur + " (sessions, CPU %)"))
    adm.graphe.ancrage = "centre"
    adm.graphe:libelleserie(1, "Sessions")
    adm.graphe:libelleserie(2, "CPU %")
    locale i = 0
    pour chaque x dans r
      i += 1
      adm.graphe:libellecategorie(i, x.h)
      adm.graphe:ajouterdonnee(1, i, x.sessions)
      adm.graphe:ajouterdonnee(2, i, arrondi(x.cpu))
    suivant
  capturer e
  finessayer
retourner

fonction ADM_SESSIONS_SIMULEES(serveur)
  locale r = {}
  locale m = CHARGE_SIMULEE(serveur)
  locale procs = RQ(nul, "select nom, base from objets where genre = 'PROCEDURE' and upper(serveur) = upper(?) order by id limit 40", {serveur})
  pour k = 1 a min(m.sessions, 30)
    locale p = sisinon(#procs > 0, procs[1 + mod(k * 7, max(1, #procs))], nul)
    locale active = k <= m.actives
    inserer(r, {session = 50 + k, connexion = sisinon(mod(k, 3) = 0, "app_erp", sisinon(mod(k, 3) = 1, "app_web", "batch")), poste = "PC-" + (100 + k), ;
                base = sisinon(p = nul, "master", p.base), etat = sisinon(active, "running", "sleeping"), commande = sisinon(active, "EXECUTE", ""), ;
                attente = sisinon(active, m.attente, ""), bloquee_par = sisinon(active et k <= m.bloquees, 50 + m.sessions, 0), cpu_ms = sisinon(active, 15 * k, 0), ;
                lectures = 1200 * k, duree_ms = sisinon(active, 300 * k, 0), texte = sisinon(p = nul ou non active, "", "EXEC " + p.nom)})
  suivant
retourner r

procedure ADM_FRAGMENTATION(ev)
  locale src = SOURCE_SERVEUR(adm.serveur)
  si non CONNECTE(src)
    STATUT("La fragmentation se lit sur le serveur (mode connecté).")
    retourner
  finsi
  locale base = ui.demander("Base à examiner :", "")
  si base = nul ou base = ""
    retourner
  finsi
  adm.index:vider()
  essayer
    pour chaque x dans RQ(nul, "select * from " + FONCTION_SCAN(src, TSQL_FRAGMENTATION(base)), nul)
      adm.index:ajouterligne(base, x.sch + "." + x.table_nom, x.index_nom, arrondi(x.fragmentation, 1) + " % · " + NB(x.pages) + " pages", ;
                             sisinon(x.fragmentation > 30, "ALTER INDEX [" + x.index_nom + "] ON [" + x.sch + "].[" + x.table_nom + "] REBUILD" + sisinon(VERSION_CIBLE() >= 12, " WITH (ONLINE = ON)", ""), ;
                             sisinon(x.fragmentation > 10, "ALTER INDEX … REORGANIZE", "")))
    suivant
    pour chaque x dans RQ(nul, "select * from " + FONCTION_SCAN(src, TSQL_USAGE_INDEX(base)), nul)
      adm.index:ajouterligne(base, x.sch + "." + x.table_nom, x.index_nom, "seeks " + x.seeks + " · scans " + x.scans + " · màj " + x.mises_a_jour, ;
                             sisinon(x.seeks + x.scans + x.lookups = 0 et x.mises_a_jour > 1000, "jamais lu, souvent écrit : candidat à la suppression", ""))
    suivant
  capturer e
    STATUT("Lecture impossible : " + COURT(e, 160))
  finessayer
  adm.onglets.valeur = 4
retourner
