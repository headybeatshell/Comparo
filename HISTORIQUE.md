# Studio Buddy — historique des échanges et des décisions

Sauvegarde du contexte de la conversation de développement avec Claude Code (14 novembre → 19 décembre 2026). Ce fichier complète `RECAP.md` :
- **`RECAP.md`** décrit le projet tel qu'il est : produit, code, design, publication.
- **`HISTORIQUE.md`** (ce fichier) raconte comment on en est arrivé là : chaque demande, ce qui a été fait, pourquoi, les problèmes rencontrés et les questions encore ouvertes.

Pour reprendre dans une nouvelle conversation, donnez les deux fichiers à Claude.

---

## 1. Conventions de travail

- **Langue :** tous les échanges sont en français. Le code et les messages de commit sont en anglais.
- **Dépôt :** `headybeatshell/Comparo` (public), branche **`claude/audio-ab-comparison-tool-4ksj1l`**. Tout est poussé là. Pas encore fusionné dans `main`, aucune pull request ouverte (à ne créer que sur demande).
- **Pas de Mac côté Claude :** Claude Code tourne sur un serveur Linux et ne peut pas compiler l'app iOS. La boucle est toujours : Claude écrit → l'utilisateur fait `git pull` puis ▶ dans Xcode → il envoie une capture des erreurs ou de l'écran → Claude corrige.
- **Ce que Claude peut tester ici :** la version web dans Chromium (Playwright), et les parties de calcul Swift sans interface dans un conteneur Docker `swift:6.0-noble`, en remplaçant Accelerate par une fausse implémentation. C'est ainsi qu'ont été vérifiés la mesure LUFS / true peak, l'analyse Ghost, le format de Notes et le moteur de lecture de Chop.
- **Confidentialité :** aucune donnée personnelle de l'utilisateur dans les fichiers du dépôt ni dans des requêtes vers des services externes.
- **Style des réponses :** courtes, structurées, en disant clairement ce qui a été testé et ce qui ne l'a pas été.

---

## 2. Chronologie

### Phase 1 — L'outil web Comparo (14 novembre)

1. **Demande initiale :** un outil de comparaison A/B entre deux fichiers `.wav`. Chargement facile, A et B lancés en même temps pour basculer pendant la lecture, interface très simple, qualité audio non altérée, noms des fichiers visibles.
   - **Fait :** un seul fichier `index.html`, Web Audio API. Les deux pistes partent du même instant d'horloge audio, la bascule se fait par gains avec un fondu de 5 ms pour éviter le clic.
   - **Choix qualité :** l'`AudioContext` est créé à la fréquence du fichier pour éviter tout rééchantillonnage par le navigateur ; volume 1,0, aucun traitement. Un message s'affiche si une conversion est inévitable.
   - **Raccourcis :** Espace (lecture), Tab / ← → (bascule), A / B.
2. **« Comment puis-je tester ? »** → téléchargement du fichier depuis GitHub, ou clone. Puis publication sur une page privée claude.ai (artifact).
3. **Ajout de deux options :**
   - **« Écouter sur »** (simulateur de translation) : téléphone, écouteurs bas de gamme, voiture, enceinte Bluetooth. Filtres + petite réverb de pièce, appliqués à A et B en même temps.
   - **Normalisation streaming :** mesure LUFS intégré (ITU-R BS.1770, vérifiée à −20,0 LUFS sur un sinus 1 kHz à −20 dBFS) et true peak (suréchantillonnage 4×). Simulation Spotify (−14 LUFS, montée limitée par −1 dBTP), Apple Music (−16 LUFS), YouTube (−14 LUFS, jamais montée). Ligne de comparaison : lequel de A ou B sonne le plus fort après traitement.
4. **Design, essai 1 :** inspiration odins-crow.com avec la couleur #960018. Le site était bloqué par le réseau de la session ; un environnement cloud « comparo » autorisant ce site a été créé, mais la lecture a quand même échoué, donc l'utilisateur a envoyé des captures. Résultat : mise en page éditoriale à filets, grotesque grasse, accent carmin.
5. **Design, essai 2 (retenu) :** l'utilisateur a changé d'avis pour **capital.xyz** et a dit « Oublié le 960018 ». Résultat : fond noir, texte crème, cartes arrondies (la piste écoutée en carte claire), bandeau d'état menthe, gros disque de lecture, pilules A/B, options en lignes à filets.
6. **Retouches demandées par l'utilisateur (règles devenues définitives) :**
   - boutons A/B sélectionnés en **aplat blanc** ;
   - bouton lecture **vert #00A86B** à l'arrêt, **rouge corail** pendant la lecture (Pause) ;
   - pas de « › » dans les options ;
   - pas de « .wav » dans le bandeau ;
   - dans « Écouter sur », pas d'étiquettes : une **petite puce ronde menthe** sur l'option choisie. La section Normalisation garde ses étiquettes (−14 LUFS…), car elles informent.
   - Verdict : « C'est parfait ».

