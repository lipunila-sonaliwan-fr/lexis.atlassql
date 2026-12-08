&& CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
&& Atlas SQL : concepteur visuel bidirectionnel (AtlasSQL.VisualDesigner, Workflow, Pipeline,
&& BusinessDesigner).
&&
&& La page « Concepteur visuel » montre en même temps trois représentations synchronisées
&& du même script :
&&   - le diagramme SQL : organigramme (Workflow) des instructions, ou flux de données
&&     (Pipeline) d'une requête : sources, jointures, filtres, regroupements, agrégats, cible ;
&&   - la vue métier : les objets métier (Client, Commande, Facture…) que le code lit,
&&     crée, modifie ou supprime, et les liens entre eux ;
&&   - le code T-SQL, modifiable.
&& Palette à gauche (nœuds par catégorie : un double-clic insère), panneau de propriétés à
&& droite. Toute modification d'un côté met à jour les deux autres : le diagramme et le
&& panneau modifient le modèle (modele_visuel.prg), qui régénère le T-SQL ; la frappe dans
&& le code relit le modèle et redessine les vues.

&&
&& Palette : catégories et nœuds (code interne, libellé affiché)
&&

fonction CV_PALETTE()
retourner { ;
  {"Sources", {{"TABLE", "🗄 Table"}, {"VIEW", "👁 Vue"}, {"PROCEDURE", "⚙ Procédure (EXEC)"}, {"FUNCTION", "ƒ Fonction"}}}, ;
  {"Requêtes", {{"SELECT", "🔍 SELECT"}, {"INSERT", "✚ INSERT"}, {"UPDATE", "✏ UPDATE"}, {"DELETE", "✖ DELETE"}, {"MERGE", "⟳ MERGE"}}}, ;
  {"Jointures", {{"J_INNER", "⊗ INNER JOIN"}, {"J_LEFT", "⊕ LEFT JOIN"}, {"J_RIGHT", "⊖ RIGHT JOIN"}, {"J_FULL", "⊛ FULL JOIN"}, ;
                 {"J_CROSS", "⇄ CROSS JOIN"}}}, ;
  {"Filtres", {{"F_WHERE", "⌕ WHERE"}, {"F_GROUP", "🗂 GROUP BY"}, {"F_HAVING", "📊 HAVING"}, {"F_ORDER", "↕ ORDER BY"}}}, ;
  {"Agrégations", {{"A_SUM", "∑ SUM"}, {"A_COUNT", "# COUNT"}, {"A_AVG", "μ AVG"}, {"A_MAX", "▲ MAX"}, {"A_MIN", "▼ MIN"}}}, ;
  {"Contrôle", {{"IF", "◇ IF"}, {"CASE", "◈ CASE (choix multiple)"}, {"WHILE", "↺ WHILE"}, {"CURSOR", "⟲ CURSOR LOOP"}, ;
                {"FOREACH", "⟳ FOREACH"}, {"RETURN", "⏎ RETURN"}}}, ;
  {"Transactions", {{"BEGIN_TRAN", "🔒 BEGIN TRANSACTION"}, {"COMMIT", "✔ COMMIT"}, {"ROLLBACK", "⛔ ROLLBACK"}, {"SAVE", "⚑ SAVEPOINT"}}}, ;
  {"Erreurs", {{"TRY", "🛡 TRY / CATCH"}, {"THROW", "⚡ THROW"}, {"RAISERROR", "⚡ RAISERROR"}, {"JOURNAL", "📋 Journalisation"}, ;
               {"PRINT", "🛈 PRINT"}}}, ;
  {"Variables", {{"DECLARE", "📦 Déclaration"}, {"SET", "✎ Affectation"}, {"PARAM", "🏷 Paramètre"}}}, ;
  {"Administration", {{"OPTION", "⚙ Option de session (SET …)"}, {"TEMP", "▤ Table temporaire"}, {"WAITFOR", "⌛ WAITFOR"}, ;
                      {"SQL", "≡ SQL libre"}}}, ;
  {"Métier", {{"M:Client", "☺ Client"}, {"M:Produit", "📦 Produit"}, {"M:Commande", "🗒 Commande"}, {"M:Facture", "🗎 Facture"}, ;
              {"M:Paiement", "💳 Paiement"}, {"M:Livraison", "⛟ Livraison"}, {"M:Fournisseur", "🏭 Fournisseur"}, {"M:Stock", "📈 Stock"}}}}

fonction CV_POSITIONS()
retourner {"Après la sélection", "Avant la sélection", "Dans le bloc (vrai / corps / TRY)", "Dans le bloc (faux / sinon / CATCH)", ;
           "Englober la sélection", "À la fin du script"}

&&
&& Construction de la page
&&

