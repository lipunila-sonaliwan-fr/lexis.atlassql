&& CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
&& Atlas SQL : chemins d'exécution (scénarios) d'une procédure, classés par coût.
&&
&& Le programme compilé (tsqlmoteur.prg) est parcouru en profondeur : chaque IF donne deux
&& branches, chaque WHILE deux cas (0 itération / k itérations, k = lignes du curseur
&& parcouru ou 10 par défaut), chaque TRY un cas « sans erreur » et un cas « erreur → CATCH ».
&& Le coût d'un chemin est la somme des coûts estimés de ses instructions (estimation.prg),
&& multipliés par le nombre d'itérations dans les boucles. Les scénarios sont classés du plus
&& coûteux au moins coûteux, avec un indice de performance (100 = le plus coûteux) ; pour
&& chacun, Atlas propose des valeurs de paramètres qui mènent sur ce chemin (exemple) et
&& impose ses décisions au débogueur quand les conditions sont symboliques.

fonction SCN_MAX()
retourner 300

procedure SCN_ESTIMER_ETAPES(P, R, ctx)
  && coût statique de chaque instruction (avec tables temporaires estimées au fil du code)
  globale scn_profondeur
  si scn_profondeur = nul
    scn_profondeur = 0
  finsi
  locale vue = {temps = {}, ctes = {}}
  locale dernier_curseur = nul
  locale curseurs = {}
  pour chaque et dans P.etapes
    et.cout = {lectures = 0, ms = 0, lignes = 0}
    si et.op = "INSTR" ou et.op = "RETOUR"
      locale E = nul
      locale kw = et.kw
      essayer
        si kw = "DECLARE"
          && curseur : estimation de sa requête
          locale pf = POS_NIVEAU0(et.toks, 1, #et.toks, "FOR")
          si #et.toks >= 3 et et.toks[3].u = "CURSOR" et pf > 0
            E = ESTIMER_SELECT(et.toks, pf + 1, #et.toks, vue, ctx)
            curseurs[et.toks[2].u] = sisinon(E = nul, 100, max(1, arrondi(E.lignes)))
            E = nul
          finsi
        sinonsi kw = "OPEN"
          dernier_curseur = curseurs[et.toks[#et.toks].u]
          et.curseur_lignes = dernier_curseur
        sinonsi kw = "CREATE" et #et.toks >= 3 et et.toks[2].u = "TABLE" et commencepar(et.toks[3].o, "#")
          vue.temps[majuscule(et.toks[3].o)] = {nom = et.toks[3].o, lignes = 0, colonnes = {}}
        sinonsi kw = "EXEC" ou kw = "EXECUTE"
          && procédure appelée : chemin le plus coûteux (deux niveaux au plus)
          si scn_profondeur < 2
            locale nm = LIRE_NOM(et.toks, sisinon(#et.toks >= 3 et et.toks[2].k = "V" et et.toks[3].o = "=", 4, 2))
            si nm <> nul
              locale rp = RQ(nul, "select definition, serveur, base, sch, nom, genre from objets where upper(nom) = ? and definition is not null and genre = 'PROCEDURE' limit 1", ;
                            {majuscule(DERNIER(nm.texte))})
              si #rp > 0
                locale c2 = {serveur = rp[1].serveur, base = rp[1].base, sch = rp[1].sch, nom = rp[1].nom, genre = rp[1].genre}
                scn_profondeur += 1
                locale sc = nul
                essayer
                  sc = SCN_PIRE_CHEMIN(ANALYSER_TEXTE(nul, rp[1].definition, c2), c2)
                capturer err
                finessayer
                scn_profondeur -= 1
                si sc <> nul
                  et.cout = {lectures = sc.lectures, ms = sc.ms, lignes = 0, appel = rp[1].nom}
                finsi
              finsi
            finsi
          finsi
        sinonsi kw = "SELECT" ou kw = "WITH" ou kw = "INSERT" ou kw = "UPDATE" ou kw = "DELETE" ou kw = "MERGE" ou kw = "SET"
          locale toks = et.toks
          si kw = "SET"
            locale ps = CHERCHER_MOT(toks, "SELECT", 1)
            si ps > 0
              E = ESTIMER_INSTRUCTION({toks = SOUS_LISTE(toks, ps, #toks), kw = "SELECT"}, vue, ctx)
            finsi
          sinon
            E = ESTIMER_INSTRUCTION({toks = toks, kw = kw}, vue, ctx)
          finsi
          && tables temporaires remplies
          si E <> nul et E.cible <> nul et commencepar(E.cible, "#")
            locale tk = majuscule(E.cible)
            si vue.temps[tk] = nul
              vue.temps[tk] = {nom = E.cible, lignes = 0, colonnes = {}}
            finsi
            vue.temps[tk].lignes = vue.temps[tk].lignes + sisinon(E.ecrites = nul, 0, E.ecrites)
          finsi
        finsi
      capturer err
        E = nul
      finessayer
      si E <> nul
        et.cout = {lectures = E.lectures, ms = DUREE_ESTIMEE(E), lignes = sisinon(E.ecrites <> nul, E.ecrites, E.lignes)}
        et.resume_est = RESUME_ESTIMATION(E)
      finsi
    sinonsi et.op = "TANTQUE"
      && nombre d'itérations : lignes du dernier curseur ouvert si la boucle teste @@FETCH_STATUS
      locale k = 10
      pour chaque j dans et.toks
        si j.u = "@@FETCH_STATUS" et dernier_curseur <> nul
          k = dernier_curseur
        finsi
      suivant
      locale ind = RV(nul, "select valeur from indications where cle = ? and genre = 'iterations' limit 1", {"BOUCLE:" + majuscule(chaine(CHAMP_OU(ctx, "nom", ""))) + ":" + et.l1})
      si ind <> nul
        k = ind
      finsi
      et.iterations = max(1, k)
    finsi
  suivant
retourner

fonction SCN_ENUMERER(P)
  && énumération en profondeur des chemins ; renvoie {chemins, tronque}
  locale C = {P = P, chemins = {}, tronque = faux}
  SCN_DFS(C, {pc = 1, mult = 1, boucles = {}, decisions = {}, lectures = 0, ms = 0, etapes = {}, resume = {}, pas = 0})
retourner C

fonction SCN_COPIE(st)
  locale b = {}
  pour chaque x dans st.boucles
    inserer(b, x)
  suivant
  locale e = {}
  pour chaque x dans st.etapes
    inserer(e, x)
  suivant
  locale r = {}
  pour chaque x dans st.resume
    inserer(r, x)
  suivant
retourner {pc = st.pc, mult = st.mult, boucles = b, decisions = copier(st.decisions), lectures = st.lectures, ms = st.ms, ;
           etapes = e, resume = r, pas = st.pas}

procedure SCN_DFS(C, st)
  locale P = C.P
  tantque vrai
    si #C.chemins >= SCN_MAX()
      C.tronque = vrai
      retourner
    finsi
    st.pas += 1
    si st.pc < 1 ou st.pc > #P.etapes ou st.pas > 20000
      inserer(C.chemins, st)
      retourner
    finsi
    locale et = P.etapes[st.pc]
    faire cas
    cas et.op = "FIN" ou et.op = "RETOUR"
      si et.op = "RETOUR"
        inserer(st.etapes, st.pc)
      finsi
      inserer(C.chemins, st)
      retourner
    cas et.op = "INSTR"
      inserer(st.etapes, st.pc)
      si et.cout <> nul
        st.lectures += et.cout.lectures * st.mult
        st.ms += et.cout.ms * st.mult
      finsi
      st.pc += 1
    cas et.op = "SI"
      inserer(st.etapes, st.pc)
      locale b = SCN_COPIE(st)
      b.decisions[chaine(st.pc)] = faux
      inserer(b.resume, "IF l." + et.l1 + " FAUX")
      b.pc = et.cible
      st.decisions[chaine(st.pc)] = vrai
      inserer(st.resume, "IF l." + et.l1 + " VRAI")
      st.pc += 1
      SCN_DFS(C, b)
    cas et.op = "TANTQUE"
      locale dans = faux
      pour chaque x dans st.boucles
        si x.debut = st.pc
          dans = vrai
        finsi
      suivant
      si dans
        && retour au début d'une boucle déjà comptée : sortie
        SCN_SORTIE_BOUCLE(st, P)
      sinon
        inserer(st.etapes, st.pc)
        locale b = SCN_COPIE(st)
        b.decisions[chaine(st.pc)] = 0
        inserer(b.resume, "WHILE l." + et.l1 + " ×0")
        b.pc = et.cible
        locale k = sisinon(et.iterations = nul, 10, et.iterations)
        st.decisions[chaine(st.pc)] = k
        inserer(st.resume, "WHILE l." + et.l1 + " ×" + NB(k))
        inserer(st.boucles, {debut = st.pc, fin = et.cible, mult = st.mult})
        st.mult = st.mult * k
        st.pc += 1
        SCN_DFS(C, b)
      finsi
    cas et.op = "SAUT"
      si et.retour_boucle ou et.sortie_boucle
        && fin du corps (ou BREAK) : sortie de la boucle courante
        SCN_SORTIE_BOUCLE(st, P)
      sinon
        st.pc = et.cible
      finsi
    cas et.op = "ESSAI"
      inserer(st.etapes, st.pc)
      locale b = SCN_COPIE(st)
      b.pc = et.cible
      b.decisions["E" + st.pc] = vrai
      inserer(b.resume, "erreur dans le TRY l." + et.l1)
      st.pc += 1
      SCN_DFS(C, b)
    cas et.op = "FINESSAI"
      st.pc = et.cible
    autrement
      inserer(st.etapes, st.pc)
      st.pc += 1
    fincas
  fintantque
retourner

procedure SCN_SORTIE_BOUCLE(st, P)
  si #st.boucles = 0
    st.pc += 1
    retourner
  finsi
  locale b = retirer(st.boucles)
  st.mult = b.mult
  st.pc = b.fin
retourner

fonction SCN_CMP(a, b)
retourner a.ms > b.ms

fonction SCENARIOS(R, ctx)
  && {scenarios, tronque, P} ; chaque scénario : {n, indice, ms, lectures, lignes, decisions, resume, valeurs}
  locale P = PRG_COMPILER(sisinon(R.brutes = nul, {}, R.brutes), CHAMP_OU(ctx, "nom", ""))
  SCN_ESTIMER_ETAPES(P, R, ctx)
  locale C = SCN_ENUMERER(P)
  locale l = C.chemins
  trier(l, @SCN_CMP)
  locale maxms = sisinon(#l > 0, max(0.001, l[1].ms), 1)
  locale res = {}
  locale k = 0
  pour chaque st dans l
    k += 1
    locale lignes = {}
    locale vu = {}
    pour chaque pc dans st.etapes
      locale et = P.etapes[pc]
      pour ln_ = et.l1 a et.l2
        si vu[chaine(ln_)] = nul
          vu[chaine(ln_)] = vrai
          inserer(lignes, ln_)
        finsi
      suivant
    suivant
    locale sc = {n = k, indice = arrondi(st.ms / maxms * 100), ms = st.ms, lectures = st.lectures, lignes = lignes, ;
                 decisions = st.decisions, resume = st.resume, etapes = st.etapes}
    sc.valeurs = SCN_VALEURS(P, R, sc)
    inserer(res, sc)
  suivant
retourner {scenarios = res, tronque = C.tronque, P = P}

fonction SCN_PIRE_CHEMIN(R, ctx)
  && coût du chemin le plus coûteux (appel non suivi, coût d'une procédure appelée)
  locale P = PRG_COMPILER(sisinon(R.brutes = nul, {}, R.brutes), "")
  SCN_ESTIMER_ETAPES(P, R, ctx)
  locale C = SCN_ENUMERER(P)
  locale m = nul
  pour chaque st dans C.chemins
    si m = nul ou st.ms > m.ms
      m = st
    finsi
  suivant
  si m = nul
    retourner {lectures = 0, ms = 0}
  finsi
retourner {lectures = m.lectures, ms = m.ms}

fonction SCN_LIBELLE(sc)
  locale d = joindre(sc.resume, ", ")
retourner sc.n + " · indice " + sc.indice + " · ≈ " + sisinon(sc.ms < 1, "< 1 ms", DUREE_TEXTE(sc.ms / 1000)) + " · " + NB(sc.lectures) + " pages" + ;
          sisinon(d = "", " · chemin linéaire", " · " + COURT(d, 120))

&&
&& Valeurs d'exemple : des paramètres qui mènent sur le chemin
&&

fonction SCN_VALEURS(P, R, sc)
  locale params = {}
  pour chaque prm dans R.params
    params[majuscule(prm.nom)] = prm
  suivant
  locale vals = {}
  pour chaque k, dec dans sc.decisions
    si type(dec) = "logique" et non commencepar(k, "E")
      locale et = P.etapes[nombre(k)]
      si et <> nul et et.op = "SI"
        SCN_CONTRAINDRE(et.toks, et.cond.d, et.cond.f, dec, params, vals)
      finsi
    finsi
  suivant
retourner vals

procedure SCN_CONTRAINDRE(toks, d, f, dec, params, vals)
  && conjonctions (AND) : toutes vraies si dec ; la première rendue fausse sinon
  locale termes = CONJONCTIONS(toks, d, f)
  pour chaque t dans termes
    locale ok = SCN_TERME(toks, t.d, t.f, dec, params, vals)
    si ok et non dec
      retourner
    finsi
  suivant
retourner

fonction SCN_EXEMPLE_TYPE(typ)
  locale u = minuscule(sisinon(typ = nul, "", typ))
  si "int" $ u ou "decimal" $ u ou "numeric" $ u ou "money" $ u ou "float" $ u ou u = "bit"
    retourner "1"
  finsi
  si "date" $ u
    retourner "'" + gauche(DATE_MAINTENANT(), 10) + "'"
  finsi
retourner "'A'"

fonction SCN_TERME(toks, d, f, dec, params, vals)
  && @p op littéral | littéral op @p | @p IS [NOT] NULL | @p IN (…) | @p LIKE 'x%'
  si d > f
    retourner faux
  finsi
  locale i = d
  locale non_ = faux
  si toks[i].u = "NOT"
    non_ = vrai
    i += 1
  finsi
  si i > f
    retourner faux
  finsi
  locale v = nul
  locale op = ""
  locale lit = nul
  locale inverse = faux
  si toks[i].k = "V" et params[toks[i].u] <> nul
    v = toks[i].u
    si i + 1 <= f
      op = toks[i + 1].o
      si toks[i + 1].u = "IS"
        op = sisinon(i + 2 <= f et toks[i + 2].u = "NOT", "ISNOTNULL", "ISNULL")
      sinonsi toks[i + 1].u = "IN" ou toks[i + 1].u = "LIKE"
        op = toks[i + 1].u
        lit = sisinon(i + 2 <= f, toks[sisinon(op = "IN", i + 3, i + 2)], nul)
      sinon
        lit = sisinon(i + 2 <= f, toks[i + 2], nul)
      finsi
    finsi
  sinonsi (toks[i].k = "N" ou toks[i].k = "S") et i + 2 <= f et toks[i + 2].k = "V" et params[toks[i + 2].u] <> nul
    v = toks[i + 2].u
    lit = toks[i]
    op = toks[i + 1].o
    inverse = vrai
  finsi
  si v = nul
    retourner faux
  finsi
  locale veut = sisinon(non_, non dec, dec)
  si inverse
    && 5 < @p  ⇔  @p > 5
    si op = "<"
      op = ">"
    sinonsi op = ">"
      op = "<"
    sinonsi op = "<="
      op = ">="
    sinonsi op = ">="
      op = "<="
    finsi
  finsi
  locale typ = params[v].type
  faire cas
  cas op = "ISNULL" ou op = "ISNOTNULL"
    locale nul_ = sisinon(op = "ISNULL", veut, non veut)
    vals[v] = sisinon(nul_, "NULL", SCN_EXEMPLE_TYPE(typ))
    retourner vrai
  fincas
  si lit = nul ou (lit.k <> "N" et lit.k <> "S")
    retourner faux
  finsi
  locale x = lit.o
  locale num = lit.k = "N"
  locale autre = sisinon(num, chaine(nombre(x) + 1), "'" + VALEUR_CHAINE(x) + "_autre'")
  faire cas
  cas op = "="
    vals[v] = sisinon(veut, x, autre)
  cas op = "<>" ou op = "!="
    vals[v] = sisinon(veut, autre, x)
  cas op = ">"
    vals[v] = sisinon(num, chaine(sisinon(veut, nombre(x) + 1, nombre(x))), x)
  cas op = "<"
    vals[v] = sisinon(num, chaine(sisinon(veut, nombre(x) - 1, nombre(x))), x)
  cas op = ">="
    vals[v] = sisinon(num, chaine(sisinon(veut, nombre(x), nombre(x) - 1)), x)
  cas op = "<="
    vals[v] = sisinon(num, chaine(sisinon(veut, nombre(x), nombre(x) + 1)), x)
  cas op = "IN"
    vals[v] = sisinon(veut, x, autre)
  cas op = "LIKE"
    locale m = remplacertexte(remplacertexte(VALEUR_CHAINE(x), "%", ""), "_", "x")
    vals[v] = sisinon(veut, "'" + m + "'", "'zz_autre'")
  autrement
    retourner faux
  fincas
retourner vrai
