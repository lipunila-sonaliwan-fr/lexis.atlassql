&& CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
&& Atlas SQL : notes rapides (Markdown) sur tous les éléments.
&&
&& Une note s'attache à un serveur, une base, un schéma, un objet (table, procédure, vue…),
&& une ligne de code ou un script. Elle est consultable :
&&   - dans son contexte : panneau « Notes » (suit l'élément courant), marque verte dans la
&&     marge de l'éditeur pour les notes de ligne (survol : le texte ; clic : l'éditer) ;
&&   - globalement : arbre Serveur › Base › Schéma › Objet › ligne, avec recherche.
&& Les créations, modifications et suppressions sont journalisées (annulables).

fonction CLE_NOTE_CONTEXTE(ctx)
  && ctx : {genre (SERVEUR | BASE | SCHEMA | OBJET | LIGNE | SCRIPT), serveur, base, sch, nom, cle, ligne}
  faire cas
  cas ctx.genre = "SERVEUR"
    retourner "SERVEUR:" + majuscule(ctx.serveur)
  cas ctx.genre = "BASE"
    retourner "BASE:" + majuscule(ctx.serveur + "." + ctx.base)
  cas ctx.genre = "SCHEMA"
    retourner "SCHEMA:" + majuscule(ctx.serveur + "." + ctx.base + "." + ctx.sch)
  cas ctx.genre = "LIGNE"
    retourner ctx.cle + "#L" + ctx.ligne
  cas ctx.genre = "SCRIPT"
    retourner "SCRIPT:" + ctx.nom
  fincas
retourner ctx.cle

procedure CONSTRUIRE_NOTES(page)
  globale nts
  nts = {ctx = nul, ids = {}, arbre_ids = {}}
  locale haut = page:ajouter(ui.rangee())
  haut.ancrage = "haut"
  haut.marge = 2
  OUTIL(haut, "+ Note", @NOTE_NOUVELLE, "Nouvelle note sur l'élément courant (ou la ligne du curseur dans l'éditeur)")
  OUTIL(haut, "Modifier", @NOTE_MODIFIER, "Modifier la note sélectionnée")
  OUTIL(haut, "Supprimer", @NOTE_SUPPRIMER, "Supprimer la note sélectionnée (annulable)")
  nts.recherche = haut:ajouter(ui.saisie{indication = "Filtrer…"})
  nts.recherche.poids = 1
  nts.recherche.surchangement = @NOTES_FILTRE
  nts.titre = page:ajouter(ui.etiquette("Notes de l'élément courant"))
  nts.titre.ancrage = "haut"
  nts.titre.couleur = "#86EFAC"
  locale sep = page:ajouter(ui.separateur{vertical = faux, position = 0.45})
  sep.ancrage = "centre"
  nts.vue = sep:ajouter(ui.markdown("Sélectionnez un serveur, une base ou un objet : ses notes s'affichent ici."))
  locale bas_ = sep:ajouter(ui.conteneur("bordure"))
  locale lb = bas_:ajouter(ui.etiquette("Toutes les notes (serveurs › bases › schémas › objets)"))
  lb.ancrage = "haut"
  lb.couleur = "#9CA3AF"
  nts.arbre = bas_:ajouter(ui.arbre())
  nts.arbre.ancrage = "centre"
  nts.arbre.surselection = @NOTES_ARBRE_CHOIX
  nts.arbre.surdoubleclic = @NOTES_ARBRE_ALLER
  NOTES_RAFRAICHIR()
retourner

procedure NOTES_CONTEXTE(ctx)
  && appelé quand l'élément courant change (navigation, éditeur)
  si nts = nul
    retourner
  finsi
  nts.ctx = ctx
  NOTES_VUE()
retourner

