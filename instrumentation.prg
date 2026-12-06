&& CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
&& Atlas SQL : débogage instrumenté en temps réel (mode connecté).
&&
&& Principe : la procédure réelle n'est JAMAIS modifiée. Atlas génère une copie instrumentée
&& sous la forme d'une procédure TEMPORAIRE locale (#atlas_<nom>), visible seulement de la
&& session d'Atlas qui la crée ; les autres sessions continuent d'exécuter la procédure
&& d'origine. Avant chaque instruction, la copie :
&&   1. écrit une trace dans ##atlas_t_<id> (pas, ligne, @@ROWCOUNT, @@ERROR, @@TRANCOUNT,
&&      valeurs des variables) ;
&&   2. attend l'ordre d'avancer dans ##atlas_c_<id> (WAITFOR DELAY de 100 ms, délai
&&      maximal configurable : le traitement reprend seul si Atlas ne répond plus) ;
&&   3. applique les valeurs modifiées dans Atlas (##atlas_v_<id>) ;
&&   4. exécute l'instruction d'origine, dont les lectures de @@ROWCOUNT / @@ERROR sont
&&      remplacées par des variables capturées juste après l'instruction précédente (la
&&      trace ne fausse donc pas la logique) ; un IF / WHILE / ELSE à instruction unique
&&      est entouré de BEGIN … END.
&& Atlas lit la trace avec une seconde connexion (lecture des tables ## globales) et
&& affiche la ligne courante et les variables. Limites : les fonctions ne peuvent pas être
&& instrumentées (pas d'effet de bord permis) ; les procédures appelées le sont si
&& l'option est cochée (EXEC p → EXEC #atlas_p) ; GOTO vers une étiquette reste possible.

fonction DIN_ID()
  locale t = chaine(entier(systeme.horloge() * 1000))
retourner droite(t, 8)

fonction DIN_TEXTE(toks, d, f)
  && texte d'une instruction, @@ROWCOUNT / @@ERROR remplacés par les captures
  locale r = ""
  locale prec = ""
  pour k = d a min(f, #toks)
    locale j = toks[k]
    locale o = j.o
    si j.u = "@@ROWCOUNT"
      o = "@__rc"
    sinonsi j.u = "@@ERROR"
      o = "@__err"
    finsi
    si r = "" ou o = ")" ou o = "," ou o = "." ou o = ":" ou prec = "(" ou prec = "." ou (o = "(" et k > d et toks[k - 1].k = "W")
      r = r + o
    sinon
      r = r + " " + o
    finsi
    prec = o
  suivant
retourner r

fonction DIN_ECHAPPER(s)
retourner remplacertexte(s, "'", "''")

fonction DIN_GENERER(R, ctx, valeurs, id, appels)
  && renvoie {script, etapes = {n → {ligne, texte}}, nom}
  locale G = {lignes = {}, etapes = {}, n = 0, vars = {}, id = id, appels = sisinon(appels = nul, {}, appels), brutes = {}, entete = nul}
  pour chaque ins dans sisinon(R.brutes = nul, {}, R.brutes)
    si ins.entete
      G.entete = ins
    sinonsi ins.kw <> "GO"
      inserer(G.brutes, ins)
    finsi
  suivant
  && paramètres : déclarés dans la procédure temporaire comme dans l'originale
  locale nom = sisinon(ctx = nul ou ctx.nom = nul, "script", ctx.nom)
  locale params_txt = ""
  pour chaque p dans R.params
    inserer(G.vars, {nom = p.nom, type = p.type})
  suivant
  si G.entete <> nul
    locale tk = G.entete.toks
    locale debut = 0
    locale fin = #tk
    pour k = 1 a #tk
      si tk[k].k = "V" et debut = 0
        debut = k
      finsi
    suivant
    && dernier AS de niveau 0 (fin d'en-tête), options WITH … exclues
    pour k = #tk a 1 pas -1
      si tk[k].u = "AS"
        fin = k - 1
        sortir
      finsi
    suivant
    pour k = max(1, debut) a fin
      si debut > 0 et tk[k].u = "WITH" et k > debut
        fin = k - 1
        sortir
      finsi
    suivant
    si debut > 0
      params_txt = DIN_TEXTE(tk, debut, fin)
      && parenthèses éventuelles autour des paramètres
      si commencepar(params_txt, "(") et finitpar(params_txt, ")")
        params_txt = souschaine(params_txt, 2, #params_txt - 2)
      finsi
    finsi
  finsi
  && corps instrumenté
  inserer(G.lignes, "DECLARE @__rc BIGINT = 0, @__err INT = 0, @__t0 DATETIME2 = SYSDATETIME(), @__vars NVARCHAR(MAX);")
  locale i = 1
  tantque i <= #G.brutes
    i = DIN_INSTR(G, i, "  ")
  fintantque
  DIN_TRACE(G, "  ", 0, "(fin)", sisinon(#G.brutes > 0, G.brutes[#G.brutes].l2, 1))
  locale corps = joindre(G.lignes, car(10))
  locale tmp = "#atlas_" + nom
  locale s = {}
  inserer(s, "-- Atlas SQL : débogage instrumenté de " + sisinon(ctx = nul, nom, ctx.sch + "." + nom) + " — session " + id)
  inserer(s, "-- La procédure d'origine n'est pas modifiée : la copie est une procédure temporaire de cette session.")
  inserer(s, "SET NOCOUNT ON;")
  inserer(s, "IF OBJECT_ID('tempdb..##atlas_t_" + id + "') IS NULL CREATE TABLE ##atlas_t_" + id + " (n INT IDENTITY(1,1) PRIMARY KEY, pas INT, ligne INT, rc BIGINT, err INT, tc INT, vars NVARCHAR(MAX), quand DATETIME2 DEFAULT SYSDATETIME());")
  inserer(s, "IF OBJECT_ID('tempdb..##atlas_c_" + id + "') IS NULL CREATE TABLE ##atlas_c_" + id + " (pas INT, ordre NVARCHAR(20));")
  inserer(s, "IF OBJECT_ID('tempdb..##atlas_v_" + id + "') IS NULL CREATE TABLE ##atlas_v_" + id + " (nom SYSNAME, valeur NVARCHAR(MAX), applique BIT DEFAULT 0);")
  pour chaque a dans G.appels
    inserer(s, "-- procédure appelée instrumentée : " + a.nom)
    inserer(s, "EXEC(N'" + DIN_ECHAPPER(a.script) + "');")
  suivant
  inserer(s, "IF OBJECT_ID('tempdb.." + tmp + "') IS NOT NULL DROP PROCEDURE " + tmp + ";")
  inserer(s, "EXEC(N'CREATE PROCEDURE " + tmp + sisinon(params_txt = "", "", " " + DIN_ECHAPPER(params_txt)) + car(10) + "AS" + car(10) + "BEGIN" + car(10) + ;
             DIN_ECHAPPER(corps) + car(10) + "END');")
  && appel avec les valeurs de départ
  locale args = {}
  pour chaque p dans R.params
    locale v = nul
    si valeurs <> nul et aclef(valeurs, majuscule(p.nom))
      v = valeurs[majuscule(p.nom)]
    finsi
    si v <> nul et non EST_SYM(v)
      inserer(args, p.nom + " = " + sisinon(type(v) = "nombre", FORMAT_NOMBRE(v), "N'" + DIN_ECHAPPER(chaine(v)) + "'"))
    finsi
  suivant
  inserer(s, "BEGIN TRY")
  inserer(s, "  EXEC " + tmp + sisinon(#args > 0, " " + joindre(args, ", "), "") + ";")
  inserer(s, "END TRY")
  inserer(s, "BEGIN CATCH")
  inserer(s, "  INSERT ##atlas_t_" + id + " (pas, ligne, rc, err, tc, vars) VALUES (-1, ERROR_LINE(), 0, ERROR_NUMBER(), @@TRANCOUNT, ERROR_MESSAGE());")
  inserer(s, "  IF @@TRANCOUNT > 0 ROLLBACK;")
  inserer(s, "END CATCH;")
  inserer(s, "INSERT ##atlas_t_" + id + " (pas, ligne, rc, err, tc, vars) VALUES (-2, 0, 0, 0, @@TRANCOUNT, N'fin');")
  inserer(s, "DROP PROCEDURE " + tmp + ";")
retourner {script = joindre(s, car(10)), etapes = G.etapes, nom = tmp, corps = corps}

fonction DIN_VARS_EXPR(G)
  && ISNULL(CONVERT(NVARCHAR(4000), @a), N'∅') + N'|' + … (toutes versions)
  locale p = {}
  pour chaque v dans G.vars
    locale u = majuscule(sisinon(v.type = nul, "", v.type))
    si non commencepar(u, "TABLE") et non commencepar(u, "CURSOR") et u <> "XML" et non commencepar(u, "GEOGRAPHY") et non commencepar(u, "GEOMETRY") et u <> "HIERARCHYID" et u <> "SQL_VARIANT"
      inserer(p, "N'" + v.nom + "=' + ISNULL(CONVERT(NVARCHAR(4000), " + v.nom + "), N'∅')")
    finsi
  suivant
  si #p = 0
    retourner "N''"
  finsi
retourner joindre(p, " + N'|' + ")

procedure DIN_TRACE(G, ind, n, texte, ligne)
  && trace + attente + application des modifications avant l'instruction
  locale id = G.id
  si n > 0
    G.etapes[chaine(n)] = {ligne = ligne, texte = texte}
  finsi
  inserer(G.lignes, ind + "SET @__vars = " + DIN_VARS_EXPR(G) + ";")
  inserer(G.lignes, ind + "INSERT ##atlas_t_" + id + " (pas, ligne, rc, err, tc, vars) VALUES (" + n + ", " + ligne + ", @__rc, @__err, @@TRANCOUNT, @__vars);")
  inserer(G.lignes, ind + "WHILE NOT EXISTS (SELECT 1 FROM ##atlas_c_" + id + " WITH (NOLOCK) WHERE pas >= " + n + " OR ordre IN (N'continuer', N'arret')) " + ;
                     "AND DATEDIFF(SECOND, @__t0, SYSDATETIME()) < " + sisinon(reglages.dbg_delai = nul, 900, reglages.dbg_delai) + " WAITFOR DELAY '00:00:00.100';")
  inserer(G.lignes, ind + "IF EXISTS (SELECT 1 FROM ##atlas_c_" + id + " WITH (NOLOCK) WHERE ordre = N'arret') RETURN;")
  && valeurs modifiées dans Atlas
  locale aff = {}
  pour chaque v dans G.vars
    locale u = majuscule(sisinon(v.type = nul, "", v.type))
    si non commencepar(u, "TABLE") et non commencepar(u, "CURSOR") et u <> ""
      inserer(aff, ind + "  SELECT " + v.nom + " = CONVERT(" + v.type + ", valeur) FROM ##atlas_v_" + id + " WHERE nom = N'" + v.nom + "' AND applique = 0;")
    finsi
  suivant
  si #aff > 0
    inserer(G.lignes, ind + "IF EXISTS (SELECT 1 FROM ##atlas_v_" + id + " WHERE applique = 0)")
    inserer(G.lignes, ind + "BEGIN")
    pour chaque a dans aff
      inserer(G.lignes, a)
    suivant
    inserer(G.lignes, ind + "  UPDATE ##atlas_v_" + id + " SET applique = 1 WHERE applique = 0;")
    inserer(G.lignes, ind + "END")
  finsi
retourner

procedure DIN_CAPTURE(G, ind)
  inserer(G.lignes, ind + "SELECT @__rc = @@ROWCOUNT, @__err = @@ERROR;")
retourner

fonction DIN_INSTR(G, i, ind)
  locale ins = G.brutes[i]
  locale kw = ins.kw
  si EST_DEBUT_BLOC(ins)
    inserer(G.lignes, ind + "BEGIN")
    i += 1
    tantque i <= #G.brutes et non EST_FIN_BLOC(G.brutes[i])
      i = DIN_INSTR(G, i, ind + "  ")
    fintantque
    inserer(G.lignes, ind + "END")
    retourner i + 1
  finsi
  si EST_FIN_BLOC(ins)
    retourner i + 1
  finsi
  si EST_MOTS(ins, "BEGIN", "TRY")
    inserer(G.lignes, ind + "BEGIN TRY")
    i += 1
    tantque i <= #G.brutes et non EST_MOTS(G.brutes[i], "END", "TRY")
      i = DIN_INSTR(G, i, ind + "  ")
    fintantque
    inserer(G.lignes, ind + "END TRY")
    i += 1
    si i <= #G.brutes et EST_MOTS(G.brutes[i], "BEGIN", "CATCH")
      inserer(G.lignes, ind + "BEGIN CATCH")
      DIN_CAPTURE(G, ind + "  ")
      i += 1
      tantque i <= #G.brutes et non EST_MOTS(G.brutes[i], "END", "CATCH")
        i = DIN_INSTR(G, i, ind + "  ")
      fintantque
      inserer(G.lignes, ind + "END CATCH")
      i += 1
    finsi
    retourner i
  finsi
  si kw = "IF" ou kw = "WHILE"
    G.n += 1
    DIN_TRACE(G, ind, G.n, TEXTE_COMPACT(ins.toks, 1, #ins.toks), ins.l1)
    inserer(G.lignes, ind + DIN_TEXTE(ins.toks, 1, #ins.toks))
    inserer(G.lignes, ind + "BEGIN")
    si kw = "WHILE"
      && trace à chaque itération : la condition vient d'être évaluée
      G.n += 1
      DIN_TRACE(G, ind + "  ", G.n, "(itération) " + TEXTE_COMPACT(ins.toks, 1, #ins.toks), ins.l1)
    finsi
    i = DIN_INSTR(G, i + 1, ind + "  ")
    inserer(G.lignes, ind + "END")
    si kw = "IF" et i <= #G.brutes et G.brutes[i].kw = "ELSE"
      inserer(G.lignes, ind + "ELSE")
      inserer(G.lignes, ind + "BEGIN")
      i = DIN_INSTR(G, i + 1, ind + "  ")
      inserer(G.lignes, ind + "END")
    finsi
    retourner i
  finsi
  si kw = "ELSE"
    retourner i + 1
  finsi
  && instruction ordinaire
  G.n += 1
  DIN_TRACE(G, ind, G.n, COURT(TEXTE_COMPACT(ins.toks, 1, #ins.toks), 200), ins.l1)
  locale txt = DIN_TEXTE(ins.toks, 1, #ins.toks)
  && procédures appelées instrumentées : EXEC p → EXEC #atlas_p
  si (kw = "EXEC" ou kw = "EXECUTE")
    pour chaque a dans G.appels
      txt = REMPLACER_CASSE(txt, " " + a.original + " ", " #atlas_" + a.nom + " ")
    suivant
  finsi
  si kw = "WITH"
    txt = ";" + txt
  finsi
  inserer(G.lignes, ind + txt + ";")
  si kw = "DECLARE"
    && nouvelles variables visibles à partir d'ici
    locale toks = ins.toks
    pour chaque p dans LISTE_NIVEAU0(toks, 2, #toks)
      si toks[p.d].k = "V"
        inserer(G.vars, {nom = toks[p.d].o, type = TYPE_A(toks, p.d + 1)})
      finsi
    suivant
  finsi
  si kw <> "RETURN" et kw <> "THROW" et kw <> "BREAK" et kw <> "CONTINUE" et kw <> "GOTO"
    DIN_CAPTURE(G, ind)
  finsi
retourner i + 1

fonction DIN_APPELS(R)
  && procédures appelées directement (EXEC nom) présentes dans l'entrepôt : un niveau
  locale res = {}
  locale vu = {}
  pour chaque rf dans R.refs
    si rf.nature = "EXEC" et vu[majuscule(rf.p1)] = nul
      vu[majuscule(rf.p1)] = vrai
      locale o = RQ(nul, "select definition, serveur, base, sch, nom, genre from objets where upper(nom) = ? and definition is not null and genre = 'PROCEDURE' limit 1", {majuscule(rf.p1)})
      si #o > 0
        locale c2 = {serveur = o[1].serveur, base = o[1].base, sch = o[1].sch, nom = o[1].nom, genre = o[1].genre}
        inserer(res, {nom = o[1].nom, original = rf.p1, R = ANALYSER_TEXTE(nul, o[1].definition, c2), ctx = c2})
      finsi
    finsi
  suivant
retourner res

fonction DIN_SCRIPT_COMPLET(R, ctx, valeurs, id, avec_appels)
  locale appels = {}
  si avec_appels
    pour chaque a dans DIN_APPELS(R)
      locale g = DIN_GENERER(a.R, a.ctx, nul, id, nul)
      && le script d'un appelé : sa seule procédure temporaire
      locale p = position("EXEC(N'CREATE PROCEDURE", g.script)
      locale q = position("BEGIN TRY", g.script)
      locale def = g.script
      si p > 0 et q > p
        def = souschaine(g.script, p + 6, q - p - 10)
        def = remplacertexte(def, "''", "'")
      finsi
      inserer(appels, {nom = a.nom, original = a.original, script = def})
    suivant
  finsi
retourner DIN_GENERER(R, ctx, valeurs, id, appels)

procedure DBG_SCRIPT_INSTRUMENTE(ev)
  locale d = DOC_ACTIF()
  si d = nul
    retourner
  finsi
  ANALYSE_EDITEUR()
  locale vd = DBG_VALEURS_DEPART(edi.analyse, d)
  locale g = DIN_SCRIPT_COMPLET(edi.analyse, d.ctx, vd.valeurs, DIN_ID(), vrai)
  NOUVEAU_SCRIPT("instrumente_" + d.nom + ".sql", "-- " + #clefs(g.etapes) + " points d'arrêt instrumentés" + car(10) + g.script + car(10))
retourner

&&
&& Session instrumentée
&&

fonction DIN_SOURCE(d)
  && source SQL Server de l'objet du document
  si d.id = nul
    retourner nul
  finsi
  locale r = RQ(nul, "select s.* from sources s join objets o on o.source_id = s.id where o.id = ?", {d.id})
  si #r = 0
    retourner nul
  finsi
  locale src = r[1]
  si src.genre <> "mssql" et src.genre <> "odbc"
    retourner nul
  finsi
retourner src

procedure DIN_DEMARRER(d)
  locale src = DIN_SOURCE(d)
  si src = nul
    STATUT("Mode instrumenté : il faut une source SQL Server connectée (la démonstration et les scripts sont simulés) — bascule en mode symbolique.")
    edi.dbg_mode:selectionner(1)
    DBG_DEMARRER(nul)
    retourner
  finsi
  si non ui.confirmer("Exécuter " + d.nom + " en mode instrumenté sur " + src.serveur + " ?" + car(10) + car(10) + ;
                      "La copie instrumentée est une procédure temporaire de la session d'Atlas : les autres sessions ne sont pas affectées. " + ;
                      "Les écritures de la procédure sont RÉELLES (utilisez une base de test ou une transaction annulée).", "question")
    retourner
  finsi
  ANALYSE_EDITEUR()
  locale R = edi.analyse
  locale vd = DBG_VALEURS_DEPART(R, d)
  locale id = DIN_ID()
  locale g = DIN_SCRIPT_COMPLET(R, d.ctx, vd.valeurs, id, vrai)
  ATTACHER(src, faux)
  locale dbg = DBG_NOUVEAU(d.ctx)
  dbg.ui = vrai
  dbg.mode = "instrumente"
  dbg.din = {id = id, src = src, etapes = g.etapes, lu = 0, cible = 0, uid = d.uid, termine = faux, vars = {}}
  edi.dbg = dbg
  edi.dbg_hist:vider()
  edi.dbg_hist_pas = {}
  edi.dbg_sortie:vider()
  edi.dbg_hist:ajouter("▶ " + d.nom + " — exécution instrumentée sur " + src.serveur + " (session Atlas, " + #clefs(g.etapes) + " points d'arrêt)")
  inserer(edi.dbg_hist_pas, 0)
  dbg.din.travail = AJOUTER_TRAVAIL("debogage", "Débogage instrumenté de " + d.nom, d.nom, {source_id = src.id, serveur = src.serveur, priorite = 1, script = g.script})
  ACTION("debogueur", "Débogage instrumenté de " + d.nom + " sur " + src.serveur, nul, nul)
  globale din_minuterie
  din_minuterie = ui.minuterie(400, @DIN_SONDER, vrai)
retourner

procedure DIN_EXECUTER(s, t)
  && travail « debogage » : exécute le script instrumenté (bloquant jusqu'à la fin de la procédure)
  locale src = SOURCE(t.source_id)
  PROGRES(t, 0.1, "Exécution instrumentée en cours…")
  si src.genre = "odbc"
    RV(s, "select count(*) from " + FONCTION_SCAN(src, t.params.script + car(10) + "SELECT 1 AS fin;"), nul)
  sinon
    RV(s, "select mssql_exec(" + SQLTEXTE(ALIAS_SOURCE(src)) + ", " + SQLTEXTE(t.params.script) + ")", nul)
  finsi
  t.message = "Débogage instrumenté terminé"
retourner

procedure DIN_ORDRE(dbg, pas, ordre)
  locale src = dbg.din.src
  locale tsql = "INSERT ##atlas_c_" + dbg.din.id + " (pas, ordre) VALUES (" + pas + ", N'" + ordre + "');"
  essayer
    si src.genre = "odbc"
      RV(nul, "select count(*) from " + FONCTION_SCAN(src, tsql + " SELECT 1 AS ok;"), nul)
    sinon
      RV(nul, "select mssql_exec(" + SQLTEXTE(ALIAS_SOURCE(src)) + ", " + SQLTEXTE(tsql) + ")", nul)
    finsi
  capturer e
    STATUT("Ordre non transmis : " + COURT(e, 160))
  finessayer
retourner

procedure DIN_PAS(dbg)
  dbg.din.cible = dbg.din.dernier_pas + 1
  DIN_ORDRE(dbg, dbg.din.cible, "pas")
retourner

procedure DIN_CONTINUER(dbg)
  DIN_ORDRE(dbg, 999999, "continuer")
retourner

procedure DIN_ARRETER(dbg)
  DIN_ORDRE(dbg, 999999, "arret")
  dbg.din.termine = vrai
retourner

procedure DIN_MODIFIER(dbg, nom, valeur)
  locale src = dbg.din.src
  locale tsql = "INSERT ##atlas_v_" + dbg.din.id + " (nom, valeur) VALUES (N'" + DIN_ECHAPPER(nom) + "', " + sisinon(valeur = nul, "NULL", "N'" + DIN_ECHAPPER(chaine(valeur)) + "'") + ");"
  essayer
    RV(nul, "select mssql_exec(" + SQLTEXTE(ALIAS_SOURCE(src)) + ", " + SQLTEXTE(tsql) + ")", nul)
  capturer e
    STATUT("Modification non transmise : " + COURT(e, 160))
  finessayer
retourner

procedure DIN_SONDER(ev)
  && lecture de la trace (seconde connexion) : ligne courante, variables, compteurs
  locale dbg = edi.dbg
  globale din_minuterie
  si dbg = nul ou dbg.mode <> "instrumente" ou dbg.din.termine
    si din_minuterie <> nul
      din_minuterie:arreter()
      din_minuterie = nul
    finsi
    retourner
  finsi
  locale lignes = {}
  essayer
    lignes = RQ(nul, "select * from " + FONCTION_SCAN(dbg.din.src, "SELECT n, pas, ligne, rc, err, tc, vars FROM ##atlas_t_" + dbg.din.id + " WITH (NOLOCK) WHERE n > " + dbg.din.lu + " ORDER BY n"), nul)
  capturer e
    && table pas encore créée : la procédure démarre
    retourner
  finessayer
  pour chaque l dans lignes
    dbg.din.lu = l.n
    dbg.pas += 1
    si l.pas = -1
      edi.dbg_hist:ajouter("✖ erreur " + l.err + " ligne " + l.ligne + " : " + l.vars)
      inserer(edi.dbg_sortie, "✖ Msg " + l.err + ", ligne " + l.ligne + " : " + l.vars)
    sinonsi l.pas = -2
      edi.dbg_hist:ajouter("■ fin de l'exécution instrumentée (@@TRANCOUNT = " + l.tc + ")")
      dbg.din.termine = vrai
      essayer
        ed:lignexecution()
      capturer e
      finessayer
    sinon
      dbg.din.dernier_pas = l.pas
      dbg.rowcount = l.rc
      dbg.err = l.err
      dbg.trancount = l.tc
      && variables : « @a=valeur|@b=valeur »
      locale fr = {vars = {}}
      pour chaque x dans decouper(sisinon(l.vars = nul, "", l.vars), "|")
        locale p = position("=", x)
        si p > 0
          locale nm = gauche(x, p - 1)
          locale val = souschaine(x, p + 1)
          dbg.din.vars[majuscule(nm)] = {nom = nm, valeur = sisinon(val = "∅", nul, val), genre = "variable", ligne = l.ligne}
        finsi
      suivant
      locale et = dbg.din.etapes[chaine(l.pas)]
      edi.dbg_hist:ajouter("#" + l.pas + " l." + l.ligne + "  " + COURT(sisinon(et = nul, "", et.texte), 90) + "   ⟶ @@ROWCOUNT = " + l.rc + sisinon(l.err <> 0, ", @@ERROR = " + l.err, ""))
      inserer(edi.dbg_hist_pas, -1)
      essayer
        ed:activer(dbg.din.uid)
        ed:lignexecution(l.ligne)
        ed:aller(l.ligne, 1)
      capturer e
      finessayer
    finsi
  suivant
  si #lignes > 0
    DIN_GRILLE(dbg)
  finsi
retourner

procedure DIN_GRILLE(dbg)
  locale g = edi.dbg_etat
  g:vider()
  edi.dbg_lignes = {}
  pour chaque k, v dans dbg.din.vars
    g:ajouterligne("Variables (serveur)", v.nom, SQL_LITTERAL(v.valeur), "", v.ligne)
    inserer(edi.dbg_lignes, {genre = "din_var", cle = v.nom})
  suivant
  pour chaque s dans {{"@@ROWCOUNT", dbg.rowcount}, {"@@ERROR", dbg.err}, {"@@TRANCOUNT", dbg.trancount}}
    g:ajouterligne("Système", s[1], SQL_LITTERAL(s[2]), "", nul)
    inserer(edi.dbg_lignes, {genre = "ro", cle = s[1]})
  suivant
retourner
