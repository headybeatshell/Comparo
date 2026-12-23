# Studio Buddy — récapitulatif du projet

Document de passation : il résume tout le travail fait jusqu'ici (décembre 2026), pour continuer dans une autre conversation avec Claude. Donnez ce fichier à Claude en début de conversation, avec les fichiers de code concernés par ce que vous voulez changer.

## 1. Le produit

**Studio Buddy** est une app iOS native (iPhone et iPad) pour producteurs et ingénieurs du son. Elle regroupe trois outils, accessibles par trois pilules sous le logo :

| Outil | Rôle |
|---|---|
| **Comparo** | Comparaison A/B de deux fichiers audio lus en parfaite synchronisation, avec bascule sans coupure. Mesure LUFS intégré (ITU-R BS.1770) et true peak (suréchantillonnage 4x). « Écouter sur » : simulation téléphone, écouteurs bas de gamme, voiture, enceinte Bluetooth. « Normalisation » : volume appliqué par Spotify (−14 LUFS), Apple Music (−16 LUFS) ou YouTube (−14 LUFS, jamais monté). |
| **Notes** | Suivi des projets inachevés : étapes (Idée, Composition, Arrangement, Mix, Master, Terminé), versions de bounce V1, V2…, notes horodatées sur la forme d'onde. Un projet non modifié depuis 14 jours est « en pause ». « Mettre en A / B » envoie une version dans Comparo. |
| **Ghost** | Détecteur de masquage : deux stems (kick et basse, voix et guitare…), analyse spectrale par tranches de 1/6 d'octave, zones où les deux sons se masquent (moins de 12 dB d'écart), spectre moyen, carte temps/fréquence, conseils EQ ou sidechain, écoute filtrée d'une zone. |

Principes : tout se fait sur l'appareil, aucune donnée collectée, aucun compte. Lecture fidèle : sans option, le son n'est ni rééchantillonné ni traité (seul un fondu de 5 ms à la bascule A/B évite les clics).

Il y a un bouton « ? » en haut à droite qui ouvre une aide plein écran sur fond noir.

## 2. Où en est la publication (22 décembre 2026)

- Compte Apple Developer actif, équipe « Benjamin Menard ».
- Identifiant de l'app (bundle ID) : `fr.benjaminmenard.studiobuddy`, enregistré chez Apple et inscrit dans le projet Xcode du dépôt. Il ne doit plus changer.
- Version 1.0 (build 1) archivée et envoyée sur App Store Connect le 17 décembre, avec un simple avertissement : à partir d'avril 2027, les envois devront être compilés avec Xcode 27.
- Fiche remplie et 1.0 soumise. Apple a répondu « Guideline 2.1 – Information Needed » (demande de vidéo et d'explications, pas un refus). Réponse envoyée le 19 décembre avec une vidéo sur iPhone et le texte de `ios-native/APP-REVIEW-REPLY.md` ; fichiers de démo dans `demo/studio-buddy-demo.zip`. **En attente d'Apple.** Le guide de publication est dans `ios-native/APP-STORE.md`.
- **1.0 validée par Apple le 21 décembre**, passée en gratuit, publication manuelle.
- Site de l'éditeur : **bananapp.fr** (hébergement Aqueos, domaine et e-mails chez Gandi, certificat HTTPS Let's Encrypt). Sources dans `web/` :
  - `web/index.html` : page d'accueil de bananapp.fr ;
  - `web/studio-buddy/` : aide (FR `/studio-buddy/`, EN `/studio-buddy/en/`), confidentialité (FR `/studio-buddy/confidentialite/`, EN `/studio-buddy/en/privacy/`) et fichiers de démo (`/studio-buddy/demo/studio-buddy-demo.zip`). Contact : contact@bananapp.fr.
  - À mettre dans App Store Connect : URL de confidentialité https://bananapp.fr/studio-buddy/confidentialite/ et URL d'assistance https://bananapp.fr/studio-buddy/ (anglais : `/en/privacy/` et `/en/`).
