&& CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
&& Atlas SQL : estimation des volumes (cardinalités), des chemins d'accès et des coûts.
&&
&& Sans exécuter la requête, le débogueur estime pour chaque instruction :
&&   - les tables lues et la façon dont elles le sont : recherche dans un index (seek) cluster
&&     ou non cluster, recherche + accès à la clé (lookup), balayage d'index, balayage de tas ;
&&   - l'emplacement de chaque condition : prédicat de recherche (dans l'index), prédicat
&&     résiduel (filtré après lecture), condition de jointure, HAVING ;
&&   - le nombre de lignes lues, gardées, jointes, regroupées, renvoyées ou écrites ;
&&   - les colonnes manipulées par table, la largeur des lignes, les lectures logiques
&&     (pages de 8 Ko), une durée indicative et un indice de coût.
&& Les données viennent de l'entrepôt : nombre de lignes de chaque table, valeurs distinctes,
&& nuls et entropie des colonnes (profilage ou collecte des histogrammes), index et leur
&& nature, clés primaires ; ou des INDICATIONS saisies par l'utilisateur (mémorisées dans
&& l'entrepôt, prioritaires). La combinaison des sélectivités suit le modèle de SQL Server :
&& indépendance (avant 2014) ou « exponential backoff » (estimateur 120 et suivants).

&&
&& Indications de l'utilisateur
&&

procedure INDICATIONS_INIT
  requete("create table if not exists indications(cle varchar, genre varchar, valeur double, note varchar, modifie timestamp)")
  requete("create table if not exists entropies(serveur varchar, base varchar, sch varchar, table_nom varchar, colonne varchar, " + ;
          "lignes bigint, distincts bigint, entropie double, source varchar, collecte timestamp)")
retourner

fonction CLE_IND_TABLE(nom)
retourner "TABLE:" + majuscule(DERNIER(nom))

fonction CLE_IND_COLONNE(tbl, col)
retourner "COLONNE:" + majuscule(DERNIER(tbl)) + "." + majuscule(col)

fonction INDICATION_TABLE(nom)
  locale r = RQ(nul, "select valeur from indications where cle = ? and genre = 'lignes' order by modifie desc limit 1", {CLE_IND_TABLE(nom)})
  si #r = 0
    retourner nul
  finsi
retourner {lignes = r[1].valeur}

fonction INDICATION_COLONNE(tbl, col)
  locale r = {}
  pour chaque x dans RQ(nul, "select genre, valeur from indications where cle = ? order by modifie", {CLE_IND_COLONNE(tbl, col)})
    r[majuscule(x.genre)] = x.valeur
  suivant
  si #clefs(r) = 0
    retourner nul
  finsi
retourner r

procedure ENREGISTRER_INDICATION(cle, genre, valeur, note)
  locale avant = RV(nul, "select valeur from indications where cle = ? and genre = ? order by modifie desc limit 1", {cle, genre})
  RQ(nul, "delete from indications where cle = ? and genre = ?", {cle, genre})
  si valeur <> nul
    RQ(nul, "insert into indications values (?, ?, ?, ?, now())", {cle, genre, valeur, sisinon(note = nul, "", note)})
  finsi
  ACTION("indication", "Indication " + cle + " · " + genre + " = " + sisinon(valeur = nul, "(retirée)", chaine(valeur)), ;
         json({cle = cle, genre = genre, valeur = avant}), json({cle = cle, genre = genre, valeur = valeur}))
  globale cache_stats
  cache_stats = nul
retourner

&&
&& Statistiques d'une table (entrepôt + indications), avec cache
&&

fonction LARGEUR_TYPE(t, lg)
  locale u = minuscule(sisinon(t = nul, "", t))
  faire cas
  cas commencepar(u, "bigint") ou commencepar(u, "datetime2") ou u = "datetime" ou commencepar(u, "float") ou u = "money"
    retourner 8
  cas commencepar(u, "int") ou u = "real" ou u = "smalldatetime" ou u = "smallmoney"
    retourner 4
  cas commencepar(u, "smallint")
    retourner 2
  cas commencepar(u, "tinyint") ou u = "bit"
    retourner 1
  cas u = "date"
    retourner 3
  cas commencepar(u, "time")
    retourner 5
  cas commencepar(u, "uniqueidentifier")
    retourner 16
  cas commencepar(u, "decimal") ou commencepar(u, "numeric") ou "montant" $ u
    retourner 9
  cas "(max)" $ u ou u = "text" ou u = "ntext" ou u = "image" ou u = "xml"
    retourner 120
  cas commencepar(u, "nvarchar") ou commencepar(u, "nchar") ou commencepar(u, "sysname")
    retourner sisinon(lg = nul, 40, max(2, lg))
  cas commencepar(u, "varchar") ou commencepar(u, "varbinary")
    retourner sisinon(lg = nul, 20, max(1, entier(lg * 0.6)))
  cas commencepar(u, "char") ou commencepar(u, "binary")
    retourner sisinon(lg = nul, 10, lg)
  cas "code_client" $ u
    retourner 10
  fincas
retourner 8

