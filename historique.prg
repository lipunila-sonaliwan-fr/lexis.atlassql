&& CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
&& Atlas SQL : journal des actions (annuler / rétablir) et versions du code.
&&
&& Chaque action de l'utilisateur qui modifie l'état d'Atlas est journalisée dans la table
&& « actions » avec son état avant et après (JSON) : indications de volumétrie, règles
&& activées ou désactivées, version cible, notes, dispositions de l'espace de travail,
&& valeurs modifiées dans le débogueur, code enregistré… L'onglet « Actions » (panneau du
&& bas) liste l'historique ; « Annuler » rétablit l'état d'avant pour les actions
&& réversibles, « Rétablir » rejoue l'état d'après. Le code édité est versionné (table
&& versions_code) : une version à chaque enregistrement, et au plus une par minute pendant
&& la frappe ; chaque version peut être comparée ou restaurée.

procedure ACTION(genre, libelle, avant, apres)
  essayer
    locale id = RV(nul, "select coalesce(max(id), 0) + 1 from actions", nul)
    RQ(nul, "insert into actions values (?, now(), ?, ?, ?, ?, false)", {id, genre, libelle, ;
       sisinon(avant = nul, "", chaine(avant)), sisinon(apres = nul, "", chaine(apres))})
    globale actions_version
    actions_version = sisinon(actions_version = nul, 0, actions_version) + 1
    si gact <> nul
      ACTIONS_RAFRAICHIR()
    finsi
  capturer e
  finessayer
retourner

fonction ACTION_REVERSIBLE(genre)
retourner genre = "indication" ou genre = "regle" ou genre = "reglage" ou genre = "note" ou genre = "disposition" ou genre = "code"

procedure CONSTRUIRE_ACTIONS(page)
  globale gact, actions_ids
  locale haut = page:ajouter(ui.rangee())
  haut.ancrage = "haut"
  haut.marge = 2
  OUTIL(haut, "↶ Annuler l'action", @ACTION_ANNULER, "Rétablir l'état d'avant l'action sélectionnée (actions réversibles)")
  OUTIL(haut, "↷ Rétablir", @ACTION_RETABLIR, "Rejouer l'action sélectionnée (état d'après)")
  OUTIL(haut, "Versions du code…", @VERSIONS_CODE, "Versions successives du code ouvert dans l'éditeur")
  OUTIL(haut, "Exporter", @ACTIONS_EXPORTER, "Exporter le journal des actions (CSV)")
  gact = GRILLE(page, {{"quand", "Quand", 150}, {"genre", "Genre", 100}, {"libelle", "Action", 620}, {"etat", "État", 110}})
  gact.ancrage = "centre"
  gact:ajouterformat("etat", "=", "annulée", {texte = "#9CA3AF", ligneentiere = vrai})
  actions_ids = {}
  ACTIONS_RAFRAICHIR()
retourner

procedure ACTIONS_RAFRAICHIR
  globale gact, actions_ids
  si gact = nul
    retourner
  finsi
  gact:vider()
  actions_ids = {}
  pour chaque a dans RQ(nul, "select id, strftime(quand, '%Y-%m-%d %H:%M:%S') as q, genre, libelle, annulee from actions order by id desc limit 500", nul)
    gact:ajouterligne(a.q, a.genre, a.libelle, sisinon(a.annulee, "annulée", sisinon(ACTION_REVERSIBLE(a.genre), "réversible", "")))
    inserer(actions_ids, a.id)
  suivant
retourner

fonction ACTION_SELECTIONNEE()
  globale gact, actions_ids
  locale i = gact:selection()
  si i = nul ou i < 1 ou i > #actions_ids
    STATUT("Sélectionnez une action dans la liste.")
    retourner nul
  finsi
  locale r = RQ(nul, "select * from actions where id = ?", {actions_ids[i]})