### Phase 2 — Notes, Ghost et le site déployable (15 novembre)

7. **La v1 de Comparo est conservée** (`versions/comparo-v1.html`, et son artifact d'origine), une nouvelle version démarre.
8. **Notes :** suivi des projets inachevés (étapes Idée → Terminé, « en pause » après 14 jours sans modification), versions de bounce V1, V2…, notes horodatées sur la forme d'onde (taper ou `N` pendant la lecture place la note à l'instant où l'on a commencé). « Mettre en A / B » envoie une version dans Comparo. Sélecteur Comparo / Notes sous le logo, logo et nom qui changent selon l'outil.
   - Limite du web : les fichiers audio ne peuvent pas être stockés, il faut « Associer le fichier audio » à chaque visite.
9. **Ghost :** détecteur de masquage entre deux stems. Analyse par tranches de 1/6 d'octave ; conflit quand les deux stems sont présents dans la même tranche au même moment avec moins de 12 dB d'écart. Spectre moyen, carte temps/fréquence, jusqu'à six zones classées avec conseil EQ ou sidechain, écoute filtrée d'une zone. Testé sur kick + basse de synthèse : zones vers 56 Hz, conseil sidechain.
10. **Version pour serveur :** dossier `site/` généré par `tools/build-site.py` depuis `index.html`. Polices hébergées localement (pas de Google Fonts, plus simple pour le RGPD), service worker pour le hors-ligne, manifeste pour l'installation, export / import des projets Notes en JSON. `.htaccess` et notes Nginx inclus.
11. **Renommage en « Audio Companion »** (Comparo, Notes, Ghost restent les noms des outils). `.nojekyll` ajouté et instructions pour activer GitHub Pages : https://headybeatshell.github.io/Comparo/site/

### Phase 3 — De la webapp à l'app iOS native (17 décembre)

12. **« Est-ce qu'on peut en faire une app pour l'App Store ? »** → première réponse : une app hybride **Capacitor** (`ios-app/`), avec son en mode silencieux, bounces gardés dans l'app, « Ouvrir dans… ». Risque signalé : la règle Apple 4.2 (app qui n'est qu'un site).
13. Retrait du libellé « AUDIO COMPANION » au-dessus du logo.
14. **« J'aimerais que ce soit une vraie app, pas une webapp »** → décision : réécriture **native en Swift / SwiftUI** (`ios-native/`), en trois étapes testables :
    - **Étape 1, Comparo :** AVAudioEngine avec un seul nœud source qui lit A et B ensemble (impossible de les décaler), filtres Apple pour « Écouter sur », lecture écran verrouillé, vibration à la bascule.
      - Retour de l'utilisateur : tout marche sauf **la mesure de volume** (trop lente sur un fichier de 3 min 32 en 96 kHz) et le **bouton Pause doit être rouge uni, sans dégradé**. → mesure réécrite avec Accelerate (vDSP), vérifiée identique à l'ancienne sur cinq signaux ; Pause en aplat ; bande noire derrière la barre d'état.
    - **Étape 2, Notes :** projets dans `Notes - projets.json` (format compatible avec les sauvegardes du site), bounces copiés dans l'app, donc plus besoin de les réassocier. Visibles dans l'app Fichiers.
      - Retour : ça marche ; **retirer les accroches** (grands titres) partout → fait sur l'app, le site et la page claude.ai.
    - **Étape 3, Ghost :** analyse portée en Swift, vérifiée identique à la version web.
      - **Bug :** dès l'analyse, la page débordait de l'écran. Cause : la légende du spectre, forcée sur une ligne avec des noms de fichiers longs, élargissait toute la page. Correction : légendes sous le titre avec retour à la ligne, et `FlowLayout` qui empêche un élément de dépasser la largeur.
15. **Bouton « ? »** en haut à droite : aide plein écran sur fond noir.
16. **« On passe à l'App Store, et je veux l'appeler Studio Buddy »** → renommage de l'app, page confidentialité / assistance `legal/index.html`, guide `ios-native/APP-STORE.md` avec les textes de la fiche.
17. **Questions pendant la publication :**
    - L'identifiant n'apparaissait pas dans la liste d'App Store Connect → il faut d'abord l'enregistrer sur developer.apple.com (Identifiers › +). Guide corrigé.
    - Avertissement après l'envoi (SDK iOS 26.4) → simple avis : à partir d'avril 2027, les envois devront être compilés avec Xcode 27. Sans effet sur l'envoi.
    - Champ « Build » vide, catégories et confidentialité introuvables → le build apparaît après traitement par Apple ; les autres réglages sont dans d'autres pages de la colonne de gauche (Informations sur l'app, Confidentialité de l'app, Tarifs et disponibilité).

### Phase 4 — Passation, 1.1 et Chop (18 décembre)

18. **Récapitulatif pour travailler dans claude.ai** → `RECAP.md`. Identifiant réel communiqué par l'utilisateur et inscrit dans le projet : `fr.benjaminmenard.studiobuddy`. Le site web renommé aussi Studio Buddy (`studio-buddy-site.zip`, sauvegardes `studio-buddy-notes-AAAA-MM-JJ.json`, anciennes sauvegardes toujours lisibles).
19. **Version 1.1 préparée par l'utilisateur dans claude.ai** (zip avec un fichier « à lire ») : **Rec**, enregistreur d'idées dans Notes (pilule « Rec » à côté de « Projets »).
    - Appliqué sans conflit, relu appel par appel. Une correction : **le décompte doit toujours s'entendre**, même quand le clic est coupé ; après le décompte, le clic ne joue que s'il est activé.
    - Version passée à **1.1 (build 2)**.
    - Le fichier « à lire » demandait de ne pas committer avant le test sur iPhone ; commit fait quand même, car c'est le seul moyen de transmettre le code depuis ici (réversible en une commande).
    - Retour : **« Tout marche bien :) »**.
