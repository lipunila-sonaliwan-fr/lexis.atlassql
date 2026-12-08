&& CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
&& Atlas SQL : fonctions « SQL Server Management Studio » de l'éditeur T-SQL.
&&
&& Deuxième barre de l'éditeur Code SQL : base de travail (contexte de résolution et de
&& complétion), analyse de syntaxe (Ctrl+F5), plan d'exécution estimé graphique (Ctrl+L),
&& commenter / décommenter, indentation, casse, rechercher / remplacer, génération de
&& scripts de l'objet courant (CREATE, ALTER, DROP, SELECT TOP 1000, INSERT, UPDATE,
&& DELETE, EXECUTE), hiérarchie d'appels, références, ouverture dans le concepteur visuel.
&& Onglets ajoutés à droite du code : Messages et Plan d'exécution.
&& IntelliSense : après « alias. », les colonnes de la table que l'alias désigne.

procedure CONSTRUIRE_BARRE_SSMS(page)
  locale b = page:ajouter(ui.rangee())
  b.marge = 2
  b.ancrage = "haut"
  locale lb = b:ajouter(ui.etiquette("Base :"))
  lb.couleur = "#9CA3AF"
  edi.base = b:ajouter(ui.combo({"(contexte de l'objet)"}))
  edi.base.largeurfixe = 150
  edi.base:selectionner(1)
  edi.base.surselection = @SSMS_BASE
  edi.base.infobulle = "Base de travail du document : résolution des noms, complétion, plan estimé"
  ESPACE_BARRE(b)
  OUTIL(b, "✔ Analyser", @SSMS_ANALYSER, "Vérifier la syntaxe et la structure du script (Ctrl+F5)")
  OUTIL(b, "📊 Plan", @SSMS_PLAN, "Plan d'exécution estimé de l'instruction du curseur ou de la sélection (Ctrl+L)")
  ESPACE_BARRE(b)
  OUTIL(b, "--", @SSMS_COMMENTER, "Commenter / décommenter les lignes sélectionnées (Ctrl+K, Ctrl+C)")
  OUTIL(b, "⇥", @SSMS_INDENTER, "Augmenter le retrait")
  OUTIL(b, "⇤", @SSMS_DESINDENTER, "Diminuer le retrait")
  OUTIL(b, "AB", @SSMS_MAJUSCULES, "Sélection en majuscules (Ctrl+Maj+U)")
  OUTIL(b, "ab", @SSMS_MINUSCULES, "Sélection en minuscules (Ctrl+Maj+L)")
  OUTIL(b, "⌕ Remplacer", @SSMS_RECHERCHER, "Rechercher et remplacer dans le document (Ctrl+H)")
  ESPACE_BARRE(b)
  edi.script = b:ajouter(ui.combo({"Script…", "CREATE", "ALTER", "DROP", "SELECT TOP (1000)", "INSERT", "UPDATE", ;
                                   "DELETE", "EXECUTE"}))
  edi.script.largeurfixe = 135
  edi.script:selectionner(1)
  edi.script.surselection = @SSMS_SCRIPT
  edi.script.infobulle = "Générer un script de l'objet courant (explorateur) dans un nouvel onglet"
  OUTIL(b, "⇅ Appels", @SSMS_HIERARCHIE, "Hiérarchie d'appels de l'objet sous le curseur (ou de l'objet courant)")
  OUTIL(b, "⛓ Réf.", @SSMS_REFERENCES, "Où l'objet ou la colonne sous le curseur est utilisé")
  ESPACE_BARRE(b)
  OUTIL(b, "⇄ Visuel", @CV_DEPUIS_EDITEUR, "Ouvrir le script dans le concepteur visuel (diagramme SQL, vue métier, propriétés), synchronisé avec l'éditeur")
retourner

procedure CONSTRUIRE_PAGES_SSMS(onglets)
  locale pm = onglets:ajouterpage("Messages", "bordure")
  edi.pages["Messages"] = pm
  edi.messages = pm:ajouter(ui.markdown("Messages de l'analyse (✔ Analyser), hiérarchie d'appels et références."))
  edi.messages.ancrage = "centre"
  edi.messages.surselection = @BIB_LIEN
  locale pp = onglets:ajouterpage("Plan d'exécution", "bordure")
  edi.pages["Plan d'exécution"] = pp
  edi.plan_info = pp:ajouter(ui.etiquette("📊 Plan estimé (Ctrl+L) : instruction du curseur ou sélection."))
  edi.plan_info.ancrage = "haut"
  edi.plan_info.couleur = "#9CA3AF"
  locale sp = pp:ajouter(ui.separateur{vertical = faux, position = 0.62})
  sp.ancrage = "centre"
  edi.plan = sp:ajouter(ui.diagramme{modifiable = faux, deplacable = vrai, direction = "droite"})
  edi.plan.surselection = @SSMS_PLAN_CHOIX
  edi.plan_md = sp:ajouter(ui.markdown(""))
  edi.plan_noeuds = {}
