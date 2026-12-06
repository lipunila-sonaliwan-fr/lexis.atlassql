&& CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
&& Atlas SQL : bibliothèque de code SQL Server.
&&
&& bibliotheque.md (à côté du programme) contient ~150 fiches : besoins usuels (CTE, compteurs,
&& tableaux croisés, pagination, dédoublonnage, îlots et lacunes…) et toutes les familles
&& d'instructions T-SQL, avec une explication, les versions concernées, les règles d'Atlas
&& associées et un exemple prêt à l'emploi. Format d'une fiche :
&&   # Catégorie
&&   ## Titre
&&   @id CLE @mots m1, m2 @version 2016 @regles REGLE1, REGLE2
&&   explication (Markdown) … ```sql exemple ```
&& Recherche par sujet ou instruction (titre, mots-clés, texte, code) ; insertion de
&& l'exemple au curseur de l'éditeur, ou dans un nouveau script. Les fiches de
&& l'utilisateur (bibliotheque_perso.md dans le dossier du projet) s'ajoutent aux autres.

fonction BIB_CHARGER()
  globale bib_fiches, bib_index
  si bib_fiches <> nul
    retourner bib_fiches
  finsi
  bib_fiches = {}
  bib_index = {}
  pour chaque chemin dans {fichier.joindre(systeme.dossierprogramme(), "bibliotheque.md"), fichier.joindre(dossier, "bibliotheque_perso.md")}
    essayer
      si fichier.existe(chemin)
        BIB_ANALYSER(fichier.lire(chemin), chemin)
      finsi
    capturer e
      TRACE("avertissement", "Bibliothèque : " + chemin + " illisible (" + COURT(e, 100) + ")")
    finessayer
  suivant
retourner bib_fiches

procedure BIB_ANALYSER(texte_, origine)
  locale categorie = ""
  locale f = nul
  locale dans_code = faux
  pour chaque l dans decouper(remplacertexte(texte_, car(13), ""), car(10))
    si non dans_code et commencepar(l, "# ")
      BIB_FERMER(f)
      f = nul
      categorie = rogner(souschaine(l, 3))
    sinonsi non dans_code et commencepar(l, "## ")
      BIB_FERMER(f)
      f = {titre = rogner(souschaine(l, 4)), categorie = categorie, id = "", mots = "", version = 2000, regles = {}, corps = {}, code = nul, ;
           code_lignes = {}, origine = origine}
    sinonsi f <> nul
      si commencepar(l, "@id ")
        BIB_META(f, l)
      sinon
        si commencepar(rogner(l), "```")
          si dans_code
            dans_code = faux
            si f.code = nul
              f.code = joindre(f.code_lignes, car(10))
            finsi
          sinon
            dans_code = vrai
            f.code_lignes = {}
          finsi
        sinonsi dans_code
          inserer(f.code_lignes, l)
        finsi
        inserer(f.corps, l)
      finsi
    finsi
  suivant
  BIB_FERMER(f)
retourner

procedure BIB_META(f, l)
  && @id CLE @mots a, b @version 2016 @regles R1, R2
  pour chaque morceau dans decouper(l, "@")
    locale m = rogner(morceau)
    locale p = position(" ", m)
    si p > 0
      locale cle = minuscule(gauche(m, p - 1))
      locale val = rogner(souschaine(m, p + 1))
      faire cas
      cas cle = "id"
        f.id = val
      cas cle = "mots"
        f.mots = val
      cas cle = "version"
        f.version = nombre(val)
      cas cle = "regles"
        pour chaque r dans decouper(val, ",")
          inserer(f.regles, majuscule(rogner(r)))
        suivant
      fincas
    finsi
  suivant
retourner

procedure BIB_FERMER(f)
  globale bib_fiches, bib_index
  si f = nul
    retourner
  finsi
  si f.id = ""
    f.id = "F" + (#bib_fiches + 1)
  finsi
  f.texte = joindre(f.corps, car(10))
  f.cherche = minuscule(f.titre + " " + f.mots + " " + f.categorie + " " + f.id + " " + joindre(f.regles, " ") + " " + f.texte)
  inserer(bib_fiches, f)
  bib_index[majuscule(f.id)] = f
retourner

fonction BIB_FICHE(id)
  BIB_CHARGER()
retourner bib_index[majuscule(id)]

fonction BIB_EXEMPLE_REGLE(regle)
  && fiche liée à une règle d'Atlas (lien depuis les marges de l'éditeur) : celle qui porte
  && le même identifiant, sinon la première qui la cite
  locale f0 = BIB_FICHE(regle)
  si f0 <> nul
    retourner f0
  finsi
  pour chaque f dans BIB_CHARGER()
    pour chaque r dans f.regles
      si r = majuscule(regle)
        retourner f
      finsi
    suivant
  suivant