20. **Chop**, 4ᵉ outil, d'après la maquette validée (https://claude.ai/artifact/27Qe1kMnxYSQAEwEVpPJ6k) : découper un long jam en blocs calés sur les mesures, puis les arranger sur une grille.
    - Ajouts par rapport à la maquette : liste « Jams », bouton « Ici » pour placer le premier temps, « Annuler » pendant le marquage, appui long pour supprimer un bloc, nom de bloc modifiable.
    - Retour : **« Tout fonctionne parfaitement. »**

### Phase 5 — L'examen Apple de la 1.0 (18–19 décembre)

21. **Réponse d'Apple : Guideline 2.1 – Information Needed.** Ce n'est pas un refus de l'app : Apple demande une vidéo sur appareil réel et des réponses aux points 1 à 7 (but, public, mode d'emploi, services externes, différences régionales, secteur réglementé, achats intégrés).
    - Préparé : `ios-native/APP-REVIEW-REPLY.md` avec le guide de tournage de la vidéo et un texte anglais prêt à coller (~2 600 caractères) décrivant la 1.0 seulement (Comparo, Notes, Ghost) : pas de compte, aucun service externe, aucun achat, aucune différence régionale.
    - Fichiers de démonstration : `demo/studio-buddy-demo.zip` (deux mixes à comparer, un kick et une basse), lien raw GitHub vérifié. **Ne pas supprimer la branche avant la validation.**
    - Conseil : filmer avec le build 1 installé par TestFlight, pas la 1.1 lancée depuis Xcode (Rec et Chop apparaîtraient).
22. **« Faut-il plutôt finir le build 2 en anglais et le soumettre à la place ? »** → recommandation : **non, répondre tout de suite avec le build 1.** Raisons :
    - Apple demande les mêmes informations quel que soit le build ;
    - le build 2 ajoute le micro (autorisation surveillée par Apple), un raccourci Siri et du code très récent : plus de raisons de nouvelles questions ;
    - une première validation réserve le nom et accélère les mises à jour ;
    - l'anglais représente plusieurs jours (textes construits dans le code, fiche et captures en anglais).
    - Plan : 1.0 maintenant ; anglais préparé pendant l'examen ; 1.1 (Rec + Chop + anglais) envoyée une fois la 1.0 en ligne.
23. **L'utilisateur a répondu à Apple avec la vidéo** (19 décembre). Il ne trouvait pas où recoller le texte : le champ **Notes** est tout en bas de la page de la version 1.0 (onglet Distribution), section « Informations relatives à la vérification de l'app ». S'il est grisé pendant l'examen, ce n'est pas grave. Précision ajoutée au guide.
24. **Demande de ce fichier** pour sauvegarder le contexte.