- Les URL de confidentialité et d'assistance de la 1.0 sont verrouillées (elles ne changent qu'avec une nouvelle version) : elles pointent encore vers `legal/index.html` sur GitHub Pages. **Décision : le dépôt reste public jusqu'à la sortie de la 2.0**, qui passera les deux URL sur bananapp.fr ; ensuite seulement, le dépôt passe en privé.
- Modèle économique décidé pour la 2.0 : **gratuit + achat unique « Pro »** (StoreKit, sans pub ni serveur). Partage prévu : gratuit = Comparo A/B + LUFS/true peak, Notes jusqu'à 3 projets, Rec simple, accordeur ; Pro = « Écouter sur » et normalisation, projets illimités, clic/décompte/widget, Chop. Offrir Pro aux utilisateurs de la 1.0 (AppTransaction.originalAppVersion < 3, en production). **Codé le 22 décembre** : `Shared/Pro.swift` (ProStore StoreKit 2, pastille ProBadge, encart ProBanner, écran ProSheet), produit `fr.benjaminmenard.studiobuddy.pro` à 4,99 €, fichier de test `ios-native/StudioBuddy.storekit` (à choisir dans le schéma : Run › Options › StoreKit Configuration). Encarts : liste des projets à 3 projets, Chop dès 2 blocs ; section Pro dans l'aide.
- **Changement de stratégie (23 décembre) : la 2.0 sort entièrement gratuite.** `ProStore.freeForEveryone = true` (dans `Shared/Pro.swift`) : Pro actif pour tous, aucune pastille, aucun encart, aucun appel StoreKit, section Pro de l'aide masquée. Pas d'achat intégré à créer, ni contrat payant : statut DSA « non-commerçant » possible (l'app était absente de l'UE faute de statut). Dans ~6 mois, si l'intérêt est confirmé : `freeForEveryone = false` et `firstPaidBuild` = numéro de build de cette version, pour que tous les utilisateurs déjà installés gardent Pro gratuitement ; il faudra alors micro-entreprise, statut commerçant, contrat payant et achat intégré. Le site et `PITCH-BRIEF.md` sont alignés sur le « tout gratuit ».
- **2.0 validée par Apple le 23 décembre 2026** (soumise le même jour, build 3, fiches FR + EN, vidéo `dist/studio-buddy-2.0-demo.mp4`, textes dans `ios-native/APP-STORE-2.0-TEXTES.md`). Nom de la fiche anglaise différent de « Studio Buddy » (déjà pris en anglais par une autre app) ; le nom sous l'icône reste « Studio Buddy ». Langue principale encore « Français » : impossible de passer à l'anglais tant que la 1.0 (sans anglais) existait ; à refaire avec la prochaine version. Reste : publier la 2.0 si publication manuelle, statut DSA (non-commerçant) pour l'UE, mettre en ligne les pages du site (`dist/bananapp-site-v2-gratuit.zip`, `dist/bananapp-favicon.zip`).

**Pour chaque mise à jour**, augmentez `MARKETING_VERSION` (1.1…) et `CURRENT_PROJECT_VERSION` (2, 3…).

## 3. Le code

Dépôt GitHub : `headybeatshell/Comparo`, branche `claude/audio-ab-comparison-tool-4ksj1l` (pas encore fusionnée dans `main`).

| Dossier | Contenu |
|---|---|
| `ios-native/` | **L'app Studio Buddy** (Swift / SwiftUI). C'est la version à faire évoluer. |
| `index.html` | Version web d'origine, un seul fichier (Comparo, Notes, Ghost). Nom affiché : « Studio Buddy ». |
| `site/` | La version web prête à déposer sur un serveur, générée par `python3 tools/build-site.py` à partir de `index.html`. |
| `ios-app/` | Ancienne app hybride (Capacitor, le site dans une coquille). Remplacée par `ios-native/`, gardée pour mémoire. |
| `legal/` | Page confidentialité et assistance de l'App Store. |
| `versions/comparo-v1.html` | Première version, Comparo seul. |

### Structure de l'app native (`ios-native/AudioCompanion/`)

Le projet Xcode s'appelle encore `AudioCompanion` en interne : c'est sans importance, seul le nom affiché compte (« Studio Buddy »). Tout fichier `.swift` ajouté dans ce dossier est inclus automatiquement dans le projet (Xcode 16, dossiers synchronisés). Cible : iOS 17, Swift 5.