retourner nul

fonction BIB_CHERCHER(q)
  && score : titre > mots-clés > identifiant > texte ; tous les termes doivent être trouvés
  locale termes = {}
  pour chaque t dans decouper(minuscule(rogner(q)), " ")
    si rogner(t) <> ""
      inserer(termes, rogner(t))
    finsi
  suivant
  locale r = {}
  pour chaque f dans BIB_CHARGER()
    locale score = 0
    locale ok = vrai
    pour chaque t dans termes
      si non (t $ f.cherche)
        ok = faux
        sortir
      finsi
      si t $ minuscule(f.titre)
        score += 10
      finsi
      si t $ minuscule(f.mots)
        score += 6
      finsi
      si t = minuscule(f.id)
        score += 8
      finsi
      score += 1
    suivant
    si ok
      inserer(r, {fiche = f, score = score})
    finsi
  suivant
  si #termes > 0
    trier(r, @BIB_CMP)
  finsi
retourner r

fonction BIB_CMP(a, b)
retourner a.score > b.score

&&
&& Vue « Bibliothèque »
&&

procedure CONSTRUIRE_BIBLIOTHEQUE(page)
  globale bib
  bib = {resultats = {}, courante = nul, chemins = {}}
  locale haut = page:ajouter(ui.rangee())
  haut.ancrage = "haut"
  haut.marge = 2
  bib.recherche = haut:ajouter(ui.saisie{indication = "Sujet ou instruction : pivot, cte récursive, MERGE, pagination, fenêtrage, deadlock…"})
  bib.recherche.poids = 1
  bib.recherche.surchangement = @BIB_RECHERCHE
  bib.recherche.surtouchebas = @BIB_TOUCHE
  OUTIL(haut, "⤓ Insérer dans l'éditeur", @BIB_INSERER, "Insère l'exemple au curseur de l'éditeur SQL (Entrée dans la liste)")
  OUTIL(haut, "Nouveau script", @BIB_NOUVEAU_SCRIPT, "Ouvre l'exemple dans un nouveau script")
  OUTIL(haut, "Copier", @BIB_COPIER, "Copie l'exemple dans le presse-papiers")
  OUTIL(haut, "Mes fiches…", @BIB_PERSO, "Ouvrir (ou créer) bibliotheque_perso.md du projet : vos propres fiches, au même format")
  bib.info = haut:ajouter(ui.etiquette(""))
  bib.info.couleur = "#9CA3AF"
  locale sep = page:ajouter(ui.separateur{vertical = vrai, position = 0.32})
  sep.ancrage = "centre"
  bib.arbre = sep:ajouter(ui.arbre())
  bib.arbre.surselection = @BIB_CHOIX
  bib.arbre.surdoubleclic = @BIB_INSERER
  bib.vue = sep:ajouter(ui.markdown("Choisissez une fiche à gauche, ou tapez un sujet ou une instruction."))
  bib.vue.surselection = @BIB_LIEN
retourner

procedure BIB_ACTIVER
  si bib = nul
    retourner
  finsi
  si #bib.chemins = 0
    BIB_REMPLIR("")
  finsi
retourner

procedure BIB_REMPLIR(q)
  bib.arbre:vider()
  bib.chemins = {}
  locale sp = ui.sep
  locale n = 0
  si rogner(q) = ""
    pour chaque f dans BIB_CHARGER()
      locale ch = f.categorie + sp + f.titre
      bib.arbre:ajouter(ch)
      bib.chemins[ch] = f
      n += 1
    suivant
  sinon
    pour chaque r dans BIB_CHERCHER(q)
      locale ch = "Résultats pour « " + q + " »" + sp + r.fiche.titre + "  · " + r.fiche.categorie
      bib.arbre:ajouter(ch)
      bib.chemins[ch] = r.fiche
      n += 1
      si n = 1
        BIB_AFFICHER(r.fiche)
      finsi
    suivant
    essayer
      bib.arbre:deplier("Résultats pour « " + q + " »")
    capturer e
    finessayer
  finsi
  bib.info.libelle = n + " fiche(s) sur " + #BIB_CHARGER()
retourner

procedure BIB_RECHERCHE(ev)
  BIB_REMPLIR(sisinon(bib.recherche.valeur = nul, "", bib.recherche.valeur))
retourner

procedure BIB_TOUCHE(ev)
  si ev.touche = 13 et bib.courante <> nul
    BIB_INSERER(nul)
  finsi
retourner

procedure BIB_CHOIX(ev)
  locale f = bib.chemins[ev.texte]
  si f <> nul
    BIB_AFFICHER(f)
  finsi
retourner