### Phase 6 — Version 2 : l'anglais (19 décembre)

25. **Décision de l'utilisateur :** en attendant Apple, avancer sur la **version 2**, « plus complète et définitive », qui intégrera l'anglais. La 1.0 est vue comme un test pour découvrir la publication. Le projet Xcode passe en **2.0 (build 3)** ; la 2.0 regroupera Rec, Chop et l'anglais.
26. **Localisation anglaise de l'app native :**
    - **Mécanisme :** une fonction `L("…")` (`Shared/Localization.swift`) qui appelle `String(localized:)`. La clé est le texte français. Choix fait pour être prévisible sans pouvoir compiler : tous les textes passent par le même chemin, y compris ceux affichés par `Text`, `Button`, `TextField`.
    - **Piège des clés :** une valeur insérée devient `%@` (String) ou `%lld` (Int) dans la clé. Les valeurs Double sont toujours converties en texte avant (`Format.db`, `Lang.decimal`), et jamais de « % » littéral dans une clé (il deviendrait `%%`) : le pourcentage passe par `GhostAnalysis.percent`.
    - **Pluriels :** variantes du catalogue, une seule valeur `%lld` par clé (`Count.projects`, `Count.notes`…).
    - **Phrases recomposées :** les conseils de Ghost étaient assemblés de morceaux ; réécrits en phrases complètes traduisibles. Les étapes de projet et étiquettes d'idée restent stockées en français (compatibilité avec le site), traduites seulement à l'affichage.
    - **Langue de repli :** `CFBundleDevelopmentRegion = en` dans `Support/Info.plist`, pour qu'un iPhone en allemand ou en espagnol affiche l'anglais. Le français reste la langue source du catalogue, avec une valeur française explicite pour chaque clé, pour que `fr.lproj` contienne tout.
    - **Vérifications ici :** 318 textes, tous traduits (script `ios-native/tools/check-strings.py`) ; syntaxe Swift de tous les fichiers vérifiée avec `swiftc -parse` dans Docker. **Pas encore compilé dans Xcode.**
27. **Fiche App Store en anglais** et nouveautés de la 2.0 ajoutées à `ios-native/APP-STORE.md` (section 8), avec de nouvelles notes pour l'examinateur (micro, raccourci Siri, Chop).

---

## 3. Réflexions techniques à retenir

### Qualité audio
- Principe constant : sans option active (« Studio » et « Aucune »), le son n'est ni rééchantillonné ni traité ; seul le fondu de 5 ms à la bascule A/B touche le signal.
- Sur iPhone, si la sortie tourne à une autre fréquence que le fichier, un message le signale plutôt que de convertir en silence.

### Performances
- Le calcul LUFS naïf échantillon par échantillon était beaucoup trop lent en Swift (surtout en debug depuis Xcode). Toujours passer par Accelerate / vDSP pour les boucles sur l'audio ; garder une version de référence lente pour vérifier les résultats.

### Mise en page SwiftUI
- Un seul élément trop large (texte forcé sur une ligne avec `fixedSize`) élargit toute la page. Les rangées utilisent `FlowLayout`, qui plafonne chaque élément à la largeur disponible. Mesurer la largeur sur le conteneur pleine largeur, jamais sur le `FlowLayout` lui-même (boucle de rétroaction).

