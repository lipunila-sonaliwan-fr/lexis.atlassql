&& CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
&& Atlas SQL : débogueur symbolique (module 13, refondu).
&&
&& Le débogueur exécute le code T-SQL instruction par instruction SANS toucher au serveur :
&&   - les variables, paramètres, @@ROWCOUNT, @@ERROR, @@TRANCOUNT, @@FETCH_STATUS,
&&     ERROR_MESSAGE()… sont calculés (moteur tsqlmoteur.prg) ; ce qui vient des tables est
&&     symbolique, avec une estimation (COUNT(*) ≈ 1 234) ;
&&   - à chaque instruction, l'estimateur (estimation.prg) indique les tables lues et la
&&     nature du parcours (seek, lookup, scan selon les index en place), l'emplacement des
&&     conditions (prédicat de recherche, résiduel, jointure, HAVING), les colonnes
&&     manipulées, les lignes lues / gardées / écrites, les pages et une durée indicative ;
&&   - les volumes viennent de l'entrepôt (lignes, distincts, entropie, index) ou des
&&     indications saisies par l'utilisateur (onglet Indications, mémorisées) ;
&&   - TRY/CATCH, transactions, curseurs, tables temporaires et variables table, SQL
&&     dynamique (EXEC, sp_executesql : le texte construit est affiché et peut être suivi),
&&     appels de procédures (F11 : entrer), RAISERROR/THROW, RETURN, GOTO, WAITFOR…
&&   - on peut modifier une valeur (double-clic sur la valeur), revenir en arrière,
&&     placer le curseur d'exécution sur une autre ligne, rejouer depuis un pas de
&&     l'historique, imposer une branche quand la condition est symbolique ;
&&   - le mode « instrumenté » exécute une copie instrumentée de la procédure dans une
&&     procédure TEMPORAIRE de la session d'Atlas (#atlas_…) : les autres sessions
&&     continuent d'utiliser la procédure réelle, inchangée (instrumentation.prg).

&&
&& Création d'une session de débogage
&&

fonction DBG_NOUVEAU(ctx)
retourner {progs = {}, pile = {}, temps = {}, curseurs = {}, trancount = 0, rowcount = 0, err = 0, fetch = -1, ;
           identite = nul, erreur_cour = nul, essais = {}, options = {}, historique = {}, instantanes = {}, pas = 0, ;
           sortie = {}, decisions = {}, iterations = {}, cumuls = {}, ;
           volum = {lectures = 0, lues = 0, ecrites = 0, ms = 0, ext_lectures = 0, ext_ms = 0}, ;
           ctx = ctx, iter_max = 5, iter_sym = 3, fini = faux, derniere = nul, tables = {}, ctes = {}, ;
           force = faux, mode = "symbolique", entrer_dyn = faux, ui = faux}

fonction DBG_PROGRAMME(dbg, R, nom, uid, id, ctx)
  && compile une analyse et l'enregistre dans la session ; renvoie son numéro
  locale P = PRG_COMPILER(sisinon(R.brutes = nul, {}, R.brutes), nom)
  inserer(dbg.progs, {P = P, R = R, nom = nom, uid = uid, id = id, ctx = ctx})
retourner #dbg.progs