fonction STATS_TABLE(nom, ctx)
  && {nom, sch, lignes, connu, largeur, colonnes = {COL = {type, pk, distincts, nuls, entropie, largeur}},
  &&  index = {{nom, cluster, unique, cles = {…}}}, tas, pkcols}
  globale cache_stats
  si cache_stats = nul
    cache_stats = {}
  finsi
  locale cle = majuscule(nom)
  si cache_stats[cle] <> nul
    retourner cache_stats[cle]
  finsi
  locale parties = decouper(remplacertexte(remplacertexte(nom, "[", ""), "]", ""), ".")
  locale tn = majuscule(parties[#parties])
  locale sn = sisinon(#parties >= 2, majuscule(parties[#parties - 1]), "")
  locale st = {nom = parties[#parties], sch = sn, lignes = nul, connu = faux, largeur = 11, colonnes = {}, index = {}, tas = vrai, pkcols = {}, id = nul}
  locale o = nul
  essayer
    locale r = RQ(nul, "select id, sch, nom, lignes, taille_ko, serveur, base from objets where genre in ('TABLE', 'VUE') and upper(nom) = ? " + ;
                       "and (? = '' or upper(sch) = ?) order by case when base = ? then 0 else 1 end, lignes desc nulls last limit 1", ;
                  {tn, sn, sn, CHAMP_OU(ctx, "base", "")})
    si #r > 0
      o = r[1]
    finsi
  capturer e
  finessayer
  si o <> nul
    st.id = o.id
    st.sch = o.sch
    st.nom = o.nom
    st.lignes = o.lignes
    st.connu = o.lignes <> nul
    st.serveur = o.serveur
    st.base = o.base
    pour chaque c dans RQ(nul, "select c.nom, c.type_sql, c.longueur, c.pk, c.distincts, c.nuls, e.entropie from colonnes c " + ;
                              "left join entropies e on upper(e.table_nom) = upper(c.table_nom) and upper(e.colonne) = upper(c.nom) and e.base = c.base " + ;
                              "where c.objet_id = ? order by c.ordre", {o.id})
      locale w = LARGEUR_TYPE(c.type_sql, c.longueur)
      st.colonnes[majuscule(c.nom)] = {nom = c.nom, type = c.type_sql, pk = c.pk = vrai, distincts = c.distincts, nuls = c.nuls, ;
                                       entropie = c.entropie, largeur = w}
      st.largeur += w
      si c.pk = vrai
        inserer(st.pkcols, majuscule(c.nom))
      finsi
    suivant
    pour chaque x dans RQ(nul, "select nom, upper(coalesce(detail, '')) as nature, definition from objets where genre = 'INDEX' " + ;
                              "and serveur = ? and base = ? and sch = ? and parent_nom = ?", {o.serveur, o.base, o.sch, o.nom})
      locale defn = sisinon(x.definition = nul, "", x.definition)
      locale p1 = position("(", defn)
      locale p2 = position(")", defn)
      locale cles = {}
      si p1 > 0 et p2 > p1
        pour chaque k dans decouper(souschaine(defn, p1 + 1, p2 - p1 - 1), ",")
          inserer(cles, majuscule(rogner(remplacertexte(remplacertexte(k, "[", ""), "]", ""))))
        suivant
      finsi
      locale cluster = ("CLUSTERED" $ x.nature et non ("NONCLUSTERED" $ x.nature)) ou commencepar(majuscule(defn), "CLUSTERED")
      inserer(st.index, {nom = x.nom, cluster = cluster, unique = commencepar(majuscule(x.nom), "PK") ou commencepar(majuscule(x.nom), "UX") ou "UNIQUE" $ majuscule(defn), cles = cles})
      si cluster
        st.tas = faux
      finsi
    suivant
  finsi
  && indications de l'utilisateur
  locale ind = INDICATION_TABLE(st.nom)
  si ind <> nul
    st.lignes = ind.lignes
    st.connu = vrai
    st.indique = vrai
  finsi
  pour chaque k, c dans st.colonnes
    locale ic = INDICATION_COLONNE(st.nom, c.nom)
    si ic <> nul
      si ic.DISTINCTS <> nul
        c.distincts = ic.DISTINCTS
      finsi
      si ic.SELECTIVITE <> nul
        c.selectivite = ic.SELECTIVITE
      finsi
      si ic.NULS <> nul
        c.nuls = ic.NULS
      finsi
      c.indique = vrai
    finsi
  suivant
  cache_stats[cle] = st
retourner st

fonction PAGES_8K(lignes, largeur)
  si lignes = nul ou lignes <= 0
    retourner 1
  finsi
retourner max(1, plafond(lignes * max(15, largeur) * 1.1 / 8060))

&&
&& Découpage d'une requête (au niveau 0 des parenthèses)
&&

fonction CLAUSES_SQL(toks, d, f)
  && positions des clauses principales entre d et f : {SELECT, FROM, WHERE, GROUP, HAVING, ORDER, SET, ...}
  locale c = {}
  locale dp = 0
  pour i = d a f
    locale j = toks[i]
    si j.o = "("
      dp += 1
    sinonsi j.o = ")"
      dp -= 1
    sinonsi dp = 0 et j.k = "W"
      locale u = j.u
      si (u = "SELECT" ou u = "FROM" ou u = "WHERE" ou u = "HAVING" ou u = "SET" ou u = "VALUES" ou u = "USING" ou u = "OPTION" ;
          ou u = "INTO" ou u = "UNION" ou u = "EXCEPT" ou u = "INTERSECT" ou u = "OUTPUT") et c[u] = nul
        c[u] = i
      finsi
      si (u = "GROUP" ou u = "ORDER") et i < f et toks[i + 1].u = "BY" et c[u] = nul
        c[u] = i
      finsi
      si u = "TOP" et c.TOP = nul
        c.TOP = i
      finsi
      si u = "DISTINCT" et c.DISTINCT = nul
        c.DISTINCT = i
      finsi
    finsi
  suivant
retourner c

fonction FIN_CLAUSE(c, debut, f)
  && fin de la clause qui commence en debut : début de la clause suivante - 1
  locale fin = f
  pour chaque k, v dans c
    si v > debut et v - 1 < fin et k <> "TOP" et k <> "DISTINCT"
      fin = v - 1
    finsi
  suivant
retourner fin

fonction CONJONCTIONS(toks, d, f)
  && découpe une condition en termes reliés par AND (niveau 0, BETWEEN … AND compris)
  locale r = {}
  si d > f
    retourner r
  finsi
  locale dp = 0
  locale debut = d
  locale entre = faux
  pour i = d a f
    locale j = toks[i]
    si j.o = "("
      dp += 1
    sinonsi j.o = ")"
      dp -= 1
    sinonsi dp = 0 et j.u = "BETWEEN"
      entre = vrai
    sinonsi dp = 0 et j.u = "AND" et j.k = "W"
      si entre
        entre = faux
      sinon
        inserer(r, {d = debut, f = i - 1})
        debut = i + 1
      finsi
    finsi
  suivant
  inserer(r, {d = debut, f = f})
  && un terme entièrement entre parenthèses : on le garde tel quel (OR à l'intérieur)
retourner r

&&
&& Sources du FROM : tables, alias, jointures
&&

fonction SOURCES_FROM(toks, d, f, dbg)
  && liste {alias, nom, genre (table|temp|derivee|fonction), jointure (""|INNER|LEFT|RIGHT|FULL|CROSS|APPLY), on_d, on_f, sous = {d, f}}
  locale r = {}
  locale reserves = MOTS_RESERVES()
  locale i = d
  locale jointure = ""
  tantque i <= f
    locale j = toks[i]
    locale u = j.u
    si u = "INNER" ou u = "LEFT" ou u = "RIGHT" ou u = "FULL" ou u = "CROSS" ou u = "OUTER"
      si u = "CROSS" et i < f et toks[i + 1].u = "APPLY"
        jointure = "APPLY"
      sinonsi u = "OUTER" et i < f et toks[i + 1].u = "APPLY"
        jointure = "OUTER APPLY"
      sinonsi u <> "OUTER"
        jointure = u
      finsi
      i += 1
      boucler
    finsi
    si u = "JOIN" ou u = "APPLY"
      si jointure = ""
        jointure = "INNER"
      finsi
      i += 1
      boucler
    finsi
    si j.o = ","
      jointure = "VIRGULE"
      i += 1
      boucler
    finsi
    si u = "ON"
      && condition de la dernière source jusqu'au prochain JOIN de niveau 0
      locale dp = 0
      locale k = i + 1
      tantque k <= f
        locale x = toks[k]
        si x.o = "("
          dp += 1
        sinonsi x.o = ")"
          dp -= 1
        sinonsi dp = 0 et (x.u = "JOIN" ou x.u = "INNER" ou x.u = "LEFT" ou x.u = "RIGHT" ou x.u = "FULL" ou x.u = "CROSS" ou x.o = ",")
          sortir
        finsi
        k += 1
      fintantque
      si #r > 0
        r[#r].on_d = i + 1
        r[#r].on_f = k - 1
      finsi
      i = k
      boucler
    finsi
    si u = "WITH" et i < f et toks[i + 1].o = "("
      && indications de table WITH (NOLOCK…)
      locale dp = 0
      locale k = i + 1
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
      i = k + 1
      boucler
    finsi
    && une source
    locale src = {alias = "", nom = "", genre = "table", jointure = sisinon(#r = 0, "", jointure), on_d = 0, on_f = 0}
    jointure = ""
    si j.o = "("
      locale dp = 1
      locale k = i + 1
      tantque k <= f et dp > 0
        si toks[k].o = "("
          dp += 1
        sinonsi toks[k].o = ")"
          dp -= 1
        finsi
        k += 1
      fintantque
      src.genre = "derivee"
      src.sous = {d = i + 1, f = k - 2}
      i = k
    sinon
      locale nm = LIRE_NOM(toks, i)
      si nm = nul
        i += 1
        boucler
      finsi
      src.nom = nm.texte
      i = nm.fin + 1
      si i <= f et toks[i].o = "("
        && fonction table : saute les arguments
        locale dp = 0
        tantque i <= f
          si toks[i].o = "("
            dp += 1
          sinonsi toks[i].o = ")"
            dp -= 1
            si dp = 0
              sortir
            finsi
          finsi
          i += 1
        fintantque
        i += 1
        src.genre = "fonction"
      sinonsi EST_TEMP(src.nom)
        src.genre = "temp"
      sinonsi dbg <> nul et dbg.ctes <> nul et dbg.ctes[majuscule(src.nom)] <> nul
        src.genre = "cte"
      finsi
    finsi
    && alias
    si i <= f et toks[i].u = "AS"
      i += 1
    finsi
    si i <= f et (toks[i].k = "W" ou toks[i].k = "I") et reserves[toks[i].u] = nul
      src.alias = NOM_PARTIE(toks[i])
      i += 1
    finsi
    si src.alias = ""
      src.alias = DERNIER(src.nom)
    finsi
    inserer(r, src)
  fintantque
retourner r

&&
&& Estimation d'une requête SELECT (ou de la partie lecture d'une écriture)
&&

fonction EST_VIDE()
retourner {lignes = 0, lues = 0, lectures = 0, cout = 0, acces = {}, predicats = {}, jointures = {}, colonnes = {}, ;
           alertes = {}, etapes = {}, ncols = 0, largeur = 0}

fonction COLONNES_REF(toks, d, f, sources)
  && colonnes citées entre d et f, rattachées à une source : {ALIAS = {COL = vrai}}
  locale r = {}
  locale reserves = MOTS_RESERVES()
  pour i = d a f
    locale j = toks[i]
    si (j.k = "W" ou j.k = "I") et reserves[j.u] = nul et (i = f ou toks[i + 1].o <> "(")
      locale al = ""
      locale col = majuscule(NOM_PARTIE(j))
      si i + 2 <= f et toks[i + 1].o = "."
        && alias.colonne : la colonne est le jeton suivant
        boucler
      finsi
      si i > d + 1 et toks[i - 1].o = "."
        al = majuscule(NOM_PARTIE(toks[i - 2]))
      finsi
      locale src = nul
      pour chaque s dans sources
        si al <> "" et majuscule(s.alias) = al
          src = s
        finsi
      suivant
      si src = nul et al = ""
        pour chaque s dans sources
          si src = nul et s.stats <> nul et s.stats.colonnes[col] <> nul
            src = s
          finsi
        suivant
      finsi
      si src <> nul
        locale a = majuscule(src.alias)
        si r[a] = nul
          r[a] = {}
        finsi
        r[a][col] = vrai
      finsi
    finsi
  suivant
retourner r

fonction SELECTIVITE_TERME(toks, d, f, sources, version)
  && {sel, alias, col, genre (egalite, intervalle, in, like, null, exists, fonction, jointure, autre), sargable, texte, a2, c2}
  locale texte = TEXTE_TOKS(toks, d, f)
  locale res = {sel = 0.3, alias = "", col = "", genre = "autre", sargable = faux, texte = texte, defaut = vrai}
  si d > f
    retourner res
  finsi
  locale u1 = toks[d].u
  && NOT …, EXISTS (…), (… OR …)
  si u1 = "EXISTS" ou (u1 = "NOT" et d < f et toks[d + 1].u = "EXISTS")
    res.sel = 0.5
    res.genre = "exists"
    retourner res
  finsi
  si toks[d].o = "(" et toks[f].o = ")"
    && OU à l'intérieur : s1 + s2 - s1 s2
    locale dp = 0
    locale debut = d + 1
    locale parts = {}
    pour i = d + 1 a f - 1
      si toks[i].o = "("
        dp += 1
      sinonsi toks[i].o = ")"
        dp -= 1
      sinonsi dp = 0 et toks[i].u = "OR"
        inserer(parts, {d = debut, f = i - 1})
        debut = i + 1
      finsi
    suivant
    inserer(parts, {d = debut, f = f - 1})
    si #parts > 1
      locale s = 0
      pour chaque p dans parts
        locale sp = SELECTIVITE_TERME(toks, p.d, p.f, sources, version).sel
        s = s + sp - s * sp
      suivant
      res.sel = min(1, s)
      res.genre = "ou"
      retourner res
    finsi
    retourner SELECTIVITE_TERME(toks, d + 1, f - 1, sources, version)
  finsi
  && colonne à gauche
  locale i = d
  locale fonction_ = ""
  si (toks[i].k = "W") et i < f et toks[i + 1].o = "(" et MOTS_RESERVES()[toks[i].u] = nul
    fonction_ = toks[i].u
    i += 2
  finsi
  locale nm = LIRE_NOM(toks, i)
  si nm = nul
    retourner res
  finsi
  locale col = majuscule(nm.parties[#nm.parties])
  locale al = sisinon(#nm.parties >= 2, majuscule(nm.parties[#nm.parties - 1]), "")
  locale src = SOURCE_DE(sources, al, col)
  si src = nul
    retourner res
  finsi
  res.alias = majuscule(src.alias)
  res.col = col
  locale k = nm.fin + 1
  si fonction_ <> ""
    && fonction(col, …) op … : on saute jusqu'à la parenthèse fermante
    locale dp = 1
    tantque k <= f et dp > 0
      si toks[k].o = "("
        dp += 1
      sinonsi toks[k].o = ")"
        dp -= 1
      finsi
      k += 1
    fintantque
  finsi
  si k > f
    retourner res
  finsi
  locale op = toks[k].o
  locale opu = toks[k].u
  locale st = src.stats
  locale ci = sisinon(st = nul, nul, CHAMP_OU(CHAMP_OU(st, "colonnes", nul), col, nul))
  locale n = sisinon(st = nul ou st.lignes = nul, 1000, max(1, st.lignes))
  && sélectivité d'une égalité sur la colonne
  locale seq = 0.1
  locale connu = faux
  si ci <> nul
    si ci.selectivite <> nul
      seq = ci.selectivite
      connu = vrai
    sinonsi ci.pk et #st.pkcols = 1
      seq = 1 / n
      connu = vrai
    sinonsi ci.entropie <> nul et ci.entropie > 0
      seq = max(1 / n, PUISS(2, -ci.entropie))
      connu = vrai
    sinonsi ci.distincts <> nul et ci.distincts > 0
      seq = 1 / ci.distincts
      connu = vrai
    finsi
  finsi
  res.defaut = non connu
  && membre de droite : une autre colonne ? (jointure)
  si (op = "=" ou op = "<" ou op = ">" ou op = "<=" ou op = ">=") et k + 1 <= f
    locale nm2 = LIRE_NOM(toks, k + 1)
    si nm2 <> nul et toks[k + 1].k <> "V" et toks[k + 1].k <> "S" et toks[k + 1].k <> "N" et MOTS_RESERVES()[toks[k + 1].u] = nul ;
       et (nm2.fin + 1 > f ou toks[nm2.fin + 1].o <> "(")
      locale col2 = majuscule(nm2.parties[#nm2.parties])
      locale al2 = sisinon(#nm2.parties >= 2, majuscule(nm2.parties[#nm2.parties - 1]), "")
      locale src2 = SOURCE_DE(sources, al2, col2)
      si src2 <> nul et majuscule(src2.alias) <> res.alias
        res.genre = "jointure"
        res.a2 = majuscule(src2.alias)
        res.c2 = col2
        res.sel = 1
        retourner res
      finsi
    finsi
  finsi
  si fonction_ <> ""
    res.genre = "fonction"
    res.sargable = faux
    res.sel = sisinon(op = "=", seq * 3, 0.3)
    res.fonction = fonction_
    retourner res
  finsi
  faire cas
  cas op = "="
    res.genre = "egalite"
    res.sargable = vrai
    res.sel = seq
  cas op = "<>" ou op = "!="
    res.genre = "difference"
    res.sel = 1 - seq
  cas op = "<" ou op = ">" ou op = "<=" ou op = ">="
    res.genre = "intervalle"
    res.sargable = vrai
    res.sel = 0.3
  cas opu = "BETWEEN"
    res.genre = "intervalle"
    res.sargable = vrai
    res.sel = 0.09
  cas opu = "IN"
    locale nv = 1
    si k + 1 <= f et toks[k + 1].o = "(" et k + 2 <= f et toks[k + 2].u = "SELECT"
      res.genre = "semi-jointure"
      res.sel = 0.5
    sinon
      pour m = k + 1 a f
        si toks[m].o = ","
          nv += 1
        finsi
      suivant
      res.genre = "in"
      res.sargable = vrai
      res.sel = min(1, nv * seq)
    finsi
  cas opu = "LIKE"
    locale motif = sisinon(k + 1 <= f et toks[k + 1].k = "S", VALEUR_CHAINE(toks[k + 1].o), "")
    si commencepar(motif, "%") ou commencepar(motif, "_") ou motif = ""
      res.genre = "like_contient"
      res.sel = 0.1
    sinon
      res.genre = "like_prefixe"
      res.sargable = vrai
      res.sel = max(seq, 0.09 / max(1, #motif - 1))
    finsi
  cas opu = "IS"
    locale nn = k + 1 <= f et toks[k + 1].u = "NOT"
    locale pn = 0.05
    si ci <> nul et ci.nuls <> nul
      pn = ci.nuls / n
    finsi
    res.genre = "null"
    res.sargable = non nn
    res.sel = sisinon(nn, 1 - pn, pn)
  cas opu = "NOT"
    res.genre = "negation"
    res.sel = 0.7
  fincas
retourner res

fonction SOURCE_DE(sources, al, col)
  pour chaque s dans sources
    si al <> "" et majuscule(s.alias) = al
      retourner s
    finsi
  suivant
  si al = ""
    pour chaque s dans sources
      si s.stats <> nul et s.stats.colonnes[col] <> nul
        retourner s
      finsi
    suivant
    si #sources = 1
      retourner sources[1]
    finsi
  finsi
retourner nul

fonction COMBINER(sels, version)
  && indépendance (estimateur 70) ou « exponential backoff » (120+) : s1 · s2^½ · s3^¼ · s4^⅛
  si #sels = 0
    retourner 1
  finsi
  locale l = copier(sels)
  trier(l)
  locale r = 1
  si version < 12
    pour chaque s dans l
      r = r * s
    suivant
    retourner r
  finsi
  locale e = 1
  pour i = 1 a min(4, #l)
    r = r * PUISS(l[i], e)
    e = e / 2
  suivant
retourner r

fonction ESTIMER_SELECT(toks, d, f, dbg, ctx)
  && estimation d'une requête de lecture entre d et f (SELECT … ou FROM … WHERE …)
  locale E = EST_VIDE()
  locale version = VERSION_CIBLE()
  locale c = CLAUSES_SQL(toks, d, f)
  && union : somme des parties
  si c.UNION <> nul ou c.EXCEPT <> nul ou c.INTERSECT <> nul
    locale p = sisinon(c.UNION <> nul, c.UNION, sisinon(c.EXCEPT <> nul, c.EXCEPT, c.INTERSECT))
    locale g = ESTIMER_SELECT(toks, d, p - 1, dbg, ctx)
    locale saut = sisinon(p + 1 <= f et toks[p + 1].u = "ALL", 2, 1)
    locale dr = ESTIMER_SELECT(toks, p + saut, f, dbg, ctx)
    E = g
    E.lignes = g.lignes + dr.lignes
    E.lectures = g.lectures + dr.lectures
    E.cout = g.cout + dr.cout
    pour chaque a dans dr.acces
      inserer(E.acces, a)
    suivant
    pour chaque a dans dr.predicats
      inserer(E.predicats, a)
    suivant
    si saut = 1
      inserer(E.etapes, "UNION : dédoublonnage (tri ou hachage) de " + NB(E.lignes) + " lignes")
      E.cout += E.lignes * 0.002
    finsi
    retourner E
  finsi
  locale sources = {}
  si c.FROM <> nul
    sources = SOURCES_FROM(toks, c.FROM + 1, FIN_CLAUSE(c, c.FROM, f), dbg)
  finsi
  && statistiques de chaque source
  pour chaque s dans sources
    faire cas
    cas s.genre = "table"
      s.stats = STATS_TABLE(s.nom, ctx)
      s.lignes = sisinon(s.stats.lignes = nul, 1000, s.stats.lignes)
      s.inconnu = s.stats.lignes = nul
    cas s.genre = "temp" ou s.genre = "cte"
      locale t = nul
      si dbg <> nul
        t = sisinon(s.genre = "cte", dbg.ctes[majuscule(s.nom)], dbg.temps[majuscule(s.nom)])
      finsi
      s.lignes = CHAMP_OU(t, "lignes", 100)
      s.stats = {nom = s.nom, lignes = s.lignes, colonnes = {}, index = {}, tas = vrai, pkcols = {}, largeur = 60}
      si t <> nul et t.colonnes <> nul
        s.stats.colonnes = t.colonnes
      finsi
    cas s.genre = "derivee"
      locale sous = ESTIMER_SELECT(toks, s.sous.d, s.sous.f, dbg, ctx)
      s.lignes = max(1, sous.lignes)
      s.stats = {nom = "(sous-requête)", lignes = s.lignes, colonnes = {}, index = {}, tas = vrai, pkcols = {}, largeur = 60}
      E.lectures += sous.lectures
      E.cout += sous.cout
      pour chaque a dans sous.acces
        inserer(E.acces, a)
      suivant
    autrement
      s.lignes = 100
      s.stats = {nom = s.nom, lignes = 100, colonnes = {}, index = {}, tas = vrai, pkcols = {}, largeur = 60}
      inserer(E.alertes, "Fonction table " + s.nom + " : estimation fixe (100 lignes)")
    fincas
  suivant
  && termes du WHERE
  locale termes = {}
  si c.WHERE <> nul
    pour chaque t dans CONJONCTIONS(toks, c.WHERE + 1, FIN_CLAUSE(c, c.WHERE, f))
      inserer(termes, SELECTIVITE_TERME(toks, t.d, t.f, sources, version))
    suivant
  finsi
  && conditions ON des jointures
  pour chaque s dans sources
    si s.on_d > 0
      pour chaque t dans CONJONCTIONS(toks, s.on_d, s.on_f)
        locale x = SELECTIVITE_TERME(toks, t.d, t.f, sources, version)
        x.dans_on = vrai
        inserer(termes, x)
      suivant
    finsi
  suivant
  && colonnes manipulées par source
  locale cols = COLONNES_REF(toks, d, f, sources)
  && accès à chaque source
  locale etoile = c.SELECT <> nul et c.SELECT + 1 <= f et (toks[c.SELECT + 1].o = "*" ou (c.TOP <> nul et "*" $ TEXTE_TOKS(toks, c.SELECT, min(f, c.SELECT + 5))))
  pour chaque s dans sources
    locale a = majuscule(s.alias)
    locale propres = {}
    pour chaque t dans termes
      si t.alias = a et t.genre <> "jointure"
        inserer(propres, t)
      finsi
    suivant
    locale acc = ACCES_SOURCE(s, propres, cols[a], etoile, version)
    s.acc = acc
    s.sortie = acc.sortie
    inserer(E.acces, acc)
    E.lectures += acc.lectures
    E.lues = E.lues + acc.lues
    pour chaque p dans acc.predicats
      inserer(E.predicats, p)
    suivant
    pour chaque al dans acc.alertes
      inserer(E.alertes, al)
    suivant
  suivant
  && jointures : de gauche à droite
  locale courant = 1
  locale prem = vrai
  locale nbcols = 0
  pour chaque s dans sources
    si prem
      courant = s.sortie
      prem = faux
      boucler
    finsi
    locale jt = nul
    pour chaque t dans termes
      si t.genre = "jointure" et (t.a2 = majuscule(s.alias) ou t.alias = majuscule(s.alias))
        jt = t
      finsi
    suivant
    locale avant = courant
    locale algo = ""
    si s.jointure = "CROSS" ou (s.jointure = "VIRGULE" et jt = nul)
      courant = courant * s.sortie
      algo = "Nested Loops (produit cartésien)"
      inserer(E.alertes, "Produit cartésien avec " + s.alias + " : " + NB(courant) + " lignes")
    sinonsi s.jointure = "APPLY" ou s.jointure = "OUTER APPLY"
      courant = courant * max(1, s.sortie / max(1, s.lignes) * 3)
      algo = "Nested Loops (APPLY)"
    sinon
      && cardinalité d'équi-jointure : |A|·|B| / max(dA, dB) ; clé unique d'un côté : |autre|
      locale da = nul
      locale db = nul
      si jt <> nul
        locale cA = sisinon(jt.alias = majuscule(s.alias), jt.c2, jt.col)
        locale cB = sisinon(jt.alias = majuscule(s.alias), jt.col, jt.c2)
        locale ciB = CHAMP_OU(CHAMP_OU(s.stats, "colonnes", nul), cB, nul)
        si ciB <> nul et (ciB.pk et #s.stats.pkcols = 1)
          db = s.lignes
        sinonsi ciB <> nul et ciB.distincts <> nul
          db = ciB.distincts
        finsi
      finsi
      si db <> nul
        courant = avant * s.sortie / max(1, min(db, s.lignes))
      sinon
        courant = max(avant, s.sortie)
      finsi
      si s.jointure = "LEFT" ou s.jointure = "FULL"
        courant = max(courant, avant)
      finsi
      && algorithme probable
      si avant <= 1000 et s.acc.seek_possible_jointure
        algo = "Nested Loops + Index Seek sur " + s.alias
      sinonsi avant > 1000 et s.sortie > 1000
        algo = "Hash Match (hachage de " + sisinon(avant < s.sortie, "l'entrée gauche", s.alias) + ")"
      sinon
        algo = "Nested Loops"
      finsi
    finsi
    locale cout_j = 0
    si "Hash" $ algo
      cout_j = (avant + s.sortie) * 0.0006
    sinon
      cout_j = avant * 0.0003
    finsi
    E.cout += cout_j
    inserer(E.jointures, {source = s.alias, jointure = s.jointure, algo = algo, avant = avant, apres = courant, ;
                          condition = CHAMP_OU(jt, "texte", "")})
  suivant
  si #sources = 0
    courant = 1
  finsi
  && filtres de colonnes de plusieurs tables, après jointure
  pour chaque t dans termes
    si t.alias = "" et t.genre <> "jointure" et non t.dans_on
      courant = courant * t.sel
      inserer(E.predicats, {texte = t.texte, lieu = "après jointure (filtre)", sel = t.sel})
    finsi
  suivant
  && regroupement, DISTINCT, TOP
  locale sortie = courant
  E.avant_agregat = courant
  si c.GROUP <> nul
    locale gd = 1
    locale fin_g = FIN_CLAUSE(c, c.GROUP, f)
    locale ng = 0
    pour chaque t dans CONJONCTIONS(toks, c.GROUP + 2, fin_g)
      ng += 1
    suivant
    locale gcols = COLONNES_REF(toks, c.GROUP + 2, fin_g, sources)
    pour chaque al, cs dans gcols
      pour chaque cn, v dans cs
        locale srcg = SOURCE_DE(sources, al, cn)
        locale cig = CHAMP_OU(CHAMP_OU(CHAMP_OU(srcg, "stats", nul), "colonnes", nul), cn, nul)
        gd = gd * sisinon(cig = nul ou cig.distincts = nul, 10, max(1, cig.distincts))
      suivant
    suivant
    sortie = max(1, min(courant, gd))
    inserer(E.etapes, "GROUP BY : " + NB(courant) + " → " + NB(sortie) + " groupes (agrégation par " + sisinon(courant > 10000, "hachage", "flux") + ")")
    E.cout += courant * 0.0004
    si c.HAVING <> nul
      sortie = max(1, sortie * 0.3)
      inserer(E.predicats, {texte = TEXTE_TOKS(toks, c.HAVING + 1, FIN_CLAUSE(c, c.HAVING, f)), lieu = "HAVING (après regroupement)", sel = 0.3})
    finsi
  sinonsi c.SELECT <> nul et AGREGAT_SEUL(toks, c.SELECT, sisinon(c.FROM = nul, f, c.FROM - 1))
    sortie = 1
    inserer(E.etapes, "Agrégat scalaire : " + NB(courant) + " → 1 ligne")
    E.cout += courant * 0.0002
  finsi
  si c.DISTINCT <> nul
    sortie = max(1, sortie * 0.8)
    inserer(E.etapes, "DISTINCT : tri ou hachage de " + NB(courant) + " lignes")
    E.cout += courant * 0.0006
  finsi
  si c.ORDER <> nul
    locale tri_index = faux
    si #sources = 1 et sources[1].acc <> nul et sources[1].acc.index <> nul
      locale ocol = majuscule(sisinon(c.ORDER + 2 <= f, NOM_PARTIE(toks[c.ORDER + 2]), ""))
      si #sources[1].acc.index.cles > 0 et sources[1].acc.index.cles[1] = ocol
        tri_index = vrai
      finsi
    finsi
    si tri_index
      inserer(E.etapes, "ORDER BY : ordre de l'index (pas de tri)")
    sinon
      inserer(E.etapes, "ORDER BY : tri de " + NB(sortie) + " lignes" + sisinon(sortie > 100000, " (mémoire d'exécution, risque de débordement dans tempdb)", ""))
      E.cout += sortie * max(1, log(max(2, sortie)) / log(2)) * 0.00005
    finsi
  finsi
  si c.TOP <> nul et c.TOP + 1 <= f
    locale tv = nul
    si toks[c.TOP + 1].k = "N"
      tv = nombre(toks[c.TOP + 1].o)
    sinonsi toks[c.TOP + 1].o = "(" et c.TOP + 2 <= f et toks[c.TOP + 2].k = "N"
      tv = nombre(toks[c.TOP + 2].o)
    finsi
    E.avant_top = sortie
    si tv <> nul et tv < sortie
      inserer(E.etapes, "TOP " + tv + " : " + NB(sortie) + " → " + tv + " lignes")
      sortie = tv
    finsi
  finsi
  && colonnes renvoyées
  si c.SELECT <> nul
    locale fin_s = sisinon(c.FROM <> nul, c.FROM - 1, sisinon(c.INTO <> nul, c.INTO - 1, f))
    locale dp = 0
    nbcols = 1
    pour i = c.SELECT + 1 a fin_s
      si toks[i].o = "("
        dp += 1
      sinonsi toks[i].o = ")"
        dp -= 1
      sinonsi toks[i].o = "," et dp = 0
        nbcols += 1
      finsi
    suivant
    si etoile
      nbcols = 0
      pour chaque s dans sources
        nbcols += sisinon(s.stats = nul, 5, max(1, #clefs(s.stats.colonnes)))
      suivant
    finsi
  finsi
  E.ncols = nbcols
  E.lignes = max(0, sortie)
  E.colonnes = cols
  E.sources = sources
  E.cout += E.lectures * 0.01 + E.lues * 0.0001
retourner E

fonction AGREGAT_SEUL(toks, d, f)
  pour i = d a f
    locale u = toks[i].u
    si (u = "COUNT" ou u = "SUM" ou u = "MAX" ou u = "MIN" ou u = "AVG" ou u = "COUNT_BIG") et i < f et toks[i + 1].o = "("
      retourner vrai
    finsi
  suivant
retourner faux

fonction ACCES_SOURCE(s, termes, cols, etoile, version)
  && chemin d'accès probable à une source : {texte, genre, index, lues, sortie, lectures, predicats, alertes, seek_possible_jointure}
  locale st = s.stats
  locale n = max(1, s.lignes)
  locale acc = {source = s.alias, nom = s.nom, genre = "", index = nul, lues = n, sortie = n, lectures = 0, predicats = {}, ;
                alertes = {}, seek_possible_jointure = faux, colonnes = {}, total = n}
  si cols <> nul
    pour chaque k, v dans cols
      inserer(acc.colonnes, k)
    suivant
  finsi
  && sélectivité de tous les prédicats propres à la source
  locale sels = {}
  pour chaque t dans termes
    inserer(sels, t.sel)
  suivant
  locale sel_tot = COMBINER(sels, version)
  acc.sortie = max(sisinon(#termes > 0, 1, 0), n * sel_tot)
  si #termes > 0 et acc.sortie < 1
    acc.sortie = 1
  finsi
  && meilleur index : colonne de tête avec un prédicat SARGable
  locale meilleur = nul
  locale msel = 1
  locale mtermes = {}
  si st <> nul
    pour chaque ix dans st.index
      si #ix.cles > 0
        locale utilises = {}
        locale s_ix = {}
        locale k = 1
        tantque k <= #ix.cles
          locale trouve = nul
          pour chaque t dans termes
            si t.sargable et t.col = ix.cles[k]
              trouve = t
            finsi
          suivant
          si trouve = nul
            sortir
          finsi
          inserer(utilises, trouve)
          inserer(s_ix, trouve.sel)
          si trouve.genre <> "egalite" et trouve.genre <> "in"
            sortir
          finsi
          k += 1
        fintantque
        si #utilises > 0
          locale sv = COMBINER(s_ix, version)
          si meilleur = nul ou sv < msel ou (sv = msel et ix.cluster)
            meilleur = ix
            msel = sv
            mtermes = utilises
          finsi
        finsi
      finsi
    suivant
    && une jointure peut-elle chercher dans un index de cette table ? (colonne de tête)
    pour chaque ix dans st.index
      si #ix.cles > 0
        pour chaque k2, v2 dans sisinon(cols = nul, {}, cols)
          si ix.cles[1] = k2
            acc.seek_possible_jointure = vrai
          finsi
        suivant
      finsi
    suivant
  finsi
  locale largeur = CHAMP_OU(st, "largeur", 60)
  locale cluster = nul
  si st <> nul
    pour chaque ix dans st.index
      si ix.cluster
        cluster = ix
      finsi
    suivant
  finsi
  si meilleur <> nul
    locale lues = max(1, n * msel)
    && couverture : toutes les colonnes utiles sont dans la clé de l'index (+ clé cluster)
    locale couvert = non etoile et cols <> nul
    si couvert
      pour chaque k3, v3 dans cols
        locale dedans = faux
        pour chaque kc dans meilleur.cles
          si kc = k3
            dedans = vrai
          finsi
        suivant
        si cluster <> nul
          pour chaque kc dans cluster.cles
            si kc = k3
              dedans = vrai
            finsi
          suivant
        finsi
        si non dedans
          couvert = faux
        finsi
      suivant
    finsi
    locale lookup = non meilleur.cluster et non couvert
    && point de bascule : trop de recherches de clé → balayage de l'index cluster
    si lookup et lues > n * 0.01 et n > 10000
      acc.genre = sisinon(cluster <> nul, "Clustered Index Scan", "Table Scan")
      acc.texte = acc.genre + " — l'index " + meilleur.nom + " exigerait " + NB(lues) + " recherches de clé (point de bascule dépassé)"
      acc.lues = n
      acc.lectures = PAGES_8K(n, largeur)
      acc.index = cluster
      inserer(acc.alertes, s.alias + " : index " + meilleur.nom + " non couvrant (≈ " + NB(lues) + " lookups) ; INCLUDE des colonnes utiles pour en faire un index couvrant")
      pour chaque t dans termes
        inserer(acc.predicats, {texte = t.texte, lieu = "résiduel sur " + s.alias + " (après lecture)", sel = t.sel})
      suivant
    sinon
      acc.genre = sisinon(meilleur.cluster, "Clustered Index Seek", "Index Seek")
      acc.index = meilleur
      acc.lues = lues
      acc.lectures = 3 + PAGES_8K(lues, sisinon(meilleur.cluster, largeur, 8 * #meilleur.cles + 12))
      acc.texte = acc.genre + " " + meilleur.nom + " (" + joindre(meilleur.cles, ", ") + ")"
      si lookup
        acc.texte = acc.texte + " + Key Lookup (" + NB(lues) + " accès à la clé cluster)"
        acc.lectures += lues * 3
        acc.genre = acc.genre + " + Key Lookup"
      finsi
      pour chaque t dans termes
        locale dans = faux
        pour chaque m dans mtermes
          si m = t
            dans = vrai
          finsi
        suivant
        inserer(acc.predicats, {texte = t.texte, lieu = sisinon(dans, "prédicat de recherche (dans l'index " + meilleur.nom + ")", ;
                                                               "résiduel sur " + s.alias + " (après lecture)"), sel = t.sel})
      suivant
    finsi
  sinon
    si s.genre = "table" et st <> nul et st.id = nul
      acc.genre = "Table (inconnue)"
      acc.texte = "Table inconnue de l'entrepôt : 1 000 lignes supposées (indiquer le volume)"
    sinonsi cluster <> nul
      acc.genre = "Clustered Index Scan"
      acc.texte = "Clustered Index Scan " + cluster.nom + " (toute la table)"
    sinonsi s.genre = "temp" ou s.genre = "cte" ou s.genre = "derivee"
      acc.genre = sisinon(s.genre = "cte", "CTE", sisinon(s.genre = "derivee", "Sous-requête", "Table Scan (temporaire)"))
      acc.texte = acc.genre + " " + s.nom
    sinon
      acc.genre = "Table Scan"
      acc.texte = "Table Scan (tas, pas d'index cluster)"
    finsi
    acc.lues = n
    acc.lectures = PAGES_8K(n, largeur)
    pour chaque t dans termes
      inserer(acc.predicats, {texte = t.texte, lieu = "résiduel sur " + s.alias + " (après lecture de toutes les lignes)", sel = t.sel})
      si t.genre = "fonction"
        inserer(acc.alertes, "Fonction " + t.fonction + "() sur " + t.col + " : pas de recherche possible dans l'index")
      sinonsi t.genre = "like_contient"
        inserer(acc.alertes, "LIKE '%…' sur " + t.col + " : balayage")
      sinonsi t.sargable et n > 10000
        inserer(acc.alertes, "Aucun index en tête sur " + s.alias + "." + t.col + " : CREATE INDEX IX_" + DERNIER(s.nom) + "_" + t.col + " ON " + s.nom + " (" + t.col + ")")
      finsi
    suivant
  finsi
  si n > 100000 et (acc.genre = "Table Scan" ou acc.genre = "Clustered Index Scan")
    inserer(acc.alertes, "Balayage de " + NB(n) + " lignes (" + NB(acc.lectures) + " pages) sur " + s.alias)
  finsi
  pour chaque t dans termes
    si t.defaut et t.col <> ""
      inserer(acc.alertes, s.alias + "." + t.col + " : pas de statistiques (sélectivité supposée " + arrondi(t.sel * 100, 1) + " %) — saisir une indication")
    finsi
  suivant
  acc.total = n
retourner acc

&&
&& Estimation d'une instruction quelconque
&&

fonction ESTIMER_INSTRUCTION(ins, dbg, ctx)
  && ins : instruction (toks, kw) ; renvoie EST + {genre, ecrites, cible, resume}
  locale toks = ins.toks
  locale n = #toks
  locale kw = ins.kw
  locale E = EST_VIDE()
  E.genre = kw
  si n = 0
    retourner E
  finsi
  essayer
    faire cas
    cas kw = "SELECT" ou kw = "WITH"
      locale d = 1
      si kw = "WITH"
        && CTE : estimées une à une, puis la requête principale
        d = ESTIMER_CTES(toks, dbg, ctx)
      finsi
      E = ESTIMER_SELECT(toks, d, n, dbg, ctx)
      E.genre = kw
      locale c = CLAUSES_SQL(toks, d, n)
      locale principal = sisinon(d <= n, toks[d].u, "")
      si principal = "INSERT" ou principal = "UPDATE" ou principal = "DELETE" ou principal = "MERGE"
        locale sous = {toks = SOUS_LISTE(toks, d, n), kw = principal}
        retourner ESTIMER_INSTRUCTION(sous, dbg, ctx)
      finsi
      si c.INTO <> nul et c.INTO + 1 <= n
        locale nm = LIRE_NOM(toks, c.INTO + 1)
        si nm <> nul et toks[c.INTO + 1].k <> "V"
          E.ecrites = E.lignes
          E.cible = nm.texte
          E.cout += E.lignes * 0.002
          inserer(E.etapes, "SELECT INTO " + nm.texte + " : création et écriture de " + NB(E.lignes) + " lignes")
        finsi
      finsi
      si n >= 3 et toks[2].k = "V" et toks[3].o = "="
        E.affectation = vrai
      finsi
    cas kw = "INSERT"
      locale k = 2
      si k <= n et toks[k].u = "INTO"
        k += 1
      finsi
      locale nm = LIRE_NOM(toks, k)
      E.cible = CHAMP_OU(nm, "texte", "?")
      locale ps = CHERCHER_MOT(toks, "SELECT", k)
      locale pv = CHERCHER_MOT(toks, "VALUES", k)
      locale pe = max(CHERCHER_MOT(toks, "EXEC", k), CHERCHER_MOT(toks, "EXECUTE", k))
      si ps > 0
        E = ESTIMER_SELECT(toks, ps, n, dbg, ctx)
        E.cible = CHAMP_OU(nm, "texte", "?")
      sinonsi pv > 0
        locale nb = 1
        locale dp = 0
        pour i = pv + 1 a n
          si toks[i].o = "("
            dp += 1
          sinonsi toks[i].o = ")"
            dp -= 1
          sinonsi toks[i].o = "," et dp = 0
            nb += 1
          finsi
        suivant
        E.lignes = nb
      sinonsi pe > 0
        E.lignes = 100
        inserer(E.alertes, "INSERT … EXEC : volume inconnu (100 lignes supposées)")
      finsi
      E.genre = "INSERT"
      E.ecrites = E.lignes
      ECRITURE_COUT(E, E.cible, E.lignes, ctx)
    cas kw = "UPDATE" ou kw = "DELETE"
      locale k = 2
      si k <= n et toks[k].u = "TOP"
        k = CHERCHER_MOT(toks, ")", k)
        k = sisinon(k = 0, 4, k + 1)
      finsi
      si k <= n et toks[k].u = "FROM"
        k += 1
      finsi
      locale nm = LIRE_NOM(toks, k)
      locale cible = CHAMP_OU(nm, "texte", "?")
      locale c = CLAUSES_SQL(toks, 1, n)
      locale txt = {}
      && sans FROM : la cible est la seule source
      si c.FROM = nul ou (kw = "DELETE" et c.FROM = 2 et CHERCHER_MOT(toks, "FROM", 3) = 0)
        locale fin_c = CHAMP_OU(nm, "fin", k)
        locale toks2 = {}
        inserer(toks2, {o = "FROM", u = "FROM", k = "W", l = toks[1].l})
        pour i = k a fin_c
          inserer(toks2, toks[i])
        suivant
        si c.WHERE <> nul
          pour i = c.WHERE a n
            inserer(toks2, toks[i])
          suivant
        finsi
        E = ESTIMER_SELECT(toks2, 1, #toks2, dbg, ctx)
      sinon
        E = ESTIMER_SELECT(toks, c.FROM, n, dbg, ctx)
      finsi
      && la cible peut être un alias
      E.genre = kw
      E.cible = cible
      pour chaque s dans sisinon(E.sources = nul, {}, E.sources)
        si majuscule(s.alias) = majuscule(cible)
          E.cible = s.nom
        finsi
      suivant
      E.ecrites = E.lignes
      ECRITURE_COUT(E, E.cible, E.lignes, ctx)
      si c.WHERE = nul et non EST_TEMP(E.cible)
        inserer(E.alertes, kw + " sans WHERE : toutes les lignes de " + E.cible)
      finsi
    cas kw = "MERGE"
      locale pu = CHERCHER_MOT(toks, "USING", 1)
      locale nm = LIRE_NOM(toks, sisinon(toks[2].u = "INTO", 3, 2))
      E.cible = CHAMP_OU(nm, "texte", "?")
      si pu > 0
        locale srcn = LIRE_NOM(toks, pu + 1)
        si srcn <> nul
          locale st = STATS_TABLE(srcn.texte, ctx)
          E.lignes = sisinon(st.lignes = nul, 1000, st.lignes)
          E.lues = E.lignes
        finsi
      finsi
      E.ecrites = E.lignes
      ECRITURE_COUT(E, E.cible, E.lignes, ctx)
      inserer(E.etapes, "MERGE : jointure source / cible puis écritures (mises à jour et insertions)")
    cas kw = "TRUNCATE"
      E.ecrites = 0
      inserer(E.etapes, "TRUNCATE : désallocation des pages (journalisation minimale)")
    autrement
      E.lignes = 0
    fincas
  capturer err
    inserer(E.alertes, "Estimation impossible : " + COURT(err, 120))
  finessayer
retourner E

fonction ESTIMER_CTES(toks, dbg, ctx)
  && WITH a AS (…), b AS (…) requête : estime chaque CTE (dbg.ctes) ; renvoie le début de la requête principale
  locale n = #toks
  locale i = 2
  si dbg <> nul et dbg.ctes = nul
    dbg.ctes = {}
  finsi
  tantque i <= n
    si (toks[i].k = "W" ou toks[i].k = "I") et i + 1 <= n
      locale nom = toks[i].u
      locale k = i + 1
      si toks[k].o = "("
        && liste de colonnes
        locale dp = 0
        tantque k <= n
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
        k += 1
      finsi
      si k <= n et toks[k].u = "AS" et k + 1 <= n et toks[k + 1].o = "("
        locale d = k + 2
        locale dp = 1
        locale m = d
        tantque m <= n et dp > 0
          si toks[m].o = "("
            dp += 1
          sinonsi toks[m].o = ")"
            dp -= 1
          finsi
          m += 1
        fintantque
        locale E = ESTIMER_SELECT(toks, d, m - 2, dbg, ctx)
        si dbg <> nul
          dbg.ctes[nom] = {lignes = max(1, E.lignes), colonnes = {}}
        finsi
        i = m
        si i <= n et toks[i].o = ","
          i += 1
          boucler
        finsi
        retourner i
      finsi
    finsi
    i += 1
  fintantque
retourner 2

procedure ECRITURE_COUT(E, cible, lignes, ctx)
  && écriture : pages de données + chaque index + journal
  locale nidx = 1
  si non EST_TEMP(cible) et cible <> "?"
    locale st = STATS_TABLE(cible, ctx)
    nidx = max(1, #st.index)
    E.index_cible = nidx
  finsi
  E.cout += lignes * nidx * 0.003
  E.lectures += lignes * nidx
  inserer(E.etapes, "Écriture de " + NB(lignes) + " ligne(s) dans " + cible + " (" + nidx + " structure(s) à maintenir, journal)")
  si lignes > 5000 et non EST_TEMP(cible)
    inserer(E.alertes, "Plus de 5 000 verrous de ligne sur " + cible + " : escalade possible en verrou de table (traiter par lots)")
  finsi
retourner

&&
&& Présentation
&&

fonction DUREE_ESTIMEE(E)
  && durée indicative (ms) : pages en mémoire, lignes traitées, écritures
  si E = nul
    retourner 0
  finsi
retourner E.lectures * 0.006 + E.lues * 0.0004 + sisinon(E.ecrites = nul, 0, E.ecrites * 0.02) + E.cout * 0.5

fonction RESUME_ESTIMATION(E)
  si E = nul
    retourner ""
  finsi
  locale t = "≈ " + NB(E.lignes) + " ligne(s)"
  si E.ecrites <> nul
    t = t + " écrite(s) dans " + E.cible
  finsi
  si E.lues > 0
    t = t + " · " + NB(E.lues) + " lue(s)"
  finsi
  si E.lectures > 0
    t = t + " · " + NB(E.lectures) + " page(s)"
  finsi
  locale ms = DUREE_ESTIMEE(E)
  si ms > 0
    t = t + " · ≈ " + sisinon(ms < 1, "< 1 ms", DUREE_TEXTE(ms / 1000))
  finsi
retourner t

fonction ESTIMATION_MD(E, titre)
  locale md = {"#### " + titre, "", "**" + RESUME_ESTIMATION(E) + "**", ""}
  si E.ncols <> nul et E.ncols > 0
    inserer(md, "Colonnes renvoyées : **" + E.ncols + "**")
    inserer(md, "")
  finsi
  si #E.acces > 0
    inserer(md, "**Accès aux données**")
    pour chaque a dans E.acces
      inserer(md, "- **" + a.source + "** (" + a.nom + ", " + NB(a.total) + " lignes) : " + a.texte + " → lues " + NB(a.lues) + ", gardées " + NB(a.sortie) + ;
                  sisinon(#a.colonnes > 0, " · colonnes : " + joindre(a.colonnes, ", "), ""))
    suivant
    inserer(md, "")
  finsi
  si #E.predicats > 0
    inserer(md, "**Conditions**")
    pour chaque p dans E.predicats
      inserer(md, "- " + MDCODE(COURT(p.texte, 80)) + " — " + p.lieu + " — sélectivité " + arrondi(p.sel * 100, 2) + " %")
    suivant
    inserer(md, "")
  finsi
  si #E.jointures > 0
    inserer(md, "**Jointures**")
    pour chaque j dans E.jointures
      inserer(md, "- " + sisinon(j.jointure = "" ou j.jointure = "VIRGULE", "", j.jointure + " ") + j.source + " : " + j.algo + " — " + NB(j.avant) + " → " + NB(j.apres) + " lignes" + ;
                  sisinon(j.condition = "", "", " (" + MDCODE(COURT(j.condition, 60)) + ")"))
    suivant
    inserer(md, "")
  finsi
  si #E.etapes > 0
    inserer(md, "**Étapes**")
    pour chaque x dans E.etapes
      inserer(md, "- " + x)
    suivant
    inserer(md, "")
  finsi
  si #E.alertes > 0
    inserer(md, "**À surveiller**")
    pour chaque x dans E.alertes
      inserer(md, "- ⚠ " + x)
    suivant
  finsi
retourner joindre(md, car(10))

&&
&& Collecte des statistiques (mode connecté) : lignes, distincts et entropie par colonne
&& d'après les histogrammes (sys.dm_db_stats_histogram, 2016 SP1 CU2+), ou estimation
&& depuis le profilage (démonstration, hors ligne).
&&

fonction TSQL_ENTROPIES()
retourner "SELECT N'{N}' AS base, sc.name AS sch, o.name AS table_nom, c.name AS colonne, " + ;
  "CAST(MAX(sp.rows) AS BIGINT) AS lignes, CAST(SUM(h.distinct_range_rows) + COUNT(*) AS BIGINT) AS distincts, " + ;
  "CAST(-SUM(CASE WHEN h.equal_rows > 0 THEN (h.equal_rows / NULLIF(sp.rows, 0)) * LOG(h.equal_rows / NULLIF(sp.rows, 0), 2) ELSE 0 END) " + ;
  "- SUM(CASE WHEN h.range_rows > 0 AND h.distinct_range_rows > 0 THEN (h.range_rows / NULLIF(sp.rows, 0)) * " + ;
  "LOG((h.range_rows / h.distinct_range_rows) / NULLIF(sp.rows, 0), 2) ELSE 0 END) AS FLOAT) AS entropie " + ;
  "FROM {B}.sys.stats s JOIN {B}.sys.objects o ON o.object_id = s.object_id AND o.is_ms_shipped = 0 AND o.type = 'U' " + ;
  "JOIN {B}.sys.schemas sc ON sc.schema_id = o.schema_id " + ;
  "JOIN {B}.sys.stats_columns stc ON stc.object_id = s.object_id AND stc.stats_id = s.stats_id AND stc.stats_column_id = 1 " + ;
  "JOIN {B}.sys.columns c ON c.object_id = stc.object_id AND c.column_id = stc.column_id " + ;
  "CROSS APPLY {B}.sys.dm_db_stats_properties(s.object_id, s.stats_id) sp " + ;
  "CROSS APPLY {B}.sys.dm_db_stats_histogram(s.object_id, s.stats_id) h " + ;
  "GROUP BY sc.name, o.name, c.name"

procedure ENTROPIES_DEPUIS_PROFILS(s)
  && hors ligne : entropie d'une distribution uniforme sur les valeurs distinctes connues
  RQ(s, "delete from entropies where source = 'profil'", nul)
  RQ(s, "insert into entropies select o.serveur, o.base, o.sch, o.nom, c.nom, o.lignes, c.distincts, " + ;
        "case when c.distincts > 0 then log2(least(c.distincts, greatest(o.lignes, 1))) * case when c.distincts < 20 then 0.85 else 1 end else null end, " + ;
        "'profil', now() from colonnes c join objets o on o.id = c.objet_id where c.distincts is not null " + ;
        "and not exists (select 1 from entropies e where e.base = o.base and e.table_nom = o.nom and e.colonne = c.nom and e.source = 'histogramme')", nul)
retourner

procedure COLLECTER_STATS(s, t)
  && travail « collecte » : histogrammes sur une source SQL Server, profilage sinon
  locale src = nul
  si t.source_id <> nul
    locale r = RQ(s, "select * from sources where id = ?", {t.source_id})
    si #r > 0
      src = r[1]
    finsi
  finsi
  si src = nul ou (src.genre <> "mssql" et src.genre <> "odbc")
    PROGRES(t, 0.5, "Entropies estimées depuis le profilage des colonnes…")
    ENTROPIES_DEPUIS_PROFILS(s)
    t.message = RV(s, "select count(*) from entropies", nul) + " colonnes (profilage)"
    retourner
  finsi
  locale bases = RQ(s, "select distinct base from objets where source_id = ? and genre = 'TABLE'", {src.id})
  locale k = 0
  pour chaque b dans bases
    k += 1
    PROGRES(t, k / max(1, #bases), "Histogrammes de " + b.base + "…")
    locale tsql = remplacertexte(remplacertexte(TSQL_ENTROPIES(), "{B}", "[" + b.base + "]"), "{N}", b.base)
    RQ(s, "delete from entropies where serveur = ? and base = ? and source = 'histogramme'", {src.serveur, b.base})
    RQ(s, "insert into entropies select ? as serveur, base, sch, table_nom, colonne, lignes, distincts, entropie, 'histogramme', now() from " + ;
          FONCTION_SCAN(src, tsql), {src.serveur})
  suivant
  RQ(s, "update colonnes c set distincts = e.distincts from entropies e where e.base = c.base and upper(e.table_nom) = upper(c.table_nom) " + ;
        "and upper(e.colonne) = upper(c.nom) and e.source = 'histogramme' and c.distincts is null", nul)
  t.message = RV(s, "select count(*) from entropies where source = 'histogramme'", nul) + " colonnes (histogrammes)"
retourner

fonction PUISS(x, y)
  si x <= 0
    retourner 0
  finsi
retourner exp(y * log(x))

fonction CHAMP_OU(o, cle, defaut)
  && o.cle, ou defaut si o est nul ou si le champ est absent (sisinon évalue ses deux branches)
  si o = nul ou type(o) <> "table"
    retourner defaut
  finsi
  locale v = o[majuscule(cle)]
  si v = nul
    retourner defaut
  finsi
retourner v

&&
&& Boîte « Indications de volumétrie » (menu Outils)
&&

procedure INDICATIONS_DIALOGUE
  globale inddlg, indctl
  si inddlg <> nul
    inddlg:premierplan()
    retourner
  finsi
  indctl = {cles = {}}
  inddlg = ui.fenetre{titre = "Indications de volumétrie (prioritaires sur l'entrepôt)", largeur = 900, hauteur = 560, disposition = "bordure", ;
                      sombre = reglages.sombre, densite = "compacte", parent = fen}
  inddlg.surfermeture = @IND_FERMER
  locale haut = inddlg:ajouter(ui.rangee())
  haut.ancrage = "haut"
  OUTIL(haut, "+ Table…", @IND_AJOUTER_TABLE, "Nombre de lignes d'une table (ex. table vide en test, pleine en production)")
  OUTIL(haut, "+ Colonne…", @IND_AJOUTER_COLONNE, "Valeurs distinctes ou sélectivité d'une colonne")
  OUTIL(haut, "Supprimer", @IND_SUPPRIMER, "Retirer l'indication sélectionnée (annulable)")
  locale aide = haut:ajouter(ui.etiquette("  Valeur modifiable par double-clic ; utilisée par le débogueur, les scénarios et les estimations."))
  aide.couleur = "#9CA3AF"
  indctl.grille = GRILLE(inddlg, {{"cle", "Élément", 300}, {"genre", "Indication", 120}, {"valeur", "Valeur", 120}, {"note", "Note", 200}, {"modifie", "Modifiée", 150}})
  indctl.grille.ancrage = "centre"
  indctl.grille:fixermodifiable(vrai)
  pour chaque c dans {"cle", "genre", "modifie"}
    indctl.grille:fixermodecolonne(c, "ReadOnly")
  suivant
  indctl.grille.surchangement = @IND_MODIFIEE
  IND_REMPLIR()
retourner

procedure IND_REMPLIR
  indctl.grille:vider()
  indctl.cles = {}
  pour chaque r dans RQ(nul, "select cle, genre, valeur, note, strftime(modifie, '%Y-%m-%d %H:%M') as m from indications order by cle, genre", nul)
    indctl.grille:ajouterligne(r.cle, r.genre, NB(r.valeur), sisinon(r.note = nul, "", r.note), r.m)
    inserer(indctl.cles, {cle = r.cle, genre = r.genre, note = r.note})
  suivant
retourner

procedure IND_FERMER(ev)
  globale inddlg
  inddlg = nul
retourner

procedure IND_MODIFIEE(ev)
  locale i = ev.index
  si i = nul ou i < 1 ou i > #indctl.cles
    retourner
  finsi
  locale k = indctl.cles[i]
  si ev.colonne = 3
    locale t = remplacertexte(remplacertexte(remplacertexte(rogner(ev.texte), " ", ""), " ", ""), " ", "")
    ENREGISTRER_INDICATION(k.cle, k.genre, sisinon(t = "", nul, nombre(remplacertexte(t, ",", "."))), k.note)
  sinonsi ev.colonne = 4
    RQ(nul, "update indications set note = ? where cle = ? and genre = ?", {ev.texte, k.cle, k.genre})
  finsi
  IND_REMPLIR()
retourner

procedure IND_AJOUTER_TABLE(ev)
  locale t = ui.demander("Table (schéma.nom) :", sisinon(courant = nul ou courant.genre <> "TABLE", "", courant.sch + "." + courant.nom))
  si t = nul ou rogner(t) = ""
    retourner
  finsi
  locale n = ui.demander("Nombre de lignes de " + t + " :", "")
  si n = nul ou rogner(n) = ""
    retourner
  finsi
  ENREGISTRER_INDICATION(CLE_IND_TABLE(t), "lignes", nombre(remplacertexte(remplacertexte(n, " ", ""), ",", ".")), "saisie")
  IND_REMPLIR()
retourner

procedure IND_AJOUTER_COLONNE(ev)
  locale t = ui.demander("Colonne (table.colonne) :", "")
  si t = nul ou position(".", t) = 0
    retourner
  finsi
  locale p = decouper(t, ".")
  locale g = ui.demander("Indication : « distincts » (nombre de valeurs différentes) ou « selectivite » (0 à 1, part des lignes pour une valeur) :", "distincts")
  si g = nul
    retourner
  finsi
  locale v = ui.demander("Valeur :", "")
  si v = nul ou rogner(v) = ""
    retourner
  finsi
  ENREGISTRER_INDICATION(CLE_IND_COLONNE(p[#p - 1], p[#p]), minuscule(rogner(g)), nombre(remplacertexte(remplacertexte(v, " ", ""), ",", ".")), "saisie")
  IND_REMPLIR()
retourner

procedure IND_SUPPRIMER(ev)
  locale i = indctl.grille:selection()
  si i = nul ou i < 1 ou i > #indctl.cles
    retourner
  finsi
  locale k = indctl.cles[i]
  ENREGISTRER_INDICATION(k.cle, k.genre, nul, nul)
  IND_REMPLIR()
retourner
