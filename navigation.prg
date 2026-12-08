&& CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
&& Atlas SQL : choix de la page du panneau de gauche et de la vue centrale.
&&
&& Les en-têtes d'onglets de ces trois zones (Objets, Chercher, Favoris… ; Accueil, Carte,
&& Dépendances… ; Synoptique, Arbre, Analyse… à droite du code) sont remplacés par une barre : ◀ liste déroulante ▶. La liste suit les
&& outils présents dans la zone (y compris ceux qu'on y déplace) ; ◀ et ▶ passent à la page
&& précédente ou suivante, de façon cyclique. Les en-têtes sont masqués par la propriété
&& « entetes » des onglets (runtime récent) ; avec un runtime plus ancien ils restent
&& visibles et la barre fonctionne aussi.

procedure NAV_INIT
  globale nav
  nav = {silence = faux, zones = {}}
retourner

procedure NAV_CREER(parent, zone)
  && barre ◀ [liste] ▶ en haut du conteneur de la zone
  locale r = parent:ajouter(ui.rangee())
  r.ancrage = "haut"
  r.marge = 2
  locale n = {zone = zone, cle = nul}
  si zone = "gauche"
    OUTIL(r, "◀", @NAV_G_PREC, "Page précédente du panneau")
    n.combo = r:ajouter(ui.combo({""}))
    n.combo.surselection = @NAV_G_CHOIX
    n.combo.poids = 1
    OUTIL(r, "▶", @NAV_G_SUIV, "Page suivante du panneau")
  sinonsi zone = "editeur"
    OUTIL(r, "◀", @NAV_E_PREC, "Onglet précédent")
    n.combo = r:ajouter(ui.combo({""}))
    n.combo.surselection = @NAV_E_CHOIX
    n.combo.largeurfixe = 200
    OUTIL(r, "▶", @NAV_E_SUIV, "Onglet suivant")
    n.info = r:ajouter(ui.etiquette(""))
    n.info.poids = 1
    n.info.couleur = "#6B7280"
  sinon
    OUTIL(r, "◀", @NAV_C_PREC, "Vue précédente")
    n.combo = r:ajouter(ui.combo({""}))
    n.combo.surselection = @NAV_C_CHOIX
    n.combo.largeurfixe = 240
    OUTIL(r, "▶", @NAV_C_SUIV, "Vue suivante")
    n.info = r:ajouter(ui.etiquette(""))
    n.info.poids = 1
    n.info.couleur = "#6B7280"
  finsi
  n.combo.infobulle = "Page affichée"
  nav.zones[zone] = n
retourner

procedure NAV_SANS_ENTETES(onglets)
  && runtime récent : la page active occupe tout le contrôle
  essayer
    onglets.entetes = faux
  capturer e
  finessayer
retourner

fonction NAV_LIBELLE(nom)
  && titre court des vues centrales (Carte, Types, Refacto…), sinon le nom de l'outil
  si nom = "Dépendances (code)"
    retourner "Dépendances"
  finsi
  locale noms = NOMS_VUES()
  locale titres = TITRES_VUES()
  pour k = 1 a #noms
    si noms[k] = nom
      retourner titres[k]
    finsi
  suivant
retourner nom

procedure NAV_SYNC(zone)
  && liste = outils de la zone, sélection = page affichée
  si nav = nul
    retourner
  finsi
  locale n = nav.zones[zone]
  si n = nul
    retourner
  finsi
  locale l = dispo.listes[zone]
  locale cle = joindre(l, "|")
  nav.silence = vrai
  essayer
    si cle <> n.cle
      n.combo:vider()
      pour chaque nom dans l
        n.combo:ajouter(NAV_LIBELLE(nom))
      suivant
      n.cle = cle
    finsi
    locale i = nombre(ZONE_CTRL(zone).valeur)
    si i <> nul et i >= 1 et i <= #l
      n.combo:selectionner(i)
      si n.info <> nul
        n.info.libelle = i + " / " + #l
      finsi
    finsi
  capturer e
  finessayer
  nav.silence = faux
retourner

procedure NAV_SYNC_TOUT
  NAV_SYNC("gauche")
  NAV_SYNC("centre")
  NAV_SYNC("editeur")
retourner

procedure NAV_CHOIX(zone)
  si nav.silence
    retourner
  finsi
  locale i = nav.zones[zone].combo:selection()
  locale l = dispo.listes[zone]
  si i = nul ou i < 1 ou i > #l
    retourner
  finsi
  VOIR_OUTIL(l[i])
retourner

procedure NAV_PAS(zone, pas)
  && page précédente / suivante, de façon cyclique
  locale l = dispo.listes[zone]
  si #l = 0
    retourner
  finsi
  locale i = nombre(ZONE_CTRL(zone).valeur)
  si i = nul
    i = 1
  finsi
  i += pas
  si i < 1
    i = #l
  finsi
  si i > #l
    i = 1
  finsi
  VOIR_OUTIL(l[i])
retourner

procedure NAV_G_CHOIX(ev)
  NAV_CHOIX("gauche")
retourner

procedure NAV_C_CHOIX(ev)
  NAV_CHOIX("centre")
retourner

procedure NAV_G_PREC(ev)
  NAV_PAS("gauche", -1)
retourner

procedure NAV_G_SUIV(ev)
  NAV_PAS("gauche", 1)
retourner

procedure NAV_C_PREC(ev)
  NAV_PAS("centre", -1)
retourner

procedure NAV_C_SUIV(ev)
  NAV_PAS("centre", 1)
retourner

procedure NAV_E_CHOIX(ev)
  NAV_CHOIX("editeur")
retourner

procedure NAV_E_PREC(ev)
  NAV_PAS("editeur", -1)
retourner

procedure NAV_E_SUIV(ev)
  NAV_PAS("editeur", 1)
retourner