| Fichier | Rôle |
|---|---|
| `AudioCompanionApp.swift` | Point d'entrée, session audio `.playback`, réception des fichiers « Ouvrir dans Studio Buddy ». |
| `Shared/Theme.swift` | Couleurs, polices et composants de base (bouton lecture, bandeau, lignes d'options). |
| `Shared/AppShell.swift` | En-tête (logo, nom, bouton ?), pilules Comparo / Notes / Ghost, logos, `FlowLayout`. |
| `Shared/HelpView.swift` | L'écran d'aide plein écran. |
| `Audio/PlaybackEngine.swift` | Moteur de lecture A/B (AVAudioEngine, rendu échantillon par échantillon, fondus, chaîne EQ / compresseur / réverb pour « Écouter sur »). Aussi utilisé par Ghost. |
| `Audio/Loudness.swift` | Mesure LUFS et true peak (version rapide avec Accelerate + version de référence). |
| `Audio/Presets.swift` | Réglages des simulateurs « Écouter sur », plateformes de normalisation, formatage des nombres en français. |
| `Audio/AudioFileLoader.swift` | Chargement des fichiers (WAV, AIFF, FLAC, MP3, AAC) et rééchantillonnage si besoin. |
| `Comparo/ComparoModel.swift`, `ComparoView.swift` | Logique et écran de Comparo (écran de verrouillage, vibration à la bascule…). |
| `Notes/NotesData.swift`, `NotesStore.swift`, `NotesPlayer.swift`, `NotesView.swift` | Données, enregistrement, lecture et écrans de Notes. |
| `Ghost/GhostAnalysis.swift`, `GhostModel.swift`, `GhostView.swift` | Analyse de masquage, logique et écran de Ghost. |

### Données de Notes

Dans le dossier Documents de l'app, visible dans **Fichiers › Sur mon iPhone › Studio Buddy** :
- `Notes - projets.json` : tous les projets, versions et notes (format compatible avec les sauvegardes exportées par la version web) ;
- `Bounces/` : les fichiers audio des versions.

Toute évolution du format doit rester capable de relire les anciens fichiers.

## 4. Le design

Inspiré de capital.xyz. Thème sombre uniquement.

| Élément | Valeur |
|---|---|
| Fond | noir |
| Texte | crème |
| Cartes | crème, texte noir ; la piste écoutée passe en carte claire |
| Bandeau d'état | menthe, en haut de chaque outil |
| Bouton lecture | rond, vert `#00A86B` avec halo à l'arrêt ; corail **uni, sans dégradé** pendant la lecture (Pause) |
| Boutons A / B sélectionnés | aplat blanc, lettre noire ; non sélectionné : contour |
| Options « Écouter sur » | lignes à filets fins, pas de « › », une petite puce ronde menthe sur l'option choisie |
| Typographie | grands titres en grotesque fine, libellés en mono majuscule espacée |

Choix déjà tranchés : pas d'accroche (grand titre) en haut des outils, pas de libellé de marque au-dessus du logo, pas de « .wav » dans le bandeau.

## 5. Méthode de travail

- L'historique complet des échanges et des décisions est dans `HISTORIQUE.md`.

- Maquette de design (Rec et Chop) : https://claude.ai/artifact/27Qe1kMnxYSQAEwEVpPJ6k

- Claude écrit le code, mais ne peut pas compiler une app iOS : il faut Xcode sur votre Mac.
- Boucle habituelle : Claude modifie des fichiers → vous les remplacez dans le projet → ▶ dans Xcode → en cas d'erreur, vous envoyez une capture de la liste des erreurs (icône ⚠︎) → Claude corrige.
- Pour une nouvelle version : **Product › Archive** puis **Distribute App**, après avoir augmenté le numéro de build.
- Les fiches App Store en français et les textes prêts à copier sont dans `ios-native/APP-STORE.md`.

## 6. Version 2.0 (décembre 2026)

La 1.0 sert de test pour découvrir la publication sur l'App Store. **La 2.0 est la version complète et définitive** : Rec, Chop et l'anglais. Elle est dans le projet Xcode en **2.0 (build 3)**, à envoyer une fois la 1.0 validée (guide : `ios-native/APP-STORE.md`, section 8, avec la fiche en anglais).

- **Anglais** (ajouté le 19 décembre, pas encore compilé) : l'app suit la langue de l'iPhone (français, sinon anglais). Textes via `L("…")` dans `Shared/Localization.swift`, traductions dans `Localizable.xcstrings`, `InfoPlist.xcstrings` (micro) et `AppShortcuts.xcstrings` (Siri). Nombres et dates selon la langue. Les étapes et étiquettes restent stockées en français. Contrôle : `python3 ios-native/tools/check-strings.py`. Détails : `ios-native/LISEZMOI.md`, section « Langues ».

- **Liste des chantiers 2.0** (dans l'ordre de l'utilisateur ; ne rien commencer sans son feu vert) : 1. widget bouton Rec ; 2. Chop en paysage : forme d'onde plein écran ; 3. idem dans Notes pour commenter ; 4. épurer les textes ; 5. ~~style des fenêtres modales~~ (abandonné le 19 décembre) ; 6. cœurs favoris sur les projets ; 7. anglais à la fin : **fait le 19 décembre**.
- **Épuration des textes (chantier 4, 19 décembre, pas encore compilé)** : bandeau menthe retiré partout, sauf pendant l'analyse Ghost ou si elle échoue ; textes de bas de page retirés (Comparo, Projets, Rec, Ghost, import et export de Chop) ; avertissement de fréquence de Comparo remplacé par une pastille jaune « ! » près de « Boucle » (`WarnBadge`) ; « + Nouveau projet » et « + Ajouter un bounce » remplacés par un rond menthe « + » (`PlusButton`) ; étapes du projet regroupées dans un menu « Étape : » ; étiquettes, tempo, tonalité et description d'une idée derrière « Détails » ; nom de fichier et durée retirés de l'en-tête de la timeline ; sous-titre du jam retiré dans Découper.
- **Paysage (chantiers 2 et 3, 19 décembre, pas encore compilé)** : sur iPhone, seuls la timeline d'une version (Notes) et Découper (Chop) peuvent tourner ; ailleurs l'app reste en portrait et y revient d'elle-même. `Shared/Orientation.swift` (AppDelegate qui donne les orientations permises, `Orientation.allowLandscape`), `RootView` superpose `NotesLandscape` ou `ChopLandscape` (forme d'onde plein écran, lecture, champ de note ou bouton Marquer) quand l'iPhone est de côté. Orientations iPhone déclarées dans le projet : portrait + paysage. L'iPad tourne librement comme avant. Le verrou de rotation d'iOS empêche la rotation (pas de bouton plein écran pour l'instant).
- **Retours sur le paysage (19 décembre, pas encore compilé)** : bouton de rotation (`RotateButton`, iPhone seulement) à côté du titre de la version et de « Mesure » dans Découper, et pour revenir en portrait en paysage ; une version s'ouvre maintenant en plein écran (`VersionScreen`, retour « ← nom du projet »), la liste des versions a un chevron, ouvrir un projet ou ajouter un bounce n'ouvre plus de version d'office ; Chop : appui long sur un bloc → « Trim » (feuille avec forme d'onde zoomée, début et fin à la mesure près, au temps près hors grille, écoute en boucle) ou supprimer (`ChopModel.trim`). Trim refait le même jour à la demande de l'utilisateur : au doigt et libre (jamais calé sur la grille), poignées à glisser sur une forme d'onde zoomée (pincer pour zoomer, glisser pour se déplacer, « Recadrer »), formes d'onde détaillées calculées à la volée (`ChopModel.peaks(_:from:to:bins:)`), temps au centième de seconde.
- **Passe d'anglais finale (19 décembre)** : 39 nouveaux textes traduits, 93 clés inutilisées retirées de `Localizable.xcstrings` (Ghost, bandeaux, textes épurés) ; `check-strings.py` : 264 textes, 0 sans anglais. Widget : `RecWidget/Localizable.xcstrings` et langues déclarées dans `Support/RecWidget-Info.plist`. Fiche 2.0 (`APP-STORE.md`, section 8) mise à jour : nouveautés (widget, Trim, plein écran, favoris, icône, Ghost retiré).
- **Lot de corrections (20 décembre, pas encore compilé)** : Notes, bouton lecture rapide (`QuickPlay`) à gauche de chaque version dans un projet, la lecture s'arrête au retour à la liste des projets ; Chop › Arranger, progression de lecture sur le bloc en cours (`ChopModel.slotProgress`), appui long sur un bloc → « Renommer » ; « Importer une sauvegarde du site » retiré de la liste des projets et placé à la fin de l'aide (section « Sauvegarde du site »). 4 textes traduits, 0 sans anglais.
- **Retours du 20 décembre (pas encore compilé)** : import de sauvegarde du site supprimé (le site va disparaître, `importBackup` retiré, l'ancien format reste lisible au chargement) ; une idée Rec peut être ajoutée comme nouvelle version d'un projet existant (menu « Ajouter à un projet », `IdeasStore.addToProject`) ; bouton d'arrêt de Rec sans le mot « Stop », carré centré.
- **Glisser pour supprimer (20 décembre, pas encore compilé)** : dans un projet, glisser une version vers la gauche fait apparaître un bloc corail « Supprimer » (`SwipeToDelete` dans `NotesView.swift`, une ligne ouverte à la fois, toucher la ligne la referme ; action VoiceOver « Supprimer »).
- **Widget « Rec » (chantier 1, 19 décembre, pas encore compilé)** : nouvelle cible Xcode `RecWidget` ajoutée à la main dans le projet (dossier `ios-native/RecWidget/`, Info.plist `Support/RecWidget-Info.plist`, intégrée à l'app). Petit widget d'accueil (rond corail « Rec »), rond et ligne de l'écran verrouillé ; un toucher ouvre `studiobuddy://rec` (schéma d'URL déclaré dans `Support/Info.plist`, géré dans `AudioCompanionApp.onOpenURL` → `requestQuickRecord`). Garder les numéros de version identiques dans les deux cibles.
- **Ghost retiré de la 2.0** (19 décembre, à la demande de l'utilisateur) : code déplacé dans `ios-native/archive/Ghost/` (hors compilation, avec un README pour le remettre). L'app 2.0 a trois outils : Comparo, Notes (avec Rec), Chop. Fiche App Store 2.0 (`APP-STORE.md`, section 8) mise à jour sans Ghost. Les textes Ghost restent dans `Localizable.xcstrings` jusqu'au nettoyage final.
- **Favoris sur les projets (chantier 6, 19 décembre, pas encore compilé)** : champ `fav` dans `Project` (absent = non favori, donc anciens projets et sauvegardes du site lisibles) ; cœur sur chaque ligne de projet (ne change pas la date de modification) et cœur-filtre à côté du « + ». Composants partagés `HeartButton` et `HeartFilter` dans `AppShell.swift`, aussi utilisés par Rec.
- **Nouvelle icône 2.0** (19 décembre) : version claire et version sombre dans `Assets.xcassets/AppIcon.appiconset` ; fichiers sources (SVG, PNG 1024) dans `ios-native/design/icon-v2/`.
- **Rec** (dans Notes, pilule « Rec » à côté de « Projets ») : code écrit et design validé le 18 décembre, compilé et testé sur iPhone le même jour : tout fonctionne. Le décompte s'entend toujours, même sans le clic. Fichiers : `Notes/IdeaRecorder.swift`, `IdeasStore.swift`, `IdeasView.swift`, `IdeasData.swift`, `Shared/RecordIdeaIntent.swift`, plus de petites modifications de `NotesView`, `NotesStore`, `AppShell`, `AudioCompanionApp`, `HelpView` et `Support/Info.plist` (autorisation du micro). Enregistrement WAV 24 bits sans traitement iOS ; bouton ⋯ qui ouvre une feuille de réglages (entrée, clic au casque, décompte, tempo avec Tap) ; favoris (cœur sur chaque idée, cœur-filtre à côté de « Importer ») à la place des filtres par étiquette ; étiquettes, « Créer un projet » (l'idée devient la V1), partage, import, raccourci « Enregistrer une idée ». Données : `Notes - idées.json` et dossier `Idées/`.
- **Chop** (4ᵉ outil) : codé le 18 décembre, **compilé et testé sur iPhone : tout fonctionne**. Recommandation : le sortir avec Rec dans la 1.1. Fichiers : `Chop/ChopData.swift` (jam, blocs, arrangement), `ChopEngine.swift` (lecture par morceaux depuis le disque sur un fil de lecture, anneau de tampons, clic calé sur la grille, fondus de 2 ms aux coupes, export WAV 24 bits), `ChopModel.swift`, `ChopView.swift`, plus `AppShell` (4ᵉ pilule, logo à deux barres), `AudioCompanionApp`, `HelpView`. Ajouts à la maquette : liste « Jams » des jams déjà importés, bouton « Ici » pour placer le premier temps à la tête de lecture, « Annuler » pendant le marquage, appui long pour supprimer un bloc. Données : `Chop - jams.json` et dossier `Chop/`.
- **Accordeur (21 décembre, pas encore compilé)** : pilule « Accordeur » dans Notes (à côté de Projets et Rec), `Notes/Tuner.swift` : détection YIN au micro (testée sur Linux : moins de 0,5 cent d'erreur de 41 Hz à 1,3 kHz), note en grand (lettres, solfège en français), repère −50/+50 cents, menthe sous 5 cents, diapason La4 415–466 Hz mémorisé. Le micro s'arrête quand on quitte l'accordeur ou l'app.

## 7. Idées pour la suite (non commencées)

- Fusionner la branche dans `main` pour simplifier le dépôt.
- Ajuster à l'oreille les simulateurs « Écouter sur ».
- Préparer la compilation avec Xcode 27 avant avril 2027.