retourner sisinon(#r = 0, nul, r[1])

procedure ACTION_ANNULER(ev)
  locale a = ACTION_SELECTIONNEE()
  si a = nul
    retourner
  finsi
  si non ACTION_REVERSIBLE(a.genre)
    STATUT("Cette action n'est pas réversible (" + a.genre + ").")
    retourner
  finsi
  ACTION_APPLIQUER(a.genre, a.avant, a.libelle)
  RQ(nul, "update actions set annulee = true where id = ?", {a.id})
  ACTIONS_RAFRAICHIR()
  STATUT("Action annulée : " + a.libelle)
retourner

procedure ACTION_RETABLIR(ev)
  locale a = ACTION_SELECTIONNEE()
  si a = nul ou non ACTION_REVERSIBLE(a.genre)
    retourner
  finsi
  ACTION_APPLIQUER(a.genre, a.apres, a.libelle)
  RQ(nul, "update actions set annulee = false where id = ?", {a.id})
  ACTIONS_RAFRAICHIR()
  STATUT("Action rétablie : " + a.libelle)
retourner

procedure ACTION_APPLIQUER(genre, etat_json, libelle)
  && remet un état (avant ou après) sans créer de nouvelle action
  locale x = nul
  essayer
    si etat_json <> nul et etat_json <> ""
      x = dejson(etat_json)
    finsi
  capturer e
    x = etat_json
  finessayer
  faire cas
  cas genre = "indication"
    si x <> nul
      RQ(nul, "delete from indications where cle = ? and genre = ?", {x.cle, x.genre})
      si x.valeur <> nul
        RQ(nul, "insert into indications values (?, ?, ?, 'rétabli', now())", {x.cle, x.genre, x.valeur})
      finsi
      globale cache_stats
      cache_stats = nul
    finsi
  cas genre = "regle"
    reglages.regles_off = sisinon(x = nul, {}, x)
    ECRIRE_REGLAGES()
    globale regles_idx
    regles_idx = nul
    si rgl <> nul
      RGL_REMPLIR(nul)
    finsi
    ANALYSE_EDITEUR()
  cas genre = "reglage"
    si x <> nul et type(x) = "table"
      pour chaque k, v dans x
        reglages[k] = v
      suivant
      ECRIRE_REGLAGES()
    finsi
  cas genre = "note"
    && {id, cle, …, texte} : nul = note absente
    si x <> nul
      RQ(nul, "delete from notes where id = ?", {x.id})
      si x.texte <> nul
        RQ(nul, "insert into notes values (?, ?, ?, ?, ?, ?, ?, ?, ?, now(), now())", {n = 9, x.id, x.cle, x.serveur, x.base, x.sch, x.nom, x.genre, x.ligne, x.texte})
      finsi
    finsi
    NOTES_RAFRAICHIR()
  cas genre = "disposition"
    si x <> nul
      DISPOSITION_APPLIQUER(x)
    finsi
  cas genre = "code"
    && {objet_cle, version}
    si x <> nul
      VERSION_RESTAURER(x.objet_cle, x.version)
    finsi
  fincas
retourner

procedure ACTIONS_EXPORTER(ev)
  EXPORTER_CSV("actions", "select quand, genre, libelle, annulee from actions order by id")
retourner

&&
&& Versions du code
&&

fonction CLE_DOC(d)
  si d = nul
    retourner ""
  finsi
  si d.id <> nul
    locale o = OBJET(d.id)
    si o <> nul
      retourner o.cle
    finsi
  finsi
retourner "SCRIPT:" + d.nom

procedure VERSION_ENREGISTRER(d, texte_, commentaire, forcer)
  locale cle = CLE_DOC(d)
  si cle = ""
    retourner
  finsi
  locale der = RQ(nul, "select version, texte, epoch(now() - quand) as age from versions_code where objet_cle = ? order by version desc limit 1", {cle})
  si #der > 0
    si der[1].texte = texte_
      retourner
    finsi
    si non forcer et der[1].age < 60
      && pendant la frappe : au plus une version par minute (la dernière est remplacée)
      RQ(nul, "update versions_code set texte = ?, quand = now(), commentaire = ? where objet_cle = ? and version = ?", {texte_, commentaire, cle, der[1].version})
      retourner
    finsi
  finsi
  locale v = sisinon(#der = 0, 1, der[1].version + 1)
  RQ(nul, "insert into versions_code values (?, ?, now(), ?, ?)", {cle, v, texte_, commentaire})
  si forcer
    ACTION("code", "Version " + v + " de " + d.nom + " (" + commentaire + ")", json({objet_cle = cle, version = max(1, v - 1)}), json({objet_cle = cle, version = v}))
  finsi
retourner

procedure VERSIONS_CODE(ev)
  globale verdlg, verctl
  locale d = DOC_ACTIF()
  si d = nul
    STATUT("Ouvrez un objet dans l'éditeur.")
    retourner
  finsi
  si verdlg <> nul
    verdlg:fermer()
  finsi
  locale cle = CLE_DOC(d)
  verctl = {cle = cle, versions = {}, doc = d}
  verdlg = ui.fenetre{titre = "Versions — " + d.nom, largeur = 1000, hauteur = 640, disposition = "bordure", sombre = reglages.sombre, densite = "compacte", ;
                      parent = fen}
  verdlg.surfermeture = @VERSIONS_FERMER
  locale haut = verdlg:ajouter(ui.rangee())
  haut.ancrage = "haut"
  OUTIL(haut, "Restaurer dans l'éditeur", @VERSION_CHOISIE, "Remplace le texte du document par la version sélectionnée (annulable)")
  OUTIL(haut, "Comparer à l'actuel", @VERSION_COMPARER, "Lignes ajoutées / retirées entre la version et le texte actuel")
  locale sep = verdlg:ajouter(ui.separateur{vertical = vrai, position = 0.3})
  sep.ancrage = "centre"
  verctl.liste = sep:ajouter(ui.liste())
  verctl.liste.surselection = @VERSION_APERCU
  verctl.apercu = sep:ajouter(ui.editeur{taille = reglages.police})
  pour chaque v dans RQ(nul, "select version, strftime(quand, '%Y-%m-%d %H:%M') as q, commentaire, length(texte) as n from versions_code where objet_cle = ? order by version desc", {cle})
    verctl.liste:ajouter("v" + v.version + " · " + v.q + " · " + sisinon(v.commentaire = nul, "", v.commentaire) + " (" + NB(v.n) + " car.)")
    inserer(verctl.versions, v.version)
  suivant
  si #verctl.versions = 0
    verctl.liste:ajouter("Aucune version enregistrée (une version est prise à chaque enregistrement et pendant l'édition).")
  finsi
retourner

procedure VERSIONS_FERMER(ev)
  globale verdlg
  verdlg = nul
retourner

fonction VERSION_SEL()
  globale verctl
  locale i = verctl.liste:selection()
  si i = nul ou i < 1 ou i > #verctl.versions
    retourner nul
  finsi
retourner verctl.versions[i]

procedure VERSION_APERCU(ev)
  globale verctl
  locale v = VERSION_SEL()
  si v = nul
    retourner
  finsi
  locale t = RV(nul, "select texte from versions_code where objet_cle = ? and version = ?", {verctl.cle, v})
  verctl.apercu:fixertexte(sisinon(t = nul, "", t))
  verctl.apercu:langage("sql")
retourner

procedure VERSION_CHOISIE(ev)
  globale verctl
  locale v = VERSION_SEL()
  si v = nul
    retourner
  finsi
  VERSION_ENREGISTRER(verctl.doc, ed:texte(), "avant restauration", vrai)
  VERSION_RESTAURER(verctl.cle, v)
retourner

procedure VERSION_RESTAURER(cle, v)
  locale t = RV(nul, "select texte from versions_code where objet_cle = ? and version = ?", {cle, v})
  si t = nul
    retourner
  finsi
  pour chaque k, d dans edi.docs
    si CLE_DOC(d) = cle
      ed:activer(d.uid)
      ed:fixertexte(t, d.uid)
      ANALYSE_EDITEUR()
      STATUT("Version " + v + " restaurée dans l'éditeur.")
      retourner
    finsi
  suivant
  NOUVEAU_SCRIPT("version_" + v + ".sql", t)
retourner

procedure VERSION_COMPARER(ev)
  globale verctl
  locale v = VERSION_SEL()
  si v = nul
    retourner
  finsi
  locale ancien = decouper(sisinon(RV(nul, "select texte from versions_code where objet_cle = ? and version = ?", {verctl.cle, v}) = nul, "", ;
                                   RV(nul, "select texte from versions_code where objet_cle = ? and version = ?", {verctl.cle, v})), car(10))
  locale actuel = decouper(ed:texte(), car(10))
  && différence ligne à ligne (ensembles avec répétitions)
  locale ca = {}
  pour chaque l dans actuel
    ca[l] = sisinon(ca[l] = nul, 0, ca[l]) + 1
  suivant
  locale co = {}
  pour chaque l dans ancien
    co[l] = sisinon(co[l] = nul, 0, co[l]) + 1
  suivant
  locale out = {"-- Comparaison : version " + v + " → texte actuel", "-- (- retirée, + ajoutée)", ""}
  locale na = 0
  locale nr = 0
  pour chaque l dans ancien
    si ca[l] = nul ou ca[l] = 0
      inserer(out, "- " + l)
      nr += 1
    sinon
      ca[l] = ca[l] - 1
    finsi
  suivant
  pour chaque l dans actuel
    si co[l] = nul ou co[l] = 0
      inserer(out, "+ " + l)
      na += 1
    sinon
      co[l] = co[l] - 1
    finsi
  suivant
  out[2] = "-- " + nr + " ligne(s) retirée(s), " + na + " ligne(s) ajoutée(s)"
  verctl.apercu:fixertexte(joindre(out, car(10)))
retourner
