&& CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
&& Atlas SQL : modèle visuel d'un script T-SQL (AtlasSQL.AST / AtlasSQL.Parser).
&&
&& Le concepteur visuel (concepteur.prg) travaille sur un modèle unique, tiré du code et
&& capable de le réécrire :
&&
&&     T-SQL  --MV_ANALYSER-->  modèle (arbre de nœuds)  --MV_GENERER-->  T-SQL
&&
&& Le code reste la référence : toute modification faite dans le diagramme ou le panneau de
&& propriétés modifie le modèle, qui est régénéré en T-SQL puis relu. Le diagramme, le
&& pipeline de données et la vue métier sont donc toujours l'image exacte du code.
&&
&& Nœud : {genre, props, comm (commentaires qui le précèdent), l1, l2 (lignes du code),
&&         id, chemin} et, pour les nœuds composés, leurs listes d'enfants :
&&   IF : alors, sinon · CASE : branches {{condition, corps}}, sinon · WHILE, CURSOR,
&&   FOREACH : corps · TRY : essai, capture.
&& Genres : SELECT INSERT UPDATE DELETE MERGE JOURNAL · DECLARE SET OPTION · EXEC ·
&& IF CASE WHILE CURSOR FOREACH · BEGIN_TRAN COMMIT ROLLBACK SAVE · TRY THROW RAISERROR ·
&& PRINT RETURN · SQL (instruction conservée telle quelle).

&&
&& Jetons : texte d'une plage, parenthèses, découpages au niveau 0
&&

fonction MV_MOT_CLE(u)
  globale mv_mots
  si mv_mots = nul
    mv_mots = ENSEMBLE({"IN", "AS", "AND", "OR", "NOT", "EXISTS", "VALUES", "ON", "JOIN", "FROM", "WHERE", "SELECT", ;
      "INTO", "THEN", "ELSE", "WHEN", "APPLY", "USING", "IF", "WHILE", "RETURN", "EXEC", "EXECUTE", "BY", "SET", "TOP", ;
      "CASE", "UNION", "ALL", "OUTPUT", "WITH", "TABLE", "INSERT", "UPDATE", "MERGE", "DELETE", "PROCEDURE", "PROC", ;
      "FUNCTION", "RETURNS", "BETWEEN", "LIKE", "IS", "OPTION", "HAVING", "OVER", "CURSOR", "FOR", "PRINT", "THROW", ;
      "DISTINCT", "EXCEPT", "INTERSECT", "OUTER", "CROSS", "INNER", "FULL", "DEFAULT", "NULL"})
  finsi
retourner mv_mots[u] <> nul

fonction MV_ESPACE(a, b)
  && faut-il un espace entre les jetons a et b ?
  locale bo = b.o
  si bo = "," ou bo = ";" ou bo = ")" ou bo = "." ou bo = "::"
    retourner faux
  finsi
  si a.o = "(" ou a.o = "." ou a.o = "::" ou a.o = "$"
    retourner faux
  finsi
  si bo = "(" et (a.k = "W" ou a.k = "I") et non MV_MOT_CLE(a.u)
    retourner faux
  finsi
retourner vrai

fonction MV_UNAIRE(a, avant)
  && signe d'un nombre (« - 3 » → « -3 ») : après un opérateur, une parenthèse, une virgule ou un mot-clé
  si a.o <> "-" et a.o <> "+"
    retourner faux
  finsi
  si avant = nul
    retourner vrai
  finsi
  si avant.k = "P"
    retourner avant.o <> ")"
  finsi
retourner avant.k = "W" et MV_MOT_CLE(avant.u)