retourner

procedure SSMS_BASES
  && bases connues de l'entrepôt (combo « Base : »)
  essayer
    locale l = {"(contexte de l'objet)"}
    pour chaque r dans RQ(nul, "select distinct serveur || '.' || base as b from objets where base is not null order by 1", nul)
      inserer(l, r.b)
    suivant
    edi.base:vider()
    pour chaque x dans l
      edi.base:ajouter(x)
    suivant
    edi.base:selectionner(1)
  capturer e
  finessayer
retourner

procedure SSMS_BASE(ev)
  locale d = DOC_ACTIF()
  locale i = edi.base:selection()
  si d = nul ou i = nul ou i <= 1
    retourner
  finsi
  locale t = edi.base:element(i)
  si t = nul
    retourner
  finsi
  locale p = position(".", t)
  si p > 0
    d.ctx.serveur = gauche(t, p - 1)
    d.ctx.base = souschaine(t, p + 1)
    STATUT("Base de travail du document : " + t)
    ANALYSE_EDITEUR()
  finsi
retourner

&&
&& Analyse de syntaxe (Ctrl+F5) : jetons, parenthèses, blocs, instructions reconnues
&&

procedure SSMS_ANALYSER(ev)
  locale t = ed:texte()
  locale md = {"### ✔ Analyse du script", ""}
  locale nerr = 0
  locale t0 = systeme.horloge()
  && chaînes et commentaires non fermés
  locale nq = 0
  pour chaque l dans decouper(t, car(10))
    nq += #l - #remplacertexte(l, "'", "")
  suivant
  si nq % 2 = 1
    inserer(md, "- ⛔ Chaîne non fermée (nombre impair d'apostrophes).")
    nerr += 1
  finsi
  si #t - #remplacertexte(t, "/*", "") <> #t - #remplacertexte(t, "*/", "")
    inserer(md, "- ⛔ Commentaire /* … */ non fermé.")
    nerr += 1
  finsi
  locale toks = JETONS_TEXTE(nul, t)
  && parenthèses
  locale dp = 0
  locale lp = 0
  pour chaque j dans toks
    si j.o = "("
      dp += 1
      lp = j.l
    sinonsi j.o = ")"
      dp -= 1
      si dp < 0
        inserer(md, "- ⛔ Ligne " + j.l + " : parenthèse fermante sans ouvrante.")
        nerr += 1
        dp = 0
      finsi
    finsi
  suivant
  si dp > 0
    inserer(md, "- ⛔ " + dp + " parenthèse(s) non fermée(s) (dernière ouverte ligne " + lp + ").")
    nerr += 1
  finsi
  && blocs BEGIN … END, TRY, CATCH, CASE
  locale pile = {}
  locale instrs = INSTRUCTIONS(toks)
  pour chaque ins dans instrs
    locale u2 = sisinon(#ins.toks >= 2, ins.toks[2].u, "")
    si ins.kw = "BEGIN" et (#ins.toks = 1 ou u2 = "TRY" ou u2 = "CATCH")
      inserer(pile, {genre = sisinon(#ins.toks = 1, "BEGIN", "BEGIN " + u2), ligne = ins.l1})
    sinonsi ins.kw = "END"
      si #pile = 0
        inserer(md, "- ⛔ Ligne " + ins.l1 + " : END sans BEGIN.")
        nerr += 1
      sinon
        locale o = retirer(pile)
        si (u2 = "TRY" ou u2 = "CATCH") et o.genre <> "BEGIN " + u2
          inserer(md, "- ⛔ Ligne " + ins.l1 + " : END " + u2 + " ferme " + o.genre + " (ligne " + o.ligne + ").")
          nerr += 1
        finsi
      finsi
    finsi
  suivant
  pour chaque o dans pile
    inserer(md, "- ⛔ " + o.genre + " ligne " + o.ligne + " jamais fermé.")
    nerr += 1
  suivant
  && modèle visuel : instructions reconnues
  locale nsql = 0
  essayer
    locale M = MV_ANALYSER(t)
    pour chaque k, e dans M.index
      si e.noeud.genre = "SQL"
        nsql += 1
      finsi
    suivant
    inserer(md, "")
    inserer(md, "**" + M.ninstr + "** instruction(s), **" + M.seq + "** nœud(s) dans le concepteur" + ;
                sisinon(nsql > 0, " (" + nsql + " conservée(s) telles quelles)", "") + ".")
  capturer e
    inserer(md, "- ⛔ Structure non reconnue : " + COURT(e, 200))
    nerr += 1
  finessayer
  && constats de l'analyse en direct
  si edi.analyse <> nul et #edi.analyse.diag > 0
    inserer(md, "")
    inserer(md, "**" + #edi.analyse.diag + " amélioration(s) proposée(s)** — voir l'onglet Analyse.")
  finsi
  md[1] = sisinon(nerr = 0, "### ✔ Commandes exécutées avec succès (analyse)", "### ⛔ " + nerr + " erreur(s) de syntaxe")
  inserer(md, "")
  inserer(md, "_Analyse locale en " + arrondi((systeme.horloge() - t0) * 1000) + " ms — Atlas n'envoie rien au serveur._")
  edi.messages.valeur = joindre(md, car(10))
  VOIR_OUTIL("Messages")
  STATUT(sisinon(nerr = 0, "Analyse : aucune erreur.", "Analyse : " + nerr + " erreur(s) — voir Messages."))
retourner

&&
&& Plan d'exécution estimé (Ctrl+L) : opérateurs, lignes, pages, coût relatif
&&

procedure SSMS_PLAN(ev)
  locale d = DOC_ACTIF()
  si d = nul
    retourner
  finsi
  locale t = ed:selection()
  locale ligne = nul
  si t = nul ou rogner(t) = ""
    t = ed:texte()
    locale c = ed:curseur()
    si c <> nul
      ligne = c.ligne
    finsi
  finsi
  locale toks = JETONS_TEXTE(nul, t)
  locale instrs = INSTRUCTIONS(toks)
  locale choix = {}
  pour chaque ins dans instrs
    locale kw = ins.kw
    si kw = "SELECT" ou kw = "WITH" ou kw = "INSERT" ou kw = "UPDATE" ou kw = "DELETE" ou kw = "MERGE"
      si ligne = nul ou (ligne >= ins.l1 et ligne <= ins.l2)
        inserer(choix, ins)
      finsi
    finsi
  suivant
  && curseur hors d'une requête : la première requête qui suit
  si #choix = 0 et ligne <> nul
    pour chaque ins dans instrs
      si (ins.kw = "SELECT" ou ins.kw = "WITH" ou ins.kw = "INSERT" ou ins.kw = "UPDATE" ou ins.kw = "DELETE" ou ins.kw = "MERGE") et ins.l1 >= ligne
        inserer(choix, ins)
        sortir
      finsi
    suivant
  finsi
  si #choix = 0
    edi.plan_info.libelle = "Aucune requête (SELECT, INSERT, UPDATE, DELETE, MERGE) au curseur ou dans la sélection."
    VOIR_OUTIL("Plan d'exécution")
    retourner
  finsi
  locale g = edi.plan
  g:suspendre(vrai)
  g:vider()
  edi.plan_noeuds = {}
  locale md = {}
  locale ctx = d.ctx
  pour k = 1 a min(#choix, 8)
    locale ins = choix[k]
    locale E = nul
    essayer
      E = ESTIMER_INSTRUCTION({toks = ins.toks, kw = ins.kw}, {temps = {}, ctes = {}}, ctx)
    capturer e
      inserer(md, "- ⛔ Ligne " + ins.l1 + " : " + COURT(e, 160))
    finessayer
    si E <> nul
      SSMS_PLAN_DESSINER(g, "q" + k, ins, E)
      inserer(md, ESTIMATION_MD(E, "Requête " + k + " (ligne " + ins.l1 + ")"))
    finsi
  suivant
  g:disposer("droite")
  g:suspendre(faux)
  g:ajuster(45)
  edi.plan_md.valeur = joindre(md, car(10) + car(10))
  edi.plan_info.libelle = "Plan estimé de " + min(#choix, 8) + " requête(s) — d'après les statistiques de l'entrepôt (aucune exécution). " + ;
                          "Clic sur un opérateur : détail."
  VOIR_OUTIL("Plan d'exécution")
retourner

fonction SSMS_ICONE_OP(genre)
  locale u = majuscule(sisinon(genre = nul, "", genre))
  faire cas
  cas contient(u, "LOOKUP")
    retourner "↪"
  cas contient(u, "SEEK")
    retourner "⌕"
  cas contient(u, "SCAN")
    retourner "▤"
  cas contient(u, "HASH")
    retourner "⊞"
  cas contient(u, "NESTED")
    retourner "↻"
  cas contient(u, "MERGE")
    retourner "⋈"
  cas contient(u, "SORT") ou contient(u, "TRI")
    retourner "↕"
  fincas
retourner "▢"

procedure SSMS_PLAN_DESSINER(g, pre, ins, E)
  locale total = max(1, E.lectures)
  locale ids = {}
  pour k = 1 a #E.acces
    locale a = E.acces[k]
    locale id = pre + "a" + k
    locale part = arrondi(100 * sisinon(a.lectures = nul, 0, a.lectures) / total)
    g:noeud{id = id, titre = SSMS_ICONE_OP(a.genre) + " " + a.genre, soustitre = COURT(a.nom, 34) + sisinon(a.source <> "" et a.source <> a.nom, " (" + a.source + ")", ""), ;
            lignes = {{texte = "lues", detail = NB(a.lues)}, {texte = "gardées", detail = NB(a.sortie)}, ;
                      {texte = "pages", detail = NB(sisinon(a.lectures = nul, 0, a.lectures))}}, ;
            couleur = sisinon(contient(majuscule(a.genre), "SCAN") et a.lues > 100000, "#B91C1C", sisinon(contient(majuscule(a.genre), "SEEK"), "#15803D", "#475569")), ;
            forme = "table", pastille = part + " %", jauge = part / 100}
    edi.plan_noeuds[id] = {titre = a.genre + " — " + a.nom, texte = a.texte, alertes = a.alertes}
    inserer(ids, id)
  suivant
  locale cour = sisinon(#ids > 0, ids[1], nul)
  pour k = 1 a #E.jointures
    locale j = E.jointures[k]
    locale id = pre + "j" + k
    g:noeud{id = id, titre = SSMS_ICONE_OP(j.algo) + " " + COURT(j.algo, 30), soustitre = sisinon(j.jointure = "" ou j.jointure = "VIRGULE", "", j.jointure + " ") + j.source, ;
            lignes = {{texte = "entrée", detail = NB(j.avant)}, {texte = "sortie", detail = NB(j.apres)}}, couleur = "#0369A1", forme = "table"}
    edi.plan_noeuds[id] = {titre = j.algo, texte = sisinon(j.condition = "", "", "Condition : " + j.condition), alertes = {}}
    si cour <> nul
      g:lien{de = cour, a = id, fleche = vrai, libelle = NB(j.avant), couleur = "#94A3B8"}
    finsi
    si k + 1 <= #ids
      g:lien{de = ids[k + 1], a = id, fleche = vrai, couleur = "#94A3B8"}
    finsi
    cour = id
  suivant
  && sources non jointes (rares) : reliées directement à la racine
  pour k = 1 a #E.etapes
    locale id = pre + "e" + k
    locale et = E.etapes[k]
    locale op = gauche(et, max(1, position(":", et) - 1))
    g:noeud{id = id, titre = SSMS_ICONE_OP(et) + " " + COURT(op, 28), soustitre = COURT(souschaine(et, position(":", et) + 1), 40), couleur = "#7C2D12", forme = "boite"}
    edi.plan_noeuds[id] = {titre = op, texte = et, alertes = {}}
    si cour <> nul
      g:lien{de = cour, a = id, fleche = vrai, couleur = "#94A3B8"}
    finsi
    cour = id
  suivant
  locale rid = pre + "r"
  g:noeud{id = rid, titre = "▶ " + ins.kw + sisinon(E.cible <> nul, " → " + E.cible, ""), ;
          soustitre = "ligne " + ins.l1 + " · " + RESUME_ESTIMATION(E), lignes = {{texte = "lignes", detail = NB(E.lignes)}, ;
          {texte = "pages lues", detail = NB(E.lectures)}, {texte = "coût", detail = chaine(arrondi(E.cout, 1))}}, couleur = "#1E3A8A", forme = "table"}
  edi.plan_noeuds[rid] = {titre = ins.kw, texte = RESUME_ESTIMATION(E), alertes = E.alertes}
  si cour <> nul
    g:lien{de = cour, a = rid, fleche = vrai, libelle = NB(E.lignes), couleur = "#94A3B8"}
  finsi
retourner

procedure SSMS_PLAN_CHOIX(ev)
  locale n = edi.plan_noeuds[ev.texte]
  si n = nul
    retourner
  finsi
  locale md = {"#### " + n.titre, "", sisinon(n.texte = nul, "", n.texte)}
  si n.alertes <> nul et #n.alertes > 0
    inserer(md, "")
    pour chaque a dans n.alertes
      inserer(md, "- ⚠ " + a)
    suivant
  finsi
  edi.plan_md.valeur = joindre(md, car(10))
retourner

&&
&& Édition : commentaires, retrait, casse, rechercher / remplacer
&&

procedure SSMS_COMMENTER(ev)
  ed:commande("commenter")
  ed:focus()
retourner

procedure SSMS_INDENTER(ev)
  ed:commande("indenter")
  ed:focus()
retourner

procedure SSMS_DESINDENTER(ev)
  ed:commande("desindenter")
  ed:focus()
retourner

procedure SSMS_CASSE(majus)
  locale s = ed:selection()
  si s = nul ou s = ""
    STATUT("Sélectionnez le texte à convertir.")
    retourner
  finsi
  ed:inserer(sisinon(majus, majuscule(s), minuscule(s)))
  ed:focus()
retourner

procedure SSMS_MAJUSCULES(ev)
  SSMS_CASSE(vrai)
retourner

procedure SSMS_MINUSCULES(ev)
  SSMS_CASSE(faux)
retourner

procedure SSMS_RECHERCHER(ev)
  globale rch
  si rch <> nul et rch.fen <> nul
    essayer
      rch.fen:premierplan()
      retourner
    capturer e
    finessayer
  finsi
  rch = {}
  rch.fen = ui.fenetre{titre = "Rechercher et remplacer", largeur = 520, hauteur = 200, disposition = "vertical", sombre = reglages.sombre, ;
                       densite = "compacte", parent = fen}
  rch.fen.surfermeture = @SSMS_RCH_FERMER
  rch.quoi = rch.fen:ajouter(ui.saisie{indication = "Rechercher"})
  locale s = ed:selection()
  si s <> nul et s <> "" et non contient(s, car(10))
    rch.quoi.valeur = s
  sinon
    rch.quoi.valeur = sisinon(ed:motcourant() = nul, "", ed:motcourant())
  finsi
  rch.par = rch.fen:ajouter(ui.saisie{indication = "Remplacer par"})
  rch.opts = rch.fen:ajouter(ui.cases({"Respecter la casse", "Mot entier"}))
  locale r = rch.fen:ajouter(ui.rangee())
  OUTIL(r, "Suivant", @SSMS_RCH_SUIVANT, "Occurrence suivante")
  OUTIL(r, "Précédent", @SSMS_RCH_PRECEDENT, "Occurrence précédente")
  OUTIL(r, "Remplacer", @SSMS_RCH_REMPLACER, "Remplacer la sélection puis chercher la suivante")
  OUTIL(r, "Tout remplacer", @SSMS_RCH_TOUT, "Remplacer toutes les occurrences")
  rch.info = rch.fen:ajouter(ui.etiquette(""))
  rch.info.couleur = "#9CA3AF"
  rch.quoi:focus()
retourner

fonction SSMS_RCH_OPTIONS(arriere)
retourner {casse = rch.opts:coche(1), motentier = rch.opts:coche(2), arriere = arriere}

procedure SSMS_RCH_SUIVANT(ev)
  rch.info.libelle = sisinon(ed:chercher(rch.quoi.valeur, SSMS_RCH_OPTIONS(faux)), "", "« " + rch.quoi.valeur + " » introuvable.")
retourner

procedure SSMS_RCH_PRECEDENT(ev)
  rch.info.libelle = sisinon(ed:chercher(rch.quoi.valeur, SSMS_RCH_OPTIONS(vrai)), "", "« " + rch.quoi.valeur + " » introuvable.")
retourner

procedure SSMS_RCH_REMPLACER(ev)
  ed:remplacer(rch.quoi.valeur, rch.par.valeur, SSMS_RCH_OPTIONS(faux))
retourner

procedure SSMS_RCH_TOUT(ev)
  locale n = ed:remplacertout(rch.quoi.valeur, rch.par.valeur, SSMS_RCH_OPTIONS(faux))
  rch.info.libelle = sisinon(n = nul, 0, n) + " remplacement(s)."
retourner

procedure SSMS_RCH_FERMER(ev)
  rch.fen = nul
retourner

&&
&& Scripts de l'objet courant (« Générer le script de l'objet en tant que… »)
&&

procedure SSMS_SCRIPT(ev)
  locale i = edi.script:selection()
  si i = nul ou i <= 1
    retourner
  finsi
  locale quoi = edi.script:element(i)
  edi.script:selectionner(1)
  si courant = nul ou courant.id = nul
    STATUT("Sélectionnez d'abord un objet (explorateur, carte ou recherche).")
    retourner
  finsi
  locale o = OBJET(courant.id)
  si o = nul
    retourner
  finsi
  locale texte = SSMS_TEXTE_SCRIPT(o, quoi)
  si texte = nul
    STATUT("Script « " + quoi + " » sans objet pour " + LIBELLE_GENRE(o.genre) + " " + o.nom + ".")
    retourner
  finsi
  NOUVEAU_SCRIPT(o.nom + "_" + minuscule(remplacertexte(remplacertexte(quoi, " ", "_"), "(1000)", "1000")) + ".sql", texte)
  STATUT("Script " + quoi + " de " + o.sch + "." + o.nom + " généré (nouvel onglet).")
retourner

fonction SSMS_NOM(o)
retourner "[" + o.sch + "].[" + o.nom + "]"

fonction SSMS_TEXTE_SCRIPT(o, quoi)
  locale n = car(10)
  locale tete = "USE [" + o.base + "];" + n + "GO" + n + "-- " + quoi + " de " + o.serveur + "." + o.base + "." + o.sch + "." + o.nom + ;
                " (généré par Atlas SQL d'après l'entrepôt, " + date() + ")" + n
  locale cols = RQ(nul, "select nom, type_sql, nullable, identite, pk, defaut, calculee from colonnes where objet_id = ? order by ordre", {o.id})
  locale g = o.genre
  locale code = sisinon(g = "PROCEDURE", "PROCEDURE", sisinon(g = "FONCTION", "FUNCTION", sisinon(g = "VUE", "VIEW", sisinon(g = "DECLENCHEUR", "TRIGGER", "TABLE"))))
  faire cas
  cas quoi = "CREATE" ou quoi = "ALTER"
    si g = "TABLE"
      si quoi = "ALTER"
        retourner tete + "ALTER TABLE " + SSMS_NOM(o) + " ADD [NOUVELLE_COLONNE] NVARCHAR(100) NULL;" + n + "GO" + n
      finsi
      retourner tete + SSMS_CREATE_TABLE(o, cols) + "GO" + n
    finsi
    si o.definition = nul ou o.definition = ""
      retourner nul
    finsi
    locale def = o.definition
    si quoi = "ALTER"
      && CREATE [OR ALTER] → ALTER (premier mot de la définition)
      locale toks = JETONS_TEXTE(nul, def)
      si #toks > 0 et toks[1].u = "CREATE"
        locale lignes = decouper(def, car(10))
        locale l1 = toks[1].l
        locale lt = lignes[l1]
        locale p = position(majuscule(toks[1].o), majuscule(lt))
        locale suite = souschaine(lt, p + 6)
        si commencepar(majuscule(rogner(suite)), "OR ALTER")
          suite = souschaine(rogner(suite), 9)
        finsi
        lignes[l1] = gauche(lt, p - 1) + "ALTER " + rogner(suite)
        def = joindre(lignes, car(10))
      finsi
    finsi
    retourner tete + def + n + "GO" + n
  cas quoi = "DROP"
    retourner tete + "DROP " + code + " IF EXISTS " + SSMS_NOM(o) + ";" + n + "GO" + n
  cas quoi = "SELECT TOP (1000)"
    si g <> "TABLE" et g <> "VUE"
      retourner nul
    finsi
    locale l = {}
    pour chaque c dans cols
      inserer(l, "      [" + c.nom + "]")
    suivant
    retourner "SELECT TOP (1000)" + n + sisinon(#l > 0, joindre(l, "," + n), "      *") + n + "  FROM [" + o.base + "]." + SSMS_NOM(o) + ";" + n
  cas quoi = "INSERT"
    si g <> "TABLE"
      retourner nul
    finsi
    locale cn = {}, cv_ = {}
    pour chaque c dans cols
      si non (c.identite = vrai) et non (c.calculee = vrai)
        inserer(cn, "[" + c.nom + "]")
        inserer(cv_, "<" + c.nom + ", " + sisinon(c.type_sql = nul, "", c.type_sql) + ",>")
      finsi
    suivant
    retourner "INSERT INTO [" + o.base + "]." + SSMS_NOM(o) + n + "           (" + joindre(cn, n + "           ,") + ")" + n + ;
              "     VALUES" + n + "           (" + joindre(cv_, n + "           ,") + ");" + n + "GO" + n
  cas quoi = "UPDATE"
    si g <> "TABLE"
      retourner nul
    finsi
    locale sets = {}, cles = {}
    pour chaque c dans cols
      si c.pk = vrai
        inserer(cles, "[" + c.nom + "] = <" + c.nom + ">")
      sinonsi non (c.identite = vrai) et non (c.calculee = vrai)
        inserer(sets, "[" + c.nom + "] = <" + c.nom + ", " + sisinon(c.type_sql = nul, "", c.type_sql) + ",>")
      finsi
    suivant
    retourner "UPDATE [" + o.base + "]." + SSMS_NOM(o) + n + "   SET " + joindre(sets, n + "      ,") + n + ;
              " WHERE " + sisinon(#cles > 0, joindre(cles, " AND "), "<Conditions de recherche,,>") + ";" + n + "GO" + n
  cas quoi = "DELETE"
    si g <> "TABLE"
      retourner nul
    finsi
    locale cles = {}
    pour chaque c dans cols
      si c.pk = vrai
        inserer(cles, "[" + c.nom + "] = <" + c.nom + ">")
      finsi
    suivant
    retourner "DELETE FROM [" + o.base + "]." + SSMS_NOM(o) + n + "      WHERE " + sisinon(#cles > 0, joindre(cles, " AND "), "<Conditions de recherche,,>") + ";" + n + "GO" + n
  cas quoi = "EXECUTE"
    si g <> "PROCEDURE"
      retourner nul
    finsi
    locale args = {}
    locale decl = {}
    essayer
      locale M = MV_ANALYSER(o.definition)
      si M.entete <> nul
        pour chaque p dans M.entete.params
          inserer(decl, "DECLARE " + p.nom + "_val " + p.type + sisinon(p.defaut <> "", " = " + p.defaut, "") + ";")
          inserer(args, p.nom + " = " + p.nom + "_val" + sisinon(p.sortie, " OUTPUT", ""))
        suivant
      finsi
    capturer e
    finessayer
    retourner tete + sisinon(#decl > 0, joindre(decl, n) + n, "") + "DECLARE @RC INT;" + n + "EXECUTE @RC = " + SSMS_NOM(o) + ;
              sisinon(#args > 0, n + "    " + joindre(args, "," + n + "    "), "") + ";" + n + "SELECT @RC AS CODE_RETOUR;" + n + "GO" + n
  fincas
retourner nul

fonction SSMS_CREATE_TABLE(o, cols)
  locale n = car(10)
  locale l = {}
  locale pk = {}
  pour chaque c dans cols
    locale t = "    [" + c.nom + "] " + sisinon(c.type_sql = nul ou c.type_sql = "", "NVARCHAR(100)", c.type_sql)
    si c.identite = vrai
      t = t + " IDENTITY(1,1)"
    finsi
    t = t + sisinon(c.nullable = faux ou c.pk = vrai, " NOT NULL", " NULL")
    si c.defaut <> nul et c.defaut <> ""
      t = t + " DEFAULT " + c.defaut
    finsi
    inserer(l, t)
    si c.pk = vrai
      inserer(pk, "[" + c.nom + "]")
    finsi
  suivant
  si #pk > 0
    inserer(l, "    CONSTRAINT [PK_" + o.nom + "] PRIMARY KEY CLUSTERED (" + joindre(pk, ", ") + ")")
  finsi
  && clés étrangères connues
  pour chaque c dans RQ(nul, "select nom, fk_vers from colonnes where objet_id = ? and fk_vers is not null and fk_vers <> ''", {o.id})
    locale p = decouper(c.fk_vers, ".")
    si #p >= 4
      inserer(l, "    CONSTRAINT [FK_" + o.nom + "_" + p[3] + "] FOREIGN KEY ([" + c.nom + "]) REFERENCES [" + p[2] + "].[" + p[3] + "] ([" + p[4] + "])")
    finsi
  suivant
retourner "CREATE TABLE " + SSMS_NOM(o) + " (" + n + joindre(l, "," + n) + n + ");" + n

&&
&& Hiérarchie d'appels et références (entrepôt)
&&

fonction SSMS_OBJET_MOT()
  && objet sous le curseur, sinon l'objet courant
  locale mot = rogner(sisinon(ed:motcourant() = nul, "", ed:motcourant()))
  si mot <> ""
    locale nomr = DERNIER(remplacertexte(remplacertexte(mot, "[", ""), "]", ""))
    locale r = RQ(nul, "select id from objets where lower(nom) = lower(?) and genre in ('TABLE', 'VUE', 'PROCEDURE', 'FONCTION', 'DECLENCHEUR', 'SYNONYME') " + ;
                       "order by case when genre in ('PROCEDURE', 'FONCTION') then 0 else 1 end limit 1", {nomr})
    si #r > 0
      retourner OBJET(r[1].id)
    finsi
  finsi
  si courant <> nul et courant.id <> nul
    retourner OBJET(courant.id)
  finsi
retourner nul

procedure SSMS_HIERARCHIE(ev)
  locale o = SSMS_OBJET_MOT()
  si o = nul
    STATUT("Placez le curseur sur un nom d'objet ou sélectionnez un objet.")
    retourner
  finsi
  locale md = {"### ⇅ Hiérarchie d'appels — " + ICONE_GENRE(o.genre) + " " + o.sch + "." + o.nom, ""}
  inserer(md, "**Appelé par** (qui dépend de lui)")
  SSMS_HIER_NIVEAU(md, o.id, "entrants", 1, {})
  inserer(md, "")
  inserer(md, "**Appelle** (ce dont il dépend)")
  SSMS_HIER_NIVEAU(md, o.id, "sortants", 1, {})
  edi.messages.valeur = joindre(md, car(10))
  VOIR_OUTIL("Messages")
retourner

procedure SSMS_HIER_NIVEAU(md, id, sens, niv, vus)
  si niv > 4 ou contient(vus, id)
    retourner
  finsi
  inserer(vus, id)
  locale sql = sisinon(sens = "entrants", ;
    "select distinct o.id, o.genre, o.sch || '.' || o.nom as n, d.nature from dependances d join objets o on o.id = d.de_id where d.vers_id = ? order by 3", ;
    "select distinct o.id, o.genre, coalesce(o.sch || '.' || o.nom, d.vers_nom) as n, d.nature from dependances d left join objets o on o.id = d.vers_id where d.de_id = ? order by 3")
  locale r = RQ(nul, sql, {id})
  si #r = 0 et niv = 1
    inserer(md, "- _aucun_")
  finsi
  pour chaque x dans r
    inserer(md, repliquer("  ", niv - 1) + "- " + sisinon(x.genre = nul, "", ICONE_GENRE(x.genre) + " ") + x.n + " _(" + minuscule(sisinon(x.nature = nul, "", x.nature)) + ")_")
    si x.id <> nul et (x.genre = "PROCEDURE" ou x.genre = "FONCTION" ou x.genre = "VUE" ou x.genre = "DECLENCHEUR")
      SSMS_HIER_NIVEAU(md, x.id, sens, niv + 1, vus)
    finsi
  suivant
retourner

procedure SSMS_REFERENCES(ev)
  locale mot = rogner(sisinon(ed:motcourant() = nul, "", ed:motcourant()))
  si mot = ""
    STATUT("Placez le curseur sur un nom (table, colonne, procédure).")
    retourner
  finsi
  locale nomr = DERNIER(remplacertexte(remplacertexte(mot, "[", ""), "]", ""))
  locale md = {"### ⛓ Références de « " + nomr + " »", ""}
  locale r = RQ(nul, "select distinct o.id, o.genre, o.serveur || '.' || o.base || '.' || o.sch || '.' || o.nom as n, " + ;
                     "regexp_extract(o.definition, '[^\n]*\b' || ? || '\b[^\n]*', 0) as l " + ;
                     "from objets o where o.definition is not null and regexp_matches(o.definition, '(?i)\b' || ? || '\b') order by 3 limit 200", ;
                {nomr, nomr})
  pour chaque x dans r
    inserer(md, "- " + ICONE_GENRE(x.genre) + " **" + x.n + "** — " + MDCODE(COURT(rogner(sisinon(x.l = nul, "", x.l)), 90)))
  suivant
  si #r = 0
    inserer(md, "_Aucune occurrence dans le code de l'entrepôt._")
  finsi
  inserer(md, "")
  inserer(md, "Renommer avec impact : onglet **Refactoring**.")
  edi.messages.valeur = joindre(md, car(10))
  VOIR_OUTIL("Messages")
retourner

&&
&& IntelliSense : colonnes après « alias. »
&&

procedure SSMS_ALIAS_COMPLETION(texte)
  && alias des sources du document (FROM / JOIN / UPDATE / INTO t alias) → « alias.colonne »
  si edi.noms_base = nul
    retourner
  finsi
  locale r = nul
  essayer
    r = RQ(nul, "select distinct upper(m[1]) as t, m[2] as a from (select regexp_extract_all(?, " + ;
                "'(?i)(?:from|join|update|into|apply)\s+(?:\[?\w+\]?\.)*\[?(\w+)\]?\s+(?:as\s+)?(\w+)', [1, 2]) as l) x, unnest(x.l) as u(m)", {texte})
  capturer e
    retourner
  finessayer
  locale exclus = ENSEMBLE({"WHERE", "ON", "JOIN", "INNER", "LEFT", "RIGHT", "FULL", "CROSS", "OUTER", "SET", "WITH", "GROUP", "ORDER", ;
                            "UNION", "SELECT", "VALUES", "OUTPUT", "OPTION", "HAVING", "AS", "WHEN", "THEN", "USING", "EXEC", "INSERT", "UPDATE", "DELETE"})
  locale paires = {}
  pour chaque x dans r
    si x.a <> nul et exclus[majuscule(x.a)] = nul
      inserer(paires, x.t + "=" + x.a)
    finsi
  suivant
  locale cle = joindre(paires, ",")
  si cle = edi.alias_cle
    retourner
  finsi
  edi.alias_cle = cle
  locale noms = copier(edi.noms_base)
  pour chaque x dans r
    si x.a <> nul et exclus[majuscule(x.a)] = nul
      pour chaque c dans RQ(nul, "select distinct nom from colonnes where upper(table_nom) = ? order by 1 limit 300", {x.t})
        inserer(noms, x.a + "." + c.nom)
      suivant
    finsi
  suivant
  essayer
    ed:noms(noms)
  capturer e
  finessayer
retourner