procedure NOTES_VUE
  si nts = nul
    retourner
  finsi
  locale ctx = nts.ctx
  si ctx = nul
    nts.vue.valeur = "Aucun élément courant."
    retourner
  finsi
  locale cle = CLE_NOTE_CONTEXTE(ctx)
  locale titre = sisinon(ctx.genre = "OBJET", LIBELLE_GENRE(ctx.og) + " " + ctx.sch + "." + ctx.nom, ;
                 sisinon(ctx.genre = "SERVEUR", "Serveur " + ctx.serveur, sisinon(ctx.genre = "BASE", "Base " + ctx.serveur + " › " + ctx.base, ;
                 sisinon(ctx.genre = "SCHEMA", "Schéma " + ctx.base + "." + ctx.sch, sisinon(ctx.nom = nul, "", ctx.nom)))))
  nts.titre.libelle = "✎ " + titre
  locale md = {}
  nts.ids = {}
  && notes de l'élément et, pour un objet, de ses lignes
  pour chaque n dans RQ(nul, "select id, cle, ligne, texte, strftime(modifie, '%Y-%m-%d %H:%M') as m from notes where cle = ? or cle like ? order by ligne nulls first, id", {cle, cle + "#L%"})
    inserer(md, "##### " + sisinon(n.ligne = nul, "Note", "Ligne " + n.ligne) + " · " + n.m)
    inserer(md, n.texte)
    inserer(md, "")
    inserer(nts.ids, n.id)
  suivant
  && notes des niveaux supérieurs (rappel)
  si ctx.genre = "OBJET" ou ctx.genre = "SCHEMA" ou ctx.genre = "BASE"
    locale parents = {}
    si ctx.genre <> "BASE"
      inserer(parents, "BASE:" + majuscule(ctx.serveur + "." + ctx.base))
    finsi
    inserer(parents, "SERVEUR:" + majuscule(ctx.serveur))
    pour chaque pc dans parents
      pour chaque n dans RQ(nul, "select texte from notes where cle = ?", {pc})
        inserer(md, "> **" + sisinon(commencepar(pc, "BASE"), "Base", "Serveur") + "** : " + COURT(remplacertexte(n.texte, car(10), " "), 200))
        inserer(md, "")
      suivant
    suivant
  finsi
  si #md = 0
    md = {"*Aucune note.* « + Note » pour en ajouter une (Markdown : **gras**, listes, `code`, liens…)."}
  finsi
  nts.vue.valeur = joindre(md, car(10))
retourner

procedure NOTES_RAFRAICHIR
  && arbre global
  si nts = nul
    retourner
  finsi
  nts.arbre:vider()
  nts.arbre_ids = {}
  locale sp = ui.sep
  locale filtre = ""
  si nts.recherche <> nul et nts.recherche.valeur <> nul
    filtre = minuscule(rogner(nts.recherche.valeur))
  finsi
  pour chaque n dans RQ(nul, "select id, cle, serveur, base, sch, nom, genre, ligne, texte from notes order by serveur, base, sch, nom, ligne nulls first, id", nul)
    si filtre = "" ou filtre $ minuscule(n.texte) ou filtre $ minuscule(sisinon(n.nom = nul, "", n.nom))
      locale chemin = "🖥 " + sisinon(n.serveur = nul ou n.serveur = "", "(scripts)", n.serveur)
      si n.base <> nul et n.base <> ""
        chemin = chemin + sp + "🗄 " + n.base
      finsi
      si n.sch <> nul et n.sch <> "" et (n.genre <> "BASE" et n.genre <> "SERVEUR")
        chemin = chemin + sp + n.sch
      finsi
      si n.nom <> nul et n.nom <> "" et n.genre <> "SCHEMA" et n.genre <> "BASE" et n.genre <> "SERVEUR"
        chemin = chemin + sp + ICONE_GENRE(n.genre) + " " + n.nom
      finsi
      locale feuille = chemin + sp + "✎ " + sisinon(n.ligne = nul, "", "l." + n.ligne + " · ") + COURT(remplacertexte(n.texte, car(10), " "), 70) + " #" + n.id
      nts.arbre:ajouter(feuille)
      nts.arbre_ids[feuille] = n.id
    finsi
  suivant
  NOTES_VUE()
  EDI_MARQUES_APPLIQUER()