procedure BIB_AFFICHER(f)
  bib.courante = f
  locale md = {"## " + f.titre, "", "*" + f.categorie + "* · SQL Server " + sisinon(f.version <= 2000, "toutes versions", VERSION_LIBELLE(BIB_VERSION_MAJEURE(f.version)) + " et suivantes") + ;
               sisinon(BIB_VERSION_MAJEURE(f.version) > VERSION_CIBLE(), " · ⚠ au-delà de la version cible (" + VERSION_LIBELLE(VERSION_CIBLE()) + ")", ""), ;
               "", "Mots-clés : " + f.mots, ""}
  inserer(md, f.texte)
  si #f.regles > 0
    inserer(md, "")
    locale liens = {}
    pour chaque r dans f.regles
      inserer(liens, "[" + r + "](regle:" + r + ")")
    suivant
    inserer(md, "**Règles d'Atlas liées** : " + joindre(liens, " · "))
  finsi
  bib.vue.valeur = joindre(md, car(10))
retourner

fonction BIB_VERSION_MAJEURE(annee)
  && 2005 → 9, 2008 → 10, 2012 → 11, 2014 → 12, 2016 → 13, 2017 → 14, 2019 → 15, 2022 → 16, 2025 → 17
  faire cas
  cas annee >= 2025
    retourner 17
  cas annee >= 2022
    retourner 16
  cas annee >= 2019
    retourner 15
  cas annee >= 2017
    retourner 14
  cas annee >= 2016
    retourner 13
  cas annee >= 2014
    retourner 12
  cas annee >= 2012
    retourner 11
  fincas
retourner 10

procedure BIB_LIEN(ev)
  locale t = ev.texte
  si commencepar(t, "regle:")
    VOIR_OUTIL("Règles")
    RGL_ALLER(souschaine(t, 7))
  sinonsi commencepar(t, "bib:")
    BIB_OUVRIR_FICHE(souschaine(t, 5))
  finsi
retourner

procedure BIB_OUVRIR_FICHE(id)
  locale f = BIB_FICHE(id)
  si f = nul
    retourner
  finsi
  VOIR_OUTIL("Bibliothèque")
  BIB_AFFICHER(f)
retourner

procedure BIB_OUVRIR(q, depuis_editeur)
  && depuis l'éditeur : recherche sur le mot du curseur ; l'insertion ira au curseur
  VOIR_OUTIL("Bibliothèque")
  bib.depuis_editeur = depuis_editeur
  si q <> nul et q <> ""
    bib.recherche.valeur = q
    BIB_REMPLIR(q)
  sinon
    BIB_ACTIVER()
  finsi
  bib.recherche:focus()
retourner

procedure BIB_INSERER(ev)
  locale f = bib.courante
  si f = nul ou f.code = nul
    STATUT("Choisissez une fiche qui contient un exemple.")
    retourner
  finsi
  si DOC_ACTIF() = nul
    NOUVEAU_SCRIPT(f.id + ".sql", "")
  finsi
  VOIR_OUTIL("Code SQL")
  ed:inserer("-- " + f.titre + " (bibliothèque Atlas : " + f.id + ")" + car(10) + f.code + car(10))
  ed:focus()
  ACTION("bibliotheque", "Exemple inséré : " + f.titre, nul, nul)
  STATUT("Exemple « " + f.titre + " » inséré au curseur.")
retourner

procedure BIB_NOUVEAU_SCRIPT(ev)
  locale f = bib.courante
  si f = nul ou f.code = nul
    retourner
  finsi
  NOUVEAU_SCRIPT(minuscule(f.id) + ".sql", "-- " + f.titre + car(10) + f.code + car(10))
  VOIR_OUTIL("Code SQL")
retourner

procedure BIB_COPIER(ev)
  locale f = bib.courante
  si f = nul ou f.code = nul
    retourner
  finsi
  essayer
    ed:pressepapiers(f.code)
    STATUT("Exemple copié.")
  capturer e
    STATUT("Presse-papiers indisponible.")
  finessayer
retourner

procedure BIB_PERSO(ev)
  locale p = fichier.joindre(dossier, "bibliotheque_perso.md")
  si non fichier.existe(p)
    fichier.ecrire(p, "# Mes fiches" + car(10) + car(10) + "## Exemple de fiche personnelle" + car(10) + ;
                      "@id PERSO_EXEMPLE @mots exemple, modèle @version 2016" + car(10) + ;
                      "Décrivez ici le besoin et la solution (Markdown)." + car(10) + car(10) + "```sql" + car(10) + "SELECT 1 AS EXEMPLE;" + car(10) + "```" + car(10))
  finsi
  NOUVEAU_SCRIPT("bibliotheque_perso.md", fichier.lire(p))
  ed:langage("markdown")
  STATUT("Modifiez puis enregistrez (Ctrl+S) sous " + p + " ; « Recharger » via F5 de la bibliothèque.")
  globale bib_fiches
  bib_fiches = nul
retourner