procedure CONSTRUIRE_CONCEPTEUR(page)
  globale cv
  cv = {modele = nul, texte = "", version = 0, sel = nul, mode = "Workflow", details = faux, pipe = {}, wf = {}, metier = {}, ;
        metier_extra = {}, doc_uid = nul, lie = faux, prop_lignes = {}, prop_cle = nul, cible = nul, positions = {}, ;
        genres = {}, entites = {}, palette = {}, uid = nul, charge = faux}
  && barre d'outils
  locale haut = page:ajouter(ui.rangee())
  haut.marge = 2
  haut.ancrage = "haut"
  OUTIL(haut, "⇣ Depuis l'éditeur", @CV_DEPUIS_EDITEUR, "Charger le document actif de l'éditeur Code SQL (et le garder synchronisé)")
  OUTIL(haut, "⇡ Vers l'éditeur", @CV_VERS_EDITEUR, "Envoyer le T-SQL du concepteur dans l'éditeur Code SQL")
  OUTIL(haut, "✚ Nouvelle procédure", @CV_NOUVELLE, "Partir d'une procédure vide (modèle SET NOCOUNT / TRY / transaction)")
  ESPACE_BARRE(haut)
  cv.vue = haut:ajouter(ui.combo({"Workflow (organigramme)", "Pipeline (flux de données)", "Vue métier (objets métier)"}))
  cv.vue.largeurfixe = 200
  cv.vue:selectionner(1)
  cv.vue.surselection = @CV_MODE
  OUTIL(haut, "☰ Détails", @CV_DETAILS, "Nœuds détaillés (clauses, colonnes) ou icônes seules")
  OUTIL(haut, "⤢ Disposer", @CV_DISPOSER, "Disposition automatique du diagramme")
  OUTIL(haut, "⛶ Cadrer", @CV_CADRER, "Tout le diagramme dans la vue")
  ESPACE_BARRE(haut)
  OUTIL(haut, "⬆", @CV_MONTER, "Monter le nœud sélectionné")
  OUTIL(haut, "⬇", @CV_DESCENDRE, "Descendre le nœud sélectionné")
  OUTIL(haut, "⧉", @CV_DUPLIQUER, "Dupliquer le nœud sélectionné")
  OUTIL(haut, "🗑", @CV_SUPPRIMER_EV, "Supprimer le nœud sélectionné (Suppr dans le diagramme)")
  ESPACE_BARRE(haut)
  OUTIL(haut, "☺ Générer depuis le métier", @CV_METIER_GENERER, "Requête qui enchaîne les objets métier ajoutés (Client → Commande → Facture…) par leurs clés étrangères")
  cv.info = haut:ajouter(ui.etiquette(""))
  cv.info.poids = 1
  cv.info.couleur = "#9CA3AF"
  && palette | (diagrammes + code) | propriétés
  locale s1 = page:ajouter(ui.separateur{vertical = vrai, position = 0.15})
  s1.ancrage = "centre"
  locale gpal = s1:ajouter(ui.conteneur("bordure"))
  locale lpal = gpal:ajouter(ui.etiquette("Palette — double-clic : insérer"))
  lpal.ancrage = "haut"
  lpal.couleur = "#9CA3AF"
  cv.position = gpal:ajouter(ui.combo(CV_POSITIONS()))
  cv.position.ancrage = "haut"
  cv.position:selectionner(1)
  cv.arbre = gpal:ajouter(ui.arbre())
  cv.arbre.ancrage = "centre"
  cv.arbre.surdoubleclic = @CV_PALETTE_INSERER
  cv.arbre.surselection = @CV_PALETTE_AIDE
  CV_REMPLIR_PALETTE()
  locale bpal = gpal:ajouter(ui.rangee())
  bpal.ancrage = "bas"
  OUTIL(bpal, "✚ Insérer", @CV_PALETTE_INSERER, "Insérer le nœud choisi dans la palette (ou double-clic)")
  locale s2 = s1:ajouter(ui.separateur{vertical = vrai, position = 0.76})
  locale s3 = s2:ajouter(ui.separateur{vertical = faux, position = 0.6})
  && diagramme : Workflow, Pipeline ou vue métier (liste de la barre d'outils)
  locale gd = s3:ajouter(ui.conteneur("bordure"))
  cv.titre_diag = gd:ajouter(ui.etiquette("Diagramme SQL"))
  cv.titre_diag.ancrage = "haut"
  cv.titre_diag.couleur = "#93C5FD"
  cv.diag = gd:ajouter(ui.diagramme{modifiable = vrai, deplacable = vrai, direction = "bas"})
  cv.diag.ancrage = "centre"
  cv.diag.surselection = @CV_DIAG_CHOIX
  cv.diag.surchangement = @CV_DIAG_ACTION
  && la vue métier se dessine dans le même diagramme
  cv.meta = cv.diag
  && code T-SQL
  locale gc = s3:ajouter(ui.conteneur("bordure"))
  cv.titre_code = gc:ajouter(ui.etiquette("T-SQL généré — modifiable : le diagramme suit la frappe"))
  cv.titre_code.ancrage = "haut"
  cv.titre_code.couleur = "#86EFAC"
  cv.ed = gc:ajouter(ui.editeur{minicarte = faux, taille = reglages.police, onglets = faux})
  cv.ed.ancrage = "centre"
  cv.uid = cv.ed:nouveau("concepteur.sql")
  cv.ed:langage("sql", cv.uid)
  cv.ed.surchangement = @CV_CODE_MODIFIE
  cv.ed.surselection = @CV_CODE_SIGNAL
  && propriétés
  locale gp = s2:ajouter(ui.conteneur("bordure"))
  cv.titre_prop = gp:ajouter(ui.etiquette("Propriétés"))
  cv.titre_prop.ancrage = "haut"
  cv.titre_prop.couleur = "#C4B5FD"
  locale sp = gp:ajouter(ui.separateur{vertical = faux, position = 0.55})
  sp.ancrage = "centre"
  cv.grille = GRILLE(sp, {{"libelle", "Propriété", 110}, {"valeur", "Valeur", 260}})
  cv.grille:fixermodifiable(vrai)
  cv.grille:fixermodecolonne("libelle", "ReadOnly")
  cv.grille.surchangement = @CV_PROP_GRILLE
  cv.grille.surselection = @CV_PROP_CHOIX
  locale gv = sp:ajouter(ui.conteneur("bordure"))
  cv.prop_titre = gv:ajouter(ui.etiquette("Valeur détaillée (une ligne par élément)"))
  cv.prop_titre.ancrage = "haut"
  cv.prop_titre.couleur = "#9CA3AF"
  cv.valeur = gv:ajouter(ui.saisie{multiligne = vrai})
  cv.valeur.ancrage = "centre"
  locale bv = gv:ajouter(ui.rangee())
  bv.ancrage = "bas"
  OUTIL(bv, "✔ Appliquer", @CV_PROP_APPLIQUER, "Appliquer la valeur détaillée (le T-SQL est régénéré)")
  OUTIL(bv, "↺ Rétablir", @CV_PROP_CHOIX, "Recharger la valeur de la propriété")
  cv.aide = bv:ajouter(ui.etiquette(""))
  cv.aide.poids = 1
  cv.aide.couleur = "#9CA3AF"
retourner

procedure CV_REMPLIR_PALETTE
  cv.arbre:vider()
  cv.palette = {}
  pour chaque cat dans CV_PALETTE()
    cv.arbre:ajouter(cat[1])
    pour chaque it dans cat[2]
      locale ch = cat[1] + ui.sep + it[2]
      cv.arbre:ajouter(ch)
      cv.palette[ch] = it[1]
    suivant
  suivant
  pour chaque cat dans CV_PALETTE()
    cv.arbre:deplier(cat[1])
  suivant
retourner

procedure CV_ACTIVER
  && à l'ouverture de la vue : l'objet courant, sinon un exemple
  si cv.modele <> nul
    retourner
  finsi
  si courant <> nul et courant.definition <> nul et courant.definition <> ""
    CV_CHARGER(courant.definition, nul)
    STATUT("Concepteur : " + courant.nom + " (objet courant).")
  sinon
    CV_CHARGER(CV_MODELE_PROCEDURE(), nul)
  finsi
retourner

fonction CV_MODELE_PROCEDURE()
  locale n = car(10)
retourner "-- Procédure créée avec le concepteur visuel d'Atlas SQL" + n + ;
  "CREATE OR ALTER PROCEDURE dbo.SP_NOUVELLE_PROCEDURE" + n + "    @DateTraitement DATE = NULL" + n + "AS" + n + "BEGIN" + n + ;
  "    SET NOCOUNT ON;" + n + "    SET XACT_ABORT ON;" + n + ;
  "    IF @DateTraitement IS NULL" + n + "        SET @DateTraitement = CAST(GETDATE() AS DATE);" + n + ;
  "    BEGIN TRY" + n + "        BEGIN TRANSACTION;" + n + "        -- traitement" + n + "        PRINT N'(à compléter)';" + n + ;
  "        COMMIT TRANSACTION;" + n + "    END TRY" + n + "    BEGIN CATCH" + n + "        IF @@TRANCOUNT > 0" + n + ;
  "            ROLLBACK TRANSACTION;" + n + "        THROW;" + n + "    END CATCH;" + n + "END" + n

procedure CV_NOUVELLE(ev)
  cv.doc_uid = nul
  cv.lie = faux
  cv.metier_extra = {}
  CV_CHARGER(CV_MODELE_PROCEDURE(), nul)
retourner

&&
&& Chargement et synchronisation code ⇄ modèle
&&

procedure CV_CHARGER(texte, chemin)
  && texte imposé (éditeur du concepteur mis à jour) puis analysé
  cv.texte = texte
  cv.charge = vrai
  essayer
    cv.ed:fixertexte(texte, cv.uid)
  capturer e
  finessayer
  cv.charge = faux
  CV_ANALYSER_TEXTE(texte, chemin)
retourner

procedure CV_ANALYSER_TEXTE(texte, chemin)
  locale t0 = systeme.horloge()
  locale M = nul
  essayer
    M = MV_ANALYSER(texte)
  capturer e
    cv.info.libelle = "⚠ Analyse impossible : " + COURT(e, 120)
    retourner
  finessayer
  cv.modele = M
  cv.texte = texte
  cv.sel = nul
  si chemin <> nul
    cv.sel = MV_PAR_CHEMIN(M, chemin)
  finsi
  CV_DESSINER()
  CV_PROPRIETES()
  si cv.sel <> nul
    CV_SURLIGNER(cv.sel, vrai)
  finsi
  cv.info.libelle = M.nlignes + " lignes · " + M.seq + " nœuds · " + M.ninstr + " instructions" + ;
                    sisinon(M.entete <> nul, " · " + minuscule(M.entete.genre) + " " + M.entete.nom, " · script") + ;
                    sisinon(cv.lie, " · ⇄ lié à l'éditeur", "") + " · " + arrondi((systeme.horloge() - t0) * 1000) + " ms"
  && éditeur Code SQL lié : il suit le concepteur
  si cv.lie et cv.doc_uid <> nul
    essayer
      si ed:texte(cv.doc_uid) <> texte
        ed:fixertexte(texte, cv.doc_uid)
      finsi
    capturer e
      cv.lie = faux
    finessayer
  finsi
retourner

procedure CV_APPLIQUER(chemin)
  && le modèle a changé : T-SQL régénéré, relu et redessiné
  locale texte = MV_GENERER(cv.modele)
  CV_CHARGER(texte, chemin)
retourner

procedure CV_CODE_MODIFIE(ev)
  si cv.charge
    retourner
  finsi
  cv.version += 1
  ui.minuterie(500, @CV_CODE_DIFFERE, faux)
retourner

procedure CV_CODE_DIFFERE(ev)
  globale cv_derniere
  si cv_derniere = cv.version
    retourner
  finsi
  cv_derniere = cv.version
  locale t = cv.ed:texte(cv.uid)
  si t = cv.texte
    retourner
  finsi
  locale ch = sisinon(cv.sel = nul, nul, cv.sel.chemin)
  CV_ANALYSER_TEXTE(t, ch)
retourner

procedure CV_CODE_SIGNAL(ev)
  && le curseur du code sélectionne le nœud correspondant
  locale s = ev.texte
  si s = nul ou non commencepar(s, "pos:") ou cv.modele = nul
    retourner
  finsi
  locale parts = decouper(s, ":")
  locale ligne = nombre(parts[2])
  si ligne = nul
    retourner
  finsi
  locale nd = MV_A_LA_LIGNE(cv.modele, ligne)
  si nd <> nul et (cv.sel = nul ou nd.id <> cv.sel.id)
    cv.sel = nd
    cv.cible = nul
    CV_SURLIGNER(nd, faux)
    CV_PROPRIETES()
    CV_METIER_SURLIGNER(nd)
    && la frappe continue dans le code
    essayer
      cv.ed:focus()
    capturer e
    finessayer
  finsi
retourner

procedure CV_EDITEUR_MODIFIE(uid, texte)
  && appelé par l'analyse de l'éditeur Code SQL : un document lié tient le concepteur à jour
  si cv = nul ou non cv.lie ou cv.doc_uid <> uid ou texte = cv.texte
    retourner
  finsi
  CV_CHARGER(texte, sisinon(cv.sel = nul, nul, cv.sel.chemin))
retourner

procedure CV_DEPUIS_EDITEUR(ev)
  locale uid = ed:actif()
  si uid = nul ou uid < 0
    STATUT("Aucun document ouvert dans l'éditeur Code SQL.")
    retourner
  finsi
  cv.doc_uid = uid
  cv.lie = vrai
  cv.metier_extra = {}
  CV_CHARGER(ed:texte(uid), nul)
  VOIR_OUTIL("Concepteur visuel")
  STATUT("Concepteur lié au document de l'éditeur : chaque modification est reportée des deux côtés.")
retourner

procedure CV_VERS_EDITEUR(ev)
  si cv.lie et cv.doc_uid <> nul
    essayer
      ed:fixertexte(cv.texte, cv.doc_uid)
      ed:activer(cv.doc_uid)
      VOIR_OUTIL("Code SQL")
      retourner
    capturer e
      cv.lie = faux
    finessayer
  finsi
  locale nom = "concepteur.sql"
  si cv.modele <> nul et cv.modele.entete <> nul
    nom = DERNIER(cv.modele.entete.nom) + ".sql"
  finsi
  NOUVEAU_SCRIPT(nom, cv.texte)
  cv.doc_uid = ed:actif()
  cv.lie = vrai
  VOIR_OUTIL("Code SQL")
retourner

&&
&& Diagramme SQL : organigramme (Workflow) ou flux de données (Pipeline)
&&

procedure CV_MODE(ev)
  locale i = cv.vue:selection()
  cv.mode = sisinon(i = 2, "Pipeline", sisinon(i = 3, "Metier", "Workflow"))
  CV_DESSINER()
  si cv.sel <> nul
    CV_SURLIGNER(cv.sel, faux)
  finsi
retourner

procedure CV_DETAILS(ev)
  cv.details = non cv.details
  CV_DESSINER()
retourner

procedure CV_DISPOSER(ev)
  cv.positions = {}
  CV_DESSINER()
retourner

procedure CV_CADRER(ev)
  cv.diag:ajuster(40)
retourner

procedure CV_DESSINER
  locale d = cv.diag
  d:suspendre(vrai)
  d:vider()
  cv.wf = {}
  cv.pipe = {}
  cv.retours = {}
  si cv.modele = nul
    d:suspendre(faux)
    retourner
  finsi
  si cv.mode = "Metier"
    d:suspendre(faux)
    cv.titre_diag.libelle = "Vue métier — objets lus, créés, modifiés, supprimés ; tirer un lien d'un objet à un autre : jointure"
    CV_DESSINER_METIER()
    retourner
  finsi
  si cv.mode = "Pipeline"
    cv.titre_diag.libelle = "Pipeline — flux de données " + sisinon(cv.sel <> nul et CV_EST_REQUETE(cv.sel), "de l'instruction sélectionnée", "de toutes les requêtes")
    CV_DESSINER_PIPELINE()
    d:disposer("droite")
  sinon
    cv.titre_diag.libelle = "Workflow — organigramme de " + sisinon(cv.modele.entete <> nul, cv.modele.entete.nom, "script")
    CV_DESSINER_WORKFLOW()
    d:disposer("bas")
    pour chaque l dans cv.retours
      d:lien(l)
    suivant
  finsi
  && positions mémorisées (nœuds déplacés à la main)
  pour chaque k, pos dans cv.positions
    essayer
      d:position(k, pos.x, pos.y)
    capturer e
    finessayer
  suivant
  d:suspendre(faux)
  d:ajuster(70)
retourner

&& --- Workflow ---

procedure CV_DESSINER_WORKFLOW
  locale d = cv.diag
  locale M = cv.modele
  locale lignes = {}
  locale titre = "● Début"
  locale sous = "script"
  si M.entete <> nul
    sous = minuscule(M.entete.genre) + " " + M.entete.nom
    pour chaque p dans M.entete.params
      inserer(lignes, {texte = "🏷 " + p.nom + " " + p.type + sisinon(p.sortie, " OUTPUT", ""), detail = sisinon(p.defaut <> "", "= " + p.defaut, "")})
    suivant
  finsi
  d:noeud{id = "debut", titre = titre, soustitre = sous, lignes = lignes, couleur = "#334155", forme = sisinon(#lignes > 0, "table", "boite")}
  cv.wf["debut"] = {genre = "ENTETE"}
  locale r = CV_WF_LISTE(M.corps, "debut", "")
  d:noeud{id = "fin", titre = "◉ Fin", soustitre = "", couleur = "#334155", forme = "boite"}
  CV_WF_LIEN(r.id, "fin", r.lib)
retourner

procedure CV_WF_LIEN(de, a, lib)
  locale coul = "#94A3B8"
  faire cas
  cas lib = "vrai" ou lib = "essai" ou lib = "itération"
    coul = "#22C55E"
  cas lib = "faux" ou lib = "sinon"
    coul = "#F59E0B"
  cas lib = "erreur"
    coul = "#EF4444"
  fincas
  cv.diag:lien{de = de, a = a, fleche = vrai, libelle = sisinon(lib = nul, "", lib), couleur = coul, pointille = lib = "erreur"}
retourner

fonction CV_WF_LISTE(liste, de, lib)
  && dessine une suite d'instructions à partir du nœud de ; renvoie {id, lib} de la sortie
  locale cour = {id = de, lib = lib}
  pour chaque nd dans liste
    cour = CV_WF_NOEUD(nd, cour.id, cour.lib)
  suivant
retourner cour

fonction CV_WF_ID(nd)
retourner "n" + nd.id

procedure CV_WF_BOITE(nd, titre, sous, lignes)
  locale id = CV_WF_ID(nd)
  locale avec = cv.details et lignes <> nul et #lignes > 0
  cv.diag:noeud{id = id, titre = titre, soustitre = sous, lignes = sisinon(avec, lignes, {}), couleur = MV_COULEUR(nd.genre), ;
                forme = sisinon(avec, "table", "boite"), pastille = sisinon(#nd.comm > 0, "✎", "")}
  cv.wf[id] = {id = nd.id}
retourner

fonction CV_WF_NOEUD(nd, de, lib)
  locale g = nd.genre
  locale id = CV_WF_ID(nd)
  locale titre = MV_ICONE(g) + " " + MV_LIBELLE(g)
  faire cas
  cas g = "IF"
    CV_WF_BOITE(nd, titre, MV_RESUME(nd), {nd.props.condition})
    CV_WF_LIEN(de, id, lib)
    locale ra = CV_WF_LISTE(nd.alors, id, "vrai")
    locale rs = CV_WF_LISTE(nd.sinon, id, "faux")
    locale j = "j" + nd.id
    cv.diag:noeud{id = j, titre = "◆", soustitre = "fin si", couleur = "#1E293B", forme = "boite"}
    CV_WF_LIEN(ra.id, j, ra.lib)
    CV_WF_LIEN(rs.id, j, rs.lib)
    retourner {id = j, lib = ""}
  cas g = "CASE"
    locale conds = {}
    pour chaque b dans nd.branches
      inserer(conds, b.condition)
    suivant
    CV_WF_BOITE(nd, titre, MV_RESUME(nd), conds)
    CV_WF_LIEN(de, id, lib)
    locale j = "j" + nd.id
    cv.diag:noeud{id = j, titre = "◆", soustitre = "fin du choix", couleur = "#1E293B", forme = "boite"}
    pour chaque b dans nd.branches
      locale rb = CV_WF_LISTE(b.corps, id, COURT(b.condition, 22))
      CV_WF_LIEN(rb.id, j, rb.lib)
    suivant
    locale rs = CV_WF_LISTE(nd.sinon, id, "sinon")
    CV_WF_LIEN(rs.id, j, rs.lib)
    retourner {id = j, lib = ""}
  cas g = "WHILE" ou g = "CURSOR" ou g = "FOREACH"
    locale lg = {}
    si g = "WHILE"
      inserer(lg, nd.props.condition)
    sinon
      inserer(lg, COURT(nd.props.requete, 60))
      inserer(lg, "INTO " + nd.props.variables)
    finsi
    CV_WF_BOITE(nd, titre, MV_RESUME(nd), lg)
    CV_WF_LIEN(de, id, lib)
    locale rc = CV_WF_LISTE(nd.corps, id, "itération")
    si rc.id <> id
      && retour de boucle : tracé après la disposition (il ne doit pas compter dans les couches)
      inserer(cv.retours, {de = rc.id, a = id, fleche = vrai, libelle = "boucle", couleur = "#0891B2", pointille = vrai})
    finsi
    retourner {id = id, lib = "fin"}
  cas g = "TRY"
    CV_WF_BOITE(nd, "🛡 TRY", MV_RESUME(nd), {})
    CV_WF_LIEN(de, id, lib)
    locale re = CV_WF_LISTE(nd.essai, id, "essai")
    locale c = "c" + nd.id
    cv.diag:noeud{id = c, titre = "⚠ CATCH", soustitre = #nd.capture + " instruction(s)", couleur = "#9F1239", forme = "boite"}
    cv.wf[c] = {id = nd.id, catch = vrai}
    CV_WF_LIEN(id, c, "erreur")
    locale rk = CV_WF_LISTE(nd.capture, c, "")
    locale j = "j" + nd.id
    cv.diag:noeud{id = j, titre = "◆", soustitre = "fin TRY", couleur = "#1E293B", forme = "boite"}
    CV_WF_LIEN(re.id, j, re.lib)
    CV_WF_LIEN(rk.id, j, rk.lib)
    retourner {id = j, lib = ""}
  fincas
  CV_WF_BOITE(nd, titre, MV_RESUME(nd), CV_LIGNES_DETAIL(nd))
  CV_WF_LIEN(de, id, lib)
retourner {id = id, lib = ""}

fonction CV_LIGNES_DETAIL(nd)
  && lignes affichées en mode « Détails »
  locale g = nd.genre
  locale p = nd.props
  locale r = {}
  faire cas
  cas g = "SELECT" ou g = "UPDATE" ou g = "DELETE"
    si g = "SELECT"
      pour chaque c dans p.colonnes
        inserer(r, CV_AGG_ICONE(c) + COURT(c, 50))
      suivant
    sinonsi g = "UPDATE"
      pour chaque a dans p.affectations
        inserer(r, "SET " + COURT(a, 50))
      suivant
    finsi
    si p.from <> ""
      inserer(r, "FROM " + COURT(p.from, 46))
    finsi
    pour chaque j dans p.jointures
      inserer(r, MV_ICONE(CV_CLE_JOINTURE(j.type)) + " " + COURT(j.source, 40))
    suivant
    pour chaque w dans p.where
      inserer(r, "⌕ " + COURT(w, 48))
    suivant
    si #p.groupby > 0
      inserer(r, "🗂 " + COURT(joindre(p.groupby, ", "), 48))
    finsi
  cas g = "INSERT" ou g = "JOURNAL"
    inserer(r, "→ " + p.cible)
    si p.colonnes <> ""
      inserer(r, "(" + COURT(p.colonnes, 50) + ")")
    finsi
    inserer(r, p.mode + sisinon(p.mode = "SELECT" et p.select <> nul, " FROM " + COURT(p.select.from, 40), " " + COURT(p.valeurs, 40)))
  cas g = "MERGE"
    inserer(r, "USING " + COURT(p.source, 46))
    inserer(r, "ON " + COURT(p.condition, 46))
    pour chaque c dans p.clauses
      inserer(r, COURT(c, 52))
    suivant
  cas g = "DECLARE"
    pour chaque v dans p.variables
      inserer(r, v)
    suivant
  cas g = "EXEC"
    inserer(r, COURT(p.arguments, 60))
  fincas
retourner r

fonction CV_AGG_ICONE(c)
  locale u = majuscule(rogner(c))
  faire cas
  cas contient(u, "SUM(")
    retourner "∑ "
  cas contient(u, "COUNT(") ou contient(u, "COUNT_BIG(")
    retourner "# "
  cas contient(u, "AVG(")
    retourner "μ "
  cas contient(u, "MAX(")
    retourner "▲ "
  cas contient(u, "MIN(")
    retourner "▼ "
  fincas
retourner ""

fonction CV_CLE_JOINTURE(t)
  locale u = majuscule(t)
  faire cas
  cas contient(u, "LEFT")
    retourner "LEFT"
  cas contient(u, "RIGHT")
    retourner "RIGHT"
  cas contient(u, "FULL")
    retourner "FULL"
  cas contient(u, "CROSS") ou contient(u, "APPLY")
    retourner "CROSS"
  fincas
retourner "INNER"

&& --- Pipeline ---

fonction CV_EST_REQUETE(nd)
  locale g = nd.genre
retourner g = "SELECT" ou g = "INSERT" ou g = "JOURNAL" ou g = "UPDATE" ou g = "DELETE" ou g = "MERGE" ou g = "CURSOR" ou g = "FOREACH"

procedure CV_DESSINER_PIPELINE
  locale liste = {}
  si cv.sel <> nul et CV_EST_REQUETE(cv.sel)
    inserer(liste, cv.sel)
  sinon
    locale ids = {}
    pour chaque k, e dans cv.modele.index
      si CV_EST_REQUETE(e.noeud)
        inserer(ids, e.noeud.id)
      finsi
    suivant
    trier(ids)
    pour chaque i dans ids
      inserer(liste, cv.modele.index[chaine(i)].noeud)
    suivant
  finsi
  si #liste = 0
    cv.diag:noeud{id = "vide", titre = "Aucune requête", soustitre = "insérez un SELECT, INSERT, UPDATE…", couleur = "#334155", forme = "boite"}
    retourner
  finsi
  pour chaque nd dans liste
    CV_PIPE_REQUETE(nd)
  suivant
retourner

fonction CV_PIPE_NOEUD(nd, k, titre, sous, lignes, couleur, sousq, cle)
  && nœud du pipeline ; un clic ouvre la propriété « cle » de la requête
  locale id = "p" + nd.id + "_" + k
  cv.diag:noeud{id = id, titre = titre, soustitre = sous, lignes = sisinon(lignes = nul, {}, lignes), couleur = couleur, ;
                forme = sisinon(lignes <> nul et #lignes > 0, "table", "boite")}
  cv.pipe[id] = {id = nd.id, sous = sousq, cle = cle}
retourner id

fonction CV_GENRE_SOURCE(src)
  && TABLE, VIEW (d'après l'entrepôt), TEMP, VARTABLE, SOUSREQ, FUNCTION
  si src.genre <> "TABLE"
    retourner src.genre
  finsi
  locale cle = majuscule(DERNIER(remplacertexte(remplacertexte(src.nom, "[", ""), "]", "")))
  locale g = cv.genres[cle]
  si g = nul
    g = "TABLE"
    essayer
      si RV(nul, "select count(*) from objets where upper(nom) = ? and genre = 'VUE'", {cle}) > 0
        g = "VIEW"
      finsi
    capturer e
    finessayer
    cv.genres[cle] = g
  finsi
retourner g

fonction CV_PIPE_SOURCE(nd, k, src, sousq, cle)
  locale g = CV_GENRE_SOURCE(src)
  locale coul = sisinon(g = "VIEW", "#0D9488", sisinon(g = "TEMP" ou g = "VARTABLE", "#57534E", sisinon(g = "SOUSREQ", "#6D28D9", "#1D4ED8")))
retourner CV_PIPE_NOEUD(nd, k, MV_ICONE(g) + " " + COURT(src.nom, 30), sisinon(src.alias <> "", "alias " + src.alias, minuscule(g)), nul, coul, sousq, cle)

fonction CV_PIPE_LECTURE(nd, q, sousq, k0)
  && sources → jointures → WHERE → GROUP BY → HAVING → SELECT → ORDER BY ; renvoie {id, k}
  locale k = k0
  locale cour = nul
  si q.from <> nul et q.from <> ""
    k += 1
    cour = CV_PIPE_SOURCE(nd, k, MV_SOURCE(decouper(q.from, ",")[1]), sousq, "FROM")
  finsi
  pour chaque j dans q.jointures
    k += 1
    locale s = CV_PIPE_SOURCE(nd, k, MV_SOURCE(j.source), sousq, "JOINTURES")
    k += 1
    locale cj = CV_CLE_JOINTURE(j.type)
    locale jn = CV_PIPE_NOEUD(nd, k, MV_ICONE(cj) + " " + j.type, COURT(j.condition, 40), sisinon(cv.details et j.condition <> "", {j.condition}, nul), ;
                              "#0369A1", sousq, "JOINTURES")
    si cour <> nul
      cv.diag:lien{de = cour, a = jn, fleche = vrai, couleur = "#94A3B8"}
    finsi
    cv.diag:lien{de = s, a = jn, fleche = vrai, couleur = "#94A3B8"}
    cour = jn
  suivant
  si #q.where > 0
    k += 1
    locale w = CV_PIPE_NOEUD(nd, k, "⌕ WHERE", #q.where + " condition(s)", q.where, "#B45309", sousq, "WHERE")
    CV_PIPE_LIEN(cour, w)
    cour = w
  finsi
  locale aggs = {}
  pour chaque c dans q.colonnes
    si CV_AGG_ICONE(c) <> ""
      inserer(aggs, CV_AGG_ICONE(c) + COURT(c, 40))
    finsi
  suivant
  si #q.groupby > 0
    k += 1
    locale lg = {}
    pour chaque gcol dans q.groupby
      inserer(lg, "🗂 " + gcol)
    suivant
    pour chaque a dans aggs
      inserer(lg, a)
    suivant
    locale gb = CV_PIPE_NOEUD(nd, k, "🗂 GROUP BY", #q.groupby + " clé(s) · " + #aggs + " agrégat(s)", lg, "#7C2D12", sousq, "GROUPBY")
    CV_PIPE_LIEN(cour, gb)
    cour = gb
  finsi
  si q.having <> ""
    k += 1
    locale h = CV_PIPE_NOEUD(nd, k, "📊 HAVING", COURT(q.having, 40), nul, "#9A3412", sousq, "HAVING")
    CV_PIPE_LIEN(cour, h)
    cour = h
  finsi
  k += 1
  locale lc = {}
  pour chaque c dans q.colonnes
    inserer(lc, CV_AGG_ICONE(c) + COURT(c, 50))
  suivant
  locale sel = CV_PIPE_NOEUD(nd, k, "🔍 SELECT" + sisinon(q.distinct, " DISTINCT", "") + sisinon(q.top <> "", " TOP " + q.top, ""), ;
                             #q.colonnes + " colonne(s)", lc, "#2563EB", sousq, "COLONNES")
  CV_PIPE_LIEN(cour, sel)
  cour = sel
  si #q.orderby > 0
    k += 1
    locale o = CV_PIPE_NOEUD(nd, k, "↕ ORDER BY", COURT(joindre(q.orderby, ", "), 40), nul, "#475569", sousq, "ORDERBY")
    CV_PIPE_LIEN(cour, o)
    cour = o
  finsi
retourner {id = cour, k = k}

procedure CV_PIPE_LIEN(de, a)
  si de <> nul
    cv.diag:lien{de = de, a = a, fleche = vrai, couleur = "#94A3B8"}
  finsi
retourner

procedure CV_PIPE_REQUETE(nd)
  locale g = nd.genre
  locale p = nd.props
  locale k = 0
  faire cas
  cas g = "SELECT"
    locale r = CV_PIPE_LECTURE(nd, p, nul, 0)
    si p.into <> ""
      locale ins = CV_PIPE_NOEUD(nd, r.k + 1, "✚ INTO", "crée la table", nul, "#16A34A", nul, "INTO")
      CV_PIPE_LIEN(r.id, ins)
      locale t = CV_PIPE_SOURCE(nd, r.k + 2, MV_SOURCE(p.into), nul, "INTO")
      CV_PIPE_LIEN(ins, t)
    finsi
  cas g = "INSERT" ou g = "JOURNAL"
    locale dern = nul
    k = 0
    si p.mode = "SELECT" et p.select <> nul
      locale r = CV_PIPE_LECTURE(nd, p.select, "select", 0)
      dern = r.id
      k = r.k
    sinon
      k = 1
      dern = CV_PIPE_NOEUD(nd, 1, "≡ " + p.mode, COURT(p.valeurs, 40), nul, "#57534E", nul, "SOURCE")
    finsi
    locale ins = CV_PIPE_NOEUD(nd, k + 1, MV_ICONE(g) + " " + MV_LIBELLE(g), COURT(p.colonnes, 40), nul, MV_COULEUR(g), nul, "COLONNES")
    CV_PIPE_LIEN(dern, ins)
    locale t = CV_PIPE_SOURCE(nd, k + 2, MV_SOURCE(p.cible), nul, "CIBLE")
    CV_PIPE_LIEN(ins, t)
  cas g = "UPDATE" ou g = "DELETE"
    locale r = nul
    si p.from = ""
      k = 1
      locale src = CV_PIPE_SOURCE(nd, 1, MV_SOURCE(p.cible), nul, "CIBLE")
      r = {id = src, k = 1}
      si #p.where > 0
        locale w = CV_PIPE_NOEUD(nd, 2, "⌕ WHERE", #p.where + " condition(s)", p.where, "#B45309", nul, "WHERE")
        CV_PIPE_LIEN(src, w)
        r = {id = w, k = 2}
      finsi
    sinon
      r = CV_PIPE_LECTURE_ECRITURE(nd, p)
    finsi
    locale lg = {}
    si g = "UPDATE"
      pour chaque a dans p.affectations
        inserer(lg, "✎ " + COURT(a, 50))
      suivant
    finsi
    locale op = CV_PIPE_NOEUD(nd, r.k + 1, MV_ICONE(g) + " " + g, COURT(p.cible, 36), lg, MV_COULEUR(g), nul, sisinon(g = "UPDATE", "AFFECTATIONS", "CIBLE"))
    CV_PIPE_LIEN(r.id, op)
    locale t = CV_PIPE_SOURCE(nd, r.k + 2, MV_SOURCES_REQUETE(nd).cible, nul, "CIBLE")
    CV_PIPE_LIEN(op, t)
  cas g = "MERGE"
    locale s = CV_PIPE_SOURCE(nd, 1, MV_SOURCE(p.source), nul, "SOURCE")
    locale c = CV_PIPE_SOURCE(nd, 2, MV_SOURCE(p.cible), nul, "CIBLE")
    locale lg = {"ON " + COURT(p.condition, 50)}
    pour chaque cl dans p.clauses
      inserer(lg, COURT(cl, 56))
    suivant
    locale mg = CV_PIPE_NOEUD(nd, 3, "⟳ MERGE", COURT(p.condition, 40), lg, MV_COULEUR(g), nul, "CLAUSES")
    CV_PIPE_LIEN(s, mg)
    CV_PIPE_LIEN(c, mg)
    locale t = CV_PIPE_SOURCE(nd, 4, MV_SOURCE(p.cible), nul, "CIBLE")
    CV_PIPE_LIEN(mg, t)
  cas g = "CURSOR" ou g = "FOREACH"
    si p.q <> nul
      locale r = CV_PIPE_LECTURE(nd, p.q, "q", 0)
      locale cu = CV_PIPE_NOEUD(nd, r.k + 1, MV_ICONE(g) + " " + MV_LIBELLE(g), p.curseur + " → " + COURT(p.variables, 30), nul, MV_COULEUR(g), nul, "VARIABLES")
      CV_PIPE_LIEN(r.id, cu)
    finsi
  fincas
retourner

fonction CV_PIPE_LECTURE_ECRITURE(nd, p)
  && UPDATE … FROM / DELETE … FROM : les sources sont celles du FROM
  locale q = {from = p.from, jointures = p.jointures, where = p.where, groupby = {}, having = "", colonnes = {}, orderby = {}, distinct = faux, top = ""}
  locale k = 0
  locale cour = nul
  k += 1
  cour = CV_PIPE_SOURCE(nd, k, MV_SOURCE(decouper(q.from, ",")[1]), nul, "FROM")
  pour chaque j dans q.jointures
    k += 1
    locale s = CV_PIPE_SOURCE(nd, k, MV_SOURCE(j.source), nul, "JOINTURES")
    k += 1
    locale jn = CV_PIPE_NOEUD(nd, k, MV_ICONE(CV_CLE_JOINTURE(j.type)) + " " + j.type, COURT(j.condition, 40), nul, "#0369A1", nul, "JOINTURES")
    CV_PIPE_LIEN(cour, jn)
    CV_PIPE_LIEN(s, jn)
    cour = jn
  suivant
  si #q.where > 0
    k += 1
    locale w = CV_PIPE_NOEUD(nd, k, "⌕ WHERE", #q.where + " condition(s)", q.where, "#B45309", nul, "WHERE")
    CV_PIPE_LIEN(cour, w)
    cour = w
  finsi
retourner {id = cour, k = k}

&&
&& Sélection : diagramme ⇄ code ⇄ propriétés
&&

procedure CV_SURLIGNER(nd, deplacer_code)
  && sélectionne le nœud dans le diagramme ; place le curseur du code sur sa première ligne
  essayer
    si cv.mode = "Metier"
      CV_METIER_SURLIGNER(nd)
    sinonsi cv.mode = "Pipeline"
      pour chaque k, e dans cv.pipe
        si e.id = nd.id
          cv.diag:selectionner(k)
          sortir
        finsi
      suivant
    sinon
      cv.diag:selectionner(CV_WF_ID(nd))
    finsi
  capturer e
  finessayer
  si deplacer_code et nd.l1 <> nul
    cv.charge = vrai
    essayer
      cv.ed:aller(nd.l1, 1, cv.uid)
    capturer e
    finessayer
    cv.charge = faux
  finsi
retourner

procedure CV_DIAG_CHOIX(ev)
  locale id = ev.texte
  si id = nul ou id = "" ou commencepar(id, "lien:")
    retourner
  finsi
  si cv.mode = "Metier"
    CV_METIER_CHOIX(ev)
    retourner
  finsi
  cv.cible = nul
  cv.prop_cle = nul
  si id = "debut"
    cv.sel = nul
    cv.cible = {entete = vrai}
    CV_PROPRIETES()
    si cv.modele.entete <> nul
      cv.ed:aller(cv.modele.entete.l1, 1, cv.uid)
    finsi
    retourner
  finsi
  locale e = nul
  si cv.mode = "Pipeline"
    locale pe = cv.pipe[id]
    si pe <> nul
      e = cv.modele.index[chaine(pe.id)]
      cv.cible = {sous = pe.sous, cle = pe.cle}
      cv.prop_cle = pe.cle
    finsi
  sinon
    locale w = cv.wf[id]
    si w = nul et commencepar(id, "j")
      w = {id = nombre(souschaine(id, 2))}
    finsi
    si w <> nul et w.id <> nul
      e = cv.modele.index[chaine(w.id)]
    finsi
  finsi
  si e = nul
    retourner
  finsi
  cv.sel = e.noeud
  CV_PROPRIETES()
  si cv.sel.l1 <> nul
    cv.charge = vrai
    essayer
      cv.ed:aller(cv.sel.l1, 1, cv.uid)
    capturer e2
    finessayer
    cv.charge = faux
  finsi
retourner

procedure CV_DIAG_ACTION(ev)
  locale a = cv.diag:action()
  si a = nul
    retourner
  finsi
  si cv.mode = "Metier"
    CV_METIER_TRAITER(a)
    retourner
  finsi
  faire cas
  cas a.action = "deplace"
    cv.positions[a.id] = {x = a.x, y = a.y}
  cas a.action = "supprimer"
    locale id = a.id
    si commencepar(id, "lien:")
      CV_DESSINER()
      retourner
    finsi
    locale w = cv.wf[id]
    si cv.mode = "Pipeline"
      w = cv.pipe[id]
    finsi
    si w <> nul et w.id <> nul
      cv.sel = cv.modele.index[chaine(w.id)].noeud
      CV_SUPPRIMER()
    sinon
      CV_DESSINER()
    finsi
  cas a.action = "lien"
    && un lien tiré entre deux instructions : déplacer la première juste après la seconde
    CV_LIEN_DEPLACER(a.de, a.a)
  fincas
retourner

procedure CV_LIEN_DEPLACER(de, vers)
  locale wd = cv.wf[de]
  locale wa = cv.wf[vers]
  si cv.mode <> "Workflow" ou wd = nul ou wa = nul ou wd.id = nul ou wa.id = nul ou wd.id = wa.id
    CV_DESSINER()
    STATUT("Pour réordonner : tirez un lien d'une instruction vers celle qu'elle doit suivre, ou utilisez ⬆ ⬇.")
    retourner
  finsi
  locale src = cv.modele.index[chaine(wd.id)]
  locale dst = cv.modele.index[chaine(wa.id)]
  && pas de déplacement d'un bloc dans lui-même
  si commencepar(dst.noeud.chemin + "/", src.noeud.chemin + "/")
    CV_DESSINER()
    retourner
  finsi
  locale nd = src.noeud
  retirer(src.liste, src.pos)
  MV_NUMEROTER(cv.modele)
  locale d2 = cv.modele.index[chaine(dst.noeud.id)]
  inserer(d2.liste, nd, d2.pos + 1)
  MV_NUMEROTER(cv.modele)
  CV_APPLIQUER(nd.chemin)
  STATUT("Instruction déplacée après « " + MV_LIBELLE(dst.noeud.genre) + " ».")
retourner

&&
&& Panneau de propriétés
&&

fonction CV_CIBLE_PROPS()
  && table de propriétés éditée : celle du nœud, ou la requête imbriquée (INSERT … SELECT, curseur)
  si cv.sel = nul
    retourner nul
  finsi
  si cv.cible <> nul et cv.cible.sous = "select" et cv.sel.props.select <> nul
    retourner {p = cv.sel.props.select, genre = "SELECT"}
  finsi
  si cv.cible <> nul et cv.cible.sous = "q" et cv.sel.props.q <> nul
    retourner {p = cv.sel.props.q, genre = "SELECT"}
  finsi
retourner {p = cv.sel.props, genre = cv.sel.genre}

fonction CV_DESC(cle, libelle, valeur, forme)
  && forme : texte, liste (une ligne par élément), bool (oui / non)
retourner {cle = cle, libelle = libelle, valeur = valeur, forme = forme}

fonction CV_DESCRIPTEURS()
  && propriétés modifiables de la sélection
  locale r = {}
  si cv.cible <> nul et cv.cible.entete
    locale e = cv.modele.entete
    si e = nul
      inserer(r, CV_DESC("CONVERTIR", "Procédure", "non (script) — saisir un nom pour créer la procédure", "texte"))
      retourner r
    finsi
    inserer(r, CV_DESC("NOM", "Nom", e.nom, "texte"))
    inserer(r, CV_DESC("ORDRE", "Instruction", e.ordre, "texte"))
    locale lp = {}
    pour chaque p dans e.params
      inserer(lp, MV_PARAM_TEXTE(p))
    suivant
    inserer(r, CV_DESC("PARAMS", "Paramètres", lp, "liste"))
    inserer(r, CV_DESC("OPTIONS", "Options (WITH)", e.options, "texte"))
    inserer(r, CV_DESC("COMMENTAIRE", "Commentaire", cv.modele.commentaire, "liste"))
    retourner r
  finsi
  locale c = CV_CIBLE_PROPS()
  si c = nul
    retourner r
  finsi
  locale p = c.p
  locale g = c.genre
  faire cas
  cas g = "SELECT"
    inserer(r, CV_DESC("DISTINCT", "DISTINCT", p.distinct, "bool"))
    inserer(r, CV_DESC("TOP", "TOP", p.top, "texte"))
    inserer(r, CV_DESC("COLONNES", "Colonnes", p.colonnes, "liste"))
    inserer(r, CV_DESC("INTO", "INTO (table créée)", p.into, "texte"))
    CV_DESC_SOURCES(r, p)
    inserer(r, CV_DESC("GROUPBY", "GROUP BY", p.groupby, "liste"))
    inserer(r, CV_DESC("HAVING", "HAVING", p.having, "texte"))
    inserer(r, CV_DESC("ORDERBY", "ORDER BY", p.orderby, "liste"))
    inserer(r, CV_DESC("SUITE", "UNION / OPTION…", p.suite, "texte"))
    inserer(r, CV_DESC("CTE", "WITH (CTE)", p.cte, "texte"))
  cas g = "INSERT" ou g = "JOURNAL"
    inserer(r, CV_DESC("CIBLE", "Table cible", p.cible, "texte"))
    inserer(r, CV_DESC("COLONNES", "Colonnes", p.colonnes, "texte"))
    inserer(r, CV_DESC("SOURCE", "Source (" + p.mode + ")", CV_SOURCE_INSERT(p), "liste"))
    inserer(r, CV_DESC("OUTPUT", "OUTPUT", p.output, "texte"))
    inserer(r, CV_DESC("CTE", "WITH (CTE)", p.cte, "texte"))
  cas g = "UPDATE"
    inserer(r, CV_DESC("TOP", "TOP", p.top, "texte"))
    inserer(r, CV_DESC("CIBLE", "Table cible", p.cible, "texte"))
    inserer(r, CV_DESC("AFFECTATIONS", "SET", p.affectations, "liste"))
    inserer(r, CV_DESC("OUTPUT", "OUTPUT", p.output, "texte"))
    CV_DESC_SOURCES(r, p)
    inserer(r, CV_DESC("CTE", "WITH (CTE)", p.cte, "texte"))
  cas g = "DELETE"
    inserer(r, CV_DESC("TOP", "TOP", p.top, "texte"))
    inserer(r, CV_DESC("CIBLE", "Table cible", p.cible, "texte"))
    inserer(r, CV_DESC("OUTPUT", "OUTPUT", p.output, "texte"))
    CV_DESC_SOURCES(r, p)
    inserer(r, CV_DESC("CTE", "WITH (CTE)", p.cte, "texte"))
  cas g = "MERGE"
    inserer(r, CV_DESC("CIBLE", "Cible", p.cible, "texte"))
    inserer(r, CV_DESC("SOURCE", "USING", p.source, "texte"))
    inserer(r, CV_DESC("CONDITION", "ON", p.condition, "texte"))
    inserer(r, CV_DESC("CLAUSES", "WHEN …", p.clauses, "liste"))
    inserer(r, CV_DESC("OUTPUT", "OUTPUT", p.output, "texte"))
    inserer(r, CV_DESC("CTE", "WITH (CTE)", p.cte, "texte"))
  cas g = "DECLARE"
    inserer(r, CV_DESC("VARIABLES", "Variables", p.variables, "liste"))
  cas g = "DECLARE_CURSOR"
    inserer(r, CV_DESC("CURSEUR", "Curseur", p.curseur, "texte"))
    inserer(r, CV_DESC("OPTIONS", "Options", p.options, "texte"))
    inserer(r, CV_DESC("REQUETE", "Requête", p.requete, "texte"))
  cas g = "SET"
    inserer(r, CV_DESC("VARIABLE", "Variable", p.variable, "texte"))
    inserer(r, CV_DESC("OPERATEUR", "Opérateur", p.operateur, "texte"))
    inserer(r, CV_DESC("VALEUR", "Valeur", p.valeur, "texte"))
  cas g = "OPTION" ou g = "SQL"
    inserer(r, CV_DESC("TEXTE", "Instruction", p.texte, "texte"))
  cas g = "EXEC"
    inserer(r, CV_DESC("RETOUR", "Code retour (@var)", p.retour, "texte"))
    inserer(r, CV_DESC("PROCEDURE", "Procédure", p.procedure, "texte"))
    inserer(r, CV_DESC("ARGUMENTS", "Arguments", p.arguments, "texte"))
  cas g = "IF" ou g = "WHILE"
    inserer(r, CV_DESC("CONDITION", "Condition", p.condition, "texte"))
  cas g = "CASE"
    pour k = 1 a #cv.sel.branches
      inserer(r, CV_DESC("B" + k, "Condition " + k, cv.sel.branches[k].condition, "texte"))
    suivant
    inserer(r, CV_DESC("AJOUT", "Nouvelle condition", "", "texte"))
  cas g = "CURSOR" ou g = "FOREACH"
    inserer(r, CV_DESC("CURSEUR", "Curseur", p.curseur, "texte"))
    inserer(r, CV_DESC("REQUETE", "Requête parcourue", p.requete, "texte"))
    inserer(r, CV_DESC("VARIABLES", "Variables (INTO)", p.variables, "texte"))
    inserer(r, CV_DESC("OPTIONS", "Options", p.options, "texte"))
  cas g = "BEGIN_TRAN" ou g = "COMMIT" ou g = "ROLLBACK" ou g = "SAVE"
    inserer(r, CV_DESC("NOM", "Nom (facultatif)", p.nom, "texte"))
  cas g = "THROW"
    inserer(r, CV_DESC("NUMERO", "Numéro (vide : relancer)", p.numero, "texte"))
    inserer(r, CV_DESC("MESSAGE", "Message", p.message, "texte"))
    inserer(r, CV_DESC("ETAT", "État", p.etat, "texte"))
  cas g = "RAISERROR"
    inserer(r, CV_DESC("ARGUMENTS", "Arguments", p.arguments, "texte"))
    inserer(r, CV_DESC("OPTIONS", "WITH", p.options, "texte"))
  cas g = "PRINT"
    inserer(r, CV_DESC("MESSAGE", "Message", p.message, "texte"))
  cas g = "RETURN"
    inserer(r, CV_DESC("VALEUR", "Valeur", p.valeur, "texte"))
  fincas
  si cv.cible = nul ou cv.cible.sous = nul
    inserer(r, CV_DESC("COMMENTAIRE", "Commentaire", cv.sel.comm, "liste"))
  finsi
retourner r

procedure CV_DESC_SOURCES(r, p)
  inserer(r, CV_DESC("FROM", "FROM", p.from, "texte"))
  locale lj = {}
  pour chaque j dans p.jointures
    inserer(lj, j.type + " " + j.source + sisinon(j.condition <> "", " ON " + j.condition, ""))
  suivant
  inserer(r, CV_DESC("JOINTURES", "Jointures", lj, "liste"))
  inserer(r, CV_DESC("WHERE", "WHERE", p.where, "liste"))
retourner

fonction CV_SOURCE_INSERT(p)
  si p.mode = "SELECT" et p.select <> nul
    retourner MV_LIGNES_SELECT(p.select)
  finsi
  si p.mode = "VALUES"
    retourner {"VALUES " + p.valeurs}
  finsi
  si p.mode = "DEFAULT"
    retourner {"DEFAULT VALUES"}
  finsi
retourner {p.valeurs}

fonction CV_VALEUR_TEXTE(d, sep)
  && valeur d'un descripteur en texte (liste : éléments séparés par sep)
  faire cas
  cas d.forme = "liste"
    retourner joindre(sisinon(d.valeur = nul, {}, d.valeur), sep)
  cas d.forme = "bool"
    retourner sisinon(d.valeur = vrai, "oui", "non")
  fincas
retourner sisinon(d.valeur = nul, "", chaine(d.valeur))

procedure CV_PROPRIETES
  && remplit la grille des propriétés de la sélection
  cv.prop_lignes = CV_DESCRIPTEURS()
  locale lignes = {}
  pour chaque d dans cv.prop_lignes
    inserer(lignes, {d.libelle, CV_VALEUR_TEXTE(d, " ¦ ")})
  suivant
  cv.grille:remplacerlignes(lignes)
  si cv.cible <> nul et cv.cible.entete
    cv.titre_prop.libelle = "● En-tête" + sisinon(cv.modele.entete <> nul, " — " + cv.modele.entete.nom, "")
  sinonsi cv.sel <> nul
    cv.titre_prop.libelle = MV_ICONE(cv.sel.genre) + " " + MV_LIBELLE(cv.sel.genre) + sisinon(cv.cible <> nul et cv.cible.sous <> nul, " · requête source", "") + ;
                            "  (lignes " + cv.sel.l1 + "–" + cv.sel.l2 + ")"
  sinon
    cv.titre_prop.libelle = "Propriétés — sélectionnez un nœud (diagramme ou code)"
  finsi
  && propriété mise en avant (clic dans le pipeline) ou première
  locale i = 0
  pour k = 1 a #cv.prop_lignes
    si cv.prop_cle <> nul et cv.prop_lignes[k].cle = cv.prop_cle
      i = k
    finsi
  suivant
  si i = 0 et #cv.prop_lignes > 0
    i = 1
  finsi
  si i > 0
    essayer
      cv.grille:selectionner(i)
    capturer e
    finessayer
    CV_PROP_MONTRER(i)
  sinon
    cv.valeur.valeur = ""
    cv.prop_titre.libelle = "Valeur détaillée"
  finsi
retourner

procedure CV_PROP_MONTRER(i)
  si i = nul ou i < 1 ou i > #cv.prop_lignes
    retourner
  finsi
  locale d = cv.prop_lignes[i]
  cv.prop_cle = d.cle
  cv.prop_index = i
  cv.prop_titre.libelle = d.libelle + sisinon(d.forme = "liste", " — une ligne par élément", sisinon(d.forme = "bool", " — oui / non", ""))
  cv.valeur.valeur = CV_VALEUR_TEXTE(d, car(10))
  cv.aide.libelle = CV_AIDE_PROP(d.cle)
retourner

fonction CV_AIDE_PROP(cle)
  faire cas
  cas cle = "JOINTURES"
    retourner "ex. LEFT JOIN vente.FACTURE f ON f.CODE_CLIENT = c.CODE_CLIENT"
  cas cle = "WHERE"
    retourner "une condition par ligne (reliées par AND ; « OR … » prolonge la ligne précédente)"
  cas cle = "COLONNES"
    retourner "une colonne par ligne : expression [AS alias]"
  cas cle = "PARAMS"
    retourner "@Nom TYPE [= défaut] [OUTPUT]"
  cas cle = "COMMENTAIRE"
    retourner "lignes placées avant l'instruction (-- ajouté au besoin)"
  fincas
retourner ""

procedure CV_PROP_CHOIX(ev)
  CV_PROP_MONTRER(cv.grille:selection())
retourner

procedure CV_PROP_GRILLE(ev)
  && saisie directe dans la grille (listes : éléments séparés par « ¦ »)
  locale i = ev.index
  si i = nul ou i < 1 ou i > #cv.prop_lignes
    retourner
  finsi
  locale d = cv.prop_lignes[i]
  locale t = ev.texte
  si t = nul
    t = cv.grille:cellule(i, "valeur")
  finsi
  si d.forme = "liste"
    t = joindre(decouper(t, "¦"), car(10))
  finsi
  CV_PROP_FIXER(d, t)
retourner

procedure CV_PROP_APPLIQUER(ev)
  locale i = cv.prop_index
  si i = nul ou i < 1 ou i > #cv.prop_lignes
    STATUT("Choisissez une propriété dans la grille.")
    retourner
  finsi
  CV_PROP_FIXER(cv.prop_lignes[i], cv.valeur.valeur)
retourner

fonction CV_LIGNES(t)
  && texte multiligne → éléments non vides, sans virgule finale
  locale r = {}
  pour chaque l dans decouper(remplacertexte(sisinon(t = nul, "", t), car(13), ""), car(10))
    locale x = rogner(l)
    si finitpar(x, ",")
      x = rogner(gauche(x, #x - 1))
    finsi
    si x <> ""
      inserer(r, x)
    finsi
  suivant
retourner r

fonction CV_CONDITIONS(t)
  && une condition par ligne ; « AND » initial retiré, « OR … » rattaché à la précédente
  locale r = {}
  pour chaque x dans CV_LIGNES(t)
    locale u = majuscule(x)
    si commencepar(u, "AND ")
      inserer(r, rogner(souschaine(x, 5)))
    sinonsi commencepar(u, "OR ") et #r > 0
      r[#r] = r[#r] + " " + x
    sinon
      inserer(r, x)
    finsi
  suivant
retourner r

procedure CV_PROP_FIXER(d, t)
  && applique une valeur au modèle puis régénère le T-SQL
  locale cle = d.cle
  t = sisinon(t = nul, "", t)
  locale une = rogner(joindre(CV_LIGNES(t), " "))
  && en-tête
  si cv.cible <> nul et cv.cible.entete
    locale e = cv.modele.entete
    faire cas
    cas cle = "CONVERTIR"
      si une <> "" et non commencepar(une, "non (")
        CV_EN_PROCEDURE(une)
      finsi
      retourner
    cas cle = "NOM"
      e.nom = une
    cas cle = "ORDRE"
      e.ordre = majuscule(une)
    cas cle = "OPTIONS"
      e.options = une
    cas cle = "PARAMS"
      e.params = {}
      pour chaque x dans CV_LIGNES(t)
        inserer(e.params, MV_PARAM(x))
      suivant
    cas cle = "COMMENTAIRE"
      cv.modele.commentaire = CV_COMMENTAIRE(t)
    fincas
    e.genre = "PROCEDURE"
    CV_APPLIQUER(nul)
    cv.cible = {entete = vrai}
    CV_PROPRIETES()
    retourner
  finsi
  si cv.sel = nul
    retourner
  finsi
  locale nd = cv.sel
  locale c = CV_CIBLE_PROPS()
  locale p = c.p
  locale g = c.genre
  faire cas
  cas cle = "COMMENTAIRE"
    nd.comm = CV_COMMENTAIRE(t)
  cas cle = "DISTINCT"
    p.distinct = commencepar(minuscule(une), "o") ou commencepar(minuscule(une), "v") ou majuscule(une) = "DISTINCT" ou une = "1"
  cas cle = "COLONNES" et g = "SELECT"
    p.colonnes = CV_LIGNES(t)
  cas cle = "COLONNES"
    p.colonnes = une
  cas cle = "WHERE"
    p.where = CV_CONDITIONS(t)
  cas cle = "GROUPBY"
    p.groupby = CV_LIGNES(t)
  cas cle = "ORDERBY"
    p.orderby = CV_LIGNES(t)
  cas cle = "JOINTURES"
    && relu par l'analyseur : FROM + jointures écrites à la suite
    p.from = rogner(p.from + " " + joindre(CV_LIGNES(t), " "))
    p.jointures = {}
  cas cle = "FROM"
    p.from = une
  cas cle = "AFFECTATIONS"
    p.affectations = CV_LIGNES(t)
  cas cle = "CLAUSES"
    p.clauses = CV_LIGNES(t)
  cas cle = "VARIABLES" et g = "DECLARE"
    p.variables = CV_LIGNES(t)
  cas cle = "SOURCE" et (g = "INSERT" ou g = "JOURNAL")
    p.mode = "TEXTE"
    p.valeurs = joindre(CV_LIGNES(t), car(10))
  cas commencepar(cle, "B") et g = "CASE" et nombre(souschaine(cle, 2)) <> nul
    locale k = nombre(souschaine(cle, 2))
    si une = ""
      && condition vidée : la branche disparaît
      retirer(nd.branches, k)
    sinon
      nd.branches[k].condition = une
    finsi
  cas cle = "AJOUT" et g = "CASE"
    si une <> ""
      inserer(nd.branches, {condition = une, corps = {}})
    finsi
  cas cle = "TEXTE" ou cle = "REQUETE" ou cle = "SUITE" ou cle = "CTE" ou cle = "CONDITION" ou cle = "VALEUR" ou cle = "ARGUMENTS"
    p[cle] = rogner(joindre(CV_LIGNES(t), car(10)))
  autrement
    p[cle] = une
  fincas
  && une requête parcourue modifiée : le curseur la relit
  si (g = "CURSOR" ou g = "FOREACH") et cle = "REQUETE"
    p.q = nul
  finsi
  locale ch = nd.chemin
  locale k_prop = cle
  locale cib = cv.cible
  CV_APPLIQUER(ch)
  cv.cible = cib
  cv.prop_cle = k_prop
  CV_PROPRIETES()
  STATUT("Propriété « " + d.libelle + " » appliquée : T-SQL régénéré.")
retourner

fonction CV_COMMENTAIRE(t)
  locale r = {}
  pour chaque x dans CV_LIGNES(t)
    si commencepar(x, "--") ou commencepar(x, "/*")
      inserer(r, x)
    sinon
      inserer(r, "-- " + x)
    finsi
  suivant
retourner r

procedure CV_EN_PROCEDURE(nom)
  && un script devient le corps d'une procédure
  cv.modele.entete = {genre = "PROCEDURE", ordre = "CREATE OR ALTER", nom = nom, params = {}, options = "", brut = "", bloc = vrai, l1 = 1, l2 = 1}
  CV_APPLIQUER(nul)
  cv.cible = {entete = vrai}
  CV_PROPRIETES()
retourner

&&
&& Opérations sur les nœuds : supprimer, monter, descendre, dupliquer
&&

fonction CV_ENTREE_SEL()
  si cv.sel = nul ou cv.modele = nul
    retourner nul
  finsi
retourner cv.modele.index[chaine(cv.sel.id)]

procedure CV_SUPPRIMER_EV(ev)
  CV_SUPPRIMER()
retourner

procedure CV_SUPPRIMER
  locale e = CV_ENTREE_SEL()
  si e = nul
    STATUT("Sélectionnez un nœud à supprimer.")
    retourner
  finsi
  locale lib = MV_LIBELLE(e.noeud.genre)
  retirer(e.liste, e.pos)
  locale ch = nul
  si #e.liste > 0
    locale voisin = e.liste[min(e.pos, #e.liste)]
    MV_NUMEROTER(cv.modele)
    ch = voisin.chemin
  finsi
  cv.sel = nul
  CV_APPLIQUER(ch)
  STATUT("« " + lib + " » supprimé.")
retourner

procedure CV_MONTER(ev)
  CV_DEPLACER(-1)
retourner

procedure CV_DESCENDRE(ev)
  CV_DEPLACER(1)
retourner

procedure CV_DEPLACER(sens)
  locale e = CV_ENTREE_SEL()
  si e = nul
    retourner
  finsi
  locale j = e.pos + sens
  si j < 1 ou j > #e.liste
    retourner
  finsi
  locale nd = e.liste[e.pos]
  e.liste[e.pos] = e.liste[j]
  e.liste[j] = nd
  MV_NUMEROTER(cv.modele)
  CV_APPLIQUER(nd.chemin)
retourner

procedure CV_DUPLIQUER(ev)
  locale e = CV_ENTREE_SEL()
  si e = nul
    retourner
  finsi
  locale W = {lignes = {}}
  MV_GEN_NOEUD(W, e.noeud, 0)
  locale copie = CV_NOEUDS_DE(joindre(W.lignes, car(10)))
  locale pos = e.pos
  pour chaque x dans copie
    pos += 1
    inserer(e.liste, x, pos)
  suivant
  MV_NUMEROTER(cv.modele)
  CV_APPLIQUER(sisinon(#copie > 0, copie[1].chemin, nul))
retourner

fonction CV_NOEUDS_DE(texte)
  && nœuds tirés d'un fragment de T-SQL (insertion, duplication)
  locale M = MV_ANALYSER(texte)
retourner M.corps

&&
&& Insertion depuis la palette
&&

procedure CV_PALETTE_AIDE(ev)
  locale code = cv.palette[ev.texte]
  si code = nul
    retourner
  finsi
  cv.palette_sel = ev.texte
  cv.aide.libelle = CV_AIDE_PALETTE(code)
retourner

fonction CV_AIDE_PALETTE(code)
  faire cas
  cas commencepar(code, "J_") ou code = "TABLE" ou code = "VIEW"
    retourner "Sur une requête sélectionnée : ajoute une jointure (condition tirée des clés étrangères) ; sinon un SELECT."
  cas commencepar(code, "F_") ou commencepar(code, "A_")
    retourner "S'applique à la requête sélectionnée (SELECT, UPDATE, DELETE)."
  cas commencepar(code, "M:")
    retourner "Ajoute l'objet métier : sur une requête sélectionnée, jointure de sa table ; sinon un SELECT."
  cas code = "PARAM"
    retourner "Ajoute un paramètre à la procédure (le script devient une procédure au besoin)."
  fincas
retourner "Double-clic : insère le nœud à la position choisie au-dessus de la palette."

procedure CV_PALETTE_INSERER(ev)
  locale code = nul
  si ev <> nul et ev.texte <> nul
    code = cv.palette[ev.texte]
  finsi
  si code = nul et cv.palette_sel <> nul
    code = cv.palette[cv.palette_sel]
  finsi
  si code = nul
    STATUT("Choisissez un nœud dans la palette.")
    retourner
  finsi
  si cv.modele = nul
    CV_CHARGER("", nul)
  finsi
  essayer
    CV_INSERER(code)
  capturer e
    STATUT("Insertion impossible : " + COURT(e, 200))
  finessayer
retourner

fonction CV_REQ_SEL()
  && requête sélectionnée (ou dont on a sélectionné la requête source), propriétés de lecture
  si cv.sel = nul
    retourner nul
  finsi
  locale g = cv.sel.genre
  si g = "SELECT" ou g = "UPDATE" ou g = "DELETE"
    retourner cv.sel.props
  finsi
  si (g = "INSERT" ou g = "JOURNAL") et cv.sel.props.select <> nul
    retourner cv.sel.props.select
  finsi
retourner nul

procedure CV_INSERER(code)
  locale q = CV_REQ_SEL()
  locale n = car(10)
  faire cas
  cas commencepar(code, "M:")
    CV_METIER_AJOUTER(souschaine(code, 3))
    retourner
  cas code = "PARAM"
    CV_AJOUTER_PARAM()
    retourner
  cas (code = "TABLE" ou code = "VIEW") et q <> nul
    CV_AJOUTER_JOINTURE(q, "INNER JOIN", nul)
    retourner
  cas commencepar(code, "J_")
    si q = nul
      STATUT("Sélectionnez d'abord la requête à laquelle ajouter la jointure.")
      retourner
    finsi
    CV_AJOUTER_JOINTURE(q, sisinon(code = "J_INNER", "INNER JOIN", sisinon(code = "J_LEFT", "LEFT JOIN", ;
                        sisinon(code = "J_RIGHT", "RIGHT JOIN", sisinon(code = "J_FULL", "FULL JOIN", "CROSS JOIN")))), nul)
    retourner
  cas commencepar(code, "F_") ou commencepar(code, "A_")
    si q = nul
      STATUT("Sélectionnez d'abord une requête (SELECT, UPDATE, DELETE, INSERT … SELECT).")
      retourner
    finsi
    CV_CLAUSE(q, code)
    retourner
  fincas
  && nouveau nœud : son T-SQL, relu par l'analyseur
  locale texte = CV_TEXTE_NOUVEAU(code)
  si texte = nul
    retourner
  finsi
  CV_INSERER_TEXTE(texte, code)
retourner

procedure CV_INSERER_TEXTE(texte, code)
  locale nouveaux = CV_NOEUDS_DE(texte)
  si #nouveaux = 0
    retourner
  finsi
  locale M = cv.modele
  locale pos_choix = cv.position:selection()
  locale e = CV_ENTREE_SEL()
  locale liste = M.corps
  locale pos = #M.corps + 1
  si e <> nul et pos_choix <> 6
    liste = e.liste
    pos = e.pos + 1
    faire cas
    cas pos_choix = 2
      pos = e.pos
    cas pos_choix = 3 ou pos_choix = 4
      locale sl = MV_SOUS_LISTES(e.noeud)
      si #sl > 0
        locale cible = sisinon(pos_choix = 3 ou #sl = 1, sl[1], sl[#sl])
        liste = cible.liste
        pos = #liste + 1
      finsi
    cas pos_choix = 5 et MV_COMPOSE(nouveaux[1])
      && englober : la sélection devient le premier bloc du nouveau nœud
      locale sel = e.noeud
      retirer(e.liste, e.pos)
      locale sl2 = MV_SOUS_LISTES(nouveaux[1])
      locale corps = sl2[1].liste
      tantque #corps > 0
        retirer(corps)
      fintantque
      inserer(corps, sel)
      pos = e.pos
    fincas
  finsi
  pour chaque x dans nouveaux
    inserer(liste, x, pos)
    pos += 1
  suivant
  MV_NUMEROTER(M)
  CV_APPLIQUER(nouveaux[1].chemin)
  STATUT(MV_LIBELLE(nouveaux[1].genre) + " inséré.")
retourner

fonction CV_DEMANDER(question, defaut)
  locale r = ui.demander(question, defaut)
  si r = nul
    retourner nul
  finsi
retourner rogner(r)

fonction CV_TEXTE_NOUVEAU(code)
  && T-SQL d'un nouveau nœud (questions minimales, valeurs proposées d'après l'entrepôt)
  locale n = car(10)
  faire cas
  cas code = "TABLE" ou code = "VIEW" ou code = "SELECT"
    locale t = CV_DEMANDER("Table ou vue lue :", CV_TABLE_PROPOSEE())
    si t = nul ou t = ""
      retourner nul
    finsi
    locale info = CV_TABLE_INFO(t)
    retourner "SELECT TOP (100) " + CV_COLONNES_TEXTE(info, CV_ALIAS(info.nom, {}), 8) + n + "FROM " + info.nom + " " + CV_ALIAS(info.nom, {}) + ";"
  cas code = "INSERT"
    locale t = CV_DEMANDER("Table alimentée :", CV_TABLE_PROPOSEE())
    si t = nul ou t = ""
      retourner nul
    finsi
    locale info = CV_TABLE_INFO(t)
    locale cols = {}
    locale vals = {}
    pour chaque c dans info.colonnes
      si non c.identite et #cols < 12
        inserer(cols, c.nom)
        inserer(vals, "NULL")
      finsi
    suivant
    si #cols = 0
      cols = {"Colonne1"}
      vals = {"NULL"}
    finsi
    retourner "INSERT INTO " + info.nom + " (" + joindre(cols, ", ") + ")" + n + "VALUES (" + joindre(vals, ", ") + ");"
  cas code = "UPDATE"
    locale t = CV_DEMANDER("Table modifiée :", CV_TABLE_PROPOSEE())
    si t = nul ou t = ""
      retourner nul
    finsi
    locale info = CV_TABLE_INFO(t)
    locale col = sisinon(#info.colonnes > 1, info.colonnes[2].nom, "Colonne1")
    retourner "UPDATE " + info.nom + n + "SET " + col + " = " + col + n + "WHERE " + info.pk + " = @" + remplacertexte(info.pk, " ", "") + ";"
  cas code = "DELETE"
    locale t = CV_DEMANDER("Table dont on supprime des lignes :", CV_TABLE_PROPOSEE())
    si t = nul ou t = ""
      retourner nul
    finsi
    locale info = CV_TABLE_INFO(t)
    retourner "DELETE FROM " + info.nom + n + "WHERE " + info.pk + " = @" + info.pk + ";"
  cas code = "MERGE"
    locale t = CV_DEMANDER("Table cible du MERGE :", CV_TABLE_PROPOSEE())
    si t = nul ou t = ""
      retourner nul
    finsi
    locale info = CV_TABLE_INFO(t)
    locale col = sisinon(#info.colonnes > 1, info.colonnes[2].nom, "Colonne1")
    retourner "MERGE INTO " + info.nom + " AS C" + n + "USING #SOURCE AS S ON C." + info.pk + " = S." + info.pk + n + ;
              "WHEN MATCHED THEN UPDATE SET C." + col + " = S." + col + n + ;
              "WHEN NOT MATCHED THEN INSERT (" + info.pk + ", " + col + ") VALUES (S." + info.pk + ", S." + col + ");"
  cas code = "PROCEDURE"
    locale p = CV_DEMANDER("Procédure appelée (EXEC) :", "dbo.SP_LOG")
    si p = nul ou p = ""
      retourner nul
    finsi
    retourner "EXEC " + p + CV_ARGUMENTS_PROC(p) + ";"
  cas code = "FUNCTION"
    locale f = CV_DEMANDER("Fonction appelée :", "dbo.FN_TTC(@Montant, @Taux)")
    si f = nul ou f = ""
      retourner nul
    finsi
    si non contient(f, "(")
      f = f + "()"
    finsi
    retourner "SET @Resultat = " + f + ";"
  cas code = "IF"
    locale c = CV_DEMANDER("Condition du IF :", "@@ROWCOUNT = 0")
    si c = nul
      retourner nul
    finsi
    retourner "IF " + c + n + "BEGIN" + n + "    PRINT N'(à compléter)';" + n + "END"
  cas code = "CASE"
    locale v = CV_DEMANDER("Valeur testée (choix multiple) :", "@Statut")
    si v = nul
      retourner nul
    finsi
    retourner "IF " + v + " = 'A'" + n + "    PRINT N'cas A';" + n + "ELSE IF " + v + " = 'B'" + n + "    PRINT N'cas B';" + n + ;
              "ELSE" + n + "    PRINT N'autres cas';"
  cas code = "WHILE"
    locale c = CV_DEMANDER("Condition de la boucle :", "@i <= @n")
    si c = nul
      retourner nul
    finsi
    retourner "WHILE " + c + n + "BEGIN" + n + "    PRINT N'(à compléter)';" + n + "    SET @i += 1;" + n + "END"
  cas code = "CURSOR" ou code = "FOREACH"
    locale t = CV_DEMANDER("Table parcourue ligne à ligne :", CV_TABLE_PROPOSEE())
    si t = nul ou t = ""
      retourner nul
    finsi
    locale info = CV_TABLE_INFO(t)
    locale var = "@" + remplacertexte(info.pk, " ", "")
    locale opts = sisinon(code = "FOREACH", "LOCAL FAST_FORWARD", "LOCAL STATIC READ_ONLY FORWARD_ONLY")
    locale nomc = sisinon(code = "FOREACH", "pour_chaque", "cur_") + minuscule(DERNIER(info.nom))
    retourner "DECLARE " + var + " " + info.type_pk + ";" + n + ;
              "DECLARE " + nomc + " CURSOR " + opts + " FOR SELECT " + info.pk + " FROM " + info.nom + ";" + n + ;
              "OPEN " + nomc + ";" + n + "FETCH NEXT FROM " + nomc + " INTO " + var + ";" + n + "WHILE @@FETCH_STATUS = 0" + n + "BEGIN" + n + ;
              "    PRINT " + var + ";" + n + "    FETCH NEXT FROM " + nomc + " INTO " + var + ";" + n + "END;" + n + ;
              "CLOSE " + nomc + ";" + n + "DEALLOCATE " + nomc + ";"
  cas code = "RETURN"
    retourner "RETURN 0;"
  cas code = "BEGIN_TRAN"
    retourner "BEGIN TRANSACTION;"
  cas code = "COMMIT"
    retourner "COMMIT TRANSACTION;"
  cas code = "ROLLBACK"
    retourner "IF @@TRANCOUNT > 0" + n + "    ROLLBACK TRANSACTION;"
  cas code = "SAVE"
    locale s = CV_DEMANDER("Nom du point de sauvegarde :", "point1")
    si s = nul ou s = ""
      retourner nul
    finsi
    retourner "SAVE TRANSACTION " + s + ";"
  cas code = "TRY"
    retourner "BEGIN TRY" + n + "    PRINT N'(à compléter)';" + n + "END TRY" + n + "BEGIN CATCH" + n + ;
              "    IF @@TRANCOUNT > 0" + n + "        ROLLBACK TRANSACTION;" + n + "    THROW;" + n + "END CATCH;"
  cas code = "THROW"
    locale m = CV_DEMANDER("Message de l'erreur levée :", "Traitement impossible")
    si m = nul
      retourner nul
    finsi
    retourner "THROW 50001, N'" + remplacertexte(m, "'", "''") + "', 1;"
  cas code = "RAISERROR"
    locale m = CV_DEMANDER("Message (RAISERROR) :", "Traitement impossible")
    si m = nul
      retourner nul
    finsi
    retourner "RAISERROR(N'" + remplacertexte(m, "'", "''") + "', 16, 1);"
  cas code = "JOURNAL"
    locale m = CV_DEMANDER("Message journalisé :", "Étape terminée")
    si m = nul
      retourner nul
    finsi
    retourner CV_JOURNAL(m)
  cas code = "PRINT"
    locale m = CV_DEMANDER("Message (PRINT) :", "Étape terminée")
    si m = nul
      retourner nul
    finsi
    retourner "PRINT N'" + remplacertexte(m, "'", "''") + "';"
  cas code = "DECLARE"
    locale v = CV_DEMANDER("Variable (@nom TYPE [= valeur]) :", "@Total DECIMAL(15, 2) = 0")
    si v = nul ou v = ""
      retourner nul
    finsi
    si non commencepar(v, "@")
      v = "@" + v
    finsi
    retourner "DECLARE " + v + ";"
  cas code = "SET"
    locale v = CV_DEMANDER("Affectation (@variable = expression) :", "@Total = @Total + 1")
    si v = nul ou v = ""
      retourner nul
    finsi
    retourner "SET " + v + ";"
  cas code = "OPTION"
    locale v = CV_DEMANDER("Option de session :", "NOCOUNT ON")
    si v = nul ou v = ""
      retourner nul
    finsi
    retourner "SET " + v + ";"
  cas code = "TEMP"
    locale t = CV_DEMANDER("Table temporaire (#nom) :", "#TRAVAIL")
    si t = nul ou t = ""
      retourner nul
    finsi
    si non commencepar(t, "#")
      t = "#" + t
    finsi
    retourner "CREATE TABLE " + t + " (ID INT NOT NULL PRIMARY KEY, LIBELLE NVARCHAR(100) NULL);"
  cas code = "WAITFOR"
    retourner "WAITFOR DELAY '00:00:05';"
  cas code = "SQL"
    locale t = CV_DEMANDER("Instruction T-SQL :", "TRUNCATE TABLE #TRAVAIL")
    si t = nul ou t = ""
      retourner nul
    finsi
    retourner t
  fincas
retourner nul

fonction CV_JOURNAL(message)
  && journalisation : la table de journal de l'entrepôt (LOG_…, …_JOURNAL) ou dbo.JOURNAL
  locale m = remplacertexte(message, "'", "''")
  locale t = nul
  essayer
    locale r = RQ(nul, "select sch || '.' || nom as n, id from objets where genre = 'TABLE' and (upper(nom) like 'LOG%' or upper(nom) like '%JOURNAL%') " + ;
                       "order by lignes desc nulls last limit 1", nul)
    si #r > 0
      t = CV_TABLE_INFO(r[1].n)
    finsi
  capturer e
  finessayer
  si t = nul ou #t.colonnes = 0
    retourner "INSERT INTO dbo.JOURNAL (DATE_LOG, PROCEDURE_NOM, MESSAGE)" + car(10) + ;
              "VALUES (SYSDATETIME(), OBJECT_NAME(@@PROCID), N'" + m + "');"
  finsi
  locale cols = {}
  locale vals = {}
  pour chaque c dans t.colonnes
    locale u = majuscule(c.nom)
    si non c.identite
      faire cas
      cas contient(u, "DATE")
        inserer(cols, c.nom)
        inserer(vals, "SYSDATETIME()")
      cas contient(u, "PROC")
        inserer(cols, c.nom)
        inserer(vals, "OBJECT_NAME(@@PROCID)")
      cas contient(u, "MESSAGE") ou contient(u, "LIBELLE") ou contient(u, "TEXTE")
        inserer(cols, c.nom)
        inserer(vals, "N'" + m + "'")
      cas contient(u, "NIVEAU")
        inserer(cols, c.nom)
        inserer(vals, "'INFO'")
      fincas
    finsi
  suivant
retourner "INSERT INTO " + t.nom + " (" + joindre(cols, ", ") + ")" + car(10) + "VALUES (" + joindre(vals, ", ") + ");"

fonction CV_ARGUMENTS_PROC(p)
  && paramètres d'une procédure connue de l'entrepôt : « @p = @p, … »
  locale args = {}
  essayer
    locale r = RQ(nul, "select definition from objets where genre = 'PROCEDURE' and upper(sch || '.' || nom) = upper(?) or " + ;
                       "(genre = 'PROCEDURE' and upper(nom) = upper(?)) limit 1", {p, DERNIER(p)})
    si #r > 0 et r[1].definition <> nul
      locale M = MV_ANALYSER(r[1].definition)
      si M.entete <> nul
        pour chaque pa dans M.entete.params
          inserer(args, pa.nom + " = " + sisinon(pa.defaut <> "", pa.defaut, "NULL"))
        suivant
      finsi
    finsi
  capturer e
  finessayer
retourner sisinon(#args > 0, " " + joindre(args, ", "), "")

procedure CV_AJOUTER_PARAM
  locale v = CV_DEMANDER("Paramètre (@nom TYPE [= défaut] [OUTPUT]) :", "@Parametre INT = NULL")
  si v = nul ou v = ""
    retourner
  finsi
  si non commencepar(v, "@")
    v = "@" + v
  finsi
  si cv.modele.entete = nul
    cv.modele.entete = {genre = "PROCEDURE", ordre = "CREATE OR ALTER", nom = "dbo.SP_NOUVELLE_PROCEDURE", params = {}, options = "", brut = "", ;
                        bloc = vrai, l1 = 1, l2 = 1}
  finsi
  si cv.modele.entete.genre <> "PROCEDURE"
    STATUT("Les paramètres se modifient dans l'en-tête de la fonction (code).")
    retourner
  finsi
  inserer(cv.modele.entete.params, MV_PARAM(v))
  CV_APPLIQUER(nul)
  cv.cible = {entete = vrai}
  CV_PROPRIETES()
  STATUT("Paramètre " + v + " ajouté.")
retourner

&&
&& Clauses, agrégats et jointures ajoutés à la requête sélectionnée
&&

procedure CV_CLAUSE(q, code)
  locale ch = cv.sel.chemin
  faire cas
  cas code = "F_WHERE"
    locale c = CV_DEMANDER("Condition ajoutée au WHERE :", CV_PREMIERE_COLONNE(q) + " IS NOT NULL")
    si c = nul ou c = ""
      retourner
    finsi
    inserer(q.where, c)
  cas code = "F_GROUP"
    && regroupement sur les colonnes qui ne sont pas des agrégats
    locale cles = {}
    pour chaque c dans q.colonnes
      si CV_AGG_ICONE(c) = "" et c <> "*" et non finitpar(c, ".*")
        inserer(cles, CV_SANS_ALIAS(c))
      finsi
    suivant
    locale v = CV_DEMANDER("Colonnes du GROUP BY (séparées par des virgules) :", joindre(cles, ", "))
    si v = nul ou v = ""
      retourner
    finsi
    q.groupby = MV_ELEMENTS(v)
  cas code = "F_HAVING"
    locale c = CV_DEMANDER("Condition du HAVING :", "COUNT(*) > 1")
    si c = nul ou c = ""
      retourner
    finsi
    q.having = c
  cas code = "F_ORDER"
    locale v = CV_DEMANDER("Tri (ORDER BY) :", CV_PREMIERE_COLONNE(q) + " DESC")
    si v = nul ou v = ""
      retourner
    finsi
    q.orderby = MV_ELEMENTS(v)
  autrement
    && agrégat : SUM, COUNT, AVG, MAX, MIN
    si q.colonnes = nul
      STATUT("Les agrégats s'ajoutent aux colonnes d'un SELECT.")
      retourner
    finsi
    locale f = souschaine(code, 3)
    locale col = CV_DEMANDER(f + " de quelle expression ?", sisinon(f = "COUNT", "*", CV_PREMIERE_COLONNE(q)))
    si col = nul ou col = ""
      retourner
    finsi
    locale al = f + "_" + remplacertexte(remplacertexte(DERNIER(col), "*", "LIGNES"), " ", "")
    && SELECT * : remplacé par l'agrégat seul
    si #q.colonnes = 1 et (q.colonnes[1] = "*" ou finitpar(q.colonnes[1], ".*"))
      q.colonnes = {}
    finsi
    inserer(q.colonnes, f + "(" + col + ") AS " + al)
    && regroupement automatique sur les autres colonnes
    si #q.groupby = 0
      pour chaque c dans q.colonnes
        si CV_AGG_ICONE(c) = "" et c <> "*" et non commencepar(c, "@")
          inserer(q.groupby, CV_SANS_ALIAS(c))
        finsi
      suivant
    finsi
    && TOP sans ORDER BY d'un agrégat global : retiré
    si #q.groupby = 0
      q.top = ""
    finsi
  fincas
  CV_APPLIQUER(ch)
retourner

fonction MV_ELEMENTS(v)
  locale r = {}
  pour chaque x dans decouper(v, ",")
    si rogner(x) <> ""
      inserer(r, rogner(x))
    finsi
  suivant
retourner r

fonction CV_SANS_ALIAS(c)
  && « expr AS alias » → « expr »
  locale u = majuscule(c)
  locale pa = position(" AS ", u)
  si pa > 0
    retourner rogner(gauche(c, pa - 1))
  finsi
retourner c

fonction CV_PREMIERE_COLONNE(q)
  pour chaque c dans q.colonnes
    si c <> "*" et non finitpar(c, ".*") et CV_AGG_ICONE(c) = ""
      retourner CV_SANS_ALIAS(c)
    finsi
  suivant
  && sinon : première colonne de la première source connue de l'entrepôt
  si q.from <> nul et q.from <> ""
    locale s = MV_SOURCE(decouper(q.from, ",")[1])
    locale info = CV_TABLE_INFO(s.nom)
    si #info.colonnes > 0
      retourner sisinon(s.alias <> "", s.alias + ".", "") + info.colonnes[min(2, #info.colonnes)].nom
    finsi
  finsi
retourner "1"

procedure CV_AJOUTER_JOINTURE(q, typ, table_)
  && jointure de la requête q avec une table (condition déduite des clés étrangères)
  locale t = table_
  si t = nul
    t = CV_DEMANDER(typ + " avec quelle table ?", CV_TABLE_LIEE(q))
    si t = nul ou t = ""
      retourner
    finsi
  finsi
  locale info = CV_TABLE_INFO(t)
  locale alias_ = {}
  locale srcs = {}
  si q.from <> nul et q.from <> ""
    inserer(srcs, MV_SOURCE(decouper(q.from, ",")[1]))
  finsi
  pour chaque j dans q.jointures
    inserer(srcs, MV_SOURCE(j.source))
  suivant
  pour chaque s dans srcs
    inserer(alias_, majuscule(sisinon(s.alias <> "", s.alias, DERNIER(s.nom))))
  suivant
  locale al = CV_ALIAS(info.nom, alias_)
  locale cond = ""
  si typ <> "CROSS JOIN"
    cond = CV_CONDITION_JOINTURE(srcs, info.nom, al)
  finsi
  si q.from = nul ou q.from = ""
    q.from = info.nom + " " + al
  sinon
    inserer(q.jointures, {type = typ, source = info.nom + " " + al, condition = cond})
  finsi
  CV_APPLIQUER(cv.sel.chemin)
  STATUT(typ + " " + info.nom + sisinon(cond <> "" et cond <> "1 = 1", " ON " + cond, sisinon(typ <> "CROSS JOIN", " (condition à préciser)", "")))
retourner

fonction CV_CONDITION_JOINTURE(srcs, nom, al)
  && clé étrangère entre l'une des sources et la nouvelle table, sinon colonne de même nom
  && d'abord une vraie clé étrangère avec n'importe quelle source, puis une colonne de même nom
  pour chaque mode dans {"fk", "nom"}
    pour chaque s dans srcs
      si s.genre = "TABLE"
        locale c = CV_FK(s.nom, sisinon(s.alias <> "", s.alias, DERNIER(s.nom)), nom, al, mode)
        si c <> ""
          retourner c
        finsi
      finsi
    suivant
  suivant
retourner "1 = 1"

fonction CV_FK(ta, aa, tb, ab, mode)
  && condition de jointure entre ta (alias aa) et tb (alias ab) d'après colonnes.fk_vers
  locale na = majuscule(DERNIER(remplacertexte(remplacertexte(ta, "[", ""), "]", "")))
  locale nb = majuscule(DERNIER(remplacertexte(remplacertexte(tb, "[", ""), "]", "")))
  essayer
    locale r = RQ(nul, "select upper(table_nom) as t, nom, split_part(fk_vers, '.', 4) as ref from colonnes " + ;
                       "where fk_vers is not null and ((upper(table_nom) = ? and upper(split_part(fk_vers, '.', 3)) = ?) " + ;
                       "or (upper(table_nom) = ? and upper(split_part(fk_vers, '.', 3)) = ?)) limit 1", {na, nb, nb, na})
    si #r > 0
      si r[1].t = na
        retourner aa + "." + r[1].nom + " = " + ab + "." + r[1].ref
      finsi
      retourner ab + "." + r[1].nom + " = " + aa + "." + r[1].ref
    finsi
    si mode = "fk"
      retourner ""
    finsi
    && colonne de même nom (CODE_CLIENT, COMMANDE_ID…)
    locale c = RQ(nul, "select a.nom from colonnes a join colonnes b on upper(a.nom) = upper(b.nom) where upper(a.table_nom) = ? " + ;
                       "and upper(b.table_nom) = ? and (a.nom ilike '%id' or a.nom ilike '%code%' or a.nom ilike 'num%' or b.pk) " + ;
                       "order by b.pk desc limit 1", {na, nb})
    si #c > 0
      retourner aa + "." + c[1].nom + " = " + ab + "." + c[1].nom
    finsi
  capturer e
  finessayer
retourner ""

fonction CV_TABLE_PROPOSEE()
  && table proposée par défaut : celle de l'objet courant ou la plus volumineuse
  essayer
    si courant <> nul et courant.genre = "TABLE"
      retourner courant.sch + "." + courant.nom
    finsi
    locale r = RQ(nul, "select sch || '.' || nom as n from objets where genre = 'TABLE' order by lignes desc nulls last limit 1", nul)
    si #r > 0
      retourner r[1].n
    finsi
  capturer e
  finessayer
retourner "dbo.MA_TABLE"

fonction CV_TABLE_LIEE(q)
  && table reliée par clé étrangère à la première source de la requête
  si q.from = nul ou q.from = ""
    retourner CV_TABLE_PROPOSEE()
  finsi
  locale s = MV_SOURCE(decouper(q.from, ",")[1])
  locale na = majuscule(DERNIER(s.nom))
  essayer
    locale r = RQ(nul, "select o.sch || '.' || o.nom as n from colonnes c join objets o on o.genre = 'TABLE' and " + ;
                       "upper(o.nom) = upper(split_part(c.fk_vers, '.', 3)) where upper(c.table_nom) = ? and c.fk_vers is not null " + ;
                       "union all select c.sch || '.' || c.table_nom from colonnes c where upper(split_part(c.fk_vers, '.', 3)) = ? limit 1", {na, na})
    si #r > 0
      retourner r[1].n
    finsi
  capturer e
  finessayer
retourner CV_TABLE_PROPOSEE()

fonction CV_TABLE_INFO(t)
  && {nom (schéma.table), colonnes {nom, type, identite, pk}, pk, type_pk} d'après l'entrepôt
  locale nom = rogner(t)
  locale info = {nom = nom, colonnes = {}, pk = "ID", type_pk = "INT"}
  locale court = DERNIER(remplacertexte(remplacertexte(nom, "[", ""), "]", ""))
  essayer
    locale r = RQ(nul, "select id, sch, nom from objets where genre in ('TABLE', 'VUE') and (upper(nom) = upper(?) or upper(sch || '.' || nom) = upper(?)) " + ;
                       "order by lignes desc nulls last limit 1", {court, nom})
    si #r > 0
      si non contient(nom, ".")
        info.nom = r[1].sch + "." + r[1].nom
      finsi
      pour chaque c dans RQ(nul, "select nom, type_sql, identite, pk from colonnes where objet_id = ? order by ordre", {r[1].id})
        inserer(info.colonnes, {nom = c.nom, type = c.type_sql, identite = c.identite = vrai, pk = c.pk = vrai})
      suivant
    finsi
  capturer e
  finessayer
  pour chaque c dans info.colonnes
    si c.pk
      info.pk = c.nom
      info.type_pk = sisinon(c.type = nul ou c.type = "", "INT", c.type)
      sortir
    finsi
  suivant
  si #info.colonnes > 0 et info.pk = "ID"
    info.pk = info.colonnes[1].nom
    info.type_pk = sisinon(info.colonnes[1].type = nul, "INT", info.colonnes[1].type)
  finsi
retourner info

fonction CV_COLONNES_TEXTE(info, al, n)
  && « al.C1, al.C2, … » (n colonnes au plus), « * » sans métadonnées
  si #info.colonnes = 0
    retourner "*"
  finsi
  locale r = {}
  pour chaque c dans info.colonnes
    si #r < n
      inserer(r, al + "." + c.nom)
    finsi
  suivant
retourner joindre(r, ", ")

fonction CV_ALIAS(nom, pris)
  && alias court : initiales des mots du nom (LIGNE_COMMANDE → lc), unique dans la requête
  locale court = DERNIER(remplacertexte(remplacertexte(nom, "[", ""), "]", ""))
  locale mots = decouper(court, "_")
  locale a = ""
  pour chaque m dans mots
    si m <> ""
      a = a + minuscule(gauche(m, 1))
    finsi
  suivant
  si a = ""
    a = "t"
  finsi
  locale base_ = a
  locale k = 1
  tantque contient(pris, majuscule(a))
    k += 1
    a = base_ + k
  fintantque
retourner a

&&
&& Vue métier (AtlasSQL.BusinessDesigner)
&&

fonction CV_ENTITE(nom_table)
  && objet métier d'une table : dictionnaire (dico_tables.objet_metier) ou nom de la table
  locale court = majuscule(DERNIER(remplacertexte(remplacertexte(nom_table, "[", ""), "]", "")))
  locale e = cv.entites[court]
  si e <> nul
    retourner e
  finsi
  locale lib = nul
  essayer
    lib = RV(nul, "select d.objet_metier from dico_tables d join objets o on o.id = d.objet_id where upper(o.nom) = ? " + ;
                  "and d.objet_metier is not null order by o.lignes desc nulls last limit 1", {court})
  capturer e2
  finessayer
  si lib = nul ou lib = ""
    locale t = court
    pour chaque pre dans {"T_", "TB_", "TBL_", "STG_", "DIM_", "FAIT_", "TMP_", "SYN_", "V_", "VW_"}
      si commencepar(t, pre)
        t = souschaine(t, #pre + 1)
      finsi
    suivant
    lib = majuscule(gauche(t, 1)) + minuscule(remplacertexte(souschaine(t, 2), "_", " "))
  finsi
  e = {cle = court, libelle = lib, icone = CV_ICONE_METIER(court + " " + majuscule(lib)), table = nom_table}
  cv.entites[court] = e
retourner e

fonction CV_ICONE_METIER(u)
  faire cas
  cas contient(u, "LOG") ou contient(u, "JOURNAL") ou contient(u, "TRACE") ou contient(u, "AUDIT")
    retourner "📋"
  cas contient(u, "LIGNE")
    retourner "☰"
  cas contient(u, "CLIENT") ou contient(u, "CUSTOMER") ou contient(u, "CONTACT") ou contient(u, "EMPLOYE") ou contient(u, "SALARIE")
    retourner "☺"
  cas contient(u, "FACTURE") ou contient(u, "INVOICE")
    retourner "🗎"
  cas contient(u, "REGLEMENT") ou contient(u, "PAIEMENT") ou contient(u, "PAYMENT")
    retourner "💳"
  cas contient(u, "LIVRAISON") ou contient(u, "EXPEDITION") ou contient(u, "SHIP")
    retourner "⛟"
  cas contient(u, "FOURNISSEUR") ou contient(u, "SUPPLIER") ou contient(u, "TIERS")
    retourner "🏭"
  cas contient(u, "STOCK") ou contient(u, "INVENTAIRE") ou contient(u, "MOUVEMENT")
    retourner "📈"
  cas contient(u, "COMMANDE") ou contient(u, "ORDER")
    retourner "🗒"
  cas contient(u, "ARTICLE") ou contient(u, "PRODUIT") ou contient(u, "PRODUCT")
    retourner "📦"
  cas contient(u, "ECRITURE") ou contient(u, "COMPTE") ou contient(u, "VENTE")
    retourner "⚖"
  fincas
retourner "⬢"

fonction CV_COULEUR_METIER(icone)
  faire cas
  cas icone = "☺"
    retourner "#0E7490"
  cas icone = "🗎" ou icone = "💳"
    retourner "#15803D"
  cas icone = "🗒" ou icone = "☰"
    retourner "#1D4ED8"
  cas icone = "📦" ou icone = "📈"
    retourner "#A16207"
  cas icone = "🏭" ou icone = "⛟"
    retourner "#7E22CE"
  cas icone = "📋"
    retourner "#57534E"
  fincas
retourner "#334155"

fonction CV_EST_METIER(src)
  && les tables de travail (#, @, sous-requêtes, fonctions) ne sont pas des objets métier
retourner src.genre = "TABLE" et src.nom <> ""

procedure CV_DESSINER_METIER
  && la vue métier n'est dessinée que lorsqu'elle est affichée
  si cv.mode <> "Metier"
    retourner
  finsi
  locale d = cv.meta
  d:suspendre(vrai)
  d:vider()
  cv.metier = {}
  locale noeuds = {}
  locale liens = {}
  locale origines = {}
  si cv.modele <> nul
    locale ids = {}
    pour chaque k, e dans cv.modele.index
      inserer(ids, e.noeud.id)
    suivant
    trier(ids)
    pour chaque i dans ids
      locale nd = cv.modele.index[chaine(i)].noeud
      CV_METIER_INSTR(nd, noeuds, liens, origines)
    suivant
  finsi
  && objets ajoutés depuis la palette, enchaînés dans l'ordre d'ajout
  locale prec = nul
  pour chaque x dans cv.metier_extra
    locale e = CV_ENTITE(x.table)
    CV_METIER_NOEUD(noeuds, e, nul, nul)
    noeuds[e.cle].extra = vrai
    si prec <> nul et prec <> e.cle
      CV_METIER_LIEN_AJOUT(liens, prec, e.cle, "à relier", vrai)
    finsi
    prec = e.cle
  suivant
  pour chaque k, n dans noeuds
    locale lignes = {}
    pour chaque a dans {"lit", "crée", "modifie", "supprime", "fusionne"}
      si n.actions[a] <> nul
        inserer(lignes, {texte = a, detail = n.actions[a] + "×"})
      finsi
    suivant
    si n.extra et #lignes = 0
      inserer(lignes, {texte = "ajouté (palette)", detail = ""})
    finsi
    d:noeud{id = "m" + k, titre = n.e.icone + " " + n.e.libelle, soustitre = DERNIER(n.e.table), lignes = lignes, ;
            couleur = CV_COULEUR_METIER(n.e.icone), forme = "table"}
    cv.metier["m" + k] = n
  suivant
  pour chaque cle, l dans liens
    d:lien{de = "m" + l.de, a = "m" + l.a, fleche = l.fleche, libelle = l.libelle, couleur = sisinon(l.libelle = "à relier", "#FBBF24", sisinon(l.fleche, "#22C55E", "#94A3B8")), ;
           pointille = l.libelle = "à relier"}
  suivant
  si #clefs(noeuds) = 0
    d:noeud{id = "vide", titre = "Aucun objet métier", soustitre = "ajoutez-en depuis la palette (Métier)", couleur = "#334155", forme = "boite"}
  finsi
  d:disposer("droite")
  d:suspendre(faux)
  d:ajuster(60)
retourner

procedure CV_METIER_NOEUD(noeuds, e, action, ndid)
  locale n = noeuds[e.cle]
  si n = nul
    n = {e = e, actions = {}, instr = {}, extra = faux}
    noeuds[e.cle] = n
  finsi
  si action <> nul
    n.actions[action] = sisinon(n.actions[action] = nul, 0, n.actions[action]) + 1
  finsi
  si ndid <> nul
    inserer(n.instr, ndid)
  finsi
retourner

procedure CV_METIER_LIEN_AJOUT(liens, a, b, libelle, fleche)
  si a = b
    retourner
  finsi
  locale cle = sisinon(fleche, a + ">" + b, sisinon(a < b, a + "-" + b, b + "-" + a))
  si liens[cle] = nul
    liens[cle] = {de = a, a = b, libelle = libelle, fleche = fleche}
  finsi
retourner

procedure CV_METIER_INSTR(nd, noeuds, liens, origines)
  && objets lus et écrits par une instruction ; les tables temporaires propagent leurs origines
  si non CV_EST_REQUETE(nd) et nd.genre <> "DECLARE_CURSOR"
    retourner
  finsi
  locale s = MV_SOURCES_REQUETE(nd)
  locale lus = {}
  pour chaque src dans s.lues
    si CV_EST_METIER(src)
      locale e = CV_ENTITE(src.nom)
      CV_METIER_NOEUD(noeuds, e, "lit", nd.id)
      inserer(lus, e.cle)
    sinon
      locale o = origines[majuscule(src.nom)]
      si o <> nul
        pour chaque x dans o
          inserer(lus, x)
        suivant
      finsi
    finsi
  suivant
  && objets joints entre eux
  si #lus > 1
    pour k = 2 a #lus
      CV_METIER_LIEN_AJOUT(liens, lus[1], lus[k], "lié à", faux)
    suivant
  finsi
  si s.cible <> nul
    locale act = "crée"
    faire cas
    cas nd.genre = "UPDATE"
      act = "modifie"
    cas nd.genre = "DELETE"
      act = "supprime"
    cas nd.genre = "MERGE"
      act = "fusionne"
    fincas
    si CV_EST_METIER(s.cible)
      locale ec = CV_ENTITE(s.cible.nom)
      CV_METIER_NOEUD(noeuds, ec, act, nd.id)
      pour chaque x dans lus
        CV_METIER_LIEN_AJOUT(liens, x, ec.cle, "alimente", vrai)
      suivant
    sinon
      locale ct = majuscule(s.cible.nom)
      si origines[ct] = nul
        origines[ct] = {}
      finsi
      pour chaque x dans lus
        inserer(origines[ct], x)
      suivant
    finsi
  finsi
retourner

procedure CV_METIER_SURLIGNER(nd)
  && sélectionne dans la vue métier le premier objet touché par l'instruction
  si cv.mode <> "Metier"
    retourner
  finsi
  pour chaque k, n dans cv.metier
    pour chaque i dans n.instr
      si i = nd.id
        essayer
          cv.meta:selectionner(k)
        capturer e
        finessayer
        retourner
      finsi
    suivant
  suivant
retourner

procedure CV_METIER_CHOIX(ev)
  locale n = cv.metier[ev.texte]
  si n = nul
    retourner
  finsi
  locale act = {}
  pour chaque a, v dans n.actions
    inserer(act, a + " " + v + "×")
  suivant
  STATUT(n.e.icone + " " + n.e.libelle + " (" + n.e.table + ")" + sisinon(#act > 0, " : " + joindre(act, ", "), "") + ;
         " — tirez un lien vers un autre objet pour les joindre.")
  && première instruction qui touche l'objet
  si #n.instr > 0
    locale e = cv.modele.index[chaine(n.instr[1])]
    si e <> nul
      cv.sel = e.noeud
      cv.cible = nul
      CV_PROPRIETES()
      && le code suit ; la sélection reste sur l'objet cliqué
      si e.noeud.l1 <> nul
        cv.charge = vrai
        essayer
          cv.ed:aller(e.noeud.l1, 1, cv.uid)
        capturer err
        finessayer
        cv.charge = faux
      finsi
    finsi
  finsi
retourner

procedure CV_METIER_TRAITER(a)
  faire cas
  cas a.action = "lien"
    locale na = cv.metier[a.de]
    locale nb = cv.metier[a.a]
    si na = nul ou nb = nul
      CV_DESSINER_METIER()
      retourner
    finsi
    CV_METIER_LIER(na.e, nb.e)
  cas a.action = "supprimer"
    && retire un objet ajouté depuis la palette
    locale n = cv.metier[a.id]
    si n <> nul
      locale reste = {}
      pour chaque x dans cv.metier_extra
        si CV_ENTITE(x.table).cle <> n.e.cle
          inserer(reste, x)
        finsi
      suivant
      cv.metier_extra = reste
    finsi
    CV_DESSINER_METIER()
  fincas
retourner

procedure CV_METIER_LIER(ea, eb)
  && lien métier A → B : jointure de B dans la requête sélectionnée qui lit A, sinon nouveau SELECT
  locale q = CV_REQ_SEL()
  si q <> nul
    locale lit_a = faux
    si q.from <> nul et q.from <> "" et majuscule(DERNIER(MV_SOURCE(decouper(q.from, ",")[1]).nom)) = ea.cle
      lit_a = vrai
    finsi
    pour chaque j dans q.jointures
      si majuscule(DERNIER(MV_SOURCE(j.source).nom)) = ea.cle
        lit_a = vrai
      finsi
    suivant
    si lit_a
      CV_AJOUTER_JOINTURE(q, "INNER JOIN", CV_TABLE_INFO(eb.table).nom)
      retourner
    finsi
  finsi
  CV_INSERER_TEXTE(CV_SELECT_CHAINE({ea.table, eb.table}), "SELECT")
  STATUT(ea.libelle + " → " + eb.libelle + " : requête de jointure générée.")
retourner

fonction CV_SELECT_CHAINE(tables)
  && SELECT qui enchaîne des tables par leurs clés étrangères (ordre donné)
  locale infos = {}
  locale pris = {}
  locale srcs = {}
  locale lignes = {}
  locale cols = {}
  pour k = 1 a #tables
    locale info = CV_TABLE_INFO(tables[k])
    locale al = CV_ALIAS(info.nom, pris)
    inserer(pris, majuscule(al))
    si k = 1
      inserer(lignes, "FROM " + info.nom + " " + al)
    sinon
      locale cond = CV_CONDITION_JOINTURE(srcs, info.nom, al)
      inserer(lignes, "    INNER JOIN " + info.nom + " " + al + " ON " + cond)
    finsi
    inserer(srcs, {nom = info.nom, alias = al, genre = "TABLE"})
    pour chaque c dans info.colonnes
      si #cols < 4 * k et (c.pk ou #cols < 2 * k)
        inserer(cols, al + "." + c.nom)
      finsi
    suivant
  suivant
  si #cols = 0
    cols = {"*"}
  finsi
retourner "SELECT TOP (100) " + joindre(cols, ", ") + car(10) + joindre(lignes, car(10)) + ";"

procedure CV_METIER_AJOUTER(entite)
  && objet métier de la palette → sa table (dictionnaire, nom) ; jointure ou SELECT
  locale t = CV_TABLE_METIER(entite)
  inserer(cv.metier_extra, {libelle = entite, table = t})
  locale q = CV_REQ_SEL()
  si q <> nul
    CV_AJOUTER_JOINTURE(q, "INNER JOIN", t)
  sinon
    && l'objet ajouté se voit dans la vue métier
    cv.mode = "Metier"
    cv.vue:selectionner(3)
    CV_DESSINER()
    STATUT("☺ " + entite + " → " + t + " ajouté à la vue métier : ajoutez d'autres objets puis « Générer depuis le métier », " + ;
           "ou tirez un lien entre deux objets.")
  finsi
retourner

fonction CV_MOTS_METIER(entite)
  locale t = {}
  t["Client"] = {"CLIENT", "CUSTOMER"}
  t["Produit"] = {"ARTICLE", "PRODUIT", "PRODUCT"}
  t["Commande"] = {"COMMANDE", "ORDER"}
  t["Facture"] = {"FACTURE", "INVOICE"}
  t["Paiement"] = {"REGLEMENT", "PAIEMENT", "PAYMENT"}
  t["Livraison"] = {"LIVRAISON", "EXPEDITION", "SHIPMENT"}
  t["Fournisseur"] = {"FOURNISSEUR", "SUPPLIER", "TIERS"}
  t["Stock"] = {"STOCK", "INVENTAIRE"}
  locale m = t[entite]
retourner sisinon(m = nul, {majuscule(entite)}, m)

fonction CV_TABLE_METIER(entite)
  && table de l'entrepôt qui porte l'objet métier : nom exact, puis dictionnaire, puis nom contenant le mot
  pour chaque mot dans CV_MOTS_METIER(entite)
    essayer
      locale r = RQ(nul, "select o.sch || '.' || o.nom as n from objets o left join dico_tables d on d.objet_id = o.id " + ;
                         "where o.genre = 'TABLE' and (upper(o.nom) = ? or upper(d.objet_metier) = ?) " + ;
                         "order by case when upper(o.nom) = ? then 0 else 1 end, o.lignes desc nulls last limit 1", {mot, mot, mot})
      si #r > 0
        retourner r[1].n
      finsi
      r = RQ(nul, "select sch || '.' || nom as n from objets where genre = 'TABLE' and upper(nom) like '%' || ? || '%' " + ;
                  "and upper(nom) not like 'STG%' and upper(nom) not like 'TMP%' and upper(nom) not like '%HIST%' and upper(nom) not like '%OLD%' " + ;
                  "order by length(nom), lignes desc nulls last limit 1", {mot})
      si #r > 0
        retourner r[1].n
      finsi
    capturer e
    finessayer
  suivant
retourner "dbo." + majuscule(entite)

procedure CV_METIER_GENERER(ev)
  && Client → Commande → Facture → Paiement : la requête qui les enchaîne
  si #cv.metier_extra = 0
    STATUT("Ajoutez des objets depuis la palette (catégorie Métier), dans l'ordre du parcours : Client, Commande, Facture…")
    retourner
  finsi
  locale tables = {}
  pour chaque x dans cv.metier_extra
    inserer(tables, x.table)
  suivant
  && la nouvelle requête va à la fin du script
  cv.sel = nul
  CV_INSERER_TEXTE(CV_SELECT_CHAINE(tables), "SELECT")
  STATUT("Requête générée depuis la vue métier (" + #tables + " objet(s)) : le pipeline et le T-SQL sont à jour.")
retourner