fonction MV_TXT(toks, d, f)
  && texte d'une plage de jetons, espacé comme on l'écrit
  locale morceaux = {}
  locale prec = nul, prec2 = nul
  pour i = d a min(f, #toks)
    locale j = toks[i]
    si prec <> nul et MV_ESPACE(prec, j) et non MV_UNAIRE(prec, prec2)
      inserer(morceaux, " ")
    finsi
    inserer(morceaux, j.o)
    prec2 = prec
    prec = j
  suivant
retourner joindre(morceaux, "")

fonction MV_FERMANTE(toks, i, f)
  && position de la parenthèse fermante associée à celle de i
  locale dp = 0
  pour k = i a f
    si toks[k].o = "("
      dp += 1
    sinonsi toks[k].o = ")"
      dp -= 1
      si dp = 0
        retourner k
      finsi
    finsi
  suivant
retourner f

fonction MV_NIVEAUX(toks, d, f)
  && niveau de chaque jeton : 0 hors parenthèses et hors CASE … END
  locale niv = {}
  locale dp = 0, cd = 0
  pour i = d a f
    locale j = toks[i]
    si j.o = ")"
      dp = max(0, dp - 1)
    finsi
    si j.k = "W" et j.u = "END" et cd > 0 et dp = 0
      cd -= 1
      niv[i] = dp + cd + 1
    sinon
      niv[i] = dp + cd
    finsi
    si j.o = "("
      dp += 1
    finsi
    si j.k = "W" et j.u = "CASE" et dp = 0
      cd += 1
    finsi
  suivant
retourner niv

fonction MV_CHERCHER0(toks, d, f, mot)
  && premier jeton « mot » au niveau 0 entre d et f (0 si absent)
  locale niv = MV_NIVEAUX(toks, d, f)
  pour i = d a f
    si niv[i] = 0 et toks[i].u = mot et (toks[i].k = "W" ou toks[i].k = "P")
      retourner i
    finsi
  suivant
retourner 0

fonction MV_VIRGULES(toks, d, f)
  && éléments séparés par des virgules au niveau 0
  locale r = {}
  si d > f
    retourner r
  finsi
  locale niv = MV_NIVEAUX(toks, d, f)
  locale debut = d
  pour i = d a f
    si niv[i] = 0 et toks[i].o = ","
      si i > debut
        inserer(r, MV_TXT(toks, debut, i - 1))
      finsi
      debut = i + 1
    finsi
  suivant
  si debut <= f
    inserer(r, MV_TXT(toks, debut, f))
  finsi
retourner r

fonction MV_CONJONCTIONS(toks, d, f)
  && conditions reliées par AND au niveau 0 (le AND d'un BETWEEN reste dans sa condition)
  locale r = {}
  si d > f
    retourner r
  finsi
  locale niv = MV_NIVEAUX(toks, d, f)
  locale debut = d
  locale entre = faux
  pour i = d a f
    si niv[i] = 0 et toks[i].k = "W"
      si toks[i].u = "BETWEEN"
        entre = vrai
      sinonsi toks[i].u = "AND"
        si entre
          entre = faux
        sinon
          si i > debut
            inserer(r, MV_TXT(toks, debut, i - 1))
          finsi
          debut = i + 1
        finsi
      finsi
    finsi
  suivant
  si debut <= f
    inserer(r, MV_TXT(toks, debut, f))
  finsi
retourner r

fonction MV_CLAUSES(toks, d, f, mots, dernier)
  && découpe d..f en clauses commençant par l'un des mots (niveau 0) ; GROUP / ORDER
  && exigent BY ; un mot de « dernier » (UNION…) termine le découpage : tout le reste
  && lui appartient. Renvoie {{mot, d, f}} ; la première clause a le mot "".
  locale r = {}
  locale cour = {mot = "", d = d, f = f}
  inserer(r, cour)
  si d > f
    cour.f = d - 1
    retourner r
  finsi
  locale niv = MV_NIVEAUX(toks, d, f)
  pour i = d a f
    locale j = toks[i]
    si niv[i] = 0 et j.k = "W" et mots[j.u] <> nul
      locale ok = vrai
      si (j.u = "GROUP" ou j.u = "ORDER") et (i = f ou toks[i + 1].u <> "BY")
        ok = faux
      finsi
      si j.u = "FOR" et (i = f ou (toks[i + 1].u <> "XML" et toks[i + 1].u <> "JSON" et toks[i + 1].u <> "BROWSE"))
        ok = faux
      finsi
      si ok
        cour.f = i - 1
        cour = {mot = j.u, d = i, f = f}
        inserer(r, cour)
        si dernier[j.u] <> nul
          retourner r
        finsi
      finsi
    finsi
  suivant
retourner r

fonction MV_TOP(toks, i, f)
  && TOP n | TOP (n) [PERCENT] [WITH TIES] à partir de i (jeton TOP) : {texte, fin}
  locale t0 = i + 1
  locale t1 = t0
  si t0 <= f et toks[t0].o = "("
    t1 = MV_FERMANTE(toks, t0, f)
  finsi
  tantque t1 + 1 <= f et (toks[t1 + 1].u = "PERCENT" ou (toks[t1 + 1].u = "WITH" et t1 + 2 <= f et toks[t1 + 2].u = "TIES"))
    t1 += sisinon(toks[t1 + 1].u = "WITH", 2, 1)
  fintantque
retourner {texte = MV_TXT(toks, t0, t1), fin = t1}

&&
&& Requêtes : SELECT, FROM et jointures, INSERT, UPDATE, DELETE, MERGE, CTE
&&

fonction MV_SELECT_VIDE()
retourner {distinct = faux, top = "", colonnes = {}, into = "", from = "", jointures = {}, where = {}, groupby = {}, ;
           having = "", orderby = {}, suite = "", cte = ""}

fonction MV_SELECT(toks, d, f)
  && toks[d] = SELECT
  locale q = MV_SELECT_VIDE()
  locale i = d + 1
  si i <= f et toks[i].u = "ALL"
    i += 1
  finsi
  si i <= f et toks[i].u = "DISTINCT"
    q.distinct = vrai
    i += 1
  finsi
  si i <= f et toks[i].u = "TOP"
    locale tp = MV_TOP(toks, i, f)
    q.top = tp.texte
    i = tp.fin + 1
  finsi
  locale cl = MV_CLAUSES(toks, i, f, ENSEMBLE({"INTO", "FROM", "WHERE", "GROUP", "HAVING", "ORDER", "UNION", "EXCEPT", ;
                                              "INTERSECT", "OPTION", "FOR"}), ENSEMBLE({"UNION", "EXCEPT", "INTERSECT"}))
  pour chaque c dans cl
    faire cas
    cas c.mot = ""
      q.colonnes = MV_VIRGULES(toks, c.d, c.f)
    cas c.mot = "INTO"
      q.into = MV_TXT(toks, c.d + 1, c.f)
    cas c.mot = "FROM"
      MV_FROM(toks, c.d + 1, c.f, q)
    cas c.mot = "WHERE"
      q.where = MV_CONJONCTIONS(toks, c.d + 1, c.f)
    cas c.mot = "GROUP"
      q.groupby = MV_VIRGULES(toks, c.d + 2, c.f)
    cas c.mot = "HAVING"
      q.having = MV_TXT(toks, c.d + 1, c.f)
    cas c.mot = "ORDER"
      q.orderby = MV_VIRGULES(toks, c.d + 2, c.f)
    autrement
      q.suite = rogner(q.suite + " " + MV_TXT(toks, c.d, c.f))
    fincas
  suivant
retourner q

fonction MV_TYPE_JOINTURE(t)
  && LEFT OUTER JOIN → LEFT JOIN, JOIN → INNER JOIN
  t = remplacertexte(majuscule(t), " OUTER JOIN", " JOIN")
  si t = "JOIN"
    t = "INNER JOIN"
  finsi
retourner t

procedure MV_FROM(toks, d, f, q)
  && première source, puis jointures {type, source, condition}
  q.from = ""
  q.jointures = {}
  si d > f
    retourner
  finsi
  locale niv = MV_NIVEAUX(toks, d, f)
  locale mods = ENSEMBLE({"INNER", "LEFT", "RIGHT", "FULL", "OUTER", "CROSS", "HASH", "LOOP", "MERGE", "REMOTE"})
  locale js = {}
  pour i = d a f
    si niv[i] = 0 et toks[i].k = "W" et (toks[i].u = "JOIN" ou toks[i].u = "APPLY")
      locale s = i
      tantque s - 1 >= d et niv[s - 1] = 0 et mods[toks[s - 1].u] <> nul
        s -= 1
      fintantque
      inserer(js, {debut = s, mot = i})
    finsi
  suivant
  si #js = 0
    q.from = MV_TXT(toks, d, f)
    retourner
  finsi
  q.from = MV_TXT(toks, d, js[1].debut - 1)
  pour k = 1 a #js
    locale jd = js[k].mot + 1
    locale jf = sisinon(k < #js, js[k + 1].debut - 1, f)
    locale typ = MV_TYPE_JOINTURE(MV_TXT(toks, js[k].debut, js[k].mot))
    locale pon = 0
    pour i = jd a jf
      si niv[i] = 0 et toks[i].u = "ON" et toks[i].k = "W"
        pon = i
        sortir
      finsi
    suivant
    si pon > 0
      inserer(q.jointures, {type = typ, source = MV_TXT(toks, jd, pon - 1), condition = MV_TXT(toks, pon + 1, jf)})
    sinon
      inserer(q.jointures, {type = typ, source = MV_TXT(toks, jd, jf), condition = ""})
    finsi
  suivant
retourner

fonction MV_UPDATE(toks, d, f)
  locale q = MV_SELECT_VIDE()
  q.cible = ""
  q.affectations = {}
  q.output = ""
  locale i = d + 1
  si i <= f et toks[i].u = "TOP"
    locale tp = MV_TOP(toks, i, f)
    q.top = tp.texte
    i = tp.fin + 1
  finsi
  locale ps = MV_CHERCHER0(toks, i, f, "SET")
  si ps = 0
    erreur "UPDATE sans SET"
  finsi
  q.cible = MV_TXT(toks, i, ps - 1)
  locale cl = MV_CLAUSES(toks, ps + 1, f, ENSEMBLE({"OUTPUT", "FROM", "WHERE", "OPTION"}), ENSEMBLE({"OPTION"}))
  pour chaque c dans cl
    faire cas
    cas c.mot = ""
      q.affectations = MV_VIRGULES(toks, c.d, c.f)
    cas c.mot = "OUTPUT"
      q.output = MV_TXT(toks, c.d + 1, c.f)
    cas c.mot = "FROM"
      MV_FROM(toks, c.d + 1, c.f, q)
    cas c.mot = "WHERE"
      q.where = MV_CONJONCTIONS(toks, c.d + 1, c.f)
    autrement
      q.suite = MV_TXT(toks, c.d, c.f)
    fincas
  suivant
retourner q

fonction MV_DELETE(toks, d, f)
  locale q = MV_SELECT_VIDE()
  q.cible = ""
  q.output = ""
  locale i = d + 1
  si i <= f et toks[i].u = "TOP"
    locale tp = MV_TOP(toks, i, f)
    q.top = tp.texte
    i = tp.fin + 1
  finsi
  si i <= f et toks[i].u = "FROM"
    i += 1
  finsi
  locale cl = MV_CLAUSES(toks, i, f, ENSEMBLE({"OUTPUT", "FROM", "WHERE", "OPTION"}), ENSEMBLE({"OPTION"}))
  pour chaque c dans cl
    faire cas
    cas c.mot = ""
      q.cible = MV_TXT(toks, c.d, c.f)
    cas c.mot = "OUTPUT"
      q.output = MV_TXT(toks, c.d + 1, c.f)
    cas c.mot = "FROM"
      MV_FROM(toks, c.d + 1, c.f, q)
    cas c.mot = "WHERE"
      q.where = MV_CONJONCTIONS(toks, c.d + 1, c.f)
    autrement
      q.suite = MV_TXT(toks, c.d, c.f)
    fincas
  suivant
retourner q

fonction MV_INSERT(toks, d, f)
  locale q = {cible = "", colonnes = "", output = "", mode = "VALUES", select = nul, valeurs = "", top = "", cte = ""}
  locale i = d + 1
  si i <= f et toks[i].u = "TOP"
    locale tp = MV_TOP(toks, i, f)
    q.top = tp.texte
    i = tp.fin + 1
  finsi
  si i <= f et toks[i].u = "INTO"
    i += 1
  finsi
  && cible : jusqu'à « ( », OUTPUT, SELECT, VALUES, EXEC, DEFAULT (WITH (TABLOCK) compris)
  locale c0 = i
  locale fins = ENSEMBLE({"OUTPUT", "SELECT", "VALUES", "EXEC", "EXECUTE", "DEFAULT"})
  tantque i <= f
    locale j = toks[i]
    si j.u = "WITH" et i < f et toks[i + 1].o = "("
      i = MV_FERMANTE(toks, i + 1, f) + 1
      boucler
    finsi
    si j.o = "(" ou (j.k = "W" et fins[j.u] <> nul)
      sortir
    finsi
    i += 1
  fintantque
  q.cible = MV_TXT(toks, c0, i - 1)
  si i <= f et toks[i].o = "("
    locale fe = MV_FERMANTE(toks, i, f)
    && « INSERT INTO t (SELECT …) » : la parenthèse entoure la source, pas les colonnes
    si i + 1 <= f et toks[i + 1].u <> "SELECT"
      q.colonnes = joindre(MV_VIRGULES(toks, i + 1, fe - 1), ", ")
      i = fe + 1
    finsi
  finsi
  si i <= f et toks[i].u = "OUTPUT"
    locale o0 = i + 1
    tantque i <= f et non (toks[i].k = "W" et (toks[i].u = "SELECT" ou toks[i].u = "VALUES" ou toks[i].u = "EXEC" ;
                                               ou toks[i].u = "EXECUTE" ou toks[i].u = "DEFAULT"))
      i += 1
    fintantque
    q.output = MV_TXT(toks, o0, i - 1)
  finsi
  si i > f
    retourner q
  finsi
  locale u = toks[i].u
  faire cas
  cas u = "SELECT"
    q.mode = "SELECT"
    q.select = MV_SELECT(toks, i, f)
  cas u = "VALUES"
    q.mode = "VALUES"
    q.valeurs = MV_TXT(toks, i + 1, f)
  cas u = "EXEC" ou u = "EXECUTE"
    q.mode = "EXEC"
    q.valeurs = MV_TXT(toks, i, f)
  cas u = "DEFAULT"
    q.mode = "DEFAULT"
  autrement
    q.mode = "TEXTE"
    q.valeurs = MV_TXT(toks, i, f)
  fincas
retourner q

fonction MV_MERGE(toks, d, f)
  locale q = {cible = "", source = "", condition = "", clauses = {}, output = "", suite = "", top = "", cte = ""}
  locale i = d + 1
  si i <= f et toks[i].u = "TOP"
    locale tp = MV_TOP(toks, i, f)
    q.top = tp.texte
    i = tp.fin + 1
  finsi
  si i <= f et toks[i].u = "INTO"
    i += 1
  finsi
  locale pu = MV_CHERCHER0(toks, i, f, "USING")
  locale po = MV_CHERCHER0(toks, max(i, pu), f, "ON")
  si pu = 0 ou po = 0
    erreur "MERGE incomplet"
  finsi
  q.cible = MV_TXT(toks, i, pu - 1)
  q.source = MV_TXT(toks, pu + 1, po - 1)
  locale niv = MV_NIVEAUX(toks, po + 1, f)
  locale debut = po + 1
  locale cour = "condition"
  pour k = po + 1 a f
    locale j = toks[k]
    si niv[k] = 0 et j.k = "W" et (j.u = "WHEN" ou j.u = "OUTPUT" ou j.u = "OPTION")
      MV_MERGE_RANGER(q, cour, MV_TXT(toks, debut, k - 1))
      cour = j.u
      debut = sisinon(j.u = "WHEN", k, k + 1)
    finsi
  suivant
  MV_MERGE_RANGER(q, cour, MV_TXT(toks, debut, f))
retourner q

procedure MV_MERGE_RANGER(q, cour, t)
  faire cas
  cas cour = "condition"
    q.condition = t
  cas cour = "WHEN"
    inserer(q.clauses, t)
  cas cour = "OUTPUT"
    q.output = t
  autrement
    q.suite = "OPTION " + t
  fincas
retourner

fonction MV_EST_JOURNAL(cible)
  && table de journalisation : LOG, JOURNAL, TRACE, AUDIT dans le nom
  locale u = majuscule(DERNIER(remplacertexte(remplacertexte(sisinon(cible = nul, "", cible), "[", ""), "]", "")))
  si position(" ", u) > 0
    u = gauche(u, position(" ", u) - 1)
  finsi
retourner u = "LOG" ou commencepar(u, "LOG_") ou finitpar(u, "_LOG") ou contient(u, "JOURNAL") ou contient(u, "TRACE") ou contient(u, "AUDIT")

&&
&& Instructions simples → nœuds
&&

fonction MV_NOEUD(ins)
  locale nd = {genre = "SQL", props = {texte = ""}, comm = sisinon(ins.comm = nul, {}, ins.comm), l1 = ins.l1, l2 = ins.l2}
  locale toks = ins.toks
  locale n = #toks
  si n = 0
    retourner nd
  finsi
  nd.props.texte = MV_TXT(toks, 1, n)
  essayer
    MV_NOEUD_DETAIL(nd, ins, toks, n)
  capturer e
    && instruction non reconnue : conservée telle quelle
    nd.genre = "SQL"
    nd.props = {texte = MV_TXT(toks, 1, n)}
  finessayer
  si nd.genre = "SQL" et (ins.entete ou toks[1].u = "GO")
    nd.props.sanspv = vrai
  finsi
retourner nd

procedure MV_NOEUD_DETAIL(nd, ins, toks, n)
  locale kw = ins.kw
  locale u2 = sisinon(n >= 2, toks[2].u, "")
  faire cas
  cas ins.entete
    nd.genre = "SQL"
  cas kw = "SELECT"
    nd.genre = "SELECT"
    nd.props = MV_SELECT(toks, 1, n)
  cas kw = "WITH"
    locale pp = 0
    locale niv = MV_NIVEAUX(toks, 1, n)
    pour i = 2 a n
      si niv[i] = 0 et toks[i].k = "W" et (toks[i].u = "SELECT" ou toks[i].u = "INSERT" ou toks[i].u = "UPDATE" ;
                                          ou toks[i].u = "DELETE" ou toks[i].u = "MERGE")
        pp = i
        sortir
      finsi
    suivant
    si pp = 0
      erreur "WITH sans instruction principale"
    finsi
    MV_REQUETE(nd, toks, pp, n)
    nd.props.cte = MV_TXT(toks, 1, pp - 1)
  cas kw = "INSERT" ou kw = "UPDATE" ou kw = "DELETE" ou kw = "MERGE"
    MV_REQUETE(nd, toks, 1, n)
  cas kw = "DECLARE"
    locale pc = MV_CHERCHER0(toks, 2, n, "CURSOR")
    si pc > 0
      locale pf = MV_CHERCHER0(toks, pc + 1, n, "FOR")
      si pf = 0
        erreur "curseur sans FOR"
      finsi
      nd.genre = "DECLARE_CURSOR"
      nd.props = {curseur = toks[2].o, options = MV_TXT(toks, pc + 1, pf - 1), requete = MV_TXT(toks, pf + 1, n), q = nul}
      si pf + 1 <= n et toks[pf + 1].u = "SELECT"
        nd.props.q = MV_SELECT(toks, pf + 1, n)
      finsi
    sinon
      nd.genre = "DECLARE"
      nd.props = {variables = MV_VIRGULES(toks, 2, n)}
    finsi
  cas kw = "SET"
    si n >= 3 et toks[2].k = "V" et (toks[3].o = "=" ou toks[3].o = "+=" ou toks[3].o = "-=" ou toks[3].o = "*=" ou toks[3].o = "/=")
      nd.genre = "SET"
      nd.props = {variable = toks[2].o, operateur = toks[3].o, valeur = MV_TXT(toks, 4, n)}
    sinon
      nd.genre = "OPTION"
      nd.props = {texte = MV_TXT(toks, 2, n)}
    finsi
  cas kw = "EXEC" ou kw = "EXECUTE"
    si n >= 2 et toks[2].o <> "("
      locale i = 2
      locale ret = ""
      si n >= 3 et toks[2].k = "V" et toks[3].o = "="
        ret = toks[2].o
        i = 4
      finsi
      locale nm = LIRE_NOM(toks, i)
      si nm <> nul
        nd.genre = "EXEC"
        nd.props = {retour = ret, procedure = MV_TXT(toks, i, nm.fin), arguments = MV_TXT(toks, nm.fin + 1, n)}
      finsi
    finsi
  cas kw = "BEGIN" et (u2 = "TRAN" ou u2 = "TRANSACTION" ou u2 = "DISTRIBUTED")
    locale i = 2
    locale dist = u2 = "DISTRIBUTED"
    si dist
      i = 3
    finsi
    nd.genre = "BEGIN_TRAN"
    nd.props = {nom = MV_TXT(toks, i + 1, n), distribuee = dist}
  cas kw = "COMMIT" ou kw = "ROLLBACK" ou kw = "SAVE"
    nd.genre = kw
    locale i = 2
    si i <= n et (toks[i].u = "TRAN" ou toks[i].u = "TRANSACTION" ou toks[i].u = "WORK")
      i += 1
    finsi
    nd.props = {nom = MV_TXT(toks, i, n)}
  cas kw = "THROW"
    locale a = MV_VIRGULES(toks, 2, n)
    nd.genre = "THROW"
    nd.props = {numero = sisinon(#a >= 1, a[1], ""), message = sisinon(#a >= 2, a[2], ""), etat = sisinon(#a >= 3, a[3], "")}
  cas kw = "RAISERROR"
    si u2 = "("
      locale fe = MV_FERMANTE(toks, 2, n)
      nd.genre = "RAISERROR"
      nd.props = {arguments = MV_TXT(toks, 3, fe - 1), options = sisinon(fe + 2 <= n et toks[fe + 1].u = "WITH", MV_TXT(toks, fe + 2, n), "")}
    finsi
  cas kw = "PRINT"
    nd.genre = "PRINT"
    nd.props = {message = MV_TXT(toks, 2, n)}
  cas kw = "RETURN"
    nd.genre = "RETURN"
    nd.props = {valeur = MV_TXT(toks, 2, n)}
  cas kw = "OPEN" ou kw = "CLOSE" ou kw = "DEALLOCATE"
    locale i = 2
    si i <= n et toks[i].u = "GLOBAL"
      i += 1
    finsi
    nd.genre = kw
    nd.props = {curseur = MV_TXT(toks, i, n)}
  cas kw = "FETCH"
    locale pi = MV_CHERCHER0(toks, 2, n, "INTO")
    locale fc = sisinon(pi > 0, pi - 1, n)
    locale pfr = MV_CHERCHER0(toks, 2, fc, "FROM")
    nd.genre = "FETCH"
    nd.props = {curseur = toks[fc].o, direction = sisinon(pfr > 2, MV_TXT(toks, 2, pfr - 1), "NEXT"), ;
                variables = sisinon(pi > 0, MV_TXT(toks, pi + 1, n), "")}
  fincas
retourner

procedure MV_REQUETE(nd, toks, d, n)
  locale u = toks[d].u
  faire cas
  cas u = "SELECT"
    nd.genre = "SELECT"
    nd.props = MV_SELECT(toks, d, n)
  cas u = "INSERT"
    nd.props = MV_INSERT(toks, d, n)
    nd.genre = sisinon(MV_EST_JOURNAL(nd.props.cible), "JOURNAL", "INSERT")
  cas u = "UPDATE"
    nd.genre = "UPDATE"
    nd.props = MV_UPDATE(toks, d, n)
  cas u = "DELETE"
    nd.genre = "DELETE"
    nd.props = MV_DELETE(toks, d, n)
  cas u = "MERGE"
    nd.genre = "MERGE"
    nd.props = MV_MERGE(toks, d, n)
  fincas
  si nd.props.cte = nul
    nd.props.cte = ""
  finsi
retourner

&&
&& En-tête : CREATE [OR ALTER] PROCEDURE | FUNCTION | TRIGGER | VIEW
&&

fonction MV_ENTETE(ins)
  locale toks = ins.toks
  locale n = #toks
  locale e = {genre = "", ordre = "", nom = "", params = {}, options = "", brut = MV_TXT(toks, 1, n), bloc = faux}
  locale m = 2
  e.ordre = toks[1].u
  si m + 1 <= n et toks[m].u = "OR"
    e.ordre = e.ordre + " OR " + toks[m + 1].u
    m += 2
  finsi
  locale g = toks[m].u
  e.genre = sisinon(g = "PROC", "PROCEDURE", g)
  locale nm = LIRE_NOM(toks, m + 1)
  si nm = nul
    retourner e
  finsi
  e.nom = MV_TXT(toks, m + 1, nm.fin)
  locale i = nm.fin + 1
  && fin des paramètres : WITH, FOR REPLICATION ou le AS final (ou RETURNS d'une fonction)
  locale fin = n
  si toks[n].u = "AS"
    fin = n - 1
  finsi
  locale pw = MV_CHERCHER0(toks, i, fin, "WITH")
  locale pr = MV_CHERCHER0(toks, i, fin, "RETURNS")
  locale pfor = MV_CHERCHER0(toks, i, fin, "FOR")
  locale fp = fin
  pour chaque x dans {pw, pr, pfor}
    si x > 0 et x - 1 < fp
      fp = x - 1
    finsi
  suivant
  si e.genre = "PROCEDURE" ou e.genre = "FUNCTION"
    locale d = i, f = fp
    si d <= f et toks[d].o = "(" et MV_FERMANTE(toks, d, f) = f
      d += 1
      f -= 1
    finsi
    pour chaque t dans MV_VIRGULES(toks, d, f)
      inserer(e.params, MV_PARAM(t))
    suivant
  finsi
  si pw > 0
    e.options = MV_TXT(toks, pw + 1, fin)
  finsi
retourner e

fonction MV_PARAM(t)
  && « @p [AS] type [= défaut] [OUTPUT|OUT] [READONLY] » → {nom, type, defaut, sortie, lecture}
  locale p = {nom = "", type = "", defaut = "", sortie = faux, lecture = faux}
  locale morceaux = decouper(rogner(t), " ")
  locale reste = {}
  pour chaque mo dans morceaux
    si mo <> ""
      inserer(reste, mo)
    finsi
  suivant
  si #reste = 0
    retourner p
  finsi
  p.nom = reste[1]
  locale etape = "type"
  locale ty = {}, df = {}
  pour k = 2 a #reste
    locale m = reste[k]
    locale um = majuscule(m)
    faire cas
    cas um = "AS" et k = 2
    cas um = "OUTPUT" ou um = "OUT"
      p.sortie = vrai
    cas um = "READONLY"
      p.lecture = vrai
    cas m = "=" et etape = "type"
      etape = "defaut"
    cas etape = "type"
      inserer(ty, m)
    autrement
      inserer(df, m)
    fincas
  suivant
  p.type = joindre(ty, " ")
  p.defaut = joindre(df, " ")
retourner p

fonction MV_PARAM_TEXTE(p)
retourner p.nom + " " + p.type + sisinon(p.defaut <> "", " = " + p.defaut, "") + sisinon(p.sortie, " OUTPUT", "") + sisinon(p.lecture, " READONLY", "")

&&
&& Structure : blocs, conditions, boucles, TRY / CATCH, curseurs
&&

fonction MV_FIN_BLOC(ins, fin)
  && l'instruction ferme-t-elle le bloc attendu ? fin : "END", "END TRY", "END CATCH"
  si ins.kw <> "END"
    retourner faux
  finsi
  locale u2 = sisinon(#ins.toks >= 2, ins.toks[2].u, "")
  faire cas
  cas fin = "END TRY"
    retourner u2 = "TRY"
  cas fin = "END CATCH"
    retourner u2 = "CATCH"
  fincas
retourner u2 <> "TRY" et u2 <> "CATCH"

fonction MV_LIRE_LISTE(P, fin)
  locale liste = {}
  tantque P.i <= P.n
    locale ins = P.ins[P.i]
    si ins.kw = "END" et fin <> nul
      && fin du bloc attendu (ou END mal apparié : on referme quand même)
      P.dernier = ins.l2
      P.i += 1
      MV_CURSEURS(liste)
      retourner liste
    finsi
    locale x = MV_LIRE(P)
    si x.genre = "BLOC"
      pour chaque y dans x.corps
        inserer(liste, y)
      suivant
    sinon
      inserer(liste, x)
    finsi
  fintantque
  MV_CURSEURS(liste)
retourner liste

fonction MV_CORPS(P)
  && corps d'un IF, d'un ELSE, d'un WHILE : une instruction ou un bloc BEGIN … END
  si P.i > P.n
    retourner {}
  finsi
  locale x = MV_LIRE(P)
  si x.genre = "BLOC"
    retourner x.corps
  finsi
retourner {x}

fonction MV_LIRE(P)
  locale ins = P.ins[P.i]
  locale toks = ins.toks
  locale kw = ins.kw
  locale u2 = sisinon(#toks >= 2, toks[2].u, "")
  locale comm = sisinon(ins.comm = nul, {}, ins.comm)
  P.dernier = ins.l2
  faire cas
  cas kw = "BEGIN" et #toks = 1
    P.i += 1
    locale corps = MV_LIRE_LISTE(P, "END")
    retourner {genre = "BLOC", corps = corps, comm = comm, l1 = ins.l1, l2 = P.dernier}
  cas kw = "BEGIN" et u2 = "TRY" et #toks = 2
    P.i += 1
    locale essai = MV_LIRE_LISTE(P, "END TRY")
    locale capture = {}
    si P.i <= P.n et P.ins[P.i].kw = "BEGIN" et #P.ins[P.i].toks >= 2 et P.ins[P.i].toks[2].u = "CATCH"
      P.i += 1
      capture = MV_LIRE_LISTE(P, "END CATCH")
    finsi
    retourner {genre = "TRY", props = {}, essai = essai, capture = capture, comm = comm, l1 = ins.l1, l2 = P.dernier}
  cas kw = "IF" et #toks >= 2
    P.i += 1
    locale nd = {genre = "IF", props = {condition = MV_TXT(toks, 2, #toks)}, alors = MV_CORPS(P), sinon = {}, comm = comm, l1 = ins.l1}
    si P.i <= P.n et P.ins[P.i].kw = "ELSE" et #P.ins[P.i].toks = 1
      P.i += 1
      nd.sinon = MV_CORPS(P)
    finsi
    nd.l2 = P.dernier
    retourner MV_CHAINE_CASE(nd)
  cas kw = "WHILE" et #toks >= 2
    P.i += 1
    locale nd = {genre = "WHILE", props = {condition = MV_TXT(toks, 2, #toks)}, corps = MV_CORPS(P), comm = comm, l1 = ins.l1}
    nd.l2 = P.dernier
    retourner nd
  cas kw = "END" ou kw = "ELSE"
    && END ou ELSE orphelin : conservé tel quel
    P.i += 1
    retourner {genre = "SQL", props = {texte = MV_TXT(toks, 1, #toks), sanspv = vrai}, comm = comm, l1 = ins.l1, l2 = ins.l2}
  fincas
  P.i += 1
retourner MV_NOEUD(ins)

fonction MV_CHAINE_CASE(nd)
  && IF … ELSE IF … ELSE IF … : un choix multiple (nœud CASE) dès deux conditions
  si #nd.sinon <> 1 ou (nd.sinon[1].genre <> "IF" et nd.sinon[1].genre <> "CASE") ou #nd.sinon[1].comm > 0
    retourner nd
  finsi
  locale s = nd.sinon[1]
  locale c = {genre = "CASE", props = {}, branches = {{condition = nd.props.condition, corps = nd.alors}}, sinon = {}, ;
              comm = nd.comm, l1 = nd.l1, l2 = nd.l2}
  si s.genre = "IF"
    inserer(c.branches, {condition = s.props.condition, corps = s.alors})
    c.sinon = s.sinon
  sinon
    pour chaque b dans s.branches
      inserer(c.branches, b)
    suivant
    c.sinon = s.sinon
  finsi
retourner c

procedure MV_CURSEURS(liste)
  && DECLARE c CURSOR … ; OPEN c ; FETCH … ; WHILE @@FETCH_STATUS = 0 BEGIN … FETCH … END ;
  && CLOSE c ; DEALLOCATE c   →   un seul nœud « boucle sur curseur » (FOREACH si FAST_FORWARD)
  locale k = 1
  tantque k + 3 <= #liste
    locale nd = liste[k]
    si nd.genre = "DECLARE_CURSOR"
      locale c = majuscule(nd.props.curseur)
      locale o = liste[k + 1]
      locale fe = liste[k + 2]
      locale w = liste[k + 3]
      si o.genre = "OPEN" et majuscule(o.props.curseur) = c et fe.genre = "FETCH" et majuscule(fe.props.curseur) = c ;
         et w.genre = "WHILE" et contient(majuscule(w.props.condition), "@@FETCH_STATUS")
        locale corps = w.corps
        si #corps > 0 et corps[#corps].genre = "FETCH" et majuscule(corps[#corps].props.curseur) = c
          retirer(corps)
          locale opts = majuscule(nd.props.options)
          locale cur = {genre = sisinon(contient(opts, "FAST_FORWARD"), "FOREACH", "CURSOR"), ;
                        props = {curseur = nd.props.curseur, options = nd.props.options, requete = nd.props.requete, ;
                                 variables = fe.props.variables, q = nd.props.q}, ;
                        corps = corps, comm = nd.comm, l1 = nd.l1, l2 = w.l2}
          locale nfin = k + 3
          si nfin + 1 <= #liste et liste[nfin + 1].genre = "CLOSE" et majuscule(liste[nfin + 1].props.curseur) = c
            nfin += 1
            cur.l2 = liste[nfin].l2
          finsi
          si nfin + 1 <= #liste et liste[nfin + 1].genre = "DEALLOCATE" et majuscule(liste[nfin + 1].props.curseur) = c
            nfin += 1
            cur.l2 = liste[nfin].l2
          finsi
          tantque nfin > k
            retirer(liste, nfin)
            nfin -= 1
          fintantque
          liste[k] = cur
        finsi
      finsi
    finsi
    k += 1
  fintantque
retourner

&&
&& Analyse complète : texte → modèle
&&

fonction MV_COMMENTAIRES(lignes, l1, l2)
  && lignes de commentaire (-- … ou /* … */) entre deux instructions, conservées telles quelles
  locale r = {}
  locale dans = faux
  pour k = max(1, l1) a min(l2, #lignes)
    locale t = rogner(remplacertexte(lignes[k], car(13), ""))
    si dans
      inserer(r, t)
      si contient(t, "*/")
        dans = faux
      finsi
    sinonsi commencepar(t, "--")
      inserer(r, t)
    sinonsi commencepar(t, "/*")
      inserer(r, t)
      dans = non contient(t, "*/")
    finsi
  suivant
retourner r

fonction MV_ANALYSER(texte)
  locale toks = JETONS_TEXTE(nul, texte)
  locale instrs = INSTRUCTIONS(toks)
  locale lignes = decouper(texte, car(10))
  locale prec = 0
  pour chaque ins dans instrs
    ins.comm = MV_COMMENTAIRES(lignes, prec + 1, ins.l1 - 1)
    prec = max(prec, ins.l2)
  suivant
  locale M = {entete = nul, corps = {}, commentaire = {}, fin_comm = MV_COMMENTAIRES(lignes, prec + 1, #lignes), go = faux, ;
              ninstr = #instrs, nlignes = #lignes}
  locale P = {ins = instrs, i = 1, n = #instrs, dernier = 0}
  && GO final
  tantque P.n > 0 et #instrs[P.n].toks = 1 et instrs[P.n].toks[1].u = "GO"
    P.n -= 1
    M.go = vrai
  fintantque
  si P.n > 0 et instrs[1].entete
    M.entete = MV_ENTETE(instrs[1])
    M.commentaire = instrs[1].comm
    M.entete.l1 = instrs[1].l1
    M.entete.l2 = instrs[1].l2
    P.i = 2
    si P.i <= P.n
      locale x = MV_LIRE(P)
      si x.genre = "BLOC" et P.i > P.n
        M.entete.bloc = vrai
        M.corps = x.corps
      sinon
        locale suite = MV_LIRE_LISTE(P, nul)
        si x.genre = "BLOC"
          M.corps = x.corps
        sinon
          M.corps = {x}
        finsi
        pour chaque y dans suite
          inserer(M.corps, y)
        suivant
      finsi
    finsi
  sinon
    M.corps = MV_LIRE_LISTE(P, nul)
  finsi
  MV_NUMEROTER(M)
retourner M

&&
&& Index des nœuds : id → {noeud, liste, pos, parent, cle} ; chemin stable (corps.3/alors.1)
&&

fonction MV_SOUS_LISTES(nd)
  locale r = {}
  faire cas
  cas nd.genre = "IF"
    inserer(r, {cle = "alors", liste = nd.alors, libelle = "vrai"})
    inserer(r, {cle = "sinon", liste = nd.sinon, libelle = "faux"})
  cas nd.genre = "CASE"
    pour k = 1 a #nd.branches
      inserer(r, {cle = "b" + k, liste = nd.branches[k].corps, libelle = COURT(nd.branches[k].condition, 24)})
    suivant
    inserer(r, {cle = "sinon", liste = nd.sinon, libelle = "sinon"})
  cas nd.genre = "WHILE" ou nd.genre = "CURSOR" ou nd.genre = "FOREACH"
    inserer(r, {cle = "corps", liste = nd.corps, libelle = "itération"})
  cas nd.genre = "TRY"
    inserer(r, {cle = "essai", liste = nd.essai, libelle = "essai"})
    inserer(r, {cle = "capture", liste = nd.capture, libelle = "erreur"})
  fincas
retourner r

procedure MV_NUMEROTER(M)
  M.index = {}
  M.seq = 0
  MV_NUM_LISTE(M, M.corps, "corps", nul, "corps")
retourner

procedure MV_NUM_LISTE(M, liste, chemin, parent, cle)
  pour k = 1 a #liste
    locale nd = liste[k]
    M.seq += 1
    nd.id = M.seq
    nd.chemin = chemin + "." + k
    M.index[chaine(nd.id)] = {noeud = nd, liste = liste, pos = k, parent = parent, cle = cle}
    pour chaque sl dans MV_SOUS_LISTES(nd)
      MV_NUM_LISTE(M, sl.liste, nd.chemin + "/" + sl.cle, nd, sl.cle)
    suivant
  suivant
retourner

fonction MV_PAR_CHEMIN(M, chemin)
  pour chaque k, e dans M.index
    si e.noeud.chemin = chemin
      retourner e.noeud
    finsi
  suivant
retourner nul

fonction MV_A_LA_LIGNE(M, ligne)
  && nœud le plus profond qui contient la ligne
  locale meilleur = nul
  pour chaque k, e dans M.index
    locale nd = e.noeud
    si nd.l1 <> nul et ligne >= nd.l1 et ligne <= nd.l2
      si meilleur = nul ou (nd.l2 - nd.l1) <= (meilleur.l2 - meilleur.l1)
        meilleur = nd
      finsi
    finsi
  suivant
retourner meilleur

fonction MV_COMPOSE(nd)
retourner nd.genre = "IF" ou nd.genre = "CASE" ou nd.genre = "WHILE" ou nd.genre = "CURSOR" ou nd.genre = "FOREACH" ou nd.genre = "TRY"

&&
&& Génération : modèle → T-SQL (4 espaces par niveau, une clause par ligne)
&&

procedure MV_LIGNE(W, niv, texte)
  pour chaque l dans decouper(texte, car(10))
    inserer(W.lignes, espace(niv * 4) + l)
  suivant
retourner

fonction MV_GENERER(M)
  locale W = {lignes = {}}
  pour chaque c dans M.commentaire
    MV_LIGNE(W, 0, c)
  suivant
  locale niv = 0
  si M.entete <> nul
    MV_GEN_ENTETE(W, M.entete)
    si M.entete.bloc
      MV_LIGNE(W, 0, "BEGIN")
      niv = 1
    finsi
  finsi
  MV_GEN_LISTE(W, M.corps, niv)
  si M.entete <> nul et M.entete.bloc
    MV_LIGNE(W, 0, "END")
  finsi
  si M.go
    MV_LIGNE(W, 0, "GO")
  finsi
  pour chaque c dans M.fin_comm
    MV_LIGNE(W, 0, c)
  suivant
retourner joindre(W.lignes, car(10)) + car(10)

procedure MV_GEN_ENTETE(W, e)
  si e.genre <> "PROCEDURE"
    MV_LIGNE(W, 0, e.brut)
    retourner
  finsi
  MV_LIGNE(W, 0, e.ordre + " PROCEDURE " + e.nom)
  pour k = 1 a #e.params
    MV_LIGNE(W, 1, MV_PARAM_TEXTE(e.params[k]) + sisinon(k < #e.params, ",", ""))
  suivant
  si e.options <> ""
    MV_LIGNE(W, 0, "WITH " + e.options)
  finsi
  MV_LIGNE(W, 0, "AS")
retourner

procedure MV_GEN_LISTE(W, liste, niv)
  pour chaque nd dans liste
    MV_GEN_NOEUD(W, nd, niv)
  suivant
retourner

fonction MV_SIMPLE(nd)
retourner non MV_COMPOSE(nd) et nd.genre <> "DECLARE" et nd.genre <> "DECLARE_CURSOR"

procedure MV_GEN_CORPS(W, liste, niv)
  && corps d'un IF / ELSE / WHILE : une instruction simple seule, sinon BEGIN … END
  si #liste = 1 et MV_SIMPLE(liste[1]) et #liste[1].comm = 0
    MV_GEN_NOEUD(W, liste[1], niv + 1)
    retourner
  finsi
  MV_LIGNE(W, niv, "BEGIN")
  si #liste = 0
    MV_LIGNE(W, niv + 1, "PRINT N'(à compléter)';")
  sinon
    MV_GEN_LISTE(W, liste, niv + 1)
  finsi
  MV_LIGNE(W, niv, "END")
retourner

procedure MV_GEN_NOEUD(W, nd, niv)
  pour chaque c dans nd.comm
    MV_LIGNE(W, niv, c)
  suivant
  locale g = nd.genre
  locale p = nd.props
  faire cas
  cas g = "IF"
    MV_LIGNE(W, niv, "IF " + p.condition)
    MV_GEN_CORPS(W, nd.alors, niv)
    si #nd.sinon > 0
      MV_LIGNE(W, niv, "ELSE")
      MV_GEN_CORPS(W, nd.sinon, niv)
    finsi
  cas g = "CASE"
    pour k = 1 a #nd.branches
      MV_LIGNE(W, niv, sisinon(k = 1, "IF ", "ELSE IF ") + nd.branches[k].condition)
      MV_GEN_CORPS(W, nd.branches[k].corps, niv)
    suivant
    si #nd.sinon > 0
      MV_LIGNE(W, niv, "ELSE")
      MV_GEN_CORPS(W, nd.sinon, niv)
    finsi
  cas g = "WHILE"
    MV_LIGNE(W, niv, "WHILE " + p.condition)
    MV_GEN_CORPS(W, nd.corps, niv)
  cas g = "TRY"
    MV_LIGNE(W, niv, "BEGIN TRY")
    si #nd.essai = 0
      MV_LIGNE(W, niv + 1, "PRINT N'(à compléter)';")
    finsi
    MV_GEN_LISTE(W, nd.essai, niv + 1)
    MV_LIGNE(W, niv, "END TRY")
    MV_LIGNE(W, niv, "BEGIN CATCH")
    si #nd.capture = 0
      MV_LIGNE(W, niv + 1, "THROW;")
    finsi
    MV_GEN_LISTE(W, nd.capture, niv + 1)
    MV_LIGNE(W, niv, "END CATCH;")
  cas g = "CURSOR" ou g = "FOREACH"
    locale opts = rogner(p.options)
    si g = "FOREACH" et opts = ""
      opts = "LOCAL FAST_FORWARD"
    finsi
    MV_LIGNE(W, niv, "DECLARE " + p.curseur + " CURSOR " + sisinon(opts <> "", opts + " ", "") + "FOR")
    MV_LIGNE(W, niv + 1, p.requete + ";")
    MV_LIGNE(W, niv, "OPEN " + p.curseur + ";")
    locale fetch = "FETCH NEXT FROM " + p.curseur + sisinon(p.variables <> "", " INTO " + p.variables, "") + ";"
    MV_LIGNE(W, niv, fetch)
    MV_LIGNE(W, niv, "WHILE @@FETCH_STATUS = 0")
    MV_LIGNE(W, niv, "BEGIN")
    MV_GEN_LISTE(W, nd.corps, niv + 1)
    MV_LIGNE(W, niv + 1, fetch)
    MV_LIGNE(W, niv, "END;")
    MV_LIGNE(W, niv, "CLOSE " + p.curseur + ";")
    MV_LIGNE(W, niv, "DEALLOCATE " + p.curseur + ";")
  autrement
    locale lignes = MV_LIGNES_INSTR(nd)
    si #lignes > 0
      locale der = lignes[#lignes]
      si non (p.sanspv = vrai) et non finitpar(der, ";")
        lignes[#lignes] = der + ";"
      finsi
    finsi
    pour chaque l dans lignes
      MV_LIGNE(W, niv, l)
    suivant
  fincas
retourner

fonction MV_LIGNES_INSTR(nd)
  locale g = nd.genre
  locale p = nd.props
  locale L = {}
  faire cas
  cas g = "SELECT"
    L = MV_LIGNES_SELECT(p)
  cas g = "INSERT" ou g = "JOURNAL"
    L = MV_LIGNES_INSERT(p)
  cas g = "UPDATE"
    L = MV_LIGNES_UPDATE(p)
  cas g = "DELETE"
    L = MV_LIGNES_DELETE(p)
  cas g = "MERGE"
    L = MV_LIGNES_MERGE(p)
  cas g = "DECLARE"
    pour k = 1 a #p.variables
      inserer(L, sisinon(k = 1, "DECLARE ", "        ") + p.variables[k] + sisinon(k < #p.variables, ",", ""))
    suivant
  cas g = "DECLARE_CURSOR"
    inserer(L, "DECLARE " + p.curseur + " CURSOR " + sisinon(rogner(p.options) <> "", rogner(p.options) + " ", "") + "FOR " + p.requete)
  cas g = "SET"
    inserer(L, "SET " + p.variable + " " + p.operateur + " " + p.valeur)
  cas g = "OPTION"
    inserer(L, "SET " + p.texte)
  cas g = "EXEC"
    inserer(L, "EXEC " + sisinon(p.retour <> "", p.retour + " = ", "") + p.procedure + sisinon(p.arguments <> "", " " + p.arguments, ""))
  cas g = "BEGIN_TRAN"
    inserer(L, "BEGIN " + sisinon(p.distribuee = vrai, "DISTRIBUTED ", "") + "TRANSACTION" + sisinon(p.nom <> "", " " + p.nom, ""))
  cas g = "COMMIT" ou g = "ROLLBACK" ou g = "SAVE"
    inserer(L, g + " TRANSACTION" + sisinon(p.nom <> "", " " + p.nom, ""))
  cas g = "THROW"
    si rogner(p.numero) = ""
      inserer(L, "THROW")
    sinon
      inserer(L, "THROW " + p.numero + ", " + p.message + ", " + sisinon(p.etat = "", "1", p.etat))
    finsi
  cas g = "RAISERROR"
    inserer(L, "RAISERROR(" + p.arguments + ")" + sisinon(p.options <> "", " WITH " + p.options, ""))
  cas g = "PRINT"
    inserer(L, "PRINT " + p.message)
  cas g = "RETURN"
    inserer(L, "RETURN" + sisinon(p.valeur <> "", " " + p.valeur, ""))
  cas g = "OPEN" ou g = "CLOSE" ou g = "DEALLOCATE"
    inserer(L, g + " " + p.curseur)
  cas g = "FETCH"
    inserer(L, "FETCH " + p.direction + " FROM " + p.curseur + sisinon(p.variables <> "", " INTO " + p.variables, ""))
  autrement
    inserer(L, p.texte)
  fincas
retourner L

fonction MV_LISTE_COURTE(l, n)
  && liste en ligne si elle est courte
retourner #joindre(l, ", ") <= n

procedure MV_LIGNES_SOURCES(L, q)
  si q.from <> nul et q.from <> ""
    inserer(L, "FROM " + q.from)
  finsi
  si q.jointures <> nul
    pour chaque j dans q.jointures
      inserer(L, "    " + j.type + " " + j.source + sisinon(j.condition <> "", " ON " + j.condition, ""))
    suivant
  finsi
retourner

procedure MV_LIGNES_WHERE(L, w)
  si w = nul
    retourner
  finsi
  pour k = 1 a #w
    inserer(L, sisinon(k = 1, "WHERE ", "    AND ") + w[k])
  suivant
retourner

fonction MV_CTE_TEXTE(c)
  && « ;WITH » : la CTE reste valide après une instruction sans point-virgule (END d'un bloc)
  si commencepar(majuscule(c), "WITH")
    retourner ";" + c
  finsi
retourner c

fonction MV_LIGNES_SELECT(q)
  locale L = {}
  si q.cte <> nul et q.cte <> ""
    inserer(L, MV_CTE_TEXTE(q.cte))
  finsi
  locale tete = "SELECT" + sisinon(q.distinct, " DISTINCT", "") + sisinon(q.top <> "", " TOP " + q.top, "")
  si #q.colonnes = 0
    inserer(L, tete + " *")
  sinonsi #q.colonnes = 1 et #q.colonnes[1] <= 70
    inserer(L, tete + " " + q.colonnes[1])
  sinon
    inserer(L, tete)
    pour k = 1 a #q.colonnes
      inserer(L, "    " + q.colonnes[k] + sisinon(k < #q.colonnes, ",", ""))
    suivant
  finsi
  si q.into <> ""
    inserer(L, "INTO " + q.into)
  finsi
  MV_LIGNES_SOURCES(L, q)
  MV_LIGNES_WHERE(L, q.where)
  si #q.groupby > 0
    inserer(L, "GROUP BY " + joindre(q.groupby, ", "))
  finsi
  si q.having <> ""
    inserer(L, "HAVING " + q.having)
  finsi
  si #q.orderby > 0
    inserer(L, "ORDER BY " + joindre(q.orderby, ", "))
  finsi
  si q.suite <> ""
    inserer(L, q.suite)
  finsi
retourner L

fonction MV_LIGNES_INSERT(q)
  locale L = {}
  si q.cte <> nul et q.cte <> ""
    inserer(L, MV_CTE_TEXTE(q.cte))
  finsi
  inserer(L, "INSERT " + sisinon(q.top <> "", "TOP " + q.top + " ", "") + "INTO " + q.cible + sisinon(q.colonnes <> "", " (" + q.colonnes + ")", ""))
  si q.output <> ""
    inserer(L, "OUTPUT " + q.output)
  finsi
  faire cas
  cas q.mode = "SELECT" et q.select <> nul
    pour chaque ls dans MV_LIGNES_SELECT(q.select)
      inserer(L, ls)
    suivant
  cas q.mode = "VALUES"
    inserer(L, "VALUES " + q.valeurs)
  cas q.mode = "DEFAULT"
    inserer(L, "DEFAULT VALUES")
  autrement
    inserer(L, q.valeurs)
  fincas
retourner L

fonction MV_LIGNES_UPDATE(q)
  locale L = {}
  si q.cte <> ""
    inserer(L, MV_CTE_TEXTE(q.cte))
  finsi
  inserer(L, "UPDATE " + sisinon(q.top <> "", "TOP " + q.top + " ", "") + q.cible)
  pour k = 1 a #q.affectations
    inserer(L, sisinon(k = 1, "SET ", "    ") + q.affectations[k] + sisinon(k < #q.affectations, ",", ""))
  suivant
  si q.output <> ""
    inserer(L, "OUTPUT " + q.output)
  finsi
  MV_LIGNES_SOURCES(L, q)
  MV_LIGNES_WHERE(L, q.where)
  si q.suite <> ""
    inserer(L, q.suite)
  finsi
retourner L

fonction MV_LIGNES_DELETE(q)
  locale L = {}
  si q.cte <> ""
    inserer(L, MV_CTE_TEXTE(q.cte))
  finsi
  locale top = sisinon(q.top <> "", "TOP " + q.top + " ", "")
  si q.from <> ""
    inserer(L, "DELETE " + top + q.cible)
  sinon
    inserer(L, "DELETE " + top + "FROM " + q.cible)
  finsi
  si q.output <> ""
    inserer(L, "OUTPUT " + q.output)
  finsi
  MV_LIGNES_SOURCES(L, q)
  MV_LIGNES_WHERE(L, q.where)
  si q.suite <> ""
    inserer(L, q.suite)
  finsi
retourner L

fonction MV_LIGNES_MERGE(q)
  locale L = {}
  si q.cte <> ""
    inserer(L, MV_CTE_TEXTE(q.cte))
  finsi
  inserer(L, "MERGE " + sisinon(q.top <> "", "TOP " + q.top + " ", "") + "INTO " + q.cible)
  inserer(L, "USING " + q.source)
  inserer(L, "    ON " + q.condition)
  pour chaque c dans q.clauses
    inserer(L, c)
  suivant
  si q.output <> ""
    inserer(L, "OUTPUT " + q.output)
  finsi
  si q.suite <> ""
    inserer(L, q.suite)
  finsi
retourner L

&&
&& Présentation : icône, libellé, catégorie, couleur, résumé d'un nœud
&&

fonction MV_ICONE(g)
  locale t = {SELECT = "🔍", INSERT = "✚", UPDATE = "✏", DELETE = "✖", MERGE = "⟳", JOURNAL = "📋", ;
              DECLARE = "📦", DECLARE_CURSOR = "📦", SET = "✎", OPTION = "⚙", EXEC = "▶", IF = "◇", CASE = "◈", WHILE = "↺", ;
              CURSOR = "⟲", FOREACH = "⟳", BEGIN_TRAN = "🔒", COMMIT = "✔", ROLLBACK = "⛔", SAVE = "⚑", TRY = "🛡", ;
              CATCH = "⚠", THROW = "⚡", RAISERROR = "⚡", PRINT = "🛈", RETURN = "⏎", SQL = "≡", PARAM = "🏷", ;
              OPEN = "≡", CLOSE = "≡", DEALLOCATE = "≡", FETCH = "≡", ;
              TABLE = "🗄", VIEW = "👁", PROCEDURE = "⚙", FUNCTION = "ƒ", TEMP = "▤", SOUSREQ = "⧉", VARTABLE = "▦", ;
              INNER = "⊗", LEFT = "⊕", RIGHT = "⊖", FULL = "⊛", CROSS = "⇄", APPLY = "⇄", ;
              WHERE = "⌕", GROUPBY = "🗂", HAVING = "📊", ORDERBY = "↕", ;
              SUM = "∑", COUNT = "#", AVG = "μ", MAX = "▲", MIN = "▼"}
  locale i = t[g]
retourner sisinon(i = nul, "≡", i)

fonction MV_LIBELLE(g)
  locale t = {SELECT = "SELECT", INSERT = "INSERT", UPDATE = "UPDATE", DELETE = "DELETE", MERGE = "MERGE", JOURNAL = "Journalisation", ;
              DECLARE = "Déclaration", DECLARE_CURSOR = "Curseur (déclaration)", SET = "Affectation", OPTION = "Option de session", ;
              EXEC = "EXEC", IF = "IF", CASE = "CASE (choix multiple)", WHILE = "WHILE", CURSOR = "CURSOR LOOP", FOREACH = "FOREACH", ;
              BEGIN_TRAN = "BEGIN TRANSACTION", COMMIT = "COMMIT", ROLLBACK = "ROLLBACK", SAVE = "SAVEPOINT", TRY = "TRY / CATCH", ;
              THROW = "THROW", RAISERROR = "RAISERROR", PRINT = "PRINT", RETURN = "RETURN", SQL = "SQL", PARAM = "Paramètre", ;
              OPEN = "OPEN", CLOSE = "CLOSE", DEALLOCATE = "DEALLOCATE", FETCH = "FETCH"}
  locale l = t[g]
retourner sisinon(l = nul, g, l)

fonction MV_CATEGORIE(g)
  faire cas
  cas g = "SELECT" ou g = "INSERT" ou g = "UPDATE" ou g = "DELETE" ou g = "MERGE"
    retourner "SQL"
  cas g = "IF" ou g = "CASE" ou g = "WHILE" ou g = "CURSOR" ou g = "FOREACH" ou g = "RETURN"
    retourner "Contrôle"
  cas g = "BEGIN_TRAN" ou g = "COMMIT" ou g = "ROLLBACK" ou g = "SAVE"
    retourner "Transactions"
  cas g = "TRY" ou g = "THROW" ou g = "RAISERROR" ou g = "JOURNAL" ou g = "CATCH"
    retourner "Erreurs"
  cas g = "DECLARE" ou g = "DECLARE_CURSOR" ou g = "SET" ou g = "PARAM"
    retourner "Variables"
  cas g = "EXEC"
    retourner "Sources"
  fincas
retourner "Autres"

fonction MV_COULEUR(g)
  locale c = MV_CATEGORIE(g)
  faire cas
  cas c = "SQL"
    retourner sisinon(g = "SELECT", "#2563EB", sisinon(g = "DELETE", "#DC2626", sisinon(g = "UPDATE", "#D97706", sisinon(g = "MERGE", "#7C3AED", "#16A34A"))))
  cas c = "Contrôle"
    retourner "#0891B2"
  cas c = "Transactions"
    retourner sisinon(g = "ROLLBACK", "#B91C1C", sisinon(g = "COMMIT", "#15803D", "#64748B"))
  cas c = "Erreurs"
    retourner sisinon(g = "JOURNAL", "#78716C", "#BE123C")
  cas c = "Variables"
    retourner "#475569"
  cas c = "Sources"
    retourner "#9333EA"
  fincas
retourner "#4B5563"

fonction MV_RESUME(nd)
  && une ligne qui dit ce que fait le nœud
  locale g = nd.genre
  locale p = nd.props
  faire cas
  cas g = "SELECT"
    locale t = sisinon(p.from <> "", DERNIER_MOT(p.from), "")
    si #p.jointures > 0
      t = t + " ⋈ " + #p.jointures
    finsi
    si p.into <> ""
      retourner "→ " + p.into + sisinon(t <> "", " ← " + t, "")
    finsi
    si #p.colonnes > 0 et commencepar(p.colonnes[1], "@")
      retourner "affecte " + COURT(p.colonnes[1], 30)
    finsi
    retourner sisinon(t = "", COURT(joindre(p.colonnes, ", "), 40), t)
  cas g = "INSERT" ou g = "JOURNAL"
    retourner "→ " + COURT(p.cible, 34) + sisinon(p.mode = "SELECT" et p.select <> nul et p.select.from <> "", " ← " + DERNIER_MOT(p.select.from), "")
  cas g = "UPDATE" ou g = "DELETE" ou g = "MERGE"
    retourner COURT(p.cible, 40)
  cas g = "DECLARE"
    retourner COURT(joindre(p.variables, ", "), 40)
  cas g = "DECLARE_CURSOR"
    retourner p.curseur
  cas g = "SET"
    retourner COURT(p.variable + " " + p.operateur + " " + p.valeur, 40)
  cas g = "OPTION" ou g = "SQL"
    retourner COURT(p.texte, 40)
  cas g = "EXEC"
    retourner COURT(p.procedure, 40)
  cas g = "IF" ou g = "WHILE"
    retourner COURT(p.condition, 40)
  cas g = "CASE"
    retourner #nd.branches + " condition(s)" + sisinon(#nd.sinon > 0, " + sinon", "")
  cas g = "CURSOR" ou g = "FOREACH"
    retourner p.curseur + sisinon(p.q <> nul et p.q.from <> "", " sur " + DERNIER_MOT(p.q.from), "")
  cas g = "BEGIN_TRAN" ou g = "COMMIT" ou g = "ROLLBACK" ou g = "SAVE"
    retourner p.nom
  cas g = "THROW"
    retourner sisinon(p.numero = "", "relance l'erreur", COURT(p.message, 40))
  cas g = "RAISERROR"
    retourner COURT(p.arguments, 40)
  cas g = "PRINT"
    retourner COURT(p.message, 40)
  cas g = "RETURN"
    retourner p.valeur
  cas g = "TRY"
    retourner #nd.essai + " / " + #nd.capture + " instruction(s)"
  fincas
retourner ""

fonction DERNIER_MOT(s)
  && « vente.CLIENT c WITH (NOLOCK) » → « vente.CLIENT c » (source sans indications)
  locale t = rogner(sisinon(s = nul, "", s))
  locale pw = position(" WITH", majuscule(t))
  si pw > 0
    t = rogner(gauche(t, pw - 1))
  finsi
retourner COURT(t, 32)

&&
&& Sources d'une requête (pipeline, vue métier) : {nom, alias, genre, texte}
&&

fonction MV_SOURCE(texte)
  && « [srv.]base.sch.T AS a WITH (NOLOCK) », « (SELECT …) x », « dbo.fn(@p) f », « #t », « @t »
  locale t = rogner(sisinon(texte = nul, "", texte))
  locale r = {texte = t, nom = t, alias = "", genre = "TABLE"}
  si t = ""
    retourner r
  finsi
  si commencepar(t, "(")
    r.genre = "SOUSREQ"
    locale pf = 0
    locale dp = 0
    pour i = 1 a #t
      locale ch = souschaine(t, i, 1)
      si ch = "("
        dp += 1
      sinonsi ch = ")"
        dp -= 1
        si dp = 0
          pf = i
          sortir
        finsi
      finsi
    suivant
    r.nom = "sous-requête"
    r.alias = rogner(remplacertexte(remplacertexte(souschaine(t, pf + 1), " AS ", " "), "AS ", ""))
    retourner r
  finsi
  && nom : jusqu'au premier espace hors crochets et parenthèses
  locale fin_nom = #t
  locale dp2 = 0
  locale crochet = faux
  pour i = 1 a #t
    locale ch2 = souschaine(t, i, 1)
    si ch2 = "["
      crochet = vrai
    sinonsi ch2 = "]"
      crochet = faux
    sinonsi ch2 = "("
      dp2 += 1
    sinonsi ch2 = ")"
      dp2 -= 1
    sinonsi ch2 = " " et non crochet et dp2 = 0
      fin_nom = i - 1
      sortir
    finsi
  suivant
  r.nom = gauche(t, fin_nom)
  locale reste = rogner(souschaine(t, fin_nom + 1))
  si commencepar(majuscule(reste), "AS ")
    reste = rogner(souschaine(reste, 4))
  finsi
  si reste <> "" et non commencepar(majuscule(reste), "WITH")
    locale ps = position(" ", reste)
    r.alias = sisinon(ps > 0, gauche(reste, ps - 1), reste)
  finsi
  faire cas
  cas commencepar(r.nom, "#")
    r.genre = "TEMP"
  cas commencepar(r.nom, "@")
    r.genre = "VARTABLE"
  cas contient(r.nom, "(")
    r.genre = "FUNCTION"
  fincas
retourner r

fonction MV_SOURCES_FROM(q)
  locale r = {}
  si q.from <> nul et q.from <> ""
    pour chaque s dans decouper(q.from, ",")
      inserer(r, MV_SOURCE(s))
    suivant
  finsi
  si q.jointures <> nul
    pour chaque j dans q.jointures
      inserer(r, MV_SOURCE(j.source))
    suivant
  finsi
retourner r

fonction MV_SOURCES_REQUETE(nd)
  && sources lues et cible écrite d'un nœud requête : {lues = {sources}, cible = source ou nul, q = props de lecture}
  locale g = nd.genre
  locale p = nd.props
  locale q = nul
  locale cible = nul
  faire cas
  cas g = "SELECT"
    q = p
    si p.into <> ""
      cible = MV_SOURCE(p.into)
    finsi
  cas g = "INSERT" ou g = "JOURNAL"
    cible = MV_SOURCE(p.cible)
    q = p.select
  cas g = "UPDATE" ou g = "DELETE"
    q = p
    cible = MV_SOURCE(p.cible)
    && « UPDATE T SET … FROM #CMD T » : la cible est l'alias d'une source du FROM
    pour chaque src dans MV_SOURCES_FROM(p)
      si src.alias <> "" et majuscule(src.alias) = majuscule(cible.nom)
        cible = src
      finsi
    suivant
  cas g = "MERGE"
    cible = MV_SOURCE(p.cible)
  cas g = "CURSOR" ou g = "FOREACH" ou g = "DECLARE_CURSOR"
    q = p.q
  fincas
  locale lues = {}
  si q <> nul
    si q.from <> nul et q.from <> ""
      pour chaque s dans decouper(q.from, ",")
        inserer(lues, MV_SOURCE(s))
      suivant
    finsi
    si q.jointures <> nul
      pour chaque j dans q.jointures
        inserer(lues, MV_SOURCE(j.source))
      suivant
    finsi
  finsi
  si g = "MERGE"
    inserer(lues, MV_SOURCE(p.source))
  finsi
retourner {lues = lues, cible = cible, q = q}
