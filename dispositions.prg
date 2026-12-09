&& CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
&& Atlas SQL : disposition de l'espace de travail (outils déplaçables, fenêtres indépendantes,
&& dispositions nommées).
&&
&& Chaque outil (vue centrale, page du panneau de gauche, du panneau du bas, onglet de
&& l'éditeur) est une page qu'on peut placer dans l'une des zones — gauche, centre, droite,
&& bas, éditeur (à droite du code) — ou dans sa propre fenêtre (second écran). La disposition
&& (zone de chaque outil, outil affiché par zone, positions des séparateurs, panneau masqué,
&& outils en fenêtre) est mémorisée à la fermeture et restaurée au démarrage ; on peut en
&& enregistrer plusieurs sous un nom (Développeur SQL, DBA, Débogage…) et les rappeler.

fonction ZONES_NOMS()
retourner {"gauche", "centre", "droite", "bas", "editeur"}

fonction LIBELLE_ZONE(z)
  faire cas
  cas z = "gauche"
    retourner "panneau de gauche"
  cas z = "centre"
    retourner "zone centrale"
  cas z = "droite"
    retourner "panneau de droite"
  cas z = "bas"
    retourner "panneau du bas"
  cas z = "editeur"
    retourner "à droite du code (éditeur)"
  fincas
retourner "fenêtre indépendante"

procedure DISPO_INIT
  globale dispo
  dispo = {outils = {}, listes = {}, fenetres = {}, dernier = nul, ordre = {}}
  NAV_INIT()
  pour chaque z dans ZONES_NOMS()
    dispo.listes[z] = {}
  suivant
retourner

fonction ZONE_CTRL(z)
  faire cas
  cas z = "gauche"
    retourner gauche
  cas z = "centre"
    retourner vues
  cas z = "droite"
    retourner droite
  cas z = "bas"
    retourner bas
  cas z = "editeur"
    retourner edi.onglets
  fincas
retourner nul

procedure OUTIL_ENREGISTRER(nom, page, zone)
  && déclaration d'un outil, dans l'ordre de création de sa zone
  dispo.outils[nom] = {nom = nom, page = page, zone = zone, defaut = zone}
  inserer(dispo.listes[zone], nom)
  inserer(dispo.ordre, nom)
retourner

fonction INDEX_DANS_ZONE(nom)
  locale o = dispo.outils[nom]
  si o = nul ou o.zone = "fenetre"
    retourner 0
  finsi
  locale l = dispo.listes[o.zone]
  pour k = 1 a #l
    si l[k] = nom
      retourner k
    finsi
  suivant
retourner 0

fonction OUTIL_ACTIF(zone)
  locale c = ZONE_CTRL(zone)
  si c = nul
    retourner nul
  finsi
  locale i = nombre(c.valeur)
  locale l = dispo.listes[zone]
  si i = nul ou i < 1 ou i > #l
    retourner nul
  finsi
retourner l[i]

fonction OUTIL_VISIBLE(nom)
  locale o = dispo.outils[nom]
  si o = nul
    retourner faux
  finsi
  si o.zone = "fenetre"
    retourner vrai
  finsi
retourner OUTIL_ACTIF(o.zone) = nom

procedure VOIR_OUTIL(nom)
  && affiche un outil là où il se trouve (onglet sélectionné ou fenêtre au premier plan)
  locale o = dispo.outils[nom]
  si o = nul
    retourner
  finsi
  si o.zone = "fenetre"
    locale f = dispo.fenetres[nom]
    si f <> nul
      essayer
        f:premierplan()
      capturer e
      finessayer
    finsi
  sinon
    si o.zone = "gauche" et non panneau_affiche et fenpanneau = nul
      AFFICHER_PANNEAU(vrai)
      ETAT_PANNEAU()
    finsi
    ZONE_CTRL(o.zone).valeur = INDEX_DANS_ZONE(nom)
  finsi
  dispo.dernier = nom
  NAV_SYNC(o.zone)
  si o.defaut = "centre" ou o.zone = "centre"
    VUE_ACTIVEE_NOM(nom)
  finsi
retourner

procedure DEPLACER_OUTIL(nom, zone)
  locale o = dispo.outils[nom]
  si o = nul ou o.zone = zone
    retourner
  finsi
  locale avant = o.zone
  && retrait de l'ancienne zone
  si avant = "fenetre"
    locale f = dispo.fenetres[nom]
    dispo.fenetres[nom] = nul
    o.zone = "transit"
    si f <> nul
      essayer
        f:fermer()
      capturer e
      finessayer
    finsi
  sinon
    locale l = dispo.listes[avant]
    locale n = {}
    pour chaque x dans l
      si x <> nom
        inserer(n, x)
      finsi
    suivant
    dispo.listes[avant] = n
  finsi
  && arrivée
  si zone = "fenetre"
    locale f = ui.fenetre{titre = "Atlas SQL — " + nom, largeur = 900, hauteur = 700, disposition = "bordure", sombre = reglages.sombre, densite = "compacte"}
    f.marge = 0
    f.surfermeture = @OUTIL_FENETRE_FERMEE
    f.surtouchebas = @TOUCHE
    f:ajouter(o.page)
    o.page.ancrage = "centre"
    dispo.fenetres[nom] = f
    o.zone = "fenetre"
  sinon
    ZONE_CTRL(zone):ajouter(o.page)
    inserer(dispo.listes[zone], nom)
    o.zone = zone
    ZONE_CTRL(zone).valeur = #dispo.listes[zone]
  finsi
  ZONE_DROITE_MAJ()
  NAV_SYNC_TOUT()
  si dispo.silence <> vrai
    STATUT(nom + " → " + LIBELLE_ZONE(zone))
  finsi
retourner

procedure OUTIL_FENETRE_FERMEE(ev)
  && fenêtre d'un outil fermée par sa case : l'outil revient à sa zone d'origine
  pour chaque nom, f dans dispo.fenetres
    si f <> nul et ev.id = f
      locale o = dispo.outils[nom]
      dispo.fenetres[nom] = nul
      o.zone = "transit"
      ZONE_CTRL(o.defaut):ajouter(o.page)
      inserer(dispo.listes[o.defaut], nom)
      o.zone = o.defaut
      ZONE_DROITE_MAJ()
      NAV_SYNC_TOUT()
      retourner
    finsi
  suivant
  && événement sans source identifiable : on rapatrie toutes les fenêtres fermées
retourner

procedure ZONE_DROITE_MAJ
  && le panneau de droite n'apparaît que s'il contient au moins un outil
  globale zone_centre
  locale avec = #dispo.listes["droite"] > 0
  locale parent = sisinon(panneau_affiche, sepg, centre)
  si avec et zone_centre <> sepd
    sepd:ajouter(cvues)
    sepd:ajouter(droite)
    parent:ajouter(sepd)
    sepd.visible = vrai
    zone_centre = sepd
  sinonsi non avec et zone_centre <> cvues
    parent:ajouter(cvues)
    sepd.visible = faux
    zone_centre = cvues
  finsi
retourner

&&
&& État, application, mémorisation
&&

fonction DISPOSITION_ETAT()
  locale zones_ = {}
  pour chaque nom dans dispo.ordre
    zones_[nom] = dispo.outils[nom].zone
  suivant
  locale ordres = {}
  pour chaque z dans ZONES_NOMS()
    ordres[z] = dispo.listes[z]
  suivant
  locale actifs = {}
  pour chaque z dans ZONES_NOMS()
    actifs[z] = OUTIL_ACTIF(z)
  suivant
retourner {zones = zones_, ordres = ordres, actifs = actifs, sep_gauche = nombre(sepg.valeur), sep_bas = nombre(sepbas.valeur), ;
           sep_droite = nombre(sepd.valeur), sep_editeur = sisinon(edi.sep = nul, 0.56, nombre(edi.sep.valeur)), ;
           panneau = panneau_affiche, panneau_fenetre = fenpanneau <> nul}

procedure DISPOSITION_APPLIQUER(x)
  si x = nul
    retourner
  finsi
  && zones : d'abord ramener les fenêtres, puis placer chaque outil
  pour chaque nom, f dans dispo.fenetres
    si f <> nul
      DEPLACER_OUTIL(nom, dispo.outils[nom].defaut)
    finsi
  suivant
  dispo.silence = vrai
  si x.ordres <> nul
    pour chaque z dans ZONES_NOMS()
      pour chaque nom dans sisinon(ZGET(x.ordres, z) = nul, {}, ZGET(x.ordres, z))
        si dispo.outils[nom] <> nul et dispo.outils[nom].zone <> z
          DEPLACER_OUTIL(nom, z)
        finsi
      suivant
    suivant
  finsi
  si x.zones <> nul
    pour chaque nom, z dans x.zones
      si dispo.outils[nom] <> nul et z = "fenetre"
        DEPLACER_OUTIL(nom, "fenetre")
      finsi
    suivant
  finsi
  essayer
    si x.sep_gauche <> nul
      sepg.valeur = x.sep_gauche
    finsi
    si x.sep_bas <> nul
      sepbas.valeur = x.sep_bas
    finsi
    si x.sep_droite <> nul
      sepd.valeur = x.sep_droite
    finsi
    si x.sep_editeur <> nul et edi.sep <> nul
      edi.sep.valeur = x.sep_editeur
    finsi
  capturer e
  finessayer
  si x.panneau <> nul
    AFFICHER_PANNEAU(x.panneau = vrai)
    ETAT_PANNEAU()
  finsi
  si x.actifs <> nul
    pour chaque z, nom dans x.actifs
      si nom <> nul et dispo.outils[nom] <> nul et dispo.outils[nom].zone = minuscule(z)
        ZONE_CTRL(minuscule(z)).valeur = INDEX_DANS_ZONE(nom)
      finsi
    suivant
  finsi
  dispo.silence = faux
  ZONE_DROITE_MAJ()
  NAV_SYNC_TOUT()
retourner

procedure DISPOSITION_MEMORISER
  && à la fermeture : la disposition courante devient celle du prochain démarrage
  essayer
    reglages.disposition = DISPOSITION_ETAT()
  capturer e
  finessayer
retourner

procedure DISPOSITION_ENREGISTRER
  locale nom = ui.demander("Nom de la disposition (ex. Développeur SQL, DBA, Débogage) :", sisinon(reglages.espace = nul, "Ma disposition", reglages.espace))
  si nom = nul ou rogner(nom) = ""
    retourner
  finsi
  locale e = {disposition = DISPOSITION_ETAT(), vue = OUTIL_ACTIF("centre"), objet = sisinon(courant = nul, nul, courant.cle), ;
              agents = reglages.agents, parserveur = reglages.parserveur, sombre = reglages.sombre}
  locale avant = RV(nul, "select contenu from espaces where nom = ?", {nom})
  RQ(nul, "delete from espaces where nom = ?", {nom})
  RQ(nul, "insert into espaces values (?, ?, now())", {nom, json(e)})
  reglages.espace = nom
  ECRIRE_REGLAGES()
  ACTION("disposition", "Disposition « " + nom + " » enregistrée", sisinon(avant = nul, nul, json(dejson(avant).disposition)), json(e.disposition))
  STATUT("Disposition « " + nom + " » enregistrée.")
retourner

procedure DISPOSITION_RAPPELER(nom)
  locale r = RQ(nul, "select contenu from espaces where nom = ?", {nom})
  si #r = 0
    retourner
  finsi
  locale e = dejson(r[1].contenu)
  locale avant = DISPOSITION_ETAT()
  si e.disposition <> nul
    DISPOSITION_APPLIQUER(e.disposition)
  sinonsi e.vue <> nul et type(e.vue) = "nombre"
    && ancien format (index de vue)
    VOIR_OUTIL(NOMS_VUES()[e.vue])
  finsi
  si e.objet <> nul
    locale id = RV(nul, "select id from objets where cle = ?", {e.objet})
    si id <> nul
      ALLER_OBJET(id, "espace")
    finsi
  finsi
  si e.vue <> nul et type(e.vue) = "chaine"
    VOIR_OUTIL(e.vue)
  finsi
  reglages.espace = nom
  ECRIRE_REGLAGES()
  ACTION("disposition", "Disposition « " + nom + " » rappelée", json(avant), json(e.disposition))
  STATUT("Disposition « " + nom + " » rappelée.")
retourner

&&
&& Dispositions prédéfinies
&&

fonction DISPOSITION_TYPE(genre)
  && tables construites clé par clé : les noms d'outils gardent leur casse exacte
  locale x = {zones = {}, ordres = {}, actifs = {}, panneau = vrai}
  faire cas
  cas genre = "dev"
    x.ordres["droite"] = {"Bibliothèque"}
    x.actifs["centre"] = "Code SQL"
    x.actifs["bas"] = "Activité"
    x.sep_gauche = 0.18
    x.sep_droite = 0.74
    x.sep_bas = 0.76
  cas genre = "dba"
    x.ordres["droite"] = {"Propriétés"}
    x.actifs["centre"] = "Administration"
    x.actifs["bas"] = "Activité"
    x.sep_gauche = 0.18
    x.sep_droite = 0.72
    x.sep_bas = 0.64
  cas genre = "debogage"
    x.zones["Débogueur"] = "fenetre"
    x.actifs["centre"] = "Code SQL"
    x.sep_gauche = 0.14
    x.sep_bas = 0.82
  cas genre = "carto"
    x.ordres["droite"] = {"Propriétés"}
    x.actifs["centre"] = "Cartographie"
    x.sep_gauche = 0.16
    x.sep_droite = 0.78
    x.sep_bas = 0.80
  autrement
    retourner nul
  fincas
retourner x

fonction ZGET(t, z)
  && clé de zone : exacte (minuscules) ou normalisée (majuscules), selon l'origine de la table
  si t = nul
    retourner nul
  finsi
  locale v = t[z]
  si v = nul
    v = t[majuscule(z)]
  finsi
retourner v

procedure DISPOSITION_DEFAUT
  && tout revient à sa zone d'origine
  pour chaque nom dans dispo.ordre
    locale o = dispo.outils[nom]
    si o.zone <> o.defaut
      DEPLACER_OUTIL(nom, o.defaut)
    finsi
  suivant
  AFFICHER_PANNEAU(vrai)
  ETAT_PANNEAU()
  sepg.valeur = 0.22
  sepbas.valeur = 0.70
  ZONE_DROITE_MAJ()
retourner

procedure DISPOSITION_PREDEFINIE(genre)
  DISPOSITION_DEFAUT()
  locale x = DISPOSITION_TYPE(genre)
  && les listes ne contiennent que les outils déplacés (les autres restent à leur place)
  si x.ordres <> nul
    pour chaque z, l dans x.ordres
      pour chaque nom dans l
        si dispo.outils[nom] <> nul
          DEPLACER_OUTIL(nom, minuscule(z))
        finsi
      suivant
    suivant
  finsi
  pour chaque nom, z dans x.zones
    si dispo.outils[nom] <> nul
      DEPLACER_OUTIL(nom, z)
    finsi
  suivant
  essayer
    sepg.valeur = x.sep_gauche
    sepbas.valeur = x.sep_bas
    si x.sep_droite <> nul
      sepd.valeur = x.sep_droite
    finsi
  capturer e
  finessayer
  pour chaque z, nom dans x.actifs
    si dispo.outils[nom] <> nul
      VOIR_OUTIL(nom)
    finsi
  suivant
retourner

&&
&& Boîte « Outils et disposition »
&&

procedure DISPOSITION_DIALOGUE
  globale dspdlg, dspctl
  si dspdlg <> nul
    dspdlg:premierplan()
    retourner
  finsi
  dspctl = {noms = {}, boutons = {}}
  dspdlg = ui.fenetre{titre = "Outils et disposition", largeur = 760, hauteur = 620, disposition = "bordure", sombre = reglages.sombre, densite = "compacte", ;
                      parent = fen}
  dspdlg.surfermeture = @DSP_FERMER
  locale aide = dspdlg:ajouter(ui.etiquette("Choisissez un outil puis sa place. Les dispositions enregistrées se rappellent depuis le menu Fenêtres ou la liste ci-dessous."))
  aide.ancrage = "haut"
  locale sep = dspdlg:ajouter(ui.separateur{vertical = vrai, position = 0.55})
  sep.ancrage = "centre"
  dspctl.grille = GRILLE(sep, {{"outil", "Outil", 200}, {"zone", "Place", 200}})
  locale droite_ = sep:ajouter(ui.conteneur("vertical"))
  pour chaque z dans {"gauche", "centre", "droite", "bas", "editeur", "fenetre"}
    locale b = droite_:ajouter(ui.bouton("→ " + LIBELLE_ZONE(z)))
    b.surclic = @DSP_PLACER
    dspctl.boutons[z] = b
  suivant
  droite_:ajouter(ui.etiquette(""))
  droite_:ajouter(ui.etiquette("Dispositions enregistrées"))
  dspctl.liste = droite_:ajouter(ui.liste())
  dspctl.liste.hauteurfixe = 160
  dspctl.liste.surdoubleclic = @DSP_RAPPELER
  locale b2 = droite_:ajouter(ui.bouton("Rappeler la disposition"))
  b2.surclic = @DSP_RAPPELER
  locale b3 = droite_:ajouter(ui.bouton("Enregistrer la disposition actuelle…"))
  b3.surclic = @DSP_ENREGISTRER
  locale b4 = droite_:ajouter(ui.bouton("Disposition par défaut"))
  b4.surclic = @DSP_DEFAUT
  DSP_REMPLIR()
retourner

procedure DSP_REMPLIR
  dspctl.grille:vider()
  dspctl.noms = {}
  pour chaque nom dans dispo.ordre
    dspctl.grille:ajouterligne(nom, LIBELLE_ZONE(dispo.outils[nom].zone))
    inserer(dspctl.noms, nom)
  suivant
  dspctl.liste:vider()
  pour chaque r dans RQ(nul, "select nom from espaces order by modifie desc", nul)
    dspctl.liste:ajouter(r.nom)
  suivant
retourner

procedure DSP_PLACER(ev)
  locale i = dspctl.grille:selection()
  si i = nul ou i < 1 ou i > #dspctl.noms
    retourner
  finsi
  locale z = nul
  pour chaque zz, b dans dspctl.boutons
    si ev.id = b
      z = minuscule(zz)
    finsi
  suivant
  si z = nul
    retourner
  finsi
  locale avant = DISPOSITION_ETAT()
  DEPLACER_OUTIL(dspctl.noms[i], z)
  ACTION("disposition", dspctl.noms[i] + " → " + LIBELLE_ZONE(z), json(avant), json(DISPOSITION_ETAT()))
  DSP_REMPLIR()
  dspctl.grille:selectionner(i)
retourner

procedure DSP_RAPPELER(ev)
  locale i = dspctl.liste:selection()
  si i = nul ou i < 1
    retourner
  finsi
  DISPOSITION_RAPPELER(dspctl.liste:element(i))
  DSP_REMPLIR()
retourner

procedure DSP_ENREGISTRER(ev)
  DISPOSITION_ENREGISTRER()
  DSP_REMPLIR()
retourner

procedure DSP_DEFAUT(ev)
  locale avant = DISPOSITION_ETAT()
  DISPOSITION_DEFAUT()
  ACTION("disposition", "Disposition par défaut", json(avant), json(DISPOSITION_ETAT()))
  DSP_REMPLIR()
retourner

procedure DSP_FERMER(ev)
  globale dspdlg
  dspdlg = nul
retourner

procedure OUTIL_COURANT_VERS(zone)
  && menu Fenêtres : déplace le dernier outil utilisé (onglet actif de la zone centrale par défaut)
  locale nom = dispo.dernier
  si nom = nul
    nom = OUTIL_ACTIF("centre")
  finsi
  si nom = nul
    retourner
  finsi
  locale avant = DISPOSITION_ETAT()
  DEPLACER_OUTIL(nom, zone)
  ACTION("disposition", nom + " → " + LIBELLE_ZONE(zone), json(avant), json(DISPOSITION_ETAT()))
retourner

procedure ZONE_CHANGEE(ev)
  && un onglet choisi dans une zone devient l'« outil courant » (cible des déplacements)
  pour chaque z dans {"gauche", "droite", "bas", "editeur"}
    locale c = ZONE_CTRL(z)
    si c <> nul et ev.id = c
      dispo.dernier = OUTIL_ACTIF(z)
      NAV_SYNC(z)
      retourner
    finsi
  suivant
retourner
