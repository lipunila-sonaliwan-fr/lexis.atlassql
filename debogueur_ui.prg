&& CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
&& Atlas SQL : interface du débogueur (onglet « Débogueur » de l'éditeur).
&&
&&  ▶ Démarrer (F5)  Pas (F10)  Détaillé (F11)  Sortir  ◀ Arrière  → Curseur  ⇢ Placer ici
&&  ⏩ Continuer  ⇄ Inverser  ■   [mode : symbolique | instrumenté]   Script instrumenté…
&&  Scénarios : [1 · indice 100 · ≈ 2,1 s · 18 400 pages · IF l.12 VRAI, WHILE l.20 ×120 ▾]  Déboguer
&&  ┌ état : paramètres, variables (valeur modifiable par double-clic), système, tables
&&  │        temporaires (lignes modifiables), variables table, curseurs
&&  └ Volumétrie | Indications | Historique (double-clic : revenir à ce pas) | Sortie | Pile

procedure CONSTRUIRE_DEBOGUEUR(page)
  locale haut = page:ajouter(ui.rangee())
  haut.marge = 2
  haut.espacement = 2
  haut.ancrage = "haut"
  OUTIL(haut, "▶", @DBG_DEMARRER, "Démarrer le débogage du document (F5 ensuite : continuer)")
  OUTIL(haut, "Pas", @DBG_PAS, "Instruction suivante (F10)")
  OUTIL(haut, "Détaillé", @DBG_PAS_DETAILLE, "Entrer dans la procédure appelée ou le SQL dynamique (F11)")
  OUTIL(haut, "Sortir", @DBG_SORTIR, "Terminer la procédure courante et revenir à l'appelant (Maj+F11)")
  OUTIL(haut, "◀", @DBG_ARRIERE, "Pas arrière : annule la dernière instruction (état restauré)")
  OUTIL(haut, "→ Curseur", @DBG_JUSQUAU_CURSEUR, "Exécuter jusqu'à la ligne du curseur")
  OUTIL(haut, "⇢ Placer ici", @DBG_PLACER, "Définir l'instruction suivante : la ligne du curseur (sauter ou rejouer une partie)")
  OUTIL(haut, "⏩", @DBG_CONTINUER, "Continuer jusqu'au prochain point d'arrêt (F9 dans la marge) ou la fin")
  OUTIL(haut, "⇄", @DBG_INVERSER, "Inverser la dernière décision (IF / WHILE) et rejouer depuis elle")
  OUTIL(haut, "■", @DBG_ARRETER, "Arrêter")
  locale l1 = page:ajouter(ui.rangee())
  l1.marge = 2
  l1.espacement = 4
  l1.ancrage = "haut"
  edi.dbg_mode = l1:ajouter(ui.combo({"Symbolique (hors connexion)", "Instrumenté (session Atlas)"}))
  edi.dbg_mode.largeurfixe = 200
  edi.dbg_mode:selectionner(1)
  OUTIL(l1, "Script instrumenté…", @DBG_SCRIPT_INSTRUMENTE, "Voir le script T-SQL instrumenté (procédure temporaire #atlas_… de la session d'Atlas)")
  OUTIL(l1, "⧉ Fenêtre", @DBG_FENETRE, "Débogueur dans une fenêtre indépendante (second écran) ; la refermer le remet ici")
  edi.scn_info = l1:ajouter(ui.etiquette("Chemins : —"))
  locale l2 = page:ajouter(ui.rangee())
  l2.marge = 2
  l2.espacement = 4
  l2.ancrage = "haut"
  edi.scn_info.couleur = "#93C5FD"
  OUTIL(l2, "▶ Scénario", @SCN_DEBOGUER, "Déboguer le scénario choisi : valeurs d'exemple et décisions du chemin imposées")
  OUTIL(l2, "↻", @SCN_CALCULER_EV, "Recalculer les chemins et leur coût")
  edi.scn = l2:ajouter(ui.combo({"Scénarios (du plus coûteux au moins coûteux)…"}))
  edi.scn.poids = 1
  edi.scn.largeurfixe = 300
  edi.scn:selectionner(1)
  edi.scn.surselection = @SCN_CHOIX
  locale s1 = page:ajouter(ui.separateur{vertical = faux, position = 0.45})
  s1.ancrage = "centre"
  edi.dbg_etat = GRILLE(s1, {{"genre", "Genre", 100}, {"nom", "Nom", 130}, {"valeur", "Valeur", 260}, {"type", "Type", 100}, {"ligne", "Ligne", 46, "nombre"}})
  edi.dbg_etat:fixerrupture("genre")
  edi.dbg_etat:fixermodifiable(vrai)
  pour chaque c dans {"genre", "nom", "type", "ligne"}
    edi.dbg_etat:fixermodecolonne(c, "ReadOnly")
  suivant
  edi.dbg_etat:ajouterformat("nom", "contient", "✎", {texte = "#FDE68A", ligneentiere = vrai})
  edi.dbg_etat.surchangement = @DBG_VALEUR_MODIFIEE
  edi.dbg_lignes = {}
  locale ong = s1:ajouter(ui.onglets())
  edi.dbg_onglets = ong
  locale pv = ong:ajouterpage("Volumétrie", "bordure")
  edi.dbg_vol = pv:ajouter(ui.markdown("Démarrez le débogage (▶) : à chaque instruction, Atlas estime les lignes lues, gardées et écrites, " + ;
                                       "la nature des parcours selon les index en place et l'emplacement des conditions."))
  edi.dbg_vol.ancrage = "centre"
  locale pi = ong:ajouterpage("Indications", "bordure")
  locale pib = pi:ajouter(ui.etiquette("Volumes connus des tables rencontrées ; saisir une valeur pour corriger l'estimation (mémorisée dans le projet)."))
  pib.ancrage = "haut"
  pib.couleur = "#9CA3AF"
  edi.dbg_ind = GRILLE(pi, {{"objet", "Table / colonne", 220}, {"connu", "Entrepôt", 90, "nombre"}, {"indique", "Indication", 90}, {"source", "Source", 120}})
  edi.dbg_ind:fixermodifiable(vrai)
  pour chaque c dans {"objet", "connu", "source"}
    edi.dbg_ind:fixermodecolonne(c, "ReadOnly")
  suivant
  edi.dbg_ind.surchangement = @DBG_IND_MODIFIEE
  edi.dbg_ind_lignes = {}
  locale ph = ong:ajouterpage("Historique", "bordure")
  edi.dbg_hist = ph:ajouter(ui.liste())
  edi.dbg_hist.ancrage = "centre"
  edi.dbg_hist.surdoubleclic = @DBG_REVENIR
  edi.dbg_hist_pas = {}
  locale ps = ong:ajouterpage("Sortie", "bordure")
  edi.dbg_sortie = ps:ajouter(ui.liste())
  edi.dbg_sortie.ancrage = "centre"
  locale pp = ong:ajouterpage("Pile", "bordure")
  edi.dbg_pile = pp:ajouter(ui.liste())
  edi.dbg_pile.ancrage = "centre"
  edi.dbg_params = nul
  DBG_ETAT_REPOS()
retourner

&&
&& Démarrage
&&

fonction DBG_VALEURS_DEPART(R, d)
  && paramètres : saisis (grille ou scénario) > dernier appel capturé > valeurs par défaut
  locale valeurs = {}
  locale source = "valeurs par défaut"
  locale caps = {}
  essayer
    caps = RQ(nul, "select parametres from captures where lower(objet) like ? order by quand desc limit 1", {"%" + minuscule(d.nom)})
  capturer e
  finessayer
  si edi.params_force <> nul
    caps = {{parametres = edi.params_force}}
    edi.params_force = nul
  finsi
  si #caps > 0
    essayer
      pour chaque k, v dans dejson(caps[1].parametres)
        valeurs["@" + majuscule(k)] = v
      suivant
      source = "paramètres du dernier appel capturé"
    capturer e
    finessayer
  finsi
  si edi.dbg_params <> nul
    pour chaque k, v dans edi.dbg_params
      essayer
        valeurs[majuscule(k)] = EVAL_SQL(DBG_NOUVEAU(d.ctx), JETONS_TEXTE(nul, v), 1, #JETONS_TEXTE(nul, v))
      capturer e
        valeurs[majuscule(k)] = v
      finessayer
    suivant
    source = "valeurs saisies"
  finsi
retourner {valeurs = valeurs, source = source}

procedure DBG_DEMARRER(ev)
  locale d = DOC_ACTIF()
  si d = nul
    STATUT("Ouvrez d'abord un objet ou un script dans l'éditeur.")
    retourner
  finsi
  si edi.dbg_mode:selection() = 2
    DIN_DEMARRER(d)
    retourner
  finsi
  ANALYSE_EDITEUR()
  locale R = edi.analyse
  locale dbg = DBG_NOUVEAU(d.ctx)
  dbg.ui = vrai
  dbg.iter_max = sisinon(reglages.dbg_iterations = nul, 5, reglages.dbg_iterations)
  locale vd = DBG_VALEURS_DEPART(R, d)
  locale prog = DBG_PROGRAMME(dbg, R, d.nom, d.uid, d.id, d.ctx)
  inserer(dbg.pile, DBG_CADRE_NOUVEAU(dbg, prog, vd.valeurs))
  && scénario choisi : ses décisions sont imposées
  si edi.scn_actif <> nul et edi.scn_force
    pour chaque k, v dans edi.scn_actif.decisions
      si non commencepar(k, "E")
        dbg.decisions[prog + ":" + k] = v
      finsi
    suivant
    dbg.force = vrai
    edi.scn_force = faux
  finsi
  edi.dbg = dbg
  edi.dbg_hist:vider()
  edi.dbg_hist_pas = {}
  edi.dbg_sortie:vider()
  edi.dbg_nsortie = 0
  locale P = dbg.progs[prog].P
  edi.dbg_hist:ajouter("▶ " + d.nom + " — " + #P.etapes + " étapes, " + vd.source + sisinon(dbg.force, ", décisions du scénario " + edi.scn_actif.n, "") + ;
                       sisinon(#P.erreurs > 0, " — " + joindre(P.erreurs, " ; "), ""))
  inserer(edi.dbg_hist_pas, 0)
  VOIR_OUTIL("Débogueur")
  DBG_PASSER_CACHES(dbg)
  DBG_AFFICHER(nul)
retourner

fonction INDEX_ONGLET_EDITEUR(nom)
  locale noms = {"Synoptique", "Arbre", "Analyse", "Dépendances", "Débogueur", "Résultat"}
  pour k = 1 a #noms
    si noms[k] = nom
      retourner k
    finsi
  suivant
retourner 1

procedure DBG_PASSER_CACHES(dbg)
  && étapes techniques (saut de fin de THEN, retour de boucle, NOP) : exécutées sans arrêt
  locale n = 0
  tantque non dbg.fini et n < 100
    locale et = DBG_ETAPE_COURANTE(dbg)
    si et = nul ou non (et.cache = vrai ou et.op = "NOP" ou et.op = "CAPTURE")
      sortir
    finsi
    locale h = DBG_PAS_EXECUTER(dbg, faux)
    h.cache = vrai
    n += 1
  fintantque
retourner

&&
&& Commandes
&&

procedure DBG_PAS(ev)
  DBG_AVANCER(faux)
retourner

procedure DBG_FENETRE(ev)
  locale o = dispo.outils["Débogueur"]
  DEPLACER_OUTIL("Débogueur", sisinon(o.zone = "fenetre", o.defaut, "fenetre"))
retourner

procedure DBG_PAS_DETAILLE(ev)
  DBG_AVANCER(vrai)
retourner

procedure DBG_AVANCER(entrer)
  si edi.dbg = nul
    DBG_DEMARRER(nul)
    retourner
  finsi
  locale dbg = edi.dbg
  si dbg.mode = "instrumente"
    DIN_PAS(dbg)
    retourner
  finsi
  si dbg.fini
    STATUT("Débogage terminé — ▶ pour recommencer, ◀ pour revenir en arrière.")
    retourner
  finsi
  dbg.pause = faux
  locale h = DBG_PAS_EXECUTER(dbg, entrer)
  DBG_PASSER_CACHES(dbg)
  DBG_AFFICHER(h)
retourner

procedure DBG_SORTIR(ev)
  locale dbg = edi.dbg
  si dbg = nul ou dbg.fini
    retourner
  finsi
  locale prof = #dbg.pile
  locale n = 0
  locale h = nul
  tantque non dbg.fini et #dbg.pile >= prof et n < 20000 et non dbg.pause
    h = DBG_PAS_EXECUTER(dbg, faux)
    DBG_HIST_AJOUTER(h)
    n += 1
  fintantque
  DBG_PASSER_CACHES(dbg)
  DBG_AFFICHER(nul)
retourner

fonction DBG_POINT_ARRET(dbg)
  && la prochaine étape est-elle sur un point d'arrêt (du document qui la contient) ?
  locale et = DBG_ETAPE_COURANTE(dbg)
  locale fr = DBG_CADRE(dbg)
  si et = nul ou fr = nul ou fr.uid = nul
    retourner faux
  finsi
  locale pa = nul
  essayer
    si ed:actif() <> fr.uid
      ed:activer(fr.uid)
    finsi
    pa = ed:pointsarret()
  capturer e
  finessayer
  si pa = nul
    retourner faux
  finsi
  pour chaque l dans pa
    si l >= et.l1 et l <= et.l2
      retourner vrai
    finsi
  suivant
retourner faux

procedure DBG_CONTINUER(ev)
  si edi.dbg = nul
    DBG_DEMARRER(nul)
  finsi
  locale dbg = edi.dbg
  si dbg = nul
    retourner
  finsi
  si dbg.mode = "instrumente"
    DIN_CONTINUER(dbg)
    retourner
  finsi
  dbg.pause = faux
  locale n = 0
  tantque non dbg.fini et n < 20000 et non dbg.pause
    locale h = DBG_PAS_EXECUTER(dbg, faux)
    DBG_HIST_AJOUTER(h)
    DBG_PASSER_CACHES(dbg)
    n += 1
    si DBG_POINT_ARRET(dbg)
      edi.dbg_hist:ajouter("● point d'arrêt ligne " + DBG_ETAPE_COURANTE(dbg).l1)
      inserer(edi.dbg_hist_pas, -1)
      sortir
    finsi
  fintantque
  DBG_AFFICHER(nul)
retourner

procedure DBG_JUSQUAU_CURSEUR(ev)
  locale cible = ed:curseur().ligne
  si edi.dbg = nul
    DBG_DEMARRER(nul)
  finsi
  locale dbg = edi.dbg
  si dbg = nul
    retourner
  finsi
  locale uid = ed:actif()
  locale n = 0
  tantque non dbg.fini et n < 20000 et non dbg.pause
    locale fr = DBG_CADRE(dbg)
    locale et = DBG_ETAPE_COURANTE(dbg)
    si n > 0 et fr.uid = uid et et <> nul et et.l1 <= cible et et.l2 >= cible
      sortir
    finsi
    locale h = DBG_PAS_EXECUTER(dbg, faux)
    DBG_HIST_AJOUTER(h)
    DBG_PASSER_CACHES(dbg)
    n += 1
  fintantque
  DBG_AFFICHER(nul)
retourner

procedure DBG_PLACER(ev)
  && définir l'instruction suivante (dans la procédure courante)
  locale dbg = edi.dbg
  si dbg = nul ou dbg.fini
    STATUT("Démarrez le débogage pour placer le curseur d'exécution.")
    retourner
  finsi
  locale fr = DBG_CADRE(dbg)
  si fr.uid <> nul et ed:actif() <> fr.uid
    STATUT("Le curseur doit être dans le document de la procédure en cours (" + fr.nom + ").")
    retourner
  finsi
  locale ligne = ed:curseur().ligne
  locale P = DBG_P(dbg, fr)
  locale avant = fr.pc
  fr.pc = PRG_ETAPE_LIGNE(P, ligne)
  edi.dbg_hist:ajouter("⇢ instruction suivante : ligne " + P.etapes[fr.pc].l1 + " (au lieu de " + P.etapes[avant].l1 + ")")
  inserer(edi.dbg_hist_pas, -1)
  ACTION("debogueur", "Instruction suivante placée ligne " + P.etapes[fr.pc].l1 + " dans " + fr.nom, nul, nul)
  DBG_AFFICHER(nul)
retourner

procedure DBG_ARRIERE(ev)
  locale dbg = edi.dbg
  si dbg = nul ou #dbg.instantanes = 0
    retourner
  finsi
  && revient avant le dernier pas visible (en sautant les étapes techniques)
  tantque #dbg.instantanes > 0
    locale s = retirer(dbg.instantanes)
    locale h = retirer(dbg.historique)
    DBG_RESTAURER(dbg, s)
    dbg.pas -= 1
    si h = nul ou h.cache <> vrai
      sortir
    finsi
  fintantque
  && retire la dernière ligne visible de l'historique
  tantque #edi.dbg_hist_pas > 1
    locale p = retirer(edi.dbg_hist_pas)
    edi.dbg_hist:supprimer(edi.dbg_hist:nombre())
    si p > 0
      sortir
    finsi
  fintantque
  DBG_AFFICHER(nul)
retourner

procedure DBG_REVENIR(ev)
  && double-clic dans l'historique : revenir à l'état d'avant ce pas, puis rejouer
  locale dbg = edi.dbg
  locale i = edi.dbg_hist:selection()
  si dbg = nul ou i = nul ou i < 1 ou i > #edi.dbg_hist_pas
    retourner
  finsi
  locale pas = edi.dbg_hist_pas[i]
  si pas <= 0
    retourner
  finsi
  locale idx = 0
  pour k = 1 a #dbg.historique
    si dbg.historique[k].pas = pas
      idx = k
    finsi
  suivant
  si idx = 0
    retourner
  finsi
  locale h = dbg.historique[idx]
  locale ii = h.instantane - sisinon(dbg.decalage = nul, 0, dbg.decalage)
  si ii < 1 ou ii > #dbg.instantanes
    STATUT("Cet état n'est plus en mémoire (plus de 3 000 pas).")
    retourner
  finsi
  DBG_RESTAURER(dbg, dbg.instantanes[ii])
  && tronque l'historique et les instantanés
  tantque #dbg.instantanes >= ii
    retirer(dbg.instantanes)
  fintantque
  tantque #dbg.historique >= idx
    retirer(dbg.historique)
  fintantque
  dbg.pas = pas - 1
  tantque #edi.dbg_hist_pas >= i
    retirer(edi.dbg_hist_pas)
    edi.dbg_hist:supprimer(edi.dbg_hist:nombre())
  fintantque
  edi.dbg_hist:ajouter("↶ retour avant le pas " + pas + " (modifiez des valeurs puis rejouez)")
  inserer(edi.dbg_hist_pas, -1)
  DBG_AFFICHER(nul)
retourner

procedure DBG_INVERSER(ev)
  && dernière décision IF/WHILE : imposer l'autre branche et rejouer depuis elle
  locale dbg = edi.dbg
  si dbg = nul
    retourner
  finsi
  locale idx = 0
  pour k = #dbg.historique a 1 pas -1
    si dbg.historique[k].decision <> nul
      idx = k
      sortir
    finsi
  suivant
  si idx = 0
    STATUT("Aucune décision IF / WHILE dans l'historique.")
    retourner
  finsi
  locale h = dbg.historique[idx]
  locale ii = h.instantane - sisinon(dbg.decalage = nul, 0, dbg.decalage)
  si ii < 1
    retourner
  finsi
  DBG_RESTAURER(dbg, dbg.instantanes[ii])
  tantque #dbg.instantanes >= ii
    retirer(dbg.instantanes)
  fintantque
  tantque #dbg.historique >= idx
    retirer(dbg.historique)
  fintantque
  dbg.pas = h.pas - 1
  locale fr = DBG_CADRE(dbg)
  locale cle = fr.prog + ":" + fr.pc
  dbg.decisions[cle] = non h.decision
  dbg.force = vrai
  edi.dbg_hist:ajouter("⇄ ligne " + h.l1 + " : branche " + sisinon(h.decision, "FAUX", "VRAI") + " imposée, rejeu")
  inserer(edi.dbg_hist_pas, -1)
  DBG_AVANCER(faux)
retourner

procedure DBG_ARRETER(ev)
  si edi.dbg <> nul
    si edi.dbg.mode = "instrumente"
      DIN_ARRETER(edi.dbg)
    finsi
    edi.dbg_hist:ajouter("■ arrêté au pas " + edi.dbg.pas)
    inserer(edi.dbg_hist_pas, -1)
  finsi
  edi.dbg = nul
  essayer
    ed:lignexecution()
  capturer e
  finessayer
  DBG_ETAT_REPOS()
retourner

&&
&& Ouverture des documents pendant le débogage (procédures appelées, SQL dynamique)
&&

fonction DBG_UI_OUVRIR(id)
  OUVRIR_CODE(id)
  locale d = DOC_ACTIF()
retourner sisinon(d = nul, nul, d.uid)

fonction DBG_UI_OUVRIR_TEXTE(titre, texte_)
  NOUVEAU_SCRIPT(titre, texte_)
  locale d = DOC_ACTIF()
retourner sisinon(d = nul, nul, d.uid)

&&
&& Affichage
&&

procedure DBG_HIST_AJOUTER(h)
  si h = nul ou h.cache = vrai
    retourner
  finsi
  si h.op = "SAUT" et h.note = ""
    retourner
  finsi
  locale indent = repliquer("  ", max(0, h.prof - 1))
  locale t = "#" + h.pas + " " + indent + h.nom + " l." + h.l1 + "  " + COURT(h.texte, 70)
  si h.note <> ""
    t = t + "   ⟶ " + COURT(h.note, 160)
  finsi
  edi.dbg_hist:ajouter(t)
  inserer(edi.dbg_hist_pas, h.pas)
retourner

procedure DBG_AFFICHER(h)
  locale dbg = edi.dbg
  si dbg = nul
    retourner
  finsi
  si h <> nul
    DBG_HIST_AJOUTER(h)
  finsi
  && sortie (PRINT, erreurs, jeux de résultats)
  locale ns = sisinon(edi.dbg_nsortie = nul, 0, edi.dbg_nsortie)
  si #dbg.sortie < ns
    edi.dbg_sortie:vider()
    ns = 0
  finsi
  pour k = ns + 1 a #dbg.sortie
    pour chaque l dans decouper(dbg.sortie[k], car(10))
      edi.dbg_sortie:ajouter(l)
    suivant
  suivant
  edi.dbg_nsortie = #dbg.sortie
  si dbg.fini
    essayer
      ed:lignexecution()
    capturer e
    finessayer
    locale v = dbg.volum
    edi.dbg_hist:ajouter("■ fin — " + dbg.pas + " pas · ≈ " + NB(v.lectures + v.ext_lectures) + " pages lues · " + NB(v.ecrites) + " lignes écrites · ≈ " + ;
                         DUREE_TEXTE((v.ms + v.ext_ms) / 1000) + sisinon(dbg.trancount > 0, " · ⚠ transaction restée ouverte (@@TRANCOUNT = " + dbg.trancount + ")", "") + ;
                         sisinon(dbg.interrompu = nul, "", " · interrompu : " + COURT(dbg.interrompu, 100)))
    inserer(edi.dbg_hist_pas, -1)
    DBG_GRILLE(dbg)
    edi.dbg_vol.valeur = DBG_VOLUMETRIE_MD(dbg, h)
    STATUT("Débogage terminé (" + dbg.pas + " pas).")
    DBG_MARQUES(dbg)
    retourner
  finsi
  locale fr = DBG_CADRE(dbg)
  locale et = DBG_ETAPE_COURANTE(dbg)
  essayer
    si fr.uid <> nul
      si ed:actif() <> fr.uid
        ed:activer(fr.uid)
      finsi
      ed:lignexecution(et.l1)
      ed:aller(et.l1, 1)
    finsi
  capturer e
  finessayer
  DBG_GRILLE(dbg)
  edi.dbg_vol.valeur = DBG_VOLUMETRIE_MD(dbg, h)
  DBG_INDICATIONS(dbg)
  edi.dbg_pile:vider()
  pour k = #dbg.pile a 1 pas -1
    locale f = dbg.pile[k]
    locale P = DBG_P(dbg, f)
    edi.dbg_pile:ajouter(sisinon(k = #dbg.pile, "▶ ", "   ") + f.nom + "  ligne " + P.etapes[min(f.pc, #P.etapes)].l1)
  suivant
  DBG_MARQUES(dbg)
  locale noms = {}
  pour chaque f dans dbg.pile
    inserer(noms, f.nom)
  suivant
  STATUT("Débogueur : pas " + dbg.pas + " · " + joindre(noms, " › ") + " · prochaine instruction ligne " + et.l1 + ;
         " · ≈ " + NB(dbg.volum.lectures + dbg.volum.ext_lectures) + " pages, ≈ " + DUREE_TEXTE((dbg.volum.ms + dbg.volum.ext_ms) / 1000))
retourner

procedure DBG_MARQUES(dbg)
  && marges de l'éditeur : volumes estimés des lignes déjà exécutées
  locale fr = DBG_CADRE(dbg)
  locale uid = sisinon(fr = nul, ed:actif(), fr.uid)
  locale m = {}
  locale vu = {}
  pour k = #dbg.historique a 1 pas -1
    locale h = dbg.historique[k]
    si h.uid = uid et h.est <> nul et vu[chaine(h.l1)] = nul
      vu[chaine(h.l1)] = vrai
      inserer(m, {ligne = h.l1, genre = "info", message = "Exécuté (pas " + h.pas + ") : " + RESUME_ESTIMATION(h.est)})
    finsi
  suivant
  edi.marques_dbg = m
  EDI_MARQUES_APPLIQUER()
retourner

procedure DBG_ETAT_REPOS()
  && hors débogage : les paramètres du document, modifiables avant le départ
  locale g = edi.dbg_etat
  g:vider()
  edi.dbg_lignes = {}
  locale R = edi.analyse
  si R = nul
    retourner
  finsi
  pour chaque p dans R.params
    locale v = sisinon(edi.dbg_params <> nul et edi.dbg_params[majuscule(p.nom)] <> nul, edi.dbg_params[majuscule(p.nom)], sisinon(p.defaut = "", "NULL", p.defaut))
    g:ajouterligne("Paramètres", p.nom, v, p.type, nul)
    inserer(edi.dbg_lignes, {genre = "param_depart", cle = majuscule(p.nom)})
  suivant
retourner

procedure DBG_GRILLE(dbg)
  locale g = edi.dbg_etat
  g:vider()
  edi.dbg_lignes = {}
  locale fr = DBG_CADRE(dbg)
  si fr <> nul
    locale tri = {}
    pour chaque k, v dans fr.vars
      inserer(tri, k)
    suivant
    trier(tri)
    pour chaque genre_ dans {"parametre", "variable", "table"}
      pour chaque k dans tri
        locale v = fr.vars[k]
        si v.genre = genre_
          locale txt = sisinon(v.genre = "table", NB(v.lignes) + " ligne(s) · " + #clefs(sisinon(v.colonnes = nul, {}, v.colonnes)) + " col.", SQL_LITTERAL(v.valeur))
          locale marque = sisinon(v.modifie <> nul et v.modifie = dbg.pas, "✎ ", "")
          g:ajouterligne(sisinon(genre_ = "parametre", "Paramètres", sisinon(genre_ = "table", "Variables table", "Variables")), marque + v.nom, txt, v.type, v.ligne)
          inserer(edi.dbg_lignes, {genre = sisinon(genre_ = "table", "table_var", "var"), cle = k})
        finsi
      suivant
    suivant
  finsi
  locale sys = {{"@@ROWCOUNT", dbg.rowcount}, {"@@ERROR", dbg.err}, {"@@TRANCOUNT", dbg.trancount}, {"@@FETCH_STATUS", dbg.fetch}, ;
                {"@@IDENTITY", dbg.identite}}
  pour chaque s dans sys
    g:ajouterligne("Système", s[1], SQL_LITTERAL(s[2]), "", nul)
    inserer(edi.dbg_lignes, {genre = "sys", cle = s[1]})
  suivant
  si dbg.erreur_cour <> nul
    g:ajouterligne("Système", "ERROR_MESSAGE()", dbg.erreur_cour.message, "n° " + dbg.erreur_cour.numero, dbg.erreur_cour.ligne)
    inserer(edi.dbg_lignes, {genre = "ro", cle = ""})
  finsi
  pour chaque k, o dans dbg.options
    si non commencepar(k, "SAVE_")
      g:ajouterligne("Options", k, TEXTE_VALEUR(o), "", nul)
      inserer(edi.dbg_lignes, {genre = "ro", cle = k})
    finsi
  suivant
  pour chaque k, t dans dbg.temps
    g:ajouterligne("Tables temporaires", t.nom, NB(t.lignes), #clefs(sisinon(t.colonnes = nul, {}, t.colonnes)) + " col. · " + sisinon(t.index = nul, 0, t.index) + " index", t.ligne)
    inserer(edi.dbg_lignes, {genre = "temp", cle = k})
  suivant
  pour chaque k, c dans dbg.curseurs
    g:ajouterligne("Curseurs", c.nom, c.etat + sisinon(c.lignes = nul, "", " · " + c.pos + " / " + NB(c.lignes)), COURT(sisinon(c.options = nul, "", c.options), 30), c.ligne)
    inserer(edi.dbg_lignes, {genre = "ro", cle = k})
  suivant
retourner

fonction DBG_VOLUMETRIE_MD(dbg, h)
  locale md = {}
  locale v = dbg.volum
  inserer(md, "**Depuis le début** : ≈ " + NB(v.lectures) + " pages lues · " + NB(v.lues) + " lignes parcourues · " + NB(v.ecrites) + " lignes écrites · ≈ " + DUREE_TEXTE(v.ms / 1000))
  si v.ext_lectures > 0
    inserer(md, "")
    inserer(md, "**Extrapolé (itérations non simulées)** : + " + NB(v.ext_lectures) + " pages · + " + DUREE_TEXTE(v.ext_ms / 1000))
  finsi
  inserer(md, "")
  si h <> nul
    inserer(md, "#### Pas " + h.pas + " — ligne " + h.l1)
    inserer(md, MDCODE(COURT(h.texte, 200)))
    inserer(md, "")
    si h.note <> ""
      inserer(md, h.note)
      inserer(md, "")
    finsi
    si h.est <> nul
      inserer(md, ESTIMATION_MD(h.est, "Estimation de l'instruction"))
      inserer(md, "")
    finsi
  finsi
  && prochaine instruction : estimation préalable
  si non dbg.fini
    locale et = DBG_ETAPE_COURANTE(dbg)
    locale fr = DBG_CADRE(dbg)
    si et <> nul et et.op = "INSTR" et (et.kw = "SELECT" ou et.kw = "WITH" ou et.kw = "INSERT" ou et.kw = "UPDATE" ou et.kw = "DELETE" ou et.kw = "MERGE")
      locale E = DBG_ESTIMER_INSTR(dbg, fr, et)
      si E <> nul
        inserer(md, "---")
        inserer(md, "#### Prochaine instruction (ligne " + et.l1 + ")")
        inserer(md, "**" + RESUME_ESTIMATION(E) + "**")
        pour chaque a dans E.acces
          inserer(md, "- " + a.source + " : " + a.texte)
        suivant
      finsi
    finsi
  finsi
  && instructions les plus coûteuses
  locale top = {}
  pour chaque x dans dbg.historique
    si x.est <> nul
      inserer(top, x)
    finsi
  suivant
  si #top > 1
    trier(top, @DBG_CMP_COUT)
    inserer(md, "")
    inserer(md, "**Instructions les plus coûteuses**")
    inserer(md, "")
    inserer(md, "| Pas | Ligne | Lignes | Pages | Durée | Instruction |")
    inserer(md, "|---:|---:|---:|---:|---:|---|")
    pour k = 1 a min(8, #top)
      locale x = top[k]
      inserer(md, "| " + x.pas + " | " + x.l1 + " | " + NB(x.est.lignes) + " | " + NB(x.est.lectures) + " | " + DUREE_TEXTE(DUREE_ESTIMEE(x.est) / 1000) + " | " + MDCELL(COURT(x.texte, 60)) + " |")
    suivant
  finsi
retourner joindre(md, car(10))

fonction DBG_CMP_COUT(a, b)
retourner DUREE_ESTIMEE(a.est) > DUREE_ESTIMEE(b.est)

procedure DBG_INDICATIONS(dbg)
  locale g = edi.dbg_ind
  g:vider()
  edi.dbg_ind_lignes = {}
  pour chaque k, t dans dbg.tables
    locale st = STATS_TABLE(t.nom, dbg.ctx)
    locale ind = INDICATION_TABLE(t.nom)
    g:ajouterligne(t.nom, sisinon(st.id = nul, nul, RV(nul, "select lignes from objets where id = ?", {st.id})), ;
                   sisinon(ind = nul, "", NB(ind.lignes)), sisinon(ind <> nul, "indication", sisinon(st.id = nul, "inconnue", "entrepôt")))
    inserer(edi.dbg_ind_lignes, {genre = "table", table = t.nom})
    pour chaque c, x dans t.colonnes
      locale ci = st.colonnes[c]
      si ci <> nul
        locale ic = INDICATION_COLONNE(t.nom, c)
        g:ajouterligne("   " + DERNIER(t.nom) + "." + ci.nom + " (distincts)", ci.distincts, ;
                       sisinon(ic = nul ou ic.DISTINCTS = nul, "", NB(ic.DISTINCTS)), ;
                       sisinon(ic <> nul, "indication", sisinon(ci.entropie <> nul, "entropie " + arrondi(ci.entropie, 2), sisinon(ci.distincts = nul, "à saisir", "profilage"))))
        inserer(edi.dbg_ind_lignes, {genre = "colonne", table = t.nom, colonne = ci.nom})
      finsi
    suivant
  suivant
retourner

&&
&& Modifications par l'utilisateur
&&

procedure DBG_VALEUR_MODIFIEE(ev)
  locale i = ev.index
  si i = nul ou i < 1 ou i > #edi.dbg_lignes
    retourner
  finsi
  locale l = edi.dbg_lignes[i]
  locale texte = rogner(ev.texte)
  locale dbg = edi.dbg
  si l.genre = "param_depart"
    si edi.dbg_params = nul
      edi.dbg_params = {}
    finsi
    edi.dbg_params[l.cle] = texte
    STATUT("Valeur de départ de " + l.cle + " : " + texte)
    retourner
  finsi
  si dbg = nul
    retourner
  finsi
  si l.genre = "din_var"
    && mode instrumenté : la valeur est appliquée par la procédure avant l'instruction suivante
    DIN_MODIFIER(dbg, l.cle, sisinon(majuscule(texte) = "NULL", nul, texte))
    edi.dbg_hist:ajouter("✎ " + l.cle + " = " + texte + " (appliquée sur le serveur au prochain pas)")
    inserer(edi.dbg_hist_pas, -1)
    retourner
  finsi
  locale fr = DBG_CADRE(dbg)
  locale v = nul
  si majuscule(texte) <> "NULL"
    essayer
      v = EV_TEXTE(dbg, texte)
    capturer e
      v = texte
    finessayer
  finsi
  faire cas
  cas l.genre = "var"
    locale var = fr.vars[l.cle]
    locale avant = var.valeur
    essayer
      var.valeur = CONVERTIR(v, var.type)
    capturer e
      STATUT("Valeur refusée : " + COURT(e, 120))
      DBG_GRILLE(dbg)
      retourner
    finessayer
    var.modifie = dbg.pas
    edi.dbg_hist:ajouter("✎ " + var.nom + " = " + SQL_LITTERAL(var.valeur) + " (était " + SQL_LITTERAL(avant) + ")")
    inserer(edi.dbg_hist_pas, -1)
    ACTION("debogueur", "Valeur modifiée : " + var.nom + " = " + SQL_LITTERAL(var.valeur), json({valeur = avant}), json({valeur = var.valeur}))
  cas l.genre = "temp" ou l.genre = "table_var"
    locale t = sisinon(l.genre = "temp", dbg.temps[l.cle], fr.vars[l.cle])
    t.lignes = sisinon(type(v) = "nombre", v, nombre(remplacertexte(remplacertexte(texte, " ", ""), " ", "")))
    edi.dbg_hist:ajouter("✎ " + t.nom + " : " + NB(t.lignes) + " ligne(s) supposée(s)")
    inserer(edi.dbg_hist_pas, -1)
  cas l.genre = "sys"
    faire cas
    cas l.cle = "@@ROWCOUNT"
      dbg.rowcount = v
    cas l.cle = "@@ERROR"
      dbg.err = v
    cas l.cle = "@@TRANCOUNT"
      dbg.trancount = v
    cas l.cle = "@@FETCH_STATUS"
      dbg.fetch = v
    cas l.cle = "@@IDENTITY"
      dbg.identite = v
    fincas
    edi.dbg_hist:ajouter("✎ " + l.cle + " = " + SQL_LITTERAL(v))
    inserer(edi.dbg_hist_pas, -1)
  fincas
  DBG_GRILLE(dbg)
retourner

procedure DBG_IND_MODIFIEE(ev)
  && indication saisie : mémorisée dans l'entrepôt, réutilisée par toutes les estimations
  locale i = ev.index
  si i = nul ou i < 1 ou i > #edi.dbg_ind_lignes
    retourner
  finsi
  locale l = edi.dbg_ind_lignes[i]
  locale t = remplacertexte(remplacertexte(remplacertexte(rogner(ev.texte), " ", ""), " ", ""), " ", "")
  locale v = sisinon(t = "", nul, nombre(t))
  si l.genre = "table"
    ENREGISTRER_INDICATION(CLE_IND_TABLE(l.table), "lignes", v, "débogueur")
  sinon
    ENREGISTRER_INDICATION(CLE_IND_COLONNE(l.table, l.colonne), "distincts", v, "débogueur")
  finsi
  STATUT("Indication enregistrée — les estimations suivantes en tiennent compte.")
  si edi.dbg <> nul
    edi.dbg_vol.valeur = DBG_VOLUMETRIE_MD(edi.dbg, nul)
  finsi
retourner

&&
&& Scénarios
&&

procedure SCN_CALCULER_EV(ev)
  SCN_CALCULER()
retourner

procedure SCN_CALCULER
  locale R = edi.analyse
  locale d = DOC_ACTIF()
  si R = nul ou d = nul
    retourner
  finsi
  locale t0 = systeme.horloge()
  locale S = nul
  essayer
    S = SCENARIOS(R, d.ctx)
  capturer e
    edi.scn_info.libelle = "Chemins : erreur"
    TRACE("avertissement", "Scénarios : " + COURT(e, 200))
    retourner
  finessayer
  edi.scenarios = S
  edi.scn_version = edi.version
  edi.scn:vider()
  edi.scn:ajouter("Scénarios : " + #S.scenarios + sisinon(S.tronque, "+", "") + " chemin(s) — choisir pour surligner le chemin…")
  pour chaque sc dans S.scenarios
    edi.scn:ajouter(SCN_LIBELLE(sc))
  suivant
  edi.scn:selectionner(1)
  edi.scn_info.libelle = "Complexité " + R.complexite + " · " + #S.scenarios + sisinon(S.tronque, "+", "") + " chemin(s) · " + arrondi((systeme.horloge() - t0) * 1000) + " ms"
  edi.scn_actif = nul
retourner

procedure SCN_CHOIX(ev)
  locale i = edi.scn:selection()
  si edi.scenarios = nul ou i = nul ou i <= 1
    edi.scn_actif = nul
    essayer
      ed:surlignes({})
    capturer e
    finessayer
    retourner
  finsi
  locale sc = edi.scenarios.scenarios[i - 1]
  edi.scn_actif = sc
  && surlignage du chemin : du rouge (le plus coûteux) au vert
  locale coul = sisinon(sc.indice >= 66, "#4C1D24", sisinon(sc.indice >= 33, "#4A3A14", "#14382A"))
  essayer
    ed:surlignes(sc.lignes, coul)
  capturer e
  finessayer
  locale md = {"#### Scénario " + sc.n + " — indice " + sc.indice + " / 100", "", ;
               "≈ **" + sisinon(sc.ms < 1, "< 1 ms", DUREE_TEXTE(sc.ms / 1000)) + "** · " + NB(sc.lectures) + " pages lues · " + #sc.lignes + " lignes de code parcourues", ""}
  si #sc.resume > 0
    inserer(md, "**Décisions**")
    pour chaque x dans sc.resume
      inserer(md, "- " + x)
    suivant
    inserer(md, "")
  finsi
  si #clefs(sc.valeurs) > 0
    inserer(md, "**Exemple de valeurs menant à ce chemin**")
    pour chaque k, v dans sc.valeurs
      inserer(md, "- " + MDCODE(k + " = " + v))
    suivant
    inserer(md, "")
  finsi
  && instructions les plus coûteuses du chemin
  locale P = edi.scenarios.P
  locale l = {}
  pour chaque pc dans sc.etapes
    locale et = P.etapes[pc]
    si et.cout <> nul et et.cout.ms > 0
      inserer(l, et)
    finsi
  suivant
  trier(l, @SCN_CMP_ETAPE)
  si #l > 0
    inserer(md, "**Instructions les plus coûteuses du chemin**")
    pour k = 1 a min(6, #l)
      inserer(md, "- l." + l[k].l1 + " · " + sisinon(l[k].resume_est = nul, NB(l[k].cout.lectures) + " pages", l[k].resume_est) + " — " + MDCODE(COURT(l[k].texte, 70)))
    suivant
  finsi
  edi.dbg_vol.valeur = joindre(md, car(10))
  edi.dbg_onglets.valeur = 1
retourner

fonction SCN_CMP_ETAPE(a, b)
retourner a.cout.ms > b.cout.ms

procedure SCN_DEBOGUER(ev)
  si edi.scn_actif = nul
    STATUT("Choisissez d'abord un scénario dans la liste.")
    retourner
  finsi
  edi.dbg_params = {}
  pour chaque k, v dans edi.scn_actif.valeurs
    edi.dbg_params[k] = v
  suivant
  edi.scn_force = vrai
  edi.dbg = nul
  DBG_DEMARRER(nul)
retourner