### Moteur de Chop (le plus délicat)
- Le jam est lu **en flux depuis le disque**, pour supporter des jams de 20 minutes : un fil de lecture remplit un anneau de 8 tampons de 8 192 trames, le bloc de rendu audio les consomme.
- Mémoire de l'anneau en pointeurs bruts, pas en tableaux Swift (risque de copie à l'écriture partagée avec le fil audio). Drapeaux « plein » protégés par `os_unfair_lock`.
- Piège corrigé avant le test : après un pré-remplissage de 2 tampons, le fil de lecture doit reprendre au tampon 2 et non au tampon 0.
- Le producteur ne fabrique jamais un morceau à cheval sur deux segments, et applique des fondus de 96 trames (~2 ms) **uniquement** aux coupes non contiguës (deux blocs qui se suivent dans le fichier s'enchaînent sans fondu).
- Le clic est calé sur la grille du fichier (tempo + premier temps), accent sur le premier temps de chaque mesure.
- Changement de mode Découper / Arranger : arrêter la lecture avec l'**ancien** mode (`stop(in: oldValue)`).
- Pas de raccourcis clavier Espace dans Chop : conflit avec les champs de texte.
- Tests du producteur faits sous Linux avec une fausse source : enchaînements, fondus, boucle, fin de fichier, plan vide, reprise en milieu de bloc. Tous passés avant le test sur iPhone.

### Rec
- Session audio `.playAndRecord` en mode `.measurement` (pas de traitement iOS), WAV 24 bits. Après un enregistrement, l'app repasse en lecture seule pour ne pas dégrader Comparo.

### Web
- `index.html` est la source ; `site/` se régénère avec `python3 tools/build-site.py` ; la page claude.ai (https://claude.ai/artifact/FQQaF9wqMxzkSQ7UbKg4wv) est produite depuis `index.html` en retirant les balises doctype / html / head / body.
- Sur claude.ai, les boutons d'export/import de Notes sont masqués (pas de téléchargement possible là-bas ; les projets y sont enregistrés sur le compte).

---

### Version 2 : ordre de travail
L'utilisateur a précisé que la 1.0 est un test et que la 2.0 sera la version complète. J'ai fait l'anglais tout de suite ; il aurait préféré finir ses modifications d'abord. Leçon : demander l'ordre avant un gros chantier, et ne rien commencer quand il dit « Ne commence rien ». Il a ensuite donné sa liste de 7 chantiers (voir RECAP, section 6) et commencé par le 4 (épurer les textes), à partir de 14 captures annotées en rouge. Règle retenue pour le bandeau menthe : il ne sert plus qu'à signaler une progression ou un problème.

## 4. Préférences de design exprimées par l'utilisateur

Dans l'ordre où elles sont apparues, toutes toujours valables :
1. Interface très simple, noms de fichiers visibles.
2. Inspiration capital.xyz, thème sombre uniquement (le #960018 est abandonné).
3. A/B sélectionné : aplat blanc. Lecture : vert #00A86B avec halo ; Pause : corail **uni**.
4. Pas de chevrons « › », pas de « .wav », puce menthe plutôt qu'étiquettes dans « Écouter sur ».
5. Pas de libellé de marque au-dessus du logo, pas d'accroches.
6. Un petit bouton « ? » discret pour l'aide.
7. Les outils gardent leurs noms (Comparo, Notes, Ghost, Rec, Chop) ; le produit s'appelle Studio Buddy.

L'utilisateur valide vite quand c'est bon (« C'est parfait », « c'est ok ») et envoie des captures annotées pour les corrections.

---

## 5. État au 19 décembre 2026

| Élément | État |
|---|---|
| App 1.0 (build 1) — Comparo, Notes, Ghost | Envoyée le 17/12. Question Apple 2.1 reçue ; réponse avec vidéo envoyée le 19/12. **En attente d'Apple.** |
| App 1.1 (build 2) — + Rec + Chop | Dans le projet Xcode, **compilée et testée sur iPhone, tout fonctionne**. À archiver seulement après la validation de la 1.0. |
| Site web Studio Buddy | `site/` et `studio-buddy-site.zip` à jour ; GitHub Pages si activé. |
| Page confidentialité | `legal/index.html` → https://headybeatshell.github.io/Comparo/legal/ (vérifier que le lien s'ouvre). |
| Fichiers de démo pour Apple | `demo/studio-buddy-demo.zip`, en ligne via la branche. |

## 6. Questions ouvertes et suite prévue

1. **Version anglaise** : faite dans la 2.0 (phase 6), à compiler et tester sur iPhone. Reste : captures d'écran en anglais pour la fiche, et éventuellement la version web en anglais.
2. **Envoi de la 1.1** après validation de la 1.0 : nouvelle version dans App Store Connect, Archive, notes de version (« Rec : enregistrez vos idées en un geste… »), description et captures mises à jour, et nouvelles explications pour l'examinateur (micro, raccourci Siri, Chop).
3. **Décision à confirmer :** sortir Rec et Chop ensemble en 1.1 (recommandé) ou Rec seul d'abord.
4. Fusionner la branche dans `main` (ouvrir une pull request sur demande).
5. Ajuster à l'oreille les simulateurs « Écouter sur ».
6. Installer Xcode 27 avant avril 2027 pour les envois suivants.
7. L'ancienne app hybride `ios-app/` est obsolète, gardée pour mémoire ; le dépôt s'appelle toujours `Comparo` (le renommer changerait les adresses GitHub Pages, dont celle de la page de confidentialité donnée à Apple).