fonction DBG_CADRE_NOUVEAU(dbg, prog, valeurs)
  && cadre d'appel : variables locales, paramètres initialisés
  locale pr = dbg.progs[prog]
  locale fr = {prog = prog, pc = 1, vars = {}, nom = pr.nom, uid = pr.uid, ctx = pr.ctx, sorties = {}, retour = nul, profondeur = #dbg.pile + 1}
  pour chaque p dans pr.R.params
    locale k = majuscule(p.nom)
    locale v = nul
    si valeurs <> nul et aclef(valeurs, k)
      v = valeurs[k]
    sinonsi p.defaut <> nul et p.defaut <> ""
      essayer
        v = EV_TEXTE(dbg, p.defaut)
      capturer e
        v = p.defaut
      finessayer
    finsi
    essayer
      v = CONVERTIR(v, p.type)
    capturer e
    finessayer
    fr.vars[k] = {nom = p.nom, type = p.type, valeur = v, genre = "parametre", ligne = 0}
  suivant
retourner fr

fonction DBG_CADRE(dbg)
  si dbg = nul ou #dbg.pile = 0
    retourner nul
  finsi
retourner dbg.pile[#dbg.pile]

fonction DBG_P(dbg, fr)
retourner dbg.progs[fr.prog].P

fonction DBG_ETAPE_COURANTE(dbg)
  locale fr = DBG_CADRE(dbg)
  si fr = nul
    retourner nul
  finsi
  locale P = DBG_P(dbg, fr)
  si fr.pc < 1 ou fr.pc > #P.etapes
    retourner nul
  finsi
retourner P.etapes[fr.pc]

&&
&& Variables
&&

fonction DBG_LIRE_VARIABLE(dbg, nom)
  locale u = majuscule(nom)
  si commencepar(u, "@@")
    faire cas
    cas u = "@@ROWCOUNT"
      retourner dbg.rowcount
    cas u = "@@ERROR"
      retourner dbg.err
    cas u = "@@TRANCOUNT"
      retourner dbg.trancount
    cas u = "@@FETCH_STATUS"
      retourner dbg.fetch
    cas u = "@@IDENTITY"
      retourner dbg.identite
    cas u = "@@SPID"
      retourner 55
    cas u = "@@NESTLEVEL"
      retourner #dbg.pile
    cas u = "@@SERVERNAME"
      retourner CHAMP_OU(dbg.ctx, "serveur", "ATLAS")
    cas u = "@@VERSION"
      retourner "Microsoft SQL Server " + VERSION_LIBELLE(VERSION_CIBLE()) + " (simulation Atlas)"
    cas u = "@@DATEFIRST"
      retourner 7
    cas u = "@@LANGUAGE"
      retourner "Français"
    cas u = "@@PROCID"
      retourner 1
    cas u = "@@MAX_PRECISION"
      retourner 38
    cas u = "@@TEXTSIZE"
      retourner 2147483647
    cas u = "@@LOCK_TIMEOUT"
      retourner -1
    fincas
    retourner SYM(nom, nul)
  finsi
  locale fr = DBG_CADRE(dbg)
  si fr = nul ou fr.vars[u] = nul
    ERREUR_SQL(137, "Vous devez déclarer la variable scalaire « " + nom + " ».")
  finsi
  locale v = fr.vars[u]
  si v.genre = "table"
    retourner SYM("variable table " + nom, nul)
  finsi
retourner v.valeur

procedure DBG_AFFECTER(dbg, nom, valeur, ligne)
  locale fr = DBG_CADRE(dbg)
  locale u = majuscule(nom)
  si fr.vars[u] = nul
    ERREUR_SQL(137, "Vous devez déclarer la variable scalaire « " + nom + " ».")
  finsi
  locale v = fr.vars[u]
  v.valeur = CONVERTIR(valeur, v.type)
  v.ligne = ligne
  v.modifie = dbg.pas
retourner

&&
&& Estimation dans le contexte du débogueur (tables temporaires, variables table, CTE)
&&

fonction DBG_VUE_ESTIMATION(dbg)
  locale t = {}
  pour chaque k, v dans dbg.temps
    t[k] = v
  suivant
  locale fr = DBG_CADRE(dbg)
  si fr <> nul
    pour chaque k, v dans fr.vars
      si v.genre = "table"
        t[k] = v
      finsi
    suivant
  finsi
retourner {temps = t, ctes = {}}

fonction DBG_ESTIMER_PLAGE(dbg, toks, d, f)
  si dbg = nul
    retourner nul
  finsi
  locale E = nul
  essayer
    locale fr = DBG_CADRE(dbg)
    E = ESTIMER_SELECT(toks, d, f, DBG_VUE_ESTIMATION(dbg), CHAMP_OU(fr, "ctx", dbg.ctx))
  capturer err
  finessayer
retourner E

fonction DBG_ESTIMER_INSTR(dbg, fr, et)
  locale E = nul
  essayer
    E = ESTIMER_INSTRUCTION({toks = et.toks, kw = et.kw}, DBG_VUE_ESTIMATION(dbg), fr.ctx)
  capturer err
  finessayer
retourner E

procedure DBG_CUMULER(dbg, E, et)
  si E = nul
    retourner
  finsi
  dbg.volum.lectures += sisinon(E.lectures = nul, 0, E.lectures)
  dbg.volum.lues += sisinon(E.lues = nul, 0, E.lues)
  dbg.volum.ecrites += sisinon(E.ecrites = nul, 0, E.ecrites)
  dbg.volum.ms += DUREE_ESTIMEE(E)
  && tables rencontrées (onglet Indications)
  pour chaque a dans E.acces
    si a.nom <> nul et a.nom <> "" et non EST_TEMP(a.nom)
      locale k = majuscule(DERNIER(a.nom))
      si dbg.tables[k] = nul
        dbg.tables[k] = {nom = a.nom, lignes = a.total, colonnes = {}, acces = a.genre}
      finsi
      pour chaque c dans a.colonnes
        dbg.tables[k].colonnes[c] = vrai
      suivant
    finsi
  suivant
retourner

&&
&& Instantanés (retour arrière, rejeu)
&&

fonction DBG_INSTANTANE(dbg)
  locale pile = {}
  pour chaque fr dans dbg.pile
    inserer(pile, {prog = fr.prog, pc = fr.pc, vars = fr.vars, nom = fr.nom, uid = fr.uid, ctx = fr.ctx, sorties = fr.sorties, ;
                   retour = fr.retour, profondeur = fr.profondeur})
  suivant
retourner json({pile = pile, temps = dbg.temps, curseurs = dbg.curseurs, trancount = dbg.trancount, rowcount = dbg.rowcount, ;
                err = dbg.err, fetch = dbg.fetch, identite = dbg.identite, erreur_cour = dbg.erreur_cour, essais = dbg.essais, ;
                options = dbg.options, iterations = dbg.iterations, cumuls = dbg.cumuls, volum = dbg.volum, nsortie = #dbg.sortie, fini = dbg.fini})

procedure DBG_RESTAURER(dbg, s)
  locale x = dejson(s)
  dbg.pile = sisinon(x.pile = nul, {}, x.pile)
  pour chaque fr dans dbg.pile
    si fr.vars = nul
      fr.vars = {}
    finsi
    si fr.sorties = nul
      fr.sorties = {}
    finsi
  suivant
  dbg.temps = sisinon(x.temps = nul, {}, x.temps)
  dbg.curseurs = sisinon(x.curseurs = nul, {}, x.curseurs)
  dbg.trancount = x.trancount
  dbg.rowcount = x.rowcount
  dbg.err = x.err
  dbg.fetch = x.fetch
  dbg.identite = x.identite
  dbg.erreur_cour = x.erreur_cour
  dbg.essais = sisinon(x.essais = nul, {}, x.essais)
  dbg.options = sisinon(x.options = nul, {}, x.options)
  dbg.iterations = sisinon(x.iterations = nul, {}, x.iterations)
  dbg.cumuls = sisinon(x.cumuls = nul, {}, x.cumuls)
  dbg.volum = x.volum
  dbg.fini = x.fini = vrai
  tantque #dbg.sortie > x.nsortie
    retirer(dbg.sortie)
  fintantque
retourner

&&
&& Exécution d'un pas
&&

fonction DBG_PAS_EXECUTER(dbg, entrer)
  && exécute l'étape courante ; renvoie l'entrée d'historique (ou nul à la fin)
  si dbg.fini
    retourner nul
  finsi
  locale fr = DBG_CADRE(dbg)
  si fr = nul
    dbg.fini = vrai
    retourner nul
  finsi
  locale P = DBG_P(dbg, fr)
  si fr.pc > #P.etapes
    fr.pc = #P.etapes
  finsi
  locale et = P.etapes[fr.pc]
  && instantané avant le pas
  inserer(dbg.instantanes, DBG_INSTANTANE(dbg))
  si #dbg.instantanes > 3000
    && garde les plus récents
    locale n = {}
    pour k = 1001 a #dbg.instantanes
      inserer(n, dbg.instantanes[k])
    suivant
    dbg.instantanes = n
    dbg.decalage = sisinon(dbg.decalage = nul, 0, dbg.decalage) + 1000
  finsi
  dbg.pas += 1
  locale h = {pas = dbg.pas, prof = #dbg.pile, nom = fr.nom, l1 = et.l1, op = et.op, texte = et.texte, note = "", est = nul, ;
              instantane = #dbg.instantanes + sisinon(dbg.decalage = nul, 0, dbg.decalage), uid = fr.uid}
  dbg.derniere = nul
  essayer
    faire cas
    cas et.op = "FIN"
      DBG_FIN_CADRE(dbg, nul)
      h.note = "fin de " + fr.nom
    cas et.op = "NOP"
      fr.pc += 1
    cas et.op = "INSTR"
      DBG_INSTRUCTION(dbg, fr, et, entrer, h)
    cas et.op = "SI" ou et.op = "TANTQUE"
      DBG_CONDITION(dbg, fr, et, h)
    cas et.op = "SAUT"
      fr.pc = et.cible
      si et.sortie_boucle
        h.note = "BREAK : sortie de la boucle"
      finsi
    cas et.op = "ESSAI"
      inserer(dbg.essais, {prof = #dbg.pile, capture = et.cible})
      fr.pc += 1
    cas et.op = "FINESSAI"
      si #dbg.essais > 0 et dbg.essais[#dbg.essais].prof = #dbg.pile
        retirer(dbg.essais)
      finsi
      fr.pc = et.cible
    cas et.op = "CAPTURE"
      fr.pc += 1
    cas et.op = "FINCAPTURE"
      dbg.erreur_cour = nul
      fr.pc += 1
    cas et.op = "RETOUR"
      locale v = nul
      si #et.toks > 1
        v = EVAL_SQL(dbg, et.toks, 2, #et.toks)
      finsi
      h.note = "RETURN " + SQL_LITTERAL(v)
      DBG_FIN_CADRE(dbg, v)
    fincas
  capturer e
    DBG_ERREUR(dbg, fr, et, e, h)
  finessayer
  si dbg.derniere <> nul
    h.est = dbg.derniere
  finsi
  inserer(dbg.historique, h)
retourner h

procedure DBG_FIN_CADRE(dbg, valeur)
  locale fr = retirer(dbg.pile)
  && tables temporaires créées dans le cadre : supprimées à sa sortie
  locale garder = {}
  pour chaque k, t dans dbg.temps
    si t.cadre = nul ou t.cadre < fr.profondeur
      garder[k] = t
    finsi
  suivant
  dbg.temps = garder
  && gestionnaires d'erreur posés dans le cadre
  tantque #dbg.essais > 0 et dbg.essais[#dbg.essais].prof >= fr.profondeur
    retirer(dbg.essais)
  fintantque
  si #dbg.pile = 0
    dbg.fini = vrai
    dbg.valeur_retour = valeur
    retourner
  finsi
  locale app = DBG_CADRE(dbg)
  && paramètres OUTPUT et code retour vers l'appelant
  pour chaque k, cible dans fr.sorties
    si fr.vars[k] <> nul et app.vars[majuscule(cible)] <> nul
      app.vars[majuscule(cible)].valeur = fr.vars[k].valeur
      app.vars[majuscule(cible)].modifie = dbg.pas
    finsi
  suivant
  si fr.retour <> nul et app.vars[majuscule(fr.retour)] <> nul
    app.vars[majuscule(fr.retour)].valeur = sisinon(valeur = nul, 0, valeur)
  finsi
retourner

procedure DBG_ERREUR(dbg, fr, et, e, h)
  && erreur levée pendant l'étape : SQL (« SQL<numéro>|message ») ou interne
  locale texte = chaine(e)
  locale p = position("SQL", texte)
  locale bar = position("|", texte)
  si p = 0 ou bar = 0
    && limite du simulateur : l'instruction est passée, signalée
    h.note = "⚠ non simulé : " + COURT(texte, 140)
    inserer(dbg.sortie, "l." + et.l1 + " · non simulé : " + COURT(texte, 200))
    si DBG_CADRE(dbg) = fr
      fr.pc += 1
    finsi
    retourner
  finsi
  locale numero = nombre(souschaine(texte, p + 3, bar - p - 3))
  locale message = souschaine(texte, bar + 1)
  DBG_LEVER(dbg, numero, message, 16, 1, et.l1, h, faux)
retourner

procedure DBG_LEVER(dbg, numero, message, severite, etat, ligne, h, relance)
  locale fr = DBG_CADRE(dbg)
  dbg.err = numero
  dbg.erreur_cour = {numero = numero, message = message, severite = severite, etat = etat, ligne = ligne, procedure = fr.nom}
  locale msg = "Msg " + numero + ", niveau " + severite + ", état " + etat + ", ligne " + ligne + " : " + message
  && gestionnaire TRY … CATCH le plus proche
  si #dbg.essais > 0 et severite >= 11
    locale hd = retirer(dbg.essais)
    tantque #dbg.pile > hd.prof
      DBG_FIN_CADRE(dbg, nul)
    fintantque
    DBG_CADRE(dbg).pc = hd.capture
    h.note = "✖ " + msg + " → CATCH"
    inserer(dbg.sortie, "✖ " + msg + "  → BEGIN CATCH")
    retourner
  finsi
  inserer(dbg.sortie, sisinon(severite >= 11, "✖ ", "ℹ ") + msg)
  && sans gestionnaire : interruption du lot ou de l'instruction seulement
  && RAISERROR (relance = "R") n'interrompt jamais le lot, même avec XACT_ABORT ON
  locale lot = relance = vrai ou (relance <> "R" et dbg.options.XACT_ABORT = "ON") ou numero = 245 ou numero = 241 ou numero = 8114 ou numero = 137 ou numero = 102 ou numero = 207 ou numero = 208
  si severite >= 11 et lot
    h.note = "✖ " + msg + " — traitement interrompu" + sisinon(dbg.trancount > 0, " (transaction " + sisinon(dbg.options.XACT_ABORT = "ON", "annulée", "restée ouverte !") + ")", "")
    si dbg.options.XACT_ABORT = "ON"
      dbg.trancount = 0
    finsi
    dbg.fini = vrai
    dbg.interrompu = msg
    retourner
  finsi
  h.note = sisinon(severite >= 11, "✖ ", "ℹ ") + msg + sisinon(severite >= 11, " — l'instruction est annulée, le traitement continue", "")
  fr.pc += 1
retourner

&&
&& Conditions (IF / WHILE)
&&

procedure DBG_CONDITION(dbg, fr, et, h)
  locale v = EVAL_SQL(dbg, et.toks, et.cond.d, et.cond.f)
  locale cle = fr.prog + ":" + fr.pc
  locale decision = faux
  locale comment = ""
  locale force = dbg.decisions[cle]
  si EST_SYM(v)
    si v.est <> nul
      decision = v.est > 0
      comment = " (sur estimation : " + COURT(v.sym, 60) + ")"
    sinonsi et.op = "TANTQUE"
      decision = sisinon(dbg.iterations[cle] = nul, 0, dbg.iterations[cle]) < sisinon(force <> nul et type(force) = "nombre", force, dbg.iter_sym)
      comment = " (condition symbolique : " + sisinon(force <> nul et type(force) = "nombre", force, dbg.iter_sym) + " itération(s) supposée(s))"
    sinon
      decision = sisinon(force = nul, vrai, force = vrai)
      comment = " (condition symbolique : branche " + sisinon(decision, "VRAI", "FAUX") + sisinon(force = nul, " supposée — « Inverser » pour l'autre", " imposée") + ")"
    finsi
  sinon
    decision = v = vrai ou (type(v) = "nombre" et v <> 0)
    si v = nul
      comment = " (NULL : inconnu → faux)"
    finsi
  finsi
  && scénario imposé : la décision du chemin choisi l'emporte
  si dbg.force et force <> nul et type(force) = "logique" et force <> decision
    comment = comment + " — imposé FAUX/VRAI par le scénario"
    decision = force
  finsi
  dbg.err = 0
  si et.op = "TANTQUE"
    locale n = sisinon(dbg.iterations[cle] = nul, 0, dbg.iterations[cle])
    si decision et EST_SYM(v) et v.est <> nul et n >= dbg.iter_max * 4
      && boucle pilotée par une estimation : simulation limitée, le reste est extrapolé
      decision = faux
      comment = comment + " — simulation arrêtée après " + n + " itérations (condition estimée)"
    finsi
    si decision
      n += 1
      dbg.iterations[cle] = n
      si n > 10000
        h.note = "⏸ plus de 10 000 itérations : boucle infinie probable (modifier une variable ou « Placer ici » après la boucle)"
        dbg.pause = vrai
        retourner
      finsi
      h.note = "WHILE → itération " + n + comment
      fr.pc += 1
    sinon
      dbg.iterations[cle] = 0
      h.note = "WHILE → fin de boucle après " + n + " itération(s)" + comment
      fr.pc = et.cible
    finsi
  sinon
    h.note = "IF → " + sisinon(decision, "VRAI", "FAUX") + comment
    fr.pc = sisinon(decision, fr.pc + 1, et.cible)
  finsi
  h.decision = decision
  h.symbolique = EST_SYM(v) et v.est = nul
retourner

&&
&& Instructions
&&

fonction LISTE_NIVEAU0(toks, d, f)
  && découpe toks[d..f] sur les virgules de niveau 0 : {{d, f}…}
  locale r = {}
  si d > f
    retourner r
  finsi
  locale dp = 0
  locale debut = d
  pour k = d a f
    locale o = toks[k].o
    si o = "("
      dp += 1
    sinonsi o = ")"
      dp -= 1
    sinonsi o = "," et dp = 0
      inserer(r, {d = debut, f = k - 1})
      debut = k + 1
    finsi
  suivant
  inserer(r, {d = debut, f = f})
retourner r

fonction POS_NIVEAU0(toks, d, f, mot)
  locale dp = 0
  pour k = d a f
    locale o = toks[k].o
    si o = "("
      dp += 1
    sinonsi o = ")"
      dp -= 1
    sinonsi dp = 0 et toks[k].u = mot et toks[k].k = "W"
      retourner k
    finsi
  suivant
retourner 0

fonction COLONNES_DEFINIES(toks, d, f)
  && (col type, …) d'un CREATE TABLE / DECLARE TABLE
  locale cols = {}
  locale nidx = 0
  pour chaque p dans LISTE_NIVEAU0(toks, d, f)
    si p.d <= p.f
      locale u = toks[p.d].u
      si u = "PRIMARY" ou u = "UNIQUE" ou u = "INDEX" ou u = "CONSTRAINT" ou u = "CHECK" ou u = "FOREIGN"
        nidx += 1
      sinon
        locale nom = NOM_PARTIE(toks[p.d])
        locale typ = TYPE_A(toks, p.d + 1)
        cols[majuscule(nom)] = {nom = nom, type = typ, largeur = LARGEUR_TYPE(typ, nul), pk = POS_NIVEAU0(toks, p.d, p.f, "PRIMARY") > 0}
        si POS_NIVEAU0(toks, p.d, p.f, "PRIMARY") > 0 ou POS_NIVEAU0(toks, p.d, p.f, "UNIQUE") > 0 ou POS_NIVEAU0(toks, p.d, p.f, "INDEX") > 0
          nidx += 1
        finsi
      finsi
    finsi
  suivant
retourner {colonnes = cols, index = nidx}

procedure DBG_INSTRUCTION(dbg, fr, et, entrer, h)
  locale toks = et.toks
  locale n = #toks
  locale kw = et.kw
  locale u2 = sisinon(n >= 2, toks[2].u, "")
  locale suivant_pc = fr.pc + 1
  locale pc_avant = fr.pc
  locale prof_avant = #dbg.pile
  faire cas
  cas kw = "DECLARE"
    DBG_DECLARE(dbg, fr, et, h)
  cas kw = "SET"
    DBG_SET(dbg, fr, et, h)
  cas kw = "SELECT" ou kw = "WITH"
    DBG_SELECT(dbg, fr, et, h)
  cas kw = "INSERT" ou kw = "UPDATE" ou kw = "DELETE" ou kw = "MERGE"
    DBG_ECRITURE(dbg, fr, et, h)
  cas kw = "PRINT"
    locale v = EVAL_SQL(dbg, toks, 2, n)
    inserer(dbg.sortie, TEXTE_VALEUR(v))
    h.note = "PRINT " + COURT(TEXTE_VALEUR(v), 100)
    dbg.rowcount = 0
  cas kw = "RAISERROR"
    DBG_RAISERROR(dbg, fr, et, h)
    retourner
  cas kw = "THROW"
    si n = 1
      si dbg.erreur_cour = nul
        DBG_LEVER(dbg, 10704, "Pour relancer une erreur, THROW doit être dans un bloc CATCH.", 16, 1, et.l1, h, vrai)
      sinon
        locale ec = dbg.erreur_cour
        DBG_LEVER(dbg, ec.numero, ec.message, ec.severite, ec.etat, et.l1, h, vrai)
      finsi
    sinon
      locale a = LISTE_NIVEAU0(toks, 2, n)
      locale num = EVAL_SQL(dbg, toks, a[1].d, a[1].f)
      locale msg = sisinon(#a >= 2, EVAL_SQL(dbg, toks, a[2].d, a[2].f), "")
      locale st = sisinon(#a >= 3, EVAL_SQL(dbg, toks, a[3].d, a[3].f), 1)
      DBG_LEVER(dbg, sisinon(EST_SYM(num), 50000, num), TEXTE_VALEUR(msg), 16, sisinon(EST_SYM(st), 1, st), et.l1, h, vrai)
    finsi
    retourner
  cas kw = "BEGIN"
    && BEGIN TRAN / DISTRIBUTED TRAN / DIALOG / CONVERSATION TIMER
    si u2 = "TRAN" ou u2 = "TRANSACTION" ou u2 = "DISTRIBUTED"
      dbg.trancount += 1
      h.note = "transaction ouverte (@@TRANCOUNT = " + dbg.trancount + ")"
      dbg.rowcount = 0
    sinon
      h.note = DESCRIPTION_INSTRUCTION(kw + " " + u2)
    finsi
  cas kw = "COMMIT"
    si dbg.trancount = 0
      DBG_LEVER(dbg, 3902, "La requête COMMIT TRANSACTION n'a pas de BEGIN TRANSACTION correspondante.", 16, 1, et.l1, h, faux)
      retourner
    finsi
    dbg.trancount -= 1
    h.note = sisinon(dbg.trancount = 0, "validation (COMMIT) : écritures rendues permanentes, verrous libérés", "COMMIT imbriqué : décrémente seulement @@TRANCOUNT (" + dbg.trancount + ")")
    dbg.rowcount = 0
  cas kw = "ROLLBACK"
    si dbg.trancount = 0
      DBG_LEVER(dbg, 3903, "La requête ROLLBACK TRANSACTION n'a pas de BEGIN TRANSACTION correspondante.", 16, 1, et.l1, h, faux)
      retourner
    finsi
    locale point = sisinon(n >= 3, toks[3].u, "")
    si point <> "" et dbg.options["SAVE_" + point] <> nul
      h.note = "retour au point de sauvegarde " + point + " (la transaction reste ouverte)"
    sinon
      dbg.trancount = 0
      h.note = "annulation (ROLLBACK) de toute la transaction : @@TRANCOUNT = 0"
    finsi
  cas kw = "SAVE"
    locale point = sisinon(n >= 3, toks[3].u, "")
    dbg.options["SAVE_" + point] = vrai
    h.note = "point de sauvegarde " + point
  cas kw = "EXEC" ou kw = "EXECUTE"
    DBG_EXEC(dbg, fr, et, entrer, h, 2)
  cas kw = "OPEN" ou kw = "FETCH" ou kw = "CLOSE" ou kw = "DEALLOCATE"
    DBG_CURSEUR(dbg, fr, et, h)
  cas kw = "CREATE"
    DBG_CREATE(dbg, fr, et, h)
  cas kw = "DROP"
    locale k = 3
    si k + 1 <= n et toks[k].u = "IF" et toks[k + 1].u = "EXISTS"
      k += 2
    finsi
    si u2 = "TABLE"
      pour chaque p dans LISTE_NIVEAU0(toks, k, n)
        locale nm = LIRE_NOM(toks, p.d)
        si nm <> nul
          locale cle = majuscule(DERNIER(nm.texte))
          si commencepar(cle, "#")
            si dbg.temps[cle] = nul et k = 3
              DBG_LEVER(dbg, 3701, "Impossible de supprimer la table '" + nm.texte + "', car elle n'existe pas.", 11, 1, et.l1, h, faux)
              retourner
            finsi
            dbg.temps[cle] = nul
            h.note = "table temporaire " + nm.texte + " supprimée"
          sinon
            h.note = "⚠ DROP TABLE " + nm.texte + " (objet permanent : non simulé)"
          finsi
        finsi
      suivant
    sinon
      h.note = DESCRIPTION_INSTRUCTION("DROP " + u2)
    finsi
  cas kw = "TRUNCATE"
    locale nm = LIRE_NOM(toks, 3)
    si nm <> nul
      locale cle = majuscule(DERNIER(nm.texte))
      si dbg.temps[cle] <> nul
        dbg.temps[cle].lignes = 0
      finsi
      h.note = "TRUNCATE " + nm.texte + " : pages désallouées (journalisation minimale)"
    finsi
  cas kw = "WAITFOR"
    locale v = sisinon(n >= 3, EVAL_SQL(dbg, toks, 3, n), nul)
    h.note = "WAITFOR " + u2 + " " + TEXTE_VALEUR(v) + " (attente non simulée)"
    si u2 = "DELAY" et type(v) = "chaine" et #v >= 8
      locale s = nombre(gauche(v, 2)) * 3600 + nombre(souschaine(v, 4, 2)) * 60 + nombre(souschaine(v, 7, 2))
      dbg.volum.ms += s * 1000
    finsi
  cas kw = "USE"
    fr.ctx = copier(fr.ctx)
    fr.ctx.base = NOM_PARTIE(toks[2])
    h.note = "base courante : " + fr.ctx.base
  cas kw = "ALTER"
    h.note = DESCRIPTION_INSTRUCTION("ALTER " + u2)
  autrement
    h.note = DESCRIPTION_INSTRUCTION(kw + sisinon(u2 = "", "", " " + u2))
  fincas
  && avance, sauf si l'instruction a changé de cadre (EXEC détaillé) ou de position (erreur)
  si #dbg.pile = prof_avant et fr.pc = pc_avant et non dbg.fini
    fr.pc = suivant_pc
  finsi
  si kw <> "SELECT" et kw <> "WITH" et kw <> "SET" et kw <> "INSERT" et kw <> "UPDATE" et kw <> "DELETE" et kw <> "MERGE" et kw <> "EXEC" et kw <> "EXECUTE" et kw <> "FETCH"
    dbg.err = 0
  finsi
retourner

procedure DBG_DECLARE(dbg, fr, et, h)
  locale toks = et.toks
  locale n = #toks
  locale notes = {}
  pour chaque p dans LISTE_NIVEAU0(toks, 2, n)
    locale j = toks[p.d]
    si j.k = "V"
      locale k = p.d + 1
      si k <= p.f et toks[k].u = "AS"
        k += 1
      finsi
      si k <= p.f et toks[k].u = "TABLE"
        locale po = k + 1
        locale cd = COLONNES_DEFINIES(toks, po + 1, p.f - 1)
        fr.vars[j.u] = {nom = j.o, type = "TABLE", genre = "table", lignes = 0, colonnes = cd.colonnes, index = cd.index, ligne = et.l1}
        inserer(notes, j.o + " TABLE (" + #clefs(cd.colonnes) + " col.)")
      sinon
        locale typ = TYPE_A(toks, p.d + 1)
        locale eg = 0
        pour m = p.d + 1 a p.f
          si toks[m].o = "=" et eg = 0
            eg = m
          finsi
        suivant
        locale v = nul
        si eg > 0
          v = CONVERTIR(EVAL_SQL(dbg, toks, eg + 1, p.f), typ)
        finsi
        fr.vars[j.u] = {nom = j.o, type = typ, genre = "variable", valeur = v, ligne = et.l1, modifie = dbg.pas}
        inserer(notes, j.o + " " + typ + " = " + SQL_LITTERAL(v))
      finsi
    sinonsi p.d + 1 <= p.f et toks[p.d + 1].u = "CURSOR"
      && DECLARE c CURSOR [LOCAL|GLOBAL…] FOR SELECT …
      locale pf = POS_NIVEAU0(toks, p.d, n, "FOR")
      locale opts = TEXTE_TOKS(toks, p.d + 2, sisinon(pf > 0, pf - 1, p.d + 1))
      dbg.curseurs[j.u] = {nom = j.o, etat = "déclaré", d = pf + 1, f = n, prog = fr.prog, pc = fr.pc, lignes = nul, pos = 0, options = opts, ligne = et.l1}
      inserer(notes, "curseur " + j.o + sisinon(opts = "", " (options par défaut : GLOBAL DYNAMIC — préférer LOCAL FAST_FORWARD)", " " + opts))
      sortir
    finsi
  suivant
  h.note = "DECLARE " + joindre(notes, ", ")
retourner

procedure DBG_SET(dbg, fr, et, h)
  locale toks = et.toks
  locale n = #toks
  si n < 2
    retourner
  finsi
  locale j = toks[2]
  si j.k = "V" et n >= 3
    locale op = toks[3].o
    si op = "=" ou op = "+=" ou op = "-=" ou op = "*=" ou op = "/=" ou op = "%=" ou op = "&=" ou op = "|=" ou op = "^="
      si n >= 4 et toks[4].u = "CURSOR"
        locale pf = POS_NIVEAU0(toks, 4, n, "FOR")
        dbg.curseurs[j.u] = {nom = j.o, etat = "déclaré", d = pf + 1, f = n, prog = fr.prog, pc = fr.pc, lignes = nul, pos = 0, ligne = et.l1}
        h.note = "variable curseur " + j.o
        retourner
      finsi
      locale v = EVAL_SQL(dbg, toks, 4, n)
      si op <> "="
        v = ARITH(DBG_LIRE_VARIABLE(dbg, j.o), v, gauche(op, 1))
      finsi
      DBG_AFFECTER(dbg, j.o, v, et.l1)
      dbg.rowcount = 1
      h.note = j.o + " = " + SQL_LITTERAL(fr.vars[j.u].valeur)
      && sous-requête : estimation
      pour k = 4 a n
        si toks[k].u = "SELECT"
          locale E = DBG_ESTIMER_INSTR(dbg, fr, {toks = SOUS_LISTE(toks, k, n), kw = "SELECT"})
          dbg.derniere = E
          DBG_CUMULER(dbg, E, et)
          sortir
        finsi
      suivant
      retourner
    finsi
  finsi
  && options de session
  locale u = j.u
  faire cas
  cas u = "TRANSACTION"
    dbg.options.ISOLATION = TEXTE_TOKS(toks, 5, n)
    h.note = "niveau d'isolation : " + dbg.options.ISOLATION
  cas u = "ROWCOUNT"
    dbg.options.ROWCOUNT = EVAL_SQL(dbg, toks, 3, n)
    h.note = "SET ROWCOUNT " + TEXTE_VALEUR(dbg.options.ROWCOUNT) + " (obsolète pour les écritures : utiliser TOP)"
  cas u = "IDENTITY_INSERT"
    h.note = "IDENTITY_INSERT " + TEXTE_TOKS(toks, 3, n)
  autrement
    locale val = sisinon(n >= 3, toks[n].u, "")
    pour chaque p dans LISTE_NIVEAU0(toks, 2, sisinon(n >= 3, n - 1, n))
      dbg.options[toks[p.d].u] = val
    suivant
    h.note = "option de session " + TEXTE_TOKS(toks, 2, n)
  fincas
  dbg.rowcount = 0
retourner

fonction DBG_LISTE_SELECT(toks, d, f)
  && éléments de la liste SELECT (après SELECT [DISTINCT] [TOP (n)]) jusqu'au FROM/INTO de niveau 0
  locale k = d + 1
  si k <= f et (toks[k].u = "DISTINCT" ou toks[k].u = "ALL")
    k += 1
  finsi
  si k <= f et toks[k].u = "TOP"
    k += 1
    si k <= f et toks[k].o = "("
      locale dp = 0
      tantque k <= f
        si toks[k].o = "("
          dp += 1
        sinonsi toks[k].o = ")"
          dp -= 1
          si dp = 0
            sortir
          finsi
        finsi
        k += 1
      fintantque
    finsi
    k += 1
    si k <= f et toks[k].u = "PERCENT"
      k += 1
    finsi
    si k + 1 <= f et toks[k].u = "WITH" et toks[k + 1].u = "TIES"
      k += 2
    finsi
  finsi
  locale fin = f
  locale dp = 0
  pour m = k a f
    si toks[m].o = "("
      dp += 1
    sinonsi toks[m].o = ")"
      dp -= 1
    sinonsi dp = 0 et (toks[m].u = "FROM" ou toks[m].u = "INTO" ou toks[m].u = "WHERE" ou toks[m].u = "UNION" ou toks[m].u = "ORDER" ;
                       ou toks[m].u = "GROUP" ou toks[m].u = "OPTION" ou toks[m].u = "EXCEPT" ou toks[m].u = "INTERSECT" ou toks[m].u = "FOR") et toks[m].k = "W"
      fin = m - 1
      sortir
    finsi
  suivant
retourner {elements = LISTE_NIVEAU0(toks, k, fin), fin = fin}

fonction A_COLONNES(toks, d, f)
  && l'expression cite-t-elle des colonnes (mots non réservés, hors fonctions) ?
  locale res = MOTS_RESERVES()
  pour k = d a f
    locale j = toks[k]
    si (j.k = "W" ou j.k = "I") et res[j.u] = nul et (k = f ou toks[k + 1].o <> "(") ;
       et j.u <> "CURRENT_TIMESTAMP" et j.u <> "NULL" et non (k > d et toks[k - 1].u = "AS")
      si non (k > d + 1 et (toks[k - 1].u = "CAST" ou toks[k - 2].u = "CONVERT"))
        retourner vrai
      finsi
    finsi
  suivant
retourner faux

procedure DBG_SELECT(dbg, fr, et, h)
  locale toks = et.toks
  locale n = #toks
  locale E = DBG_ESTIMER_INSTR(dbg, fr, et)
  && WITH … INSERT/UPDATE/DELETE : écriture
  si E <> nul et E.ecrites <> nul et et.kw = "WITH"
    DBG_ECRITURE_EFFETS(dbg, fr, et, E, h)
    retourner
  finsi
  dbg.derniere = E
  DBG_CUMULER(dbg, E, et)
  locale ds = 1
  si et.kw = "WITH"
    ds = POS_NIVEAU0(toks, 1, n, "SELECT")
    si ds = 0
      retourner
    finsi
  finsi
  locale ls = DBG_LISTE_SELECT(toks, ds, n)
  locale a_from = POS_NIVEAU0(toks, ds, n, "FROM") > 0
  && SELECT @v = expr, … : affectation
  si #ls.elements > 0 et toks[ls.elements[1].d].k = "V" et ls.elements[1].d + 1 <= n et ;
     (toks[ls.elements[1].d + 1].o = "=" ou toks[ls.elements[1].d + 1].o = "+=" ou toks[ls.elements[1].d + 1].o = "-=")
    locale lignes = sisinon(a_from, CHAMP_OU(E, "lignes", 1), 1)
    si a_from et lignes < 0.5
      h.note = "aucune ligne estimée : les variables gardent leur valeur (" + RESUME_ESTIMATION(E) + ")"
      dbg.rowcount = 0
      retourner
    finsi
    locale notes = {}
    pour chaque el dans ls.elements
      locale vj = toks[el.d]
      locale op = toks[el.d + 1].o
      locale v = nul
      locale texte = COURT(TEXTE_COMPACT(toks, el.d + 2, el.f), 60)
      locale ut = majuscule(texte)
      locale agregat = commencepar(ut, "COUNT(") ou commencepar(ut, "COUNT_BIG(") ou commencepar(ut, "SUM(") ou commencepar(ut, "MAX(") ;
                       ou commencepar(ut, "MIN(") ou commencepar(ut, "AVG(")
      si a_from et (agregat ou A_COLONNES(toks, el.d + 2, el.f))
        si commencepar(ut, "COUNT(") ou commencepar(ut, "COUNT_BIG(")
          v = SYM(texte, arrondi(sisinon(E.avant_agregat = nul, E.lignes, E.avant_agregat)))
        sinonsi commencepar(ut, "SUM(") ou commencepar(ut, "MAX(") ou commencepar(ut, "MIN(") ou commencepar(ut, "AVG(")
          v = SYM(texte + " sur ≈ " + NB(E.avant_agregat) + " ligne(s)", nul)
        sinon
          v = SYM(texte + sisinon(lignes > 1.5, " (dernière des ≈ " + NB(lignes) + " lignes)", ""), nul)
        finsi
      sinon
        v = EVAL_SQL(dbg, toks, el.d + 2, el.f)
      finsi
      si op <> "="
        v = ARITH(DBG_LIRE_VARIABLE(dbg, vj.o), v, gauche(op, 1))
      finsi
      DBG_AFFECTER(dbg, vj.o, v, et.l1)
      inserer(notes, vj.o + " = " + SQL_LITTERAL(fr.vars[vj.u].valeur))
    suivant
    dbg.rowcount = sisinon(a_from, max(1, arrondi(lignes)), 1)
    h.note = joindre(notes, ", ") + sisinon(a_from, "  · " + RESUME_ESTIMATION(E), "")
    retourner
  finsi
  && SELECT … INTO #t : création
  locale pi = POS_NIVEAU0(toks, ds, n, "INTO")
  si pi > 0 et pi + 1 <= n et toks[pi + 1].k <> "V"
    locale nm = LIRE_NOM(toks, pi + 1)
    locale cols = {}
    pour chaque el dans ls.elements
      locale dernier_ = toks[el.f]
      si dernier_.o <> "*"
        cols[majuscule(NOM_PARTIE(dernier_))] = {nom = NOM_PARTIE(dernier_), largeur = 12}
      finsi
    suivant
    locale lg = sisinon(E = nul, 100, max(0, arrondi(E.lignes)))
    si nm <> nul et commencepar(nm.texte, "#")
      dbg.temps[majuscule(nm.texte)] = {nom = nm.texte, lignes = lg, colonnes = cols, index = 0, cadre = #dbg.pile, ligne = et.l1}
    finsi
    dbg.rowcount = lg
    h.note = "SELECT INTO " + CHAMP_OU(nm, "texte", "?") + " : ≈ " + NB(lg) + " ligne(s), " + #clefs(cols) + " colonne(s) — " + RESUME_ESTIMATION(E)
    retourner
  finsi
  && jeu de résultats renvoyé au client
  si non a_from
    locale vals = {}
    pour chaque el dans ls.elements
      essayer
        locale pa = 0
        pour m = el.d a el.f
          si toks[m].u = "AS" et pa = 0
            pa = m
          finsi
        suivant
        inserer(vals, SQL_LITTERAL(EVAL_SQL(dbg, toks, el.d, sisinon(pa > 0, pa - 1, el.f))))
      capturer err
        inserer(vals, "?")
      finessayer
    suivant
    inserer(dbg.sortie, "l." + et.l1 + " · résultat : " + joindre(vals, " | "))
    dbg.rowcount = 1
    h.note = "résultat (1 ligne) : " + COURT(joindre(vals, " | "), 100)
    retourner
  finsi
  locale lg = sisinon(E = nul, 0, arrondi(E.lignes))
  dbg.rowcount = lg
  inserer(dbg.sortie, "l." + et.l1 + " · jeu de résultats ≈ " + NB(lg) + " ligne(s) × " + CHAMP_OU(E, "ncols", "?") + " colonne(s)")
  h.note = "jeu de résultats · " + RESUME_ESTIMATION(E)
retourner

procedure DBG_ECRITURE(dbg, fr, et, h)
  locale E = DBG_ESTIMER_INSTR(dbg, fr, et)
  DBG_ECRITURE_EFFETS(dbg, fr, et, E, h)
retourner

procedure DBG_ECRITURE_EFFETS(dbg, fr, et, E, h)
  locale toks = et.toks
  locale n = #toks
  dbg.derniere = E
  si E = nul
    h.note = "écriture (estimation impossible)"
    dbg.rowcount = SYM("@@ROWCOUNT", nul)
    retourner
  finsi
  locale kw = sisinon(E.genre = nul, et.kw, E.genre)
  locale lg = max(0, arrondi(sisinon(E.ecrites = nul, E.lignes, E.ecrites)))
  && TOP (n) des traitements par lots : progression d'un pas à l'autre
  locale top = nul
  si (et.kw = "DELETE" ou et.kw = "UPDATE") et n >= 3 et toks[2].u = "TOP"
    locale k = 3
    si toks[k].o = "("
      k += 1
    finsi
    locale tv = EVAL_SQL(dbg, toks, k, k)
    si type(tv) = "nombre"
      top = tv
    finsi
  finsi
  si top <> nul
    locale cle = fr.prog + ":" + fr.pc
    locale deja = sisinon(dbg.cumuls[cle] = nul, 0, dbg.cumuls[cle])
    locale reste = max(0, lg - deja)
    lg = min(top, reste)
    dbg.cumuls[cle] = deja + lg
    h.lot = "lot de " + NB(top) + " : " + NB(deja + lg) + " / " + NB(sisinon(E.ecrites = nul, E.lignes, E.ecrites)) + " traitées"
  finsi
  && effet sur les tables temporaires et variables table
  locale cible = sisinon(E.cible = nul, "", E.cible)
  locale ck = majuscule(DERNIER(cible))
  locale tt = nul
  si commencepar(ck, "#")
    tt = dbg.temps[ck]
  sinonsi commencepar(ck, "@") et fr.vars[ck] <> nul
    tt = fr.vars[ck]
  finsi
  si tt <> nul
    faire cas
    cas kw = "INSERT" ou kw = "MERGE"
      tt.lignes = sisinon(tt.lignes = nul, 0, tt.lignes) + lg
    cas kw = "DELETE"
      si POS_NIVEAU0(toks, 1, n, "WHERE") = 0
        lg = sisinon(tt.lignes = nul, 0, tt.lignes)
      finsi
      tt.lignes = max(0, sisinon(tt.lignes = nul, 0, tt.lignes) - lg)
    fincas
  sinon
    E.ecrites = lg
  finsi
  si top <> nul
    E.ecrites = lg
  finsi
  DBG_CUMULER(dbg, E, et)
  dbg.rowcount = lg
  si kw = "INSERT"
    dbg.identite = sisinon(lg > 0, SYM("identité générée dans " + cible, nul), dbg.identite)
  finsi
  h.note = kw + " " + cible + " : ≈ " + NB(lg) + " ligne(s)" + sisinon(h.lot = nul, "", " (" + h.lot + ")") + ;
           sisinon(dbg.trancount = 0 et tt = nul, " — hors transaction explicite", "") + " · " + RESUME_ESTIMATION(E)
retourner

procedure DBG_CREATE(dbg, fr, et, h)
  locale toks = et.toks
  locale n = #toks
  locale u2 = sisinon(n >= 2, toks[2].u, "")
  si u2 = "TABLE"
    locale nm = LIRE_NOM(toks, 3)
    si nm = nul
      retourner
    finsi
    locale po = nm.fin + 1
    locale cd = {colonnes = {}, index = 0}
    si po <= n et toks[po].o = "("
      cd = COLONNES_DEFINIES(toks, po + 1, n - 1)
    finsi
    si commencepar(nm.texte, "#")
      si dbg.temps[majuscule(nm.texte)] <> nul
        DBG_LEVER(dbg, 2714, "Il existe déjà un objet nommé '" + nm.texte + "' dans la base de données.", 16, 6, et.l1, h, faux)
        retourner
      finsi
      dbg.temps[majuscule(nm.texte)] = {nom = nm.texte, lignes = 0, colonnes = cd.colonnes, index = cd.index, cadre = #dbg.pile, ligne = et.l1}
      h.note = "table temporaire " + nm.texte + " créée (" + #clefs(cd.colonnes) + " colonnes, " + cd.index + " index)"
    sinon
      h.note = "⚠ CREATE TABLE " + nm.texte + " (objet permanent : non simulé)"
    finsi
    retourner
  finsi
  && CREATE [UNIQUE] [CLUSTERED|NONCLUSTERED] INDEX … ON t
  locale po = POS_NIVEAU0(toks, 1, n, "ON")
  si POS_NIVEAU0(toks, 1, n, "INDEX") > 0 et po > 0
    locale nm = LIRE_NOM(toks, po + 1)
    si nm <> nul et dbg.temps[majuscule(nm.texte)] <> nul
      locale t = dbg.temps[majuscule(nm.texte)]
      t.index = sisinon(t.index = nul, 0, t.index) + 1
      h.note = "index créé sur " + nm.texte + " (" + NB(t.lignes) + " lignes triées)"
      retourner
    finsi
  finsi
  h.note = DESCRIPTION_INSTRUCTION("CREATE " + u2)
retourner

procedure DBG_CURSEUR(dbg, fr, et, h)
  locale toks = et.toks
  locale n = #toks
  locale kw = et.kw
  && nom du curseur : dernier mot avant INTO (FETCH) ou après le mot-clé
  locale nomc = ""
  si kw = "FETCH"
    locale pi = POS_NIVEAU0(toks, 1, n, "INTO")
    locale fin = sisinon(pi > 0, pi - 1, n)
    nomc = toks[fin].u
  sinon
    nomc = toks[n].u
    si n >= 3 et toks[2].u = "GLOBAL"
      nomc = toks[3].u
    finsi
  finsi
  locale c = dbg.curseurs[nomc]
  si c = nul
    DBG_LEVER(dbg, 16916, "Un curseur nommé '" + nomc + "' n'existe pas.", 16, 1, et.l1, h, faux)
    retourner
  finsi
  faire cas
  cas kw = "OPEN"
    si c.etat = "ouvert"
      DBG_LEVER(dbg, 16905, "Le curseur est déjà ouvert.", 16, 1, et.l1, h, faux)
      retourner
    finsi
    locale P = dbg.progs[c.prog].P
    locale src = P.etapes[c.pc].toks
    locale E = DBG_ESTIMER_PLAGE(dbg, src, c.d, c.f)
    c.lignes = sisinon(E = nul, 100, max(0, arrondi(E.lignes)))
    c.simule = min(c.lignes, dbg.iter_max)
    c.pos = 0
    c.etat = "ouvert"
    c.vol0 = {lectures = dbg.volum.lectures, ms = dbg.volum.ms}
    dbg.derniere = E
    DBG_CUMULER(dbg, E, et)
    h.note = "OPEN " + c.nom + " : ≈ " + NB(c.lignes) + " ligne(s) à parcourir" + sisinon(c.lignes > c.simule, " (" + c.simule + " simulées, le reste extrapolé)", "") + " · " + RESUME_ESTIMATION(E)
  cas kw = "FETCH"
    si c.etat <> "ouvert"
      DBG_LEVER(dbg, 16917, "Le curseur n'est pas ouvert.", 16, 1, et.l1, h, faux)
      retourner
    finsi
    c.pos += 1
    si c.pos <= c.simule
      dbg.fetch = 0
      locale pi = POS_NIVEAU0(toks, 1, n, "INTO")
      locale noms = {}
      si pi > 0
        pour chaque pp dans LISTE_NIVEAU0(toks, pi + 1, n)
          locale vj = toks[pp.d]
          locale v = SYM(c.nom + " ligne " + c.pos + "/" + NB(c.lignes) + " : " + minuscule(vj.o), nul)
          DBG_AFFECTER(dbg, vj.o, v, et.l1)
          inserer(noms, vj.o)
        suivant
      finsi
      h.note = "FETCH " + c.nom + " → ligne " + c.pos + " / " + NB(c.lignes) + " (@@FETCH_STATUS = 0)"
    sinon
      dbg.fetch = -1
      h.note = "FETCH " + c.nom + " → fin (@@FETCH_STATUS = -1)"
      si c.lignes > c.simule et c.extrapole <> vrai
        && extrapolation : coût moyen d'une itération × itérations restantes
        locale reste = c.lignes - c.simule
        locale dl = (dbg.volum.lectures - c.vol0.lectures) / max(1, c.simule)
        locale dm = (dbg.volum.ms - c.vol0.ms) / max(1, c.simule)
        dbg.volum.ext_lectures += dl * reste
        dbg.volum.ext_ms += dm * reste
        c.extrapole = vrai
        h.note = h.note + " — " + NB(reste) + " itérations extrapolées : ≈ " + NB(dl * reste) + " pages, ≈ " + DUREE_TEXTE(dm * reste / 1000) + ;
                 " (traitement ligne à ligne : envisager une instruction ensembliste)"
      finsi
    finsi
  cas kw = "CLOSE"
    c.etat = "fermé"
    h.note = "CLOSE " + c.nom
  cas kw = "DEALLOCATE"
    dbg.curseurs[nomc] = nul
    h.note = "DEALLOCATE " + c.nom
  fincas
retourner

procedure DBG_RAISERROR(dbg, fr, et, h)
  locale toks = et.toks
  locale n = #toks
  locale d = 2
  locale f = n
  si d <= n et toks[d].o = "("
    d += 1
    locale dp = 0
    pour k = 2 a n
      si toks[k].o = "("
        dp += 1
      sinonsi toks[k].o = ")"
        dp -= 1
        si dp = 0
          f = k - 1
          sortir
        finsi
      finsi
    suivant
  finsi
  locale a = LISTE_NIVEAU0(toks, d, f)
  locale nv = #a
  locale vals = {}
  pour k = 1 a nv
    vals[k] = EVAL_SQL(dbg, toks, a[k].d, a[k].f)
  suivant
  locale msg = sisinon(vals[1] = nul, "", vals[1])
  locale sev = sisinon(type(vals[2]) = "nombre", vals[2], 16)
  locale st = sisinon(type(vals[3]) = "nombre", vals[3], 1)
  locale numero = 50000
  si type(msg) = "nombre"
    numero = msg
    msg = "Message utilisateur " + numero + " (sys.messages)"
  finsi
  && substitution de %s %d %i %u
  locale texte = TEXTE_VALEUR(msg)
  locale k = 4
  locale p = 1
  tantque k <= nv
    locale pos = 0
    pour chaque m dans {"%s", "%d", "%i", "%u", "%I64d", "%x", "%ls"}
      locale q = position(m, texte)
      si q > 0 et (pos = 0 ou q < pos)
        pos = q
        p = #m
      finsi
    suivant
    si pos = 0
      sortir
    finsi
    texte = gauche(texte, pos - 1) + TEXTE_VALEUR(vals[k]) + souschaine(texte, pos + p)
    k += 1
  fintantque
  locale ap = fr.pc
  DBG_LEVER(dbg, numero, texte, sev, st, et.l1, h, "R")
  si sev < 11 et fr.pc = ap
    fr.pc += 1
  finsi
retourner

&&
&& EXEC : procédures, SQL dynamique
&&

procedure DBG_EXEC(dbg, fr, et, entrer, h, k)
  locale toks = et.toks
  locale n = #toks
  locale rc = nul
  && EXEC (@sql) / EXEC ('…' + @x)
  si k <= n et toks[k].o = "("
    locale v = EVAL_SQL(dbg, toks, k, n)
    DBG_DYNAMIQUE(dbg, fr, et, v, {}, entrer, h)
    retourner
  finsi
  && EXEC @rc = proc
  si k + 1 <= n et toks[k].k = "V" et toks[k + 1].o = "="
    rc = toks[k].o
    k += 2
  finsi
  locale nm = LIRE_NOM(toks, k)
  si nm = nul
    && EXEC @nom_proc (nom dans une variable)
    si k <= n et toks[k].k = "V"
      h.note = "EXEC " + toks[k].o + " = " + SQL_LITTERAL(DBG_LIRE_VARIABLE(dbg, toks[k].o)) + " (procédure désignée par une variable)"
    finsi
    retourner
  finsi
  locale proc = DERNIER(nm.texte)
  && arguments
  locale args = {}
  si nm.fin + 1 <= n
    pour chaque p dans LISTE_NIVEAU0(toks, nm.fin + 1, n)
      locale a = {nom = nul, d = p.d, f = p.f, sortie = faux}
      si p.f >= p.d et (toks[p.f].u = "OUTPUT" ou toks[p.f].u = "OUT")
        a.sortie = vrai
        a.f = p.f - 1
      finsi
      si toks[p.d].k = "V" et p.d + 1 <= a.f et toks[p.d + 1].o = "="
        a.nom = toks[p.d].u
        a.d = p.d + 2
      finsi
      inserer(args, a)
    suivant
  finsi
  && sp_executesql @stmt, N'@p type, …', @p = valeur…
  si majuscule(proc) = "SP_EXECUTESQL"
    si #args = 0
      retourner
    finsi
    locale stmt = EVAL_SQL(dbg, toks, args[1].d, args[1].f)
    locale vals = {}
    pour m = 3 a #args
      locale a = args[m]
      si a.nom <> nul
        vals[a.nom] = EVAL_SQL(dbg, toks, a.d, a.f)
        si a.sortie et a.d = a.f et toks[a.d].k = "V"
          vals["→" + a.nom] = toks[a.d].o
        finsi
      finsi
    suivant
    locale decl = sisinon(#args >= 2, EVAL_SQL(dbg, toks, args[2].d, args[2].f), "")
    DBG_DYNAMIQUE(dbg, fr, et, stmt, {valeurs = vals, declaration = decl}, entrer, h)
    retourner
  finsi
  && procédure de l'entrepôt (d'abord : une procédure utilisateur peut porter le préfixe sp_)
  locale r = RQ(nul, "select id, definition, serveur, base, sch, nom, genre from objets where upper(nom) = ? and definition is not null " + ;
                     "and genre in ('PROCEDURE', 'FONCTION') order by case when base = ? then 0 else 1 end limit 1", ;
                {majuscule(proc), CHAMP_OU(fr.ctx, "base", "")})
  && procédure système ou étendue
  si #r = 0 et (commencepar(minuscule(proc), "sp_") ou commencepar(minuscule(proc), "xp_"))
    h.note = "procédure système " + proc + " : " + DESCRIPTION_PROC_SYSTEME(minuscule(proc))
    dbg.rowcount = 0
    retourner
  finsi
  si #r = 0
    h.note = "EXEC " + nm.texte + " : procédure inconnue de l'entrepôt (effet symbolique)"
    pour chaque a dans args
      si a.sortie et a.d = a.f et toks[a.d].k = "V"
        DBG_AFFECTER(dbg, toks[a.d].o, SYM("sortie de " + proc, nul), et.l1)
      finsi
    suivant
    si rc <> nul
      DBG_AFFECTER(dbg, rc, SYM("code retour de " + proc, 0), et.l1)
    finsi
    dbg.rowcount = SYM("@@ROWCOUNT après " + proc, nul)
    retourner
  finsi
  locale o = r[1]
  locale ctx2 = {serveur = o.serveur, base = o.base, sch = o.sch, nom = o.nom, genre = o.genre}
  locale R2 = ANALYSER_TEXTE(nul, o.definition, ctx2)
  && valeurs des paramètres
  locale vals = {}
  locale sorties = {}
  pour m = 1 a #args
    locale a = args[m]
    locale pn = a.nom
    si pn = nul et m <= #R2.params
      pn = majuscule(R2.params[m].nom)
    finsi
    si pn <> nul
      si a.d <= a.f et toks[a.d].u = "DEFAULT"
        && valeur par défaut
      sinon
        vals[pn] = EVAL_SQL(dbg, toks, a.d, a.f)
      finsi
      si a.sortie et a.d = a.f et toks[a.d].k = "V"
        sorties[pn] = toks[a.d].o
      finsi
    finsi
  suivant
  && paramètres obligatoires manquants
  pour chaque p dans R2.params
    si p.defaut = "" et non aclef(vals, majuscule(p.nom))
      DBG_LEVER(dbg, 201, "La procédure '" + o.nom + "' attend le paramètre '" + p.nom + "', qui n'a pas été fourni.", 16, 4, et.l1, h, faux)
      retourner
    finsi
  suivant
  si non entrer
    && appel non suivi : coût du chemin le plus coûteux de la procédure appelée
    locale sc = nul
    essayer
      sc = SCN_PIRE_CHEMIN(R2, ctx2)
    capturer e
    finessayer
    h.note = "EXEC " + nm.texte + " (F11 pour entrer)" + sisinon(sc = nul, "", " · chemin le plus coûteux ≈ " + NB(sc.lectures) + " pages, ≈ " + DUREE_TEXTE(sc.ms / 1000))
    si sc <> nul
      dbg.volum.lectures += sc.lectures
      dbg.volum.ms += sc.ms
    finsi
    pour chaque k2, cible dans sorties
      DBG_AFFECTER(dbg, cible, SYM("sortie " + k2 + " de " + o.nom, nul), et.l1)
    suivant
    si rc <> nul
      DBG_AFFECTER(dbg, rc, SYM("code retour de " + o.nom, 0), et.l1)
    finsi
    dbg.rowcount = SYM("@@ROWCOUNT après " + o.nom, nul)
    retourner
  finsi
  && entrée dans la procédure : nouveau cadre
  locale uid = nul
  si dbg.ui
    uid = DBG_UI_OUVRIR(o.id)
  finsi
  locale prog = DBG_PROGRAMME(dbg, R2, o.nom, uid, o.id, ctx2)
  locale nf = DBG_CADRE_NOUVEAU(dbg, prog, vals)
  nf.sorties = sorties
  nf.retour = rc
  fr.pc += 1
  inserer(dbg.pile, nf)
  h.note = "↘ entrée dans " + o.sch + "." + o.nom + " (" + #R2.params + " paramètre(s))"
retourner

procedure DBG_DYNAMIQUE(dbg, fr, et, texte, liaisons, entrer, h)
  && SQL dynamique : texte construit, analysé, estimé ; F11 l'exécute pas à pas
  si texte = nul
    h.note = "SQL dynamique NULL : rien n'est exécuté (concaténation avec une valeur NULL ?)"
    dbg.rowcount = 0
    retourner
  finsi
  si EST_SYM(texte)
    h.note = "SQL dynamique partiellement symbolique : " + COURT(texte.sym, 160)
    inserer(dbg.sortie, "l." + et.l1 + " · SQL dynamique (symbolique) : " + texte.sym)
    retourner
  finsi
  locale t = chaine(texte)
  inserer(dbg.sortie, "l." + et.l1 + " · SQL dynamique construit :" + car(10) + t)
  locale R2 = ANALYSER_TEXTE(nul, t, fr.ctx)
  si liaisons <> nul et liaisons.declaration <> nul et liaisons.declaration <> ""
    && paramètres de sp_executesql : déclaration N'@p type, …'
    R2.params = {}
    locale tk = JETONS_TEXTE(nul, liaisons.declaration)
    pour chaque p dans LISTE_NIVEAU0(tk, 1, #tk)
      si tk[p.d].k = "V"
        inserer(R2.params, {nom = tk[p.d].o, type = TYPE_A(tk, p.d + 1), defaut = ""})
      finsi
    suivant
  finsi
  locale risque = sisinon(liaisons = nul ou liaisons.valeurs = nul ou #clefs(liaisons.valeurs) = 0, " — sans paramètres : risque d'injection et de cache de plans pollué", "")
  si non entrer
    && estimation de chaque instruction du texte
    locale tot = 0
    locale lec = 0
    pour chaque ins dans sisinon(R2.brutes = nul, {}, R2.brutes)
      locale E = nul
      essayer
        E = ESTIMER_INSTRUCTION({toks = ins.toks, kw = ins.kw}, DBG_VUE_ESTIMATION(dbg), fr.ctx)
      capturer err
      finessayer
      si E <> nul
        tot += DUREE_ESTIMEE(E)
        lec += E.lectures
        si dbg.derniere = nul
          dbg.derniere = E
        finsi
        DBG_CUMULER(dbg, E, et)
      finsi
    suivant
    h.note = "SQL dynamique (" + #R2.instructions + " instruction(s), ≈ " + NB(lec) + " pages, ≈ " + DUREE_TEXTE(tot / 1000) + ") — F11 pour le suivre" + risque
    dbg.rowcount = SYM("@@ROWCOUNT du SQL dynamique", nul)
    retourner
  finsi
  && nouveau cadre : portée propre (le SQL dynamique ne voit pas les variables de l'appelant)
  locale uid = nul
  si dbg.ui
    uid = DBG_UI_OUVRIR_TEXTE("dynamique l." + et.l1 + ".sql", t)
  finsi
  locale prog = DBG_PROGRAMME(dbg, R2, "SQL dynamique (l." + et.l1 + ")", uid, nul, fr.ctx)
  locale vals = {}
  locale sorties = {}
  si liaisons <> nul et liaisons.valeurs <> nul
    pour chaque k, v dans liaisons.valeurs
      si commencepar(k, "→")
        sorties[souschaine(k, 2)] = v
      sinon
        vals[k] = v
      finsi
    suivant
  finsi
  locale nf = DBG_CADRE_NOUVEAU(dbg, prog, vals)
  nf.sorties = sorties
  fr.pc += 1
  inserer(dbg.pile, nf)
  h.note = "↘ SQL dynamique : " + COURT(t, 120) + risque
retourner

fonction DESCRIPTION_PROC_SYSTEME(p)
  faire cas
  cas p = "sp_rename"
    retourner "renommage d'objet (DDL, non simulé)"
  cas p = "sp_getapplock" ou p = "sp_releaseapplock"
    retourner "verrou applicatif (sérialisation des traitements)"
  cas p = "sp_send_dbmail"
    retourner "envoi de courriel par Database Mail (non simulé)"
  cas p = "sp_start_job"
    retourner "démarrage d'un travail SQL Agent (asynchrone)"
  cas p = "sp_refreshview" ou p = "sp_refreshsqlmodule"
    retourner "rafraîchissement des métadonnées"
  cas p = "sp_set_session_context"
    retourner "contexte de session (SESSION_CONTEXT)"
  cas p = "sp_who" ou p = "sp_who2" ou p = "sp_lock"
    retourner "consultation de l'activité (préférer les DMV sys.dm_exec_*)"
  cas p = "sp_recompile"
    retourner "marque l'objet pour recompilation"
  cas p = "xp_cmdshell"
    retourner "commande système (risque de sécurité ; à proscrire)"
  fincas
retourner "non simulée (effet symbolique)"

fonction DESCRIPTION_INSTRUCTION(m)
  && instructions sans effet sur l'état simulé : rôle et conseil
  locale u = majuscule(rogner(m))
  faire cas
  cas commencepar(u, "CREATE VIEW") ou commencepar(u, "CREATE PROC") ou commencepar(u, "CREATE FUNCTION") ou commencepar(u, "CREATE TRIGGER")
    retourner "DDL : création d'un module (non simulée)"
  cas commencepar(u, "CREATE STATISTICS") ou commencepar(u, "UPDATE STATISTICS")
    retourner "statistiques : nouvel histogramme (recompilations à suivre)"
  cas commencepar(u, "CREATE") ou commencepar(u, "ALTER") ou commencepar(u, "DROP")
    retourner "DDL " + m + " (non simulée sur les objets permanents ; verrou de schéma Sch-M pendant l'opération)"
  cas commencepar(u, "GRANT") ou commencepar(u, "REVOKE") ou commencepar(u, "DENY")
    retourner "sécurité : droits (non simulés)"
  cas commencepar(u, "DBCC")
    retourner "DBCC : commande de maintenance ou de diagnostic (non simulée)"
  cas commencepar(u, "BACKUP") ou commencepar(u, "RESTORE")
    retourner "sauvegarde / restauration (non simulée)"
  cas commencepar(u, "BULK")
    retourner "BULK INSERT : chargement massif (journalisation minimale possible en mode BULK_LOGGED / SIMPLE avec TABLOCK)"
  cas commencepar(u, "ENABLE") ou commencepar(u, "DISABLE")
    retourner "activation / désactivation de déclencheur"
  cas commencepar(u, "CHECKPOINT")
    retourner "écriture des pages modifiées sur disque"
  cas commencepar(u, "KILL")
    retourner "arrêt d'une session (non simulé)"
  cas commencepar(u, "RECONFIGURE")
    retourner "application de la configuration du serveur"
  cas commencepar(u, "SEND") ou commencepar(u, "RECEIVE") ou commencepar(u, "BEGIN DIALOG") ou commencepar(u, "END CONVERSATION") ou commencepar(u, "GET CONVERSATION") ou commencepar(u, "MOVE CONVERSATION")
    retourner "Service Broker : messagerie asynchrone (non simulée)"
  cas commencepar(u, "READTEXT") ou commencepar(u, "WRITETEXT") ou commencepar(u, "UPDATETEXT")
    retourner "instruction obsolète sur text/ntext/image : utiliser varchar(max) et .WRITE"
  cas commencepar(u, "SETUSER") ou commencepar(u, "REVERT") ou commencepar(u, "EXECUTE AS")
    retourner "changement de contexte d'exécution"
  cas commencepar(u, "OPEN MASTER KEY") ou commencepar(u, "OPEN SYMMETRIC") ou commencepar(u, "CLOSE SYMMETRIC")
    retourner "chiffrement : ouverture / fermeture de clé"
  cas commencepar(u, "SHUTDOWN")
    retourner "arrêt du serveur (jamais simulé)"
  cas commencepar(u, "GO")
    retourner "séparateur de lots (client)"
  fincas
retourner m + " : sans effet sur l'état simulé"