retourner

procedure NOTES_FILTRE(ev)
  NOTES_RAFRAICHIR()
retourner

fonction NOTE(id)
  locale r = RQ(nul, "select * from notes where id = ?", {id})
retourner sisinon(#r = 0, nul, r[1])

procedure NOTES_ARBRE_CHOIX(ev)
  locale id = nts.arbre_ids[ev.texte]
  si id = nul
    retourner
  finsi
  locale n = NOTE(id)
  nts.selection = id
  nts.vue.valeur = "##### " + sisinon(n.nom = nul, "", n.nom) + sisinon(n.ligne = nul, "", " · ligne " + n.ligne) + car(10) + car(10) + n.texte
retourner

procedure NOTES_ARBRE_ALLER(ev)
  locale id = nts.arbre_ids[ev.texte]
  si id = nul
    retourner
  finsi
  locale n = NOTE(id)
  locale cle = n.cle
  si "#L" $ cle
    cle = gauche(cle, position("#L", cle) - 1)
  finsi
  locale o = RQ(nul, "select id from objets where cle = ? limit 1", {cle})
  si #o > 0
    si n.ligne <> nul
      OUVRIR_CODE(o[1].id, n.ligne)
    sinon
      ALLER_OBJET(o[1].id, "notes")
    finsi
  finsi
retourner

fonction CONTEXTE_NOTE_COURANT()
  && l'éditeur a la priorité quand la vue Code SQL est affichée : note sur la ligne du curseur
  si dispo <> nul et OUTIL_VISIBLE("Code SQL") et DOC_ACTIF() <> nul
    locale d = DOC_ACTIF()
    locale ligne = ed:curseur().ligne
    si d.id <> nul
      locale o = OBJET(d.id)
      retourner {genre = "LIGNE", cle = o.cle, serveur = o.serveur, base = o.base, sch = o.sch, nom = o.nom, og = o.genre, ligne = ligne}
    finsi
    retourner {genre = "SCRIPT", nom = d.nom, ligne = ligne, cle = "SCRIPT:" + d.nom}
  finsi
retourner nts.ctx

procedure NOTE_NOUVELLE(ev)
  locale ctx = CONTEXTE_NOTE_COURANT()
  si ctx = nul
    STATUT("Sélectionnez d'abord un élément (serveur, base, objet) ou placez le curseur dans le code.")
    retourner
  finsi
  NOTE_DIALOGUE(nul, ctx)
retourner

procedure NOTE_MODIFIER(ev)
  locale id = nts.selection
  si id = nul et #nts.ids > 0
    id = nts.ids[1]
  finsi
  si id = nul
    STATUT("Sélectionnez une note dans l'arbre.")
    retourner
  finsi
  NOTE_DIALOGUE(NOTE(id), nul)
retourner

procedure NOTE_SUPPRIMER(ev)
  locale id = nts.selection
  si id = nul
    STATUT("Sélectionnez une note dans l'arbre.")
    retourner
  finsi
  locale n = NOTE(id)
  si n = nul ou non ui.confirmer("Supprimer la note ?" + car(10) + COURT(n.texte, 200), "question")
    retourner
  finsi
  RQ(nul, "delete from notes where id = ?", {id})
  ACTION("note", "Note supprimée : " + COURT(n.texte, 60), json(n), json({id = id, cle = n.cle}))
  nts.selection = nul
  NOTES_RAFRAICHIR()
retourner

procedure NOTE_DIALOGUE(n, ctx)
  globale ntdlg, ntctl
  si ntdlg <> nul
    ntdlg:fermer()
  finsi
  ntctl = {note = n, ctx = ctx}
  ntdlg = ui.fenetre{titre = sisinon(n = nul, "Nouvelle note", "Note"), largeur = 900, hauteur = 560, disposition = "bordure", sombre = reglages.sombre, densite = "compacte", ;
                     parent = fen}
  ntdlg.surfermeture = @NOTE_FERMER
  locale haut = ntdlg:ajouter(ui.etiquette(sisinon(n <> nul, "Note #" + n.id, "Sur : " + CLE_NOTE_CONTEXTE(ctx) + sisinon(ctx.ligne <> nul et ctx.genre = "LIGNE", " (ligne " + ctx.ligne + ")", ""))))
  haut.ancrage = "haut"
  locale sep = ntdlg:ajouter(ui.separateur{vertical = vrai, position = 0.5})
  sep.ancrage = "centre"
  ntctl.saisie = sep:ajouter(ui.saisie{multiligne = vrai, texte = sisinon(n = nul, "", n.texte)})
  ntctl.saisie.surchangement = @NOTE_APERCU
  ntctl.apercu = sep:ajouter(ui.markdown(sisinon(n = nul, "*Aperçu Markdown*", n.texte)))
  locale bas_ = ntdlg:ajouter(ui.rangee())
  bas_.ancrage = "bas"
  OUTIL(bas_, "Enregistrer", @NOTE_ENREGISTRER, "Enregistrer la note")
  OUTIL(bas_, "Annuler", @NOTE_ANNULER_DLG, "Fermer sans enregistrer")
  ntctl.saisie:focus()
retourner

procedure NOTE_APERCU(ev)
  ntctl.apercu.valeur = ntctl.saisie.valeur
retourner

procedure NOTE_FERMER(ev)
  globale ntdlg
  ntdlg = nul
retourner

procedure NOTE_ANNULER_DLG(ev)
  globale ntdlg
  si ntdlg <> nul
    ntdlg:fermer()
    ntdlg = nul
  finsi
retourner

procedure NOTE_ENREGISTRER(ev)
  globale ntdlg
  locale texte_ = rognerd(ntctl.saisie.valeur)
  si texte_ = ""
    NOTE_ANNULER_DLG(nul)
    retourner
  finsi
  locale n = ntctl.note
  si n = nul
    locale ctx = ntctl.ctx
    locale id = RV(nul, "select coalesce(max(id), 0) + 1 from notes", nul)
    locale cle = CLE_NOTE_CONTEXTE(ctx)
    locale nom = ctx.nom
    locale genre = sisinon(ctx.genre = "OBJET" ou ctx.genre = "LIGNE", ctx.og, ctx.genre)
    RQ(nul, "insert into notes values (?, ?, ?, ?, ?, ?, ?, ?, ?, now(), now())", ;
       {n = 9, id, cle, ctx.serveur, ctx.base, ctx.sch, nom, genre, sisinon(ctx.genre = "LIGNE" ou ctx.genre = "SCRIPT", ctx.ligne, nul), texte_})
    ACTION("note", "Note ajoutée : " + COURT(texte_, 60), json({id = id, cle = cle}), json(NOTE(id)))
  sinon
    locale avant = json(n)
    RQ(nul, "update notes set texte = ?, modifie = now() where id = ?", {texte_, n.id})
    ACTION("note", "Note modifiée : " + COURT(texte_, 60), avant, json(NOTE(n.id)))
  finsi
  NOTE_ANNULER_DLG(nul)
  NOTES_RAFRAICHIR()
retourner

fonction MARQUES_NOTES(d)
  && marques « note » des lignes du document
  locale m = {}
  si d = nul
    retourner m
  finsi
  locale cle = CLE_DOC(d)
  pour chaque n dans RQ(nul, "select ligne, texte from notes where (cle like ? or cle = ?) and ligne is not null", {cle + "#L%", "SCRIPT:" + d.nom})
    inserer(m, {ligne = n.ligne, genre = "note", message = "✎ " + COURT(remplacertexte(n.texte, car(10), " "), 300)})
  suivant
retourner m
