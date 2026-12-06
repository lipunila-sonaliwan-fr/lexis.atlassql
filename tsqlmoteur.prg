&& CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
&& Atlas SQL : moteur d'exécution symbolique T-SQL du débogueur.
&&
&& 1. Compilation : les instructions brutes de l'analyseur (sqlanalyse.prg) deviennent un
&&    PROGRAMME linéaire d'étapes, où les structures de contrôle sont des sauts :
&&      INSTR     instruction ordinaire (SELECT, INSERT, SET, DECLARE, EXEC, PRINT, FETCH…)
&&      SI        IF : condition ; si fausse, saut à « cible »
&&      TANTQUE   WHILE : condition ; si fausse, saut à « cible » (après la boucle)
&&      SAUT      saut inconditionnel (fin de THEN, retour de boucle, BREAK, CONTINUE, GOTO)
&&      ESSAI     BEGIN TRY : pose un gestionnaire d'erreur (cible = BEGIN CATCH)
&&      FINESSAI  END TRY : retire le gestionnaire et saute après END CATCH
&&      CAPTURE   BEGIN CATCH (atteint seulement par une erreur)
&&      FINCAPTURE END CATCH
&&      RETOUR    RETURN [valeur]
&&    Un programme linéaire permet de placer le curseur d'exécution n'importe où (« définir
&&    l'instruction suivante »), de revenir en arrière et de rejouer, d'énumérer les chemins.
&& 2. Évaluation des expressions T-SQL : analyseur de Pratt (précédences SQL Server),
&&    logique à trois valeurs (vrai / faux / NULL), valeurs SYMBOLIQUES {sym, est} pour ce
&&    qui vient des tables (avec une estimation numérique quand on en a une : COUNT(*)…),
&&    conversions implicites et explicites (CAST, CONVERT, TRY_*), ~120 fonctions intégrées.

&&
&& Compilation
&&

fonction PRG_ETAPE(op, ins, l1, l2)
  locale t = ""
  locale kw = ""
  locale toks = {}
  si ins <> nul
    t = TEXTE_INSTR(ins, 400)
    kw = ins.kw
    toks = ins.toks
  finsi
retourner {op = op, ins = ins, kw = kw, toks = toks, l1 = l1, l2 = l2, texte = t, cible = 0, est = nul}

fonction EST_DEBUT_BLOC(ins)
  && BEGIN seul (pas BEGIN TRAN / TRY / CATCH / DISTRIBUTED / DIALOG / CONVERSATION)
  si ins.kw <> "BEGIN"
    retourner faux
  finsi
  si #ins.toks = 1
    retourner vrai
  finsi
  locale u = ins.toks[2].u
retourner non (u = "TRAN" ou u = "TRANSACTION" ou u = "TRY" ou u = "CATCH" ou u = "DISTRIBUTED" ou u = "DIALOG" ou u = "CONVERSATION")

fonction EST_FIN_BLOC(ins)
  && END seul (pas END TRY / CATCH / CONVERSATION)
  si ins.kw <> "END"
    retourner faux
  finsi
  si #ins.toks = 1
    retourner vrai
  finsi
  locale u = ins.toks[2].u
retourner non (u = "TRY" ou u = "CATCH" ou u = "CONVERSATION")

fonction EST_MOTS(ins, m1, m2)
retourner ins <> nul et ins.kw = m1 et #ins.toks >= 2 et ins.toks[2].u = m2

fonction PRG_COMPILER(brutes, nom)
  && renvoie {etapes, labels, nom, erreurs}
  locale C = {etapes = {}, labels = {}, gotos = {}, boucles = {}, nom = nom, erreurs = {}, brutes = {}}
  && écarte l'en-tête CREATE PROC… AS et les GO
  pour chaque ins dans brutes
    si non ins.entete et ins.kw <> "GO"
      inserer(C.brutes, ins)
    finsi
  suivant
  locale i = 1
  tantque i <= #C.brutes
    i = PRG_INSTR(C, i)
  fintantque
  && GOTO : résolution des étiquettes
  pour chaque g dans C.gotos
    locale cible = C.labels[g.label]
    si cible = nul
      inserer(C.erreurs, "Étiquette inconnue : " + g.label)
      C.etapes[g.pas].cible = #C.etapes + 1
    sinon
      C.etapes[g.pas].cible = cible
    finsi
  suivant
  && fin
  locale l = sisinon(#C.etapes > 0, C.etapes[#C.etapes].l2, 1)
  inserer(C.etapes, PRG_ETAPE("FIN", nul, l, l))
  C.etapes[#C.etapes].texte = "(fin)"
retourner C

procedure PRG_EMETTRE(C, et)
  && étiquette « nom: » collée à la fin d'une instruction : vise l'étape suivante
  inserer(C.etapes, et)
  si et.ins <> nul
    locale tk = et.ins.toks
    locale n = #tk
    si n >= 2 et tk[n].o = ":" et (tk[n - 1].k = "W")
      C.labels[tk[n - 1].u] = #C.etapes + 1
      && retire l'étiquette du texte de l'instruction
      et.toks = SOUS_LISTE(tk, 1, n - 2)
    finsi
    si n = 2 et tk[2].o = ":"
      C.labels[tk[1].u] = #C.etapes
      et.op = "NOP"
    finsi
  finsi
retourner

fonction PRG_INSTR(C, i)
  && compile l'instruction (ou le bloc) qui commence en i ; renvoie l'indice suivant
  si i > #C.brutes
    retourner i
  finsi
  locale ins = C.brutes[i]
  locale kw = ins.kw
  && bloc BEGIN … END
  si EST_DEBUT_BLOC(ins)
    i += 1
    tantque i <= #C.brutes et non EST_FIN_BLOC(C.brutes[i])
      i = PRG_INSTR(C, i)
    fintantque
    retourner i + 1
  finsi
  && END isolé (bloc mal formé) : ignoré
  si EST_FIN_BLOC(ins)
    retourner i + 1
  finsi
  && BEGIN TRY … END TRY BEGIN CATCH … END CATCH
  si EST_MOTS(ins, "BEGIN", "TRY")
    locale e_essai = PRG_ETAPE("ESSAI", ins, ins.l1, ins.l2)
    e_essai.texte = "BEGIN TRY"
    PRG_EMETTRE(C, e_essai)
    locale p_essai = #C.etapes
    i += 1
    tantque i <= #C.brutes et non EST_MOTS(C.brutes[i], "END", "TRY")
      i = PRG_INSTR(C, i)
    fintantque
    locale lf = sisinon(i <= #C.brutes, C.brutes[i].l1, ins.l2)
    locale e_fin = PRG_ETAPE("FINESSAI", nul, lf, lf)
    e_fin.texte = "END TRY"
    PRG_EMETTRE(C, e_fin)
    locale p_fin = #C.etapes
    i += 1
    si i <= #C.brutes et EST_MOTS(C.brutes[i], "BEGIN", "CATCH")
      locale e_cap = PRG_ETAPE("CAPTURE", C.brutes[i], C.brutes[i].l1, C.brutes[i].l1)
      e_cap.texte = "BEGIN CATCH"
      PRG_EMETTRE(C, e_cap)
      C.etapes[p_essai].cible = #C.etapes
      i += 1
      tantque i <= #C.brutes et non EST_MOTS(C.brutes[i], "END", "CATCH")
        i = PRG_INSTR(C, i)
      fintantque
      locale lc = sisinon(i <= #C.brutes, C.brutes[i].l1, lf)
      locale e_fc = PRG_ETAPE("FINCAPTURE", nul, lc, lc)
      e_fc.texte = "END CATCH"
      PRG_EMETTRE(C, e_fc)
      i += 1
    sinon
      C.etapes[p_essai].cible = p_fin
    finsi
    C.etapes[p_fin].cible = #C.etapes + 1
    retourner i
  finsi
  && IF condition instruction [ELSE instruction]
  si kw = "IF"
    locale e_si = PRG_ETAPE("SI", ins, ins.l1, ins.l2)
    e_si.cond = {d = 2, f = #ins.toks}
    PRG_EMETTRE(C, e_si)
    locale p_si = #C.etapes
    i = PRG_INSTR(C, i + 1)
    si i <= #C.brutes et C.brutes[i].kw = "ELSE"
      locale e_saut = PRG_ETAPE("SAUT", nul, C.brutes[i].l1, C.brutes[i].l1)
      e_saut.texte = "(fin du THEN : saut après le ELSE)"
      e_saut.cache = vrai
      PRG_EMETTRE(C, e_saut)
      locale p_saut = #C.etapes
      C.etapes[p_si].cible = #C.etapes + 1
      i = PRG_INSTR(C, i + 1)
      C.etapes[p_saut].cible = #C.etapes + 1
    sinon
      C.etapes[p_si].cible = #C.etapes + 1
    finsi
    retourner i
  finsi
  && ELSE orphelin
  si kw = "ELSE"
    retourner i + 1
  finsi
  && WHILE condition instruction
  si kw = "WHILE"
    locale e_tq = PRG_ETAPE("TANTQUE", ins, ins.l1, ins.l2)
    e_tq.cond = {d = 2, f = #ins.toks}
    PRG_EMETTRE(C, e_tq)
    locale p_tq = #C.etapes
    inserer(C.boucles, {debut = p_tq, sorties = {}})
    i = PRG_INSTR(C, i + 1)
    locale e_ret = PRG_ETAPE("SAUT", nul, ins.l1, ins.l1)
    e_ret.cible = p_tq
    e_ret.texte = "(retour au WHILE ligne " + ins.l1 + ")"
    e_ret.cache = vrai
    e_ret.retour_boucle = vrai
    PRG_EMETTRE(C, e_ret)
    C.etapes[p_tq].cible = #C.etapes + 1
    locale b = retirer(C.boucles)
    pour chaque s dans b.sorties
      C.etapes[s].cible = #C.etapes + 1
    suivant
    retourner i
  finsi
  si kw = "BREAK" ou kw = "CONTINUE"
    locale e_b = PRG_ETAPE("SAUT", ins, ins.l1, ins.l2)
    PRG_EMETTRE(C, e_b)
    si #C.boucles = 0
      inserer(C.erreurs, kw + " hors d'une boucle (ligne " + ins.l1 + ")")
      e_b.op = "NOP"
    sinonsi kw = "BREAK"
      inserer(C.boucles[#C.boucles].sorties, #C.etapes)
      e_b.sortie_boucle = vrai
    sinon
      e_b.cible = C.boucles[#C.boucles].debut
    finsi
    retourner i + 1
  finsi
  si kw = "GOTO"
    locale e_g = PRG_ETAPE("SAUT", ins, ins.l1, ins.l2)
    PRG_EMETTRE(C, e_g)
    inserer(C.gotos, {pas = #C.etapes, label = sisinon(#ins.toks >= 2, ins.toks[2].u, "")})
    retourner i + 1
  finsi
  si kw = "RETURN"
    locale e_r = PRG_ETAPE("RETOUR", ins, ins.l1, ins.l2)
    PRG_EMETTRE(C, e_r)
    retourner i + 1
  finsi
  PRG_EMETTRE(C, PRG_ETAPE("INSTR", ins, ins.l1, ins.l2))
retourner i + 1

fonction PRG_ETAPE_LIGNE(P, ligne)
  && première étape exécutable dont la ligne est >= ligne
  pour k = 1 a #P.etapes
    locale e = P.etapes[k]
    si e.l1 >= ligne et e.op <> "CAPTURE" et e.cache <> vrai et e.op <> "NOP"
      retourner k
    finsi
  suivant
retourner #P.etapes

&&
&& Valeurs
&&

fonction SYM(texte, est)
retourner {sym = texte, est = est}

fonction EST_SYM(v)
retourner type(v) = "table" et v.sym <> nul

fonction EST_ENTIER(v)
retourner type(v) = "nombre" et entier(v) = v

fonction SQL_LITTERAL(v)
  && valeur → littéral T-SQL (affichage, génération)
  si v = nul
    retourner "NULL"
  finsi
  si EST_SYM(v)
    retourner "⟨" + v.sym + sisinon(v.est = nul, "", " ≈ " + NB(v.est)) + "⟩"
  finsi
  si type(v) = "logique"
    retourner sisinon(v, "VRAI", "FAUX")
  finsi
  si type(v) = "nombre"
    retourner chaine(v)
  finsi
retourner "'" + remplacertexte(chaine(v), "'", "''") + "'"

fonction EST_NUMERIQUE(s)
  si type(s) = "nombre"
    retourner vrai
  finsi
  si type(s) <> "chaine"
    retourner faux
  finsi
  locale t = rogner(s)
  si t = ""
    retourner faux
  finsi
  locale vu_chiffre = faux
  locale vu_point = faux
  pour k = 1 a #t
    locale c = souschaine(t, k, 1)
    si c >= "0" et c <= "9"
      vu_chiffre = vrai
    sinonsi c = "." et non vu_point
      vu_point = vrai
    sinonsi (c = "-" ou c = "+") et k = 1
    sinon
      retourner faux
    finsi
  suivant
retourner vu_chiffre

fonction EST_DATE_TEXTE(s)
  si type(s) <> "chaine" ou #s < 8
    retourner faux
  finsi
  locale t = rogner(s)
retourner (#t >= 10 et souschaine(t, 5, 1) = "-" et souschaine(t, 8, 1) = "-") ou (#t = 8 et EST_NUMERIQUE(t) et (commencepar(t, "19") ou commencepar(t, "20")))

fonction NORMALISER_DATE(s)
  && 'AAAAMMJJ' → 'AAAA-MM-JJ'
  locale t = rogner(s)
  si #t = 8 et EST_NUMERIQUE(t)
    retourner gauche(t, 4) + "-" + souschaine(t, 5, 2) + "-" + droite(t, 2)
  finsi
retourner t

procedure ERREUR_SQL(numero, message)
  && lève une erreur SQL Server (attrapée par l'exécution de l'instruction)
  erreur("SQL" + numero + "|" + message)
retourner

fonction CONVERTIR(v, typ)
  && conversion vers un type T-SQL (CAST, affectation à une variable typée)
  si v = nul ou typ = nul ou typ = "" ou EST_SYM(v)
    retourner v
  finsi
  locale t = minuscule(typ)
  locale p = position("(", t)
  locale base = sisinon(p > 0, rogner(gauche(t, p - 1)), rogner(t))
  locale lg = nul
  locale echelle = nul
  si p > 0
    locale args = decouper(souschaine(t, p + 1, max(0, position(")", t) - p - 1)), ",")
    si #args >= 1 et rogner(args[1]) <> "max"
      lg = nombre(rogner(args[1]))
    finsi
    si #args >= 2
      echelle = nombre(rogner(args[2]))
    finsi
  finsi
  si type(v) = "logique"
    v = sisinon(v, 1, 0)
  finsi
  faire cas
  cas base = "int" ou base = "bigint" ou base = "smallint" ou base = "tinyint"
    si type(v) = "nombre"
      retourner sisinon(v >= 0, plancher(v), -plancher(-v))
    finsi
    si non EST_NUMERIQUE(v) ou "." $ chaine(v)
      ERREUR_SQL(245, "Échec de la conversion de la valeur varchar '" + COURT(chaine(v), 40) + "' en type de données " + base + ".")
    finsi
    retourner entier(nombre(rogner(v)))
  cas base = "bit"
    si type(v) = "chaine"
      locale u = majuscule(rogner(v))
      si u = "TRUE"
        retourner 1
      finsi
      si u = "FALSE"
        retourner 0
      finsi
      si non EST_NUMERIQUE(u)
        ERREUR_SQL(245, "Échec de la conversion de '" + COURT(v, 40) + "' en bit.")
      finsi
      v = nombre(u)
    finsi
    retourner sisinon(v = 0, 0, 1)
  cas base = "decimal" ou base = "numeric" ou base = "money" ou base = "smallmoney" ou base = "float" ou base = "real"
    si type(v) = "chaine"
      si non EST_NUMERIQUE(v)
        ERREUR_SQL(8114, "Erreur de conversion du type de données varchar en " + base + " ('" + COURT(v, 40) + "').")
      finsi
      v = nombre(rogner(v))
    finsi
    si base = "money" ou base = "smallmoney"
      echelle = 4
    finsi
    si (base = "decimal" ou base = "numeric") et echelle = nul
      echelle = 0
    finsi
    si echelle <> nul
      retourner arrondi(v, echelle)
    finsi
    retourner v
  cas base = "varchar" ou base = "nvarchar" ou base = "char" ou base = "nchar" ou base = "sysname" ou base = "text" ou base = "ntext"
    locale s = sisinon(type(v) = "nombre", FORMAT_NOMBRE(v), chaine(v))
    si lg = nul et p = 0 et (base = "varchar" ou base = "nvarchar" ou base = "char" ou base = "nchar")
      lg = sisinon(base = "char" ou base = "nchar", 1, 30)
    finsi
    si base = "sysname"
      lg = 128
    finsi
    si lg <> nul et #s > lg
      s = gauche(s, lg)
    finsi
    si (base = "char" ou base = "nchar") et lg <> nul et #s < lg
      s = s + espace(lg - #s)
    finsi
    retourner s
  cas base = "date" ou base = "datetime" ou base = "datetime2" ou base = "smalldatetime" ou base = "datetimeoffset" ou base = "time"
    si type(v) = "nombre"
      && datetime depuis un entier : jours depuis 1900-01-01
      retourner DATE_SQL("select cast(date '1900-01-01' + to_days(?::integer) as varchar)", {entier(v)}, base)
    finsi
    locale d = NORMALISER_DATE(chaine(v))
    locale r = nul
    essayer
      r = RV(nul, "select cast(?::timestamp as varchar)", {d})
    capturer e
      ERREUR_SQL(241, "Échec de la conversion de la date et/ou de l'heure à partir d'une chaîne de caractères ('" + COURT(chaine(v), 30) + "').")
    finessayer
    retourner DATE_FORME(r, base)
  cas base = "uniqueidentifier"
    retourner chaine(v)
  cas base = "varbinary" ou base = "binary"
    retourner chaine(v)
  fincas
retourner v

fonction FORMAT_NOMBRE(v)
  si EST_ENTIER(v)
    retourner chaine(entier(v))
  finsi
retourner chaine(v)

fonction DATE_FORME(r, base)
  si r = nul
    retourner nul
  finsi
  si base = "date"
    retourner gauche(r, 10)
  finsi
  si base = "time"
    retourner sisinon(#r > 11, souschaine(r, 12), r)
  finsi
  si #r = 10
    retourner r + " 00:00:00"
  finsi
retourner r

fonction DATE_SQL(sql, params, base)
  locale r = nul
  essayer
    r = RV(nul, sql, params)
  capturer e
    ERREUR_SQL(241, "Calcul de date impossible : " + COURT(e, 80))
  finessayer
retourner DATE_FORME(r, base)

&&
&& Évaluation : analyseur de Pratt
&&

fonction EVAL_SQL(dbg, toks, d, f)
  && évalue l'expression toks[d..f] dans le contexte du débogueur
  si d > f
    retourner nul
  finsi
  locale P = {toks = toks, i = d, f = f, dbg = dbg}
  locale v = EV_EXPR(P, 0)
retourner v

fonction EV_TEXTE(dbg, texte)
  locale tk = JETONS_TEXTE(nul, texte)
retourner EVAL_SQL(dbg, tk, 1, #tk)

fonction EV_JETON(P)
  si P.i > P.f
    retourner nul
  finsi
retourner P.toks[P.i]

fonction EV_PREC(P)
  && précédence de l'opérateur infixe courant (0 : fin d'expression)
  locale j = EV_JETON(P)
  si j = nul
    retourner 0
  finsi
  locale o = j.o
  locale u = j.u
  si j.k = "W"
    si u = "OR"
      retourner 1
    finsi
    si u = "AND"
      retourner 2
    finsi
    si u = "IS" ou u = "IN" ou u = "LIKE" ou u = "BETWEEN"
      retourner 4
    finsi
    si u = "NOT" et P.i < P.f
      locale u2 = P.toks[P.i + 1].u
      si u2 = "IN" ou u2 = "LIKE" ou u2 = "BETWEEN"
        retourner 4
      finsi
    finsi
    si u = "COLLATE"
      retourner 9
    finsi
    retourner 0
  finsi
  si o = "=" ou o = "<>" ou o = "!=" ou o = "<" ou o = ">" ou o = "<=" ou o = ">=" ou o = "!<" ou o = "!>"
    retourner 4
  finsi
  si o = "+" ou o = "-" ou o = "&" ou o = "|" ou o = "^"
    retourner 5
  finsi
  si o = "*" ou o = "/" ou o = "%"
    retourner 6
  finsi
retourner 0

fonction EV_EXPR(P, prec)
  locale g = EV_UNAIRE(P)
  tantque vrai
    locale p2 = EV_PREC(P)
    si p2 = 0 ou p2 <= prec
      sortir
    finsi
    g = EV_INFIXE(P, g, p2)
  fintantque
retourner g

fonction EV_UNAIRE(P)
  locale j = EV_JETON(P)
  si j = nul
    retourner nul
  finsi
  si j.k = "W" et j.u = "NOT"
    P.i += 1
    retourner TV_NON(EV_EXPR(P, 3))
  finsi
  si j.o = "-"
    P.i += 1
    locale v = EV_EXPR(P, 7)
    si v = nul
      retourner nul
    finsi
    si EST_SYM(v)
      retourner SYM("-" + v.sym, sisinon(v.est = nul, nul, -v.est))
    finsi
    retourner -NUM(v)
  finsi
  si j.o = "+"
    P.i += 1
    retourner EV_EXPR(P, 7)
  finsi
  si j.o = "~"
    P.i += 1
    locale v = EV_EXPR(P, 7)
    si v = nul ou EST_SYM(v)
      retourner v
    finsi
    retourner sisinon(NUM(v) = 0, 1, 0)
  finsi
retourner EV_PRIMAIRE(P)

fonction NUM(v)
  si type(v) = "nombre"
    retourner v
  finsi
  si type(v) = "logique"
    retourner sisinon(v, 1, 0)
  finsi
  si EST_NUMERIQUE(v)
    retourner nombre(rogner(v))
  finsi
  ERREUR_SQL(245, "Échec de la conversion de la valeur '" + COURT(chaine(v), 40) + "' en type de données int.")
retourner 0

fonction EV_PARENTHESE_FIN(P)
  && indice de la parenthèse fermante correspondant à la parenthèse ouvrante en P.i
  locale dp = 0
  locale k = P.i
  tantque k <= P.f
    si P.toks[k].o = "("
      dp += 1
    sinonsi P.toks[k].o = ")"
      dp -= 1
      si dp = 0
        retourner k
      finsi
    finsi
    k += 1
  fintantque
retourner P.f

fonction EV_ARGUMENTS(P)
  && P.i sur « ( » : liste des plages d'arguments {d, f} ; P.i après « ) »
  locale fin = EV_PARENTHESE_FIN(P)
  locale args = {}
  locale dp = 0
  locale debut = P.i + 1
  pour k = P.i + 1 a fin - 1
    locale o = P.toks[k].o
    si o = "("
      dp += 1
    sinonsi o = ")"
      dp -= 1
    sinonsi o = "," et dp = 0
      inserer(args, {d = debut, f = k - 1})
      debut = k + 1
    finsi
  suivant
  si fin - 1 >= debut
    inserer(args, {d = debut, f = fin - 1})
  finsi
  P.i = fin + 1
retourner args

fonction EV_PRIMAIRE(P)
  locale j = EV_JETON(P)
  locale dbg = P.dbg
  P.i += 1
  faire cas
  cas j.k = "N"
    retourner nombre(j.o)
  cas j.k = "S"
    retourner VALEUR_CHAINE(j.o)
  cas j.k = "V"
    retourner DBG_LIRE_VARIABLE(dbg, j.o)
  cas j.o = "("
    P.i -= 1
    si P.i + 1 <= P.f et (P.toks[P.i + 1].u = "SELECT" ou P.toks[P.i + 1].u = "WITH")
      && sous-requête scalaire : estimée
      locale fin = EV_PARENTHESE_FIN(P)
      locale v = EV_SOUS_REQUETE(P, P.i + 1, fin - 1)
      P.i = fin + 1
      retourner v
    finsi
    locale fin = EV_PARENTHESE_FIN(P)
    locale sous = {toks = P.toks, i = P.i + 1, f = fin - 1, dbg = dbg}
    locale v = EV_EXPR(sous, 0)
    P.i = fin + 1
    retourner v
  cas j.k = "W" ou j.k = "I"
    locale u = j.u
    si u = "NULL"
      retourner nul
    finsi
    si u = "CASE"
      retourner EV_CASE(P)
    finsi
    si u = "EXISTS"
      locale fin = EV_PARENTHESE_FIN(P)
      locale E = DBG_ESTIMER_PLAGE(dbg, P.toks, P.i + 1, fin - 1)
      P.i = fin + 1
      si E <> nul et E.lignes <> nul
        locale v = SYM("EXISTS(…) : ≈ " + NB(E.lignes) + " ligne(s)", sisinon(E.lignes >= 0.5, 1, 0))
        v.booleen = vrai
        retourner v
      finsi
      retourner SYM("EXISTS(…)", nul)
    finsi
    si u = "CURRENT_TIMESTAMP"
      retourner DATE_MAINTENANT()
    finsi
    si u = "CURRENT_USER" ou u = "SESSION_USER" ou u = "SYSTEM_USER" ou u = "USER"
      retourner "atlas_debogueur"
    finsi
    si P.i <= P.f et P.toks[P.i].o = "(" et j.k = "W"
      retourner EV_FONCTION(P, u)
    finsi
    && référence de colonne [alias.]colonne
    locale nom = NOM_PARTIE(j)
    tantque P.i + 1 <= P.f et P.toks[P.i].o = "."
      nom = nom + "." + NOM_PARTIE(P.toks[P.i + 1])
      P.i += 2
    fintantque
    && pseudo-colonne d'une table temporaire/variable table connue : symbolique
    retourner SYM(nom, nul)
  cas j.o = "*"
    retourner SYM("*", nul)
  fincas
  ERREUR_SQL(102, "Syntaxe incorrecte près de '" + j.o + "'.")
retourner nul

fonction EV_SOUS_REQUETE(P, d, f)
  locale E = DBG_ESTIMER_PLAGE(P.dbg, P.toks, d, f)
  locale t = COURT(TEXTE_TOKS(P.toks, d, f), 60)
  si E = nul
    retourner SYM("(" + t + ")", nul)
  finsi
  && agrégat COUNT : la valeur estimée est le nombre de lignes avant agrégation
  locale u = majuscule(t)
  si commencepar(u, "SELECT COUNT") ou commencepar(u, "SELECT COUNT_BIG")
    retourner SYM("COUNT(…)", sisinon(E.avant_agregat = nul, E.lignes, E.avant_agregat))
  finsi
retourner SYM("(" + t + ") ≈ " + NB(E.lignes) + " ligne(s)", nul)

fonction EV_CASE(P)
  && CASE [expr] WHEN a THEN b … [ELSE c] END
  locale dbg = P.dbg
  locale simple = nul
  locale a_simple = faux
  si EV_JETON(P) <> nul et EV_JETON(P).u <> "WHEN"
    simple = EV_EXPR(P, 0)
    a_simple = vrai
  finsi
  locale resultat = nul
  locale trouve = faux
  locale symbolique = faux
  tantque P.i <= P.f
    locale j = EV_JETON(P)
    si j.u = "WHEN"
      P.i += 1
      locale c = EV_EXPR(P, 0)
      si EV_JETON(P) <> nul et EV_JETON(P).u = "THEN"
        P.i += 1
      finsi
      locale r = EV_EXPR(P, 0)
      si non trouve
        locale ok = nul
        si a_simple
          ok = TV_COMPARER(simple, c, "=")
        sinon
          ok = c
        finsi
        si EST_SYM(ok)
          si non symbolique
            resultat = SYM("CASE … → " + sisinon(EST_SYM(r), r.sym, SQL_LITTERAL(r)) + " ?", nul)
            symbolique = vrai
          finsi
        sinonsi ok = vrai et non symbolique
          resultat = r
          trouve = vrai
        finsi
      finsi
    sinonsi j.u = "ELSE"
      P.i += 1
      locale r = EV_EXPR(P, 0)
      si non trouve et non symbolique
        resultat = r
        trouve = vrai
      finsi
    sinonsi j.u = "END"
      P.i += 1
      sortir
    sinon
      P.i += 1
    finsi
  fintantque
retourner resultat

fonction EV_INFIXE(P, g, prec)
  locale j = EV_JETON(P)
  locale o = j.o
  locale u = j.u
  P.i += 1
  si j.k = "W"
    faire cas
    cas u = "AND"
      retourner TV_ET(g, EV_EXPR(P, 2))
    cas u = "OR"
      retourner TV_OU(g, EV_EXPR(P, 1))
    cas u = "COLLATE"
      P.i += 1
      retourner g
    cas u = "IS"
      locale non_ = faux
      si EV_JETON(P) <> nul et EV_JETON(P).u = "NOT"
        non_ = vrai
        P.i += 1
      finsi
      P.i += 1                         && NULL
      si EST_SYM(g)
        locale s = SYM(g.sym + " IS " + sisinon(non_, "NOT ", "") + "NULL", nul)
        retourner s
      finsi
      retourner sisinon(non_, g <> nul, g = nul)
    cas u = "NOT" ou u = "IN" ou u = "LIKE" ou u = "BETWEEN"
      locale non_ = faux
      si u = "NOT"
        non_ = vrai
        u = EV_JETON(P).u
        P.i += 1
      finsi
      locale r = nul
      si u = "IN"
        r = EV_IN(P, g)
      sinonsi u = "LIKE"
        locale motif = EV_EXPR(P, 5)
        si EV_JETON(P) <> nul et EV_JETON(P).u = "ESCAPE"
          P.i += 1
          EV_EXPR(P, 5)
        finsi
        r = TV_LIKE(g, motif)
      sinon
        locale a = EV_EXPR(P, 5)
        si EV_JETON(P) <> nul et EV_JETON(P).u = "AND"
          P.i += 1
        finsi
        locale b = EV_EXPR(P, 5)
        r = TV_ET(TV_COMPARER(g, a, ">="), TV_COMPARER(g, b, "<="))
      finsi
      retourner sisinon(non_, TV_NON(r), r)
    fincas
  finsi
  locale d = EV_EXPR(P, prec)
  si prec = 4
    retourner TV_COMPARER(g, d, o)
  finsi
retourner ARITH(g, d, o)

fonction EV_IN(P, g)
  && IN (liste) ou IN (sous-requête)
  si EV_JETON(P) = nul ou EV_JETON(P).o <> "("
    retourner nul
  finsi
  si P.i + 1 <= P.f et P.toks[P.i + 1].u = "SELECT"
    locale fin = EV_PARENTHESE_FIN(P)
    locale E = DBG_ESTIMER_PLAGE(P.dbg, P.toks, P.i + 1, fin - 1)
    P.i = fin + 1
    retourner SYM("IN (sous-requête ≈ " + sisinon(E = nul, "?", NB(E.lignes)) + " lignes)", nul)
  finsi
  locale args = EV_ARGUMENTS(P)
  locale res = faux
  pour chaque a dans args
    locale v = EVAL_SQL(P.dbg, P.toks, a.d, a.f)
    locale c = TV_COMPARER(g, v, "=")
    res = TV_OU(res, c)
  suivant
retourner res

&&
&& Logique à trois valeurs (vrai, faux, nul = inconnu, symbolique)
&&

fonction TV_NON(a)
  si a = nul
    retourner nul
  finsi
  si EST_SYM(a)
    locale r = SYM("NOT (" + a.sym + ")", sisinon(a.est = nul, nul, 1 - sisinon(a.est > 0, 1, 0)))
    r.booleen = vrai
    retourner r
  finsi
retourner non BOOL(a)

fonction BOOL(a)
  si type(a) = "logique"
    retourner a
  finsi
  si type(a) = "nombre"
    retourner a <> 0
  finsi
retourner a <> nul

fonction TV_ET(a, b)
  si (a <> nul et non EST_SYM(a) et non BOOL(a)) ou (b <> nul et non EST_SYM(b) et non BOOL(b))
    retourner faux
  finsi
  si EST_SYM(a) ou EST_SYM(b)
    locale ea = sisinon(EST_SYM(a), a.est, sisinon(a = nul, nul, 1))
    locale eb = sisinon(EST_SYM(b), b.est, sisinon(b = nul, nul, 1))
    locale r = SYM(sisinon(EST_SYM(a), a.sym, SQL_LITTERAL(a)) + " AND " + sisinon(EST_SYM(b), b.sym, SQL_LITTERAL(b)), ;
                   sisinon(ea = nul ou eb = nul, nul, sisinon(ea > 0 et eb > 0, 1, 0)))
    r.booleen = vrai
    retourner r
  finsi
  si a = nul ou b = nul
    retourner nul
  finsi
retourner vrai

fonction TV_OU(a, b)
  si (a <> nul et non EST_SYM(a) et BOOL(a)) ou (b <> nul et non EST_SYM(b) et BOOL(b))
    retourner vrai
  finsi
  si EST_SYM(a) ou EST_SYM(b)
    locale ea = sisinon(EST_SYM(a), a.est, sisinon(a = nul, nul, 0))
    locale eb = sisinon(EST_SYM(b), b.est, sisinon(b = nul, nul, 0))
    locale r = SYM(sisinon(EST_SYM(a), a.sym, SQL_LITTERAL(a)) + " OR " + sisinon(EST_SYM(b), b.sym, SQL_LITTERAL(b)), ;
                   sisinon(ea = nul ou eb = nul, nul, sisinon(ea > 0 ou eb > 0, 1, 0)))
    r.booleen = vrai
    retourner r
  finsi
  si a = nul ou b = nul
    retourner nul
  finsi
retourner faux

fonction TV_COMPARER(a, b, op)
  si a = nul ou b = nul
    retourner nul
  finsi
  si EST_SYM(a) ou EST_SYM(b)
    && avec une estimation numérique : décision « sur estimation »
    locale va = sisinon(EST_SYM(a), a.est, a)
    locale vb = sisinon(EST_SYM(b), b.est, b)
    locale r = SYM(sisinon(EST_SYM(a), a.sym, SQL_LITTERAL(a)) + " " + op + " " + sisinon(EST_SYM(b), b.sym, SQL_LITTERAL(b)), nul)
    r.booleen = vrai
    si va <> nul et vb <> nul et type(va) = "nombre" et type(vb) = "nombre"
      r.est = sisinon(COMPARER_VALEURS(va, vb, op), 1, 0)
    finsi
    retourner r
  finsi
retourner COMPARER_VALEURS(a, b, op)

fonction COMPARER_VALEURS(a, b, op)
  locale c = 0
  si type(a) = "logique"
    a = sisinon(a, 1, 0)
  finsi
  si type(b) = "logique"
    b = sisinon(b, 1, 0)
  finsi
  si type(a) = "nombre" et type(b) = "nombre"
    c = sisinon(a < b, -1, sisinon(a > b, 1, 0))
  sinonsi type(a) = "nombre" ou type(b) = "nombre"
    && conversion implicite de la chaîne vers le nombre (priorité des types)
    locale x = NUM(a)
    locale y = NUM(b)
    c = sisinon(x < y, -1, sisinon(x > y, 1, 0))
  sinon
    && classement insensible à la casse, espaces de fin ignorés (règle ANSI)
    locale x = majuscule(rognerd(chaine(a)))
    locale y = majuscule(rognerd(chaine(b)))
    si EST_DATE_TEXTE(x) et EST_DATE_TEXTE(y)
      x = NORMALISER_DATE(x)
      y = NORMALISER_DATE(y)
    finsi
    c = sisinon(x < y, -1, sisinon(x > y, 1, 0))
  finsi
  faire cas
  cas op = "="
    retourner c = 0
  cas op = "<>" ou op = "!="
    retourner c <> 0
  cas op = "<" ou op = "!>"
    retourner sisinon(op = "<", c < 0, c <= 0)
  cas op = ">" ou op = "!<"
    retourner sisinon(op = ">", c > 0, c >= 0)
  cas op = "<="
    retourner c <= 0
  cas op = ">="
    retourner c >= 0
  fincas
retourner faux

fonction TV_LIKE(a, motif)
  si a = nul ou motif = nul
    retourner nul
  finsi
  si EST_SYM(a) ou EST_SYM(motif)
    locale r = SYM(sisinon(EST_SYM(a), a.sym, SQL_LITTERAL(a)) + " LIKE " + sisinon(EST_SYM(motif), motif.sym, SQL_LITTERAL(motif)), nul)
    r.booleen = vrai
    retourner r
  finsi
  locale r = faux
  essayer
    && [abc] et [^abc] de T-SQL : traduits en expression régulière
    locale m = chaine(motif)
    si "[" $ m
      locale re = "^" + remplacertexte(remplacertexte(remplacertexte(remplacertexte(m, ".", "\."), "%", ".*"), "_", "."), "[^", "[^") + "$"
      r = RV(nul, "select regexp_matches(?, ?, 'i')", {chaine(a), re})
    sinon
      r = RV(nul, "select ? ilike ?", {chaine(a), m})
    finsi
  capturer e
    r = faux
  finessayer
retourner r

fonction ARITH(a, b, op)
  si a = nul ou b = nul
    retourner nul
  finsi
  si EST_SYM(a) ou EST_SYM(b)
    locale va = sisinon(EST_SYM(a), a.est, a)
    locale vb = sisinon(EST_SYM(b), b.est, b)
    locale est = nul
    si type(va) = "nombre" et type(vb) = "nombre"
      essayer
        est = ARITH(va, vb, op)
      capturer e
      finessayer
    finsi
    retourner SYM(sisinon(EST_SYM(a), a.sym, SQL_LITTERAL(a)) + " " + op + " " + sisinon(EST_SYM(b), b.sym, SQL_LITTERAL(b)), est)
  finsi
  si op = "+" et type(a) = "chaine" et type(b) = "chaine"
    retourner a + b
  finsi
  && date + nombre : jours
  si op = "+" ou op = "-"
    si type(a) = "chaine" et EST_DATE_TEXTE(a) et type(b) = "nombre"
      retourner DATE_SQL("select cast(?::timestamp + to_days(?::integer) as varchar)", {NORMALISER_DATE(a), entier(sisinon(op = "-", -b, b))}, sisinon(#a = 10, "date", "datetime"))
    finsi
  finsi
  locale x = NUM(a)
  locale y = NUM(b)
  faire cas
  cas op = "+"
    retourner x + y
  cas op = "-"
    retourner x - y
  cas op = "*"
    retourner x * y
  cas op = "/"
    si y = 0
      ERREUR_SQL(8134, "Division par zéro.")
    finsi
    si EST_ENTIER(x) et EST_ENTIER(y)
      locale q = x / y
      retourner sisinon(q >= 0, plancher(q), -plancher(-q))
    finsi
    retourner x / y
  cas op = "%"
    si y = 0
      ERREUR_SQL(8134, "Division par zéro.")
    finsi
    retourner x - y * sisinon(x / y >= 0, plancher(x / y), -plancher(-x / y))
  cas op = "&" ou op = "|" ou op = "^"
    retourner BITS(entier(x), entier(y), op)
  fincas
retourner nul

fonction BITS(x, y, op)
  locale r = 0
  locale p = 1
  tantque x > 0 ou y > 0
    locale bx = mod(x, 2)
    locale by = mod(y, 2)
    locale b = 0
    si op = "&"
      b = sisinon(bx = 1 et by = 1, 1, 0)
    sinonsi op = "|"
      b = sisinon(bx = 1 ou by = 1, 1, 0)
    sinon
      b = sisinon(bx <> by, 1, 0)
    finsi
    r += b * p
    p = p * 2
    x = entier(x / 2)
    y = entier(y / 2)
  fintantque
retourner r

&&
&& Fonctions intégrées
&&

fonction PARTIES_DATE()
retourner ENSEMBLE({"YEAR", "YY", "YYYY", "QUARTER", "QQ", "Q", "MONTH", "MM", "M", "DAYOFYEAR", "DY", "Y", "DAY", "DD", "D", ;
  "WEEK", "WK", "WW", "WEEKDAY", "DW", "HOUR", "HH", "MINUTE", "MI", "N", "SECOND", "SS", "S", "MILLISECOND", "MS", ;
  "MICROSECOND", "MCS", "NANOSECOND", "NS", "ISO_WEEK", "ISOWK", "ISOWW"})

fonction PARTIE_DATE(p)
  locale u = majuscule(p)
  faire cas
  cas u = "YY" ou u = "YYYY" ou u = "YEAR"
    retourner "year"
  cas u = "QQ" ou u = "Q" ou u = "QUARTER"
    retourner "quarter"
  cas u = "MM" ou u = "M" ou u = "MONTH"
    retourner "month"
  cas u = "DY" ou u = "Y" ou u = "DAYOFYEAR"
    retourner "dayofyear"
  cas u = "DD" ou u = "D" ou u = "DAY"
    retourner "day"
  cas u = "WK" ou u = "WW" ou u = "WEEK"
    retourner "week"
  cas u = "DW" ou u = "WEEKDAY"
    retourner "dayofweek"
  cas u = "HH" ou u = "HOUR"
    retourner "hour"
  cas u = "MI" ou u = "N" ou u = "MINUTE"
    retourner "minute"
  cas u = "SS" ou u = "S" ou u = "SECOND"
    retourner "second"
  cas u = "MS" ou u = "MILLISECOND"
    retourner "millisecond"
  cas u = "ISO_WEEK" ou u = "ISOWK" ou u = "ISOWW"
    retourner "isoweek"
  fincas
retourner "microsecond"

fonction DATE_MAINTENANT()
retourner RV(nul, "select cast(date_trunc('millisecond', localtimestamp) as varchar)", nul)

fonction EV_FONCTION(P, nom)
  locale dbg = P.dbg
  && fonctions à arguments particuliers
  si nom = "CAST" ou nom = "TRY_CAST"
    locale fin = EV_PARENTHESE_FIN(P)
    locale k = fin - 1
    locale dp = 0
    locale pas_ = P.i + 1
    && AS de niveau 0
    pour m = P.i + 1 a fin - 1
      si P.toks[m].o = "("
        dp += 1
      sinonsi P.toks[m].o = ")"
        dp -= 1
      sinonsi dp = 0 et P.toks[m].u = "AS"
        pas_ = m
      finsi
    suivant
    locale v = EVAL_SQL(dbg, P.toks, P.i + 1, pas_ - 1)
    locale typ = TEXTE_COMPACT(P.toks, pas_ + 1, fin - 1)
    P.i = fin + 1
    si nom = "TRY_CAST"
      locale r = nul
      essayer
        r = CONVERTIR(v, typ)
      capturer e
        r = nul
      finessayer
      retourner r
    finsi
    retourner CONVERTIR(v, typ)
  finsi
  si nom = "CONVERT" ou nom = "TRY_CONVERT"
    locale args = EV_ARGUMENTS(P)
    si #args < 2
      retourner nul
    finsi
    locale typ = TEXTE_COMPACT(P.toks, args[1].d, args[1].f)
    locale v = EVAL_SQL(dbg, P.toks, args[2].d, args[2].f)
    locale style = sisinon(#args >= 3, EVAL_SQL(dbg, P.toks, args[3].d, args[3].f), nul)
    locale r = nul
    essayer
      r = CONVERTIR(v, typ)
      si style <> nul et type(r) = "chaine" et EST_DATE_TEXTE(chaine(v)) et non EST_SYM(v)
        r = STYLE_DATE(chaine(v), style, r)
      finsi
    capturer e
      si nom = "CONVERT"
        erreur(e)
      finsi
      r = nul
    finessayer
    retourner r
  finsi
  si nom = "DATEADD" ou nom = "DATEDIFF" ou nom = "DATEDIFF_BIG" ou nom = "DATEPART" ou nom = "DATENAME" ou nom = "DATETRUNC" ou nom = "DATE_BUCKET"
    locale args = EV_ARGUMENTS(P)
    locale partie = PARTIE_DATE(P.toks[args[1].d].o)
    && valeurs rangées par position (inserer() ignore les NULL)
    locale vals = {n = #args - 1}
    pour k = 2 a #args
      vals[k - 1] = EVAL_SQL(dbg, P.toks, args[k].d, args[k].f)
    suivant
    retourner FONCTION_DATE(nom, partie, vals)
  finsi
  locale args = EV_ARGUMENTS(P)
  && fonctions d'agrégat, de fenêtrage ou de table : symboliques (calculées sur les lignes)
  si nom = "COUNT" ou nom = "COUNT_BIG" ou nom = "SUM" ou nom = "AVG" ou nom = "MIN" ou nom = "MAX" ou nom = "STRING_AGG" ;
     ou nom = "ROW_NUMBER" ou nom = "RANK" ou nom = "DENSE_RANK" ou nom = "NTILE" ou nom = "LAG" ou nom = "LEAD" ;
     ou nom = "FIRST_VALUE" ou nom = "LAST_VALUE" ou nom = "STDEV" ou nom = "VAR" ou nom = "CHECKSUM_AGG" ou nom = "APPROX_COUNT_DISTINCT" ;
     ou nom = "GROUPING" ou nom = "PERCENTILE_CONT" ou nom = "PERCENTILE_DISC"
    && OVER (…) / WITHIN GROUP (…)
    tantque P.i <= P.f et (P.toks[P.i].u = "OVER" ou P.toks[P.i].u = "WITHIN")
      P.i += 1
      si P.i <= P.f et P.toks[P.i].u = "GROUP"
        P.i += 1
      finsi
      si P.i <= P.f et P.toks[P.i].o = "("
        P.i = EV_PARENTHESE_FIN(P) + 1
      finsi
    fintantque
    retourner SYM(minuscule(nom) + "(…)", nul)
  finsi
  && arguments rangés par position : un NULL garde sa place (inserer() l'ignorerait)
  locale nv = #args
  locale v = {}
  pour k = 1 a nv
    v[k] = EVAL_SQL(dbg, P.toks, args[k].d, args[k].f)
  suivant
  locale a1 = v[1]
  locale a2 = v[2]
  locale a3 = v[3]
  && fonctions tolérantes aux NULL et aux symboles
  faire cas
  cas nom = "ISNULL"
    si EST_SYM(a1)
      retourner SYM("ISNULL(" + a1.sym + ", " + SQL_LITTERAL(a2) + ")", a1.est)
    finsi
    retourner sisinon(a1 = nul, a2, a1)
  cas nom = "COALESCE"
    pour k = 1 a nv
      locale x = v[k]
      si EST_SYM(x)
        retourner SYM("COALESCE(" + x.sym + ", …)", x.est)
      finsi
      si x <> nul
        retourner x
      finsi
    suivant
    retourner nul
  cas nom = "NULLIF"
    si EST_SYM(a1) ou EST_SYM(a2)
      retourner SYM("NULLIF(…)", nul)
    finsi
    si a1 <> nul et a2 <> nul et COMPARER_VALEURS(a1, a2, "=")
      retourner nul
    finsi
    retourner a1
  cas nom = "IIF"
    locale c = a1
    si EST_SYM(c)
      si c.est <> nul
        retourner sisinon(c.est > 0, a2, a3)
      finsi
      retourner SYM("IIF(" + c.sym + ", …)", nul)
    finsi
    retourner sisinon(c = vrai, a2, a3)
  cas nom = "CHOOSE"
    si EST_SYM(a1) ou a1 = nul
      retourner nul
    finsi
    locale k = entier(NUM(a1))
    si k >= 1 et k + 1 <= nv
      retourner v[k + 1]
    finsi
    retourner nul
  cas nom = "CONCAT"
    locale s = ""
    locale sy = faux
    pour k = 1 a nv
      locale x = v[k]
      si EST_SYM(x)
        s = s + "⟨" + x.sym + "⟩"
        sy = vrai
      sinonsi x <> nul
        s = s + TEXTE_VALEUR(x)
      finsi
    suivant
    retourner sisinon(sy, SYM(s, nul), s)
  cas nom = "CONCAT_WS"
    locale parts = {}
    pour k = 2 a nv
      si v[k] <> nul
        inserer(parts, sisinon(EST_SYM(v[k]), "⟨" + v[k].sym + "⟩", TEXTE_VALEUR(v[k])))
      finsi
    suivant
    retourner joindre(parts, sisinon(a1 = nul, "", TEXTE_VALEUR(a1)))
  cas nom = "GETDATE" ou nom = "SYSDATETIME" ou nom = "GETUTCDATE" ou nom = "SYSUTCDATETIME" ou nom = "SYSDATETIMEOFFSET"
    retourner DATE_MAINTENANT()
  cas nom = "NEWID" ou nom = "NEWSEQUENTIALID"
    retourner majuscule(uuid())
  cas nom = "RAND"
    retourner aleatoire()
  cas nom = "SCOPE_IDENTITY" ou nom = "IDENT_CURRENT"
    retourner dbg.identite
  cas nom = "ERROR_MESSAGE" ou nom = "ERROR_NUMBER" ou nom = "ERROR_SEVERITY" ou nom = "ERROR_STATE" ou nom = "ERROR_LINE" ou nom = "ERROR_PROCEDURE"
    si dbg.erreur_cour = nul
      retourner nul
    finsi
    locale e = dbg.erreur_cour
    faire cas
    cas nom = "ERROR_MESSAGE"
      retourner e.message
    cas nom = "ERROR_NUMBER"
      retourner e.numero
    cas nom = "ERROR_SEVERITY"
      retourner e.severite
    cas nom = "ERROR_STATE"
      retourner e.etat
    cas nom = "ERROR_LINE"
      retourner e.ligne
    fincas
    retourner e.procedure
  cas nom = "XACT_STATE"
    retourner sisinon(dbg.trancount > 0, sisinon(dbg.erreur_cour <> nul et dbg.options.XACT_ABORT = "ON", -1, 1), 0)
  cas nom = "OBJECT_ID"
    locale nm = TEXTE_VALEUR(a1)
    locale r = RQ(nul, "select id from objets where upper(nom) = ? limit 1", {majuscule(DERNIER(nm))})
    si commencepar(nm, "tempdb..#") ou commencepar(nm, "#")
      locale tn = majuscule(remplacertexte(nm, "tempdb..", ""))
      retourner sisinon(dbg.temps[tn] <> nul, 100000 + #tn, nul)
    finsi
    retourner sisinon(#r > 0, r[1].id, nul)
  cas nom = "OBJECT_NAME" ou nom = "OBJECT_SCHEMA_NAME" ou nom = "SCHEMA_NAME" ou nom = "COL_NAME" ou nom = "TYPE_NAME" ;
      ou nom = "OBJECTPROPERTY" ou nom = "COLUMNPROPERTY" ou nom = "SERVERPROPERTY" ou nom = "DATABASEPROPERTYEX" ou nom = "HAS_PERMS_BY_NAME" ;
      ou nom = "IS_MEMBER" ou nom = "IS_SRVROLEMEMBER" ou nom = "SESSION_CONTEXT" ou nom = "CONTEXT_INFO" ou nom = "INDEXPROPERTY" ou nom = "COLUMNS_UPDATED"
    retourner SYM(minuscule(nom) + "(…)", nul)
  cas nom = "DB_NAME"
    retourner sisinon(CHAMP_OU(dbg.ctx, "base", "") = "", "master", CHAMP_OU(dbg.ctx, "base", ""))
  cas nom = "DB_ID"
    retourner 5
  cas nom = "SUSER_SNAME" ou nom = "SUSER_NAME" ou nom = "USER_NAME" ou nom = "ORIGINAL_LOGIN" ou nom = "HOST_NAME" ou nom = "APP_NAME"
    retourner sisinon(nom = "APP_NAME", "Atlas SQL (débogueur)", sisinon(nom = "HOST_NAME", "ATLAS", "atlas_debogueur"))
  cas nom = "UPDATE"
    retourner SYM("UPDATE(colonne) dans le déclencheur", nul)
  cas nom = "TRIGGER_NESTLEVEL"
    retourner 1
  fincas
  && propagation : un argument symbolique rend le résultat symbolique (sauf estimation)
  pour k = 1 a nv
    si EST_SYM(v[k])
      retourner SYM(minuscule(nom) + "(" + v[k].sym + "…)", nul)
    finsi
  suivant
  && NULL en entrée : NULL en sortie (fonctions scalaires, hors CONCAT, ISNULL…)
  pour k = 1 a nv
    si v[k] = nul et nom <> "CONCAT" et nom <> "CONCAT_WS" et nom <> "GREATEST" et nom <> "LEAST" et nom <> "REPLACE" et nom <> "STUFF" ;
       et nom <> "ROUND" et nom <> "STR" et nom <> "CHARINDEX" et nom <> "LOG" et nom <> "EOMONTH" et nom <> "QUOTENAME"
      retourner nul
    finsi
  suivant
  faire cas
  cas nom = "LEN"
    retourner #rognerd(TEXTE_VALEUR(a1))
  cas nom = "DATALENGTH"
    retourner #TEXTE_VALEUR(a1)
  cas nom = "UPPER"
    retourner majuscule(TEXTE_VALEUR(a1))
  cas nom = "LOWER"
    retourner minuscule(TEXTE_VALEUR(a1))
  cas nom = "LTRIM"
    retourner rognerg(TEXTE_VALEUR(a1))
  cas nom = "RTRIM"
    retourner rognerd(TEXTE_VALEUR(a1))
  cas nom = "TRIM"
    retourner rogner(TEXTE_VALEUR(a1))
  cas nom = "LEFT"
    retourner gauche(TEXTE_VALEUR(a1), max(0, entier(NUM(a2))))
  cas nom = "RIGHT"
    retourner droite(TEXTE_VALEUR(a1), max(0, entier(NUM(a2))))
  cas nom = "SUBSTRING"
    locale s = TEXTE_VALEUR(a1)
    locale d = entier(NUM(a2))
    locale l = entier(NUM(a3))
    si d < 1
      l = l + d - 1
      d = 1
    finsi
    si l <= 0 ou d > #s
      retourner ""
    finsi
    retourner souschaine(s, d, l)
  cas nom = "REPLACE"
    si a2 = nul ou a3 = nul
      retourner nul
    finsi
    retourner REMPLACER_CASSE(TEXTE_VALEUR(a1), TEXTE_VALEUR(a2), TEXTE_VALEUR(a3))
  cas nom = "CHARINDEX"
    locale debut = sisinon(a3 = nul, 1, max(1, entier(NUM(a3))))
    locale s = majuscule(TEXTE_VALEUR(a2))
    locale pz = position(majuscule(TEXTE_VALEUR(a1)), souschaine(s, debut))
    retourner sisinon(pz = 0, 0, pz + debut - 1)
  cas nom = "PATINDEX"
    locale m = remplacertexte(remplacertexte(TEXTE_VALEUR(a1), "%", ""), "_", "")
    retourner position(majuscule(m), majuscule(TEXTE_VALEUR(a2)))
  cas nom = "REPLICATE"
    si a1 = nul ou a2 = nul
      retourner nul
    finsi
    retourner repliquer(TEXTE_VALEUR(a1), max(0, entier(NUM(a2))))
  cas nom = "SPACE"
    retourner espace(max(0, entier(NUM(a1))))
  cas nom = "REVERSE"
    locale s = TEXTE_VALEUR(a1)
    locale r = ""
    pour k = #s a 1 pas -1
      r = r + souschaine(s, k, 1)
    suivant
    retourner r
  cas nom = "STUFF"
    locale s = TEXTE_VALEUR(a1)
    locale d = entier(NUM(a2))
    locale l = entier(NUM(a3))
    locale ins = sisinon(v[4] <> nul, TEXTE_VALEUR(v[4]), "")
    si d < 1 ou d > #s
      retourner nul
    finsi
    retourner gauche(s, d - 1) + ins + souschaine(s, d + l)
  cas nom = "STR"
    locale lg = sisinon(a2 = nul, 10, entier(NUM(a2)))
    locale dec = sisinon(a3 = nul, 0, entier(NUM(a3)))
    locale s = FORMAT_NOMBRE(arrondi(NUM(a1), dec))
    si #s < lg
      s = espace(lg - #s) + s
    finsi
    retourner s
  cas nom = "FORMAT"
    retourner FORMAT_SQL(a1, TEXTE_VALEUR(a2))
  cas nom = "QUOTENAME"
    locale q = sisinon(a2 = nul, "[", TEXTE_VALEUR(a2))
    si q = "'"
      retourner "'" + remplacertexte(TEXTE_VALEUR(a1), "'", "''") + "'"
    finsi
    retourner "[" + remplacertexte(TEXTE_VALEUR(a1), "]", "]]") + "]"
  cas nom = "ASCII" ou nom = "UNICODE"
    retourner code(TEXTE_VALEUR(a1))
  cas nom = "CHAR" ou nom = "NCHAR"
    retourner car(entier(NUM(a1)))
  cas nom = "STRING_ESCAPE"
    retourner remplacertexte(TEXTE_VALEUR(a1), "\"", "\\\"")
  cas nom = "TRANSLATE"
    locale s = TEXTE_VALEUR(a1)
    locale de = TEXTE_VALEUR(a2)
    locale vers = TEXTE_VALEUR(a3)
    pour k = 1 a min(#de, #vers)
      s = remplacertexte(s, souschaine(de, k, 1), souschaine(vers, k, 1))
    suivant
    retourner s
  cas nom = "SOUNDEX" ou nom = "DIFFERENCE" ou nom = "COMPRESS" ou nom = "DECOMPRESS" ou nom = "HASHBYTES" ou nom = "CHECKSUM" ou nom = "BINARY_CHECKSUM"
    retourner SYM(minuscule(nom) + "(…)", nul)
  cas nom = "ABS"
    retourner abs(NUM(a1))
  cas nom = "ROUND"
    locale dec = sisinon(a2 = nul, 0, entier(NUM(a2)))
    si a3 <> nul et NUM(a3) <> 0
      locale f = PUISS(10, dec)
      retourner sisinon(NUM(a1) >= 0, plancher(NUM(a1) * f), -plancher(-NUM(a1) * f)) / f
    finsi
    retourner arrondi(NUM(a1), dec)
  cas nom = "FLOOR"
    retourner plancher(NUM(a1))
  cas nom = "CEILING"
    retourner plafond(NUM(a1))
  cas nom = "POWER"
    retourner exp(NUM(a2) * log(NUM(a1)))
  cas nom = "SQRT"
    retourner racine(NUM(a1))
  cas nom = "SQUARE"
    retourner NUM(a1) * NUM(a1)
  cas nom = "SIGN"
    retourner sisinon(NUM(a1) > 0, 1, sisinon(NUM(a1) < 0, -1, 0))
  cas nom = "LOG"
    retourner sisinon(a2 = nul, log(NUM(a1)), log(NUM(a1), NUM(a2)))
  cas nom = "LOG10"
    retourner log(NUM(a1), 10)
  cas nom = "EXP"
    retourner exp(NUM(a1))
  cas nom = "PI"
    retourner pi()
  cas nom = "SIN" ou nom = "COS" ou nom = "TAN"
    retourner sisinon(nom = "SIN", sin(NUM(a1)), sisinon(nom = "COS", cos(NUM(a1)), tan(NUM(a1))))
  cas nom = "GREATEST" ou nom = "LEAST"
    locale r = nul
    pour k = 1 a nv
      locale x = v[k]
      si x <> nul et (r = nul ou COMPARER_VALEURS(x, r, sisinon(nom = "GREATEST", ">", "<")))
        r = x
      finsi
    suivant
    retourner r
  cas nom = "ISNUMERIC"
    retourner sisinon(EST_NUMERIQUE(a1), 1, 0)
  cas nom = "ISDATE"
    locale ok = 0
    essayer
      CONVERTIR(a1, "datetime")
      ok = 1
    capturer e
    finessayer
    retourner ok
  cas nom = "ISJSON"
    locale ok = 0
    essayer
      dejson(TEXTE_VALEUR(a1))
      ok = 1
    capturer e
    finessayer
    retourner ok
  cas nom = "JSON_VALUE"
    locale r = nul
    essayer
      r = RV(nul, "select json_extract_string(?::json, ?)", {TEXTE_VALEUR(a1), remplacertexte(TEXTE_VALEUR(a2), "lax ", "")})
    capturer e
    finessayer
    retourner r
  cas nom = "JSON_QUERY" ou nom = "JSON_MODIFY" ou nom = "OPENJSON" ou nom = "STRING_SPLIT" ou nom = "GENERATE_SERIES"
    retourner SYM(minuscule(nom) + "(…)", nul)
  cas nom = "YEAR" ou nom = "MONTH" ou nom = "DAY"
    retourner FONCTION_DATE("DATEPART", PARTIE_DATE(nom), {n = 1, a1})
  cas nom = "EOMONTH"
    locale d = NORMALISER_DATE(TEXTE_VALEUR(a1))
    retourner DATE_SQL("select cast(last_day(?::date + to_months(?::integer)) as varchar)", {d, sisinon(a2 = nul, 0, entier(NUM(a2)))}, "date")
  cas nom = "DATEFROMPARTS"
    retourner DATE_SQL("select cast(make_date(?::integer, ?::integer, ?::integer) as varchar)", {entier(NUM(a1)), entier(NUM(a2)), entier(NUM(a3))}, "date")
  cas nom = "DATETIMEFROMPARTS" ou nom = "DATETIME2FROMPARTS" ou nom = "SMALLDATETIMEFROMPARTS"
    retourner DATE_SQL("select cast(make_timestamp(?::bigint, ?::bigint, ?::bigint, ?::bigint, ?::bigint, ?::double) as varchar)", ;
                       {entier(NUM(a1)), entier(NUM(a2)), entier(NUM(a3)), entier(NUM(sisinon(v[4] = nul, 0, v[4]))), entier(NUM(sisinon(v[5] = nul, 0, v[5]))), NUM(sisinon(v[6] = nul, 0, v[6]))}, "datetime")
  cas nom = "ISOWEEK"
    retourner FONCTION_DATE("DATEPART", "isoweek", {n = 1, a1})
  cas nom = "SWITCHOFFSET" ou nom = "TODATETIMEOFFSET" ou nom = "AT"
    retourner a1
  fincas
  && fonction utilisateur (dbo.f(…)) ou inconnue : symbolique, signalée
  locale tx = {}
  pour k = 1 a nv
    inserer(tx, SQL_LITTERAL(v[k]))
  suivant
  locale r = SYM(nom + "(" + joindre(tx, ", ") + ")", nul)
  r.fonction = vrai
retourner r

fonction LISTE_TEXTES(v)
  locale r = {}
  pour chaque x dans v
    inserer(r, SQL_LITTERAL(x))
  suivant
retourner r

fonction TEXTE_VALEUR(v)
  si v = nul
    retourner ""
  finsi
  si EST_SYM(v)
    retourner "⟨" + v.sym + "⟩"
  finsi
  si type(v) = "nombre"
    retourner FORMAT_NOMBRE(v)
  finsi
  si type(v) = "logique"
    retourner sisinon(v, "1", "0")
  finsi
retourner chaine(v)

fonction FONCTION_DATE(nom, partie, vals)
  locale a = vals[1]
  locale b = vals[2]
  pour k = 1 a sisinon(vals.n = nul, 2, vals.n)
    locale x = vals[k]
    si EST_SYM(x)
      retourner SYM(minuscule(nom) + "(" + partie + ", …)", nul)
    finsi
  suivant
  faire cas
  cas nom = "DATEADD"
    si a = nul ou b = nul
      retourner nul
    finsi
    locale n = entier(NUM(a))
    locale d = NORMALISER_DATE(TEXTE_VALEUR(b))
    locale fn = "to_days(?::bigint)"
    faire cas
    cas partie = "year"
      fn = "to_years(?::integer)"
    cas partie = "quarter"
      fn = "to_months(?::integer * 3)"
    cas partie = "month"
      fn = "to_months(?::integer)"
    cas partie = "week"
      fn = "to_days(?::bigint * 7)"
    cas partie = "hour"
      fn = "to_hours(?::bigint)"
    cas partie = "minute"
      fn = "to_minutes(?::bigint)"
    cas partie = "second"
      fn = "to_seconds(?::double)"
    cas partie = "millisecond"
      fn = "to_milliseconds(?::double)"
    fincas
    retourner DATE_SQL("select cast(?::timestamp + " + fn + " as varchar)", {d, n}, sisinon(#d = 10, "date", "datetime"))
  cas nom = "DATEDIFF" ou nom = "DATEDIFF_BIG"
    si a = nul ou b = nul
      retourner nul
    finsi
    locale p = sisinon(partie = "dayofyear" ou partie = "dayofweek", "day", partie)
    locale r = nul
    essayer
      r = RV(nul, "select date_diff(?, ?::timestamp, ?::timestamp)", {p, NORMALISER_DATE(TEXTE_VALEUR(a)), NORMALISER_DATE(TEXTE_VALEUR(b))})
    capturer e
      ERREUR_SQL(241, "DATEDIFF : date invalide.")
    finessayer
    retourner r
  cas nom = "DATEPART" ou nom = "DATENAME"
    si a = nul
      retourner nul
    finsi
    locale r = nul
    essayer
      r = RV(nul, "select date_part(?, ?::timestamp)", {partie, NORMALISER_DATE(TEXTE_VALEUR(a))})
    capturer e
      ERREUR_SQL(241, "DATEPART : date invalide.")
    finessayer
    si partie = "dayofweek"
      r = r + 1                       && SET DATEFIRST 7 (dimanche = 1)
    finsi
    si nom = "DATENAME"
      si partie = "month"
        retourner {"janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre", "octobre", "novembre", "décembre"}[entier(r)]
      finsi
      si partie = "dayofweek"
        retourner {"dimanche", "lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi"}[entier(r)]
      finsi
      retourner chaine(r)
    finsi
    retourner r
  cas nom = "DATETRUNC"
    si a = nul
      retourner nul
    finsi
    retourner DATE_SQL("select cast(date_trunc(?, ?::timestamp) as varchar)", {partie, NORMALISER_DATE(TEXTE_VALEUR(a))}, "datetime")
  fincas
retourner SYM(minuscule(nom) + "(…)", nul)

fonction STYLE_DATE(d, style, defaut)
  && styles CONVERT usuels (103 jj/mm/aaaa, 112 aaaammjj, 120/121 ODBC, 23 aaaa-mm-jj, 108 hh:mi:ss)
  locale t = NORMALISER_DATE(d)
  locale s = entier(NUM(style))
  faire cas
  cas s = 103
    retourner souschaine(t, 9, 2) + "/" + souschaine(t, 6, 2) + "/" + gauche(t, 4)
  cas s = 101
    retourner souschaine(t, 6, 2) + "/" + souschaine(t, 9, 2) + "/" + gauche(t, 4)
  cas s = 104
    retourner souschaine(t, 9, 2) + "." + souschaine(t, 6, 2) + "." + gauche(t, 4)
  cas s = 112
    retourner gauche(t, 4) + souschaine(t, 6, 2) + souschaine(t, 9, 2)
  cas s = 23
    retourner gauche(t, 10)
  cas s = 120 ou s = 121 ou s = 126
    retourner sisinon(#t > 10, gauche(t, sisinon(s = 120, 19, 23)), t + " 00:00:00")
  cas s = 108
    retourner sisinon(#t > 10, souschaine(t, 12, 8), "00:00:00")
  fincas
retourner defaut

fonction FORMAT_SQL(v, f)
  && FORMAT() : quelques formats courants (la fonction est lente en production : règle FORMAT_LENT)
  si type(v) = "nombre"
    si f = "N0" ou f = "N"
      retourner NB(v)
    finsi
    si commencepar(f, "N") ou commencepar(f, "F")
      retourner chaine(arrondi(v, nombre(souschaine(f, 2))))
    finsi
    si f = "D2" ou f = "00"
      retourner sisinon(v < 10, "0", "") + FORMAT_NOMBRE(v)
    finsi
    retourner FORMAT_NOMBRE(v)
  finsi
  locale t = NORMALISER_DATE(chaine(v))
  si EST_DATE_TEXTE(t)
    locale r = f
    r = remplacertexte(r, "yyyy", gauche(t, 4))
    r = remplacertexte(r, "MM", souschaine(t, 6, 2))
    r = remplacertexte(r, "dd", souschaine(t, 9, 2))
    si #t > 10
      r = remplacertexte(r, "HH", souschaine(t, 12, 2))
      r = remplacertexte(r, "mm", souschaine(t, 15, 2))
      r = remplacertexte(r, "ss", souschaine(t, 18, 2))
    finsi
    retourner r
  finsi
retourner chaine(v)
