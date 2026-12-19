# Studio Buddy — app iOS native

Version 100 % native (Swift / SwiftUI), publiée sous le nom **Studio Buddy**, pour iPhone et iPad.

Trois outils : **Comparo**, **Notes** (avec Rec) et **Chop**, plus le widget « Rec ». Ghost (dans la 1.0) a été retiré de la 2.0 ; son code est dans `archive/Ghost/`. On passe de l'un à l'autre avec les boutons sous le logo.

## Ce que fait cette version

- **Comparaison A/B :** les deux fichiers sont lus par un seul moteur, échantillon par échantillon. A et B ne peuvent donc jamais se décaler. La bascule se fait avec un fondu de 5 ms, puis le gain revient exactement à 1.
- **Qualité :** le moteur tourne à la fréquence du fichier A. B n'est converti que s'il est à une autre fréquence. Si la sortie de l'iPhone tourne à une autre fréquence, un message l'indique.
- **Mesures :** volume perçu (LUFS, ITU-R BS.1770-4) et true peak (suréchantillonnage ×4). Ce sont les mêmes calculs que sur le site, vérifiés sur des signaux de référence.
- **Écouter sur :** téléphone, écouteurs, voiture, enceinte Bluetooth. Ce sont des filtres, un compresseur et une petite pièce, avec les mêmes réglages que sur le site.
- **Normalisation :** Spotify, Apple Music, YouTube.
- **Spécifique à l'iPhone :**
  - le son passe même en mode silencieux ;
  - la lecture continue écran verrouillé, avec les commandes sur l'écran de verrouillage et dans le Centre de contrôle ;
  - la lecture se met en pause si un appel arrive ou si on débranche le casque ;
  - un petit retour haptique se fait sentir à chaque bascule A/B ;
  - « Ouvrir dans Studio Buddy » fonctionne depuis Fichiers, AirDrop, Mail…
  - sur iPad avec clavier : `Espace` lance ou arrête la lecture, `A` et `B` choisissent la piste.
- **Formats :** WAV, AIFF, CAF, FLAC, MP3, AAC.

## Notes

- **Projets :** étapes Idée → Terminé, notes du projet, filtres En cours / Terminés / Tous. Un projet non modifié depuis 14 jours est marqué « en pause ».
- **Versions :** « + Ajouter un bounce » copie le fichier dans l'app et le numérote V1, V2, V3… Le fichier reste disponible aux prochaines ouvertures.
- **Notes sur la timeline :** lancez la lecture et commencez à écrire : la note est placée à l'instant où vous avez commencé à taper. Chaque note est un repère menthe sur la forme d'onde ; touchez-le pour y revenir.
- **Mettre en A / Mettre en B :** envoie la version dans Comparo pour la comparer à une autre.
- **« Ouvrir dans Studio Buddy » :** si un projet Notes est ouvert, le fichier devient une nouvelle version ; sinon il va dans Comparo.
- **Où sont les données :** dans Fichiers › Sur mon iPhone › Studio Buddy (`Notes - projets.json` et le dossier `Bounces`). Elles sont aussi incluses dans les sauvegardes iCloud de l'iPhone.
- **Depuis le site :** « Importer une sauvegarde du site » reprend un fichier exporté avec « Exporter mes projets ». Les fichiers audio ne sont pas dans la sauvegarde : « Associer le fichier audio » les relie à nouveau.

## Rec (dans Notes, version 1.1)

- **Enregistrer :** pilule « Rec » sous le bandeau de Notes, puis le gros bouton corail. Le son est pris sans le traitement automatique de la voix d'iOS (pas de gain auto ni de réduction de bruit), en WAV 24 bits à la fréquence du matériel (48 kHz en général). Une interface audio branchée est utilisée d'office.
- **Bouton ⋯ :** à droite des pilules Projets / Rec, il ouvre les réglages d'enregistrement : entrée utilisée, clic au casque, décompte d'une mesure, tempo (réglable ou tapé au doigt). Une pastille menthe s'allume quand le clic ou le décompte est actif, et la ligne sous le vu-mètre les rappelle (« Clic · Décompte · 92 BPM »). Le tempo est gardé avec l'idée.
- **Vu-mètre :** menthe, jaune au-dessus de −3 dBFS, corail si le signal a saturé.
- **Favoris :** le cœur d'une idée la met en favori ; le cœur à côté de « Importer » n'affiche que les favoris.
- **Ranger :** nom, étiquette (Mélodie, Riff, Accords, Rythme, Voix, Autre), tempo, tonalité, texte libre.
- **Créer un projet :** l'idée devient un projet à l'étape Idée, son enregistrement devient la V1.
- **Partager le fichier :** une copie au nom lisible (« Idée du 18 déc. à 13 h 20 - 92 BPM.wav »), pour AirDrop vers le Mac.
- **Importer :** un mémo du Dictaphone ou n'importe quel fichier audio ; « Ouvrir dans Studio Buddy » fonctionne aussi quand Rec est affiché.
- **Raccourci :** « Enregistrer une idée » apparaît tout seul dans Raccourcis et Spotlight, marche avec Siri (« Enregistrer une idée dans Studio Buddy ») et peut aller sur le bouton Action.
- **Données :** `Notes - idées.json` et le dossier `Idées`, à côté des projets. Le fichier des projets n'est pas modifié.
- Quitter Notes ou recevoir un appel arrête l'enregistrement, en gardant ce qui a été joué.

## Ghost (retiré de la 2.0)

- **Détecteur de masquage :** chargez deux stems (kick et basse, voix et guitare…) qui démarrent au même moment. L'analyse se fait sur l'iPhone, en quelques secondes.
- **Spectre moyen :** A en crème, B en menthe, zones de conflit en corail.
- **Dans le temps :** où et quand les stems se masquent ; touchez pour vous placer.
- **Zones de conflit :** jusqu'à six zones, avec la part du temps, le stem le plus fort et un conseil (EQ ou sidechain). « Écouter » isole la zone avec un filtre passe-bande ; « A + B », « A seul », « B seul » choisissent ce qu'on entend.
- Mêmes calculs que sur le site : sur un kick et une basse de test, les zones trouvées sont identiques.

## Chop (version 1.2)

- **Importer un jam :** depuis Fichiers, une version de Notes ou une idée de Rec. Le fichier est copié dans l'app (dossier `Chop`) et n'est jamais modifié. Les jams déjà importés restent dans la liste « Jams ».
- **Bouton ⋯ :** tempo (− / + / Tap), premier temps (‹ › par pas de 10 ms, ou « Ici » pour le placer à la tête de lecture), caler sur les mesures, clic, lecture en boucle de l'arrangement.
- **Découper :** pendant l'écoute, « Marquer le début » puis « Marquer la fin ». Le passage devient un bloc (A à H, huit au plus), calé sur la mesure la plus proche si « Caler sur les mesures » est actif. La lettre fait écouter le bloc en boucle, « + » l'ajoute à l'arrangement, un appui long le supprime. Le nom de chaque bloc se modifie directement.
- **Arranger :** les blocs s'alignent sur une grille de 16 mesures par ligne. Touchez un bloc pour le choisir (la tête de lecture y va) : ← → le déplacent, ×2 le double, « Retirer » l'enlève. Les boutons « + A », « + B »… ajoutent un bloc après celui choisi, ou à la fin.
- **Lecture :** le jam est lu par morceaux depuis le disque (un jam de 20 minutes ne tient pas en mémoire). Les passages s'enchaînent sans trou ; un fondu de 2 ms adoucit chaque coupe. Le clic suit la grille du jam.
- **Exporter :** WAV 24 bits à la fréquence du jam, avec le tempo dans le nom. « Nouvelle version dans Notes » l'ajoute au projet d'où vient le jam (ou crée un projet à son nom), « Mettre en B dans Comparo » le charge en B, « Partager le WAV » ouvre la feuille de partage.
- **Données :** `Chop - jams.json` et le dossier `Chop`, dans Fichiers › Sur mon iPhone › Studio Buddy.
- **« Ouvrir dans Studio Buddy »** quand Chop est affiché : le fichier devient un nouveau jam.

## Lancer l'app sur votre iPhone

Il faut un Mac avec **Xcode 16** ou plus récent. Node.js n'est pas nécessaire pour cette version.

1. Récupérez la branche à jour : `git pull` si vous avez cloné le dépôt, sinon téléchargez à nouveau le ZIP.
2. Double-cliquez sur `ios-native/AudioCompanion.xcodeproj`. Xcode s'ouvre.
3. Cliquez sur **AudioCompanion**, tout en haut de la colonne de gauche, puis sur l'onglet **Signing & Capabilities**.
   - Dans **Team**, choisissez votre compte Apple.
   - L'identifiant de l'app est `fr.benjaminmenard.studiobuddy`. Ne le changez pas : c'est celui enregistré sur l'App Store.
4. Branchez l'iPhone, choisissez-le en haut de la fenêtre, puis cliquez sur ▶.

Si Xcode affiche des erreurs en rouge, faites une capture d'écran de la liste des erreurs (icône ⚠︎ dans la colonne de gauche) et envoyez-la. Je n'ai pas pu compiler cette version moi-même : il faut un Mac pour ça.

## Langues (version 2.0)

L'app est en **français** et en **anglais**. Elle suit la langue de l'iPhone : français si l'iPhone est en français, anglais sinon. Pour tester l'anglais : Réglages › Général › Langue et région, ou, dans Xcode, **Product › Scheme › Edit Scheme… › Run › Options › App Language › English**.

- **Textes :** tous les textes affichés passent par `L("…")` (`Shared/Localization.swift`). La clé est le texte français ; une valeur insérée devient `%@` (texte) ou `%lld` (nombre entier) dans la clé.
- **Traductions :** `AudioCompanion/Localizable.xcstrings`, qui s'ouvre dans Xcode comme un tableau français / anglais. Les singuliers et pluriels (« 1 projet », « 3 projets ») y sont des variantes.
- **Autorisation du micro :** `AudioCompanion/InfoPlist.xcstrings`. **Phrases Siri :** `AudioCompanion/AppShortcuts.xcstrings`.
- **Nombres et dates :** virgule décimale et dates en français, point décimal et dates en anglais (`Lang.decimal`, `Lang.locale`).
- **Données :** les étapes des projets et les étiquettes des idées restent enregistrées en français dans les fichiers (compatibles avec le site) ; seul leur affichage est traduit.
- **Vérifier qu'aucun texte n'a été oublié :** `python3 ios-native/tools/check-strings.py` liste les textes du code sans traduction anglaise.

Pour ajouter un texte : écrivez-le en français dans le code avec `L("…")`, puis ajoutez sa traduction dans `Localizable.xcstrings` (dans Xcode : bouton **+** du catalogue, clé = le texte français exact).

## Organisation

| Dossier | Contenu |
|---|---|
| `AudioCompanion/Audio/` | Moteur de lecture, chargement des fichiers, mesure LUFS / true peak, réglages des simulateurs |
| `AudioCompanion/Comparo/` | Écran et logique de Comparo |
| `AudioCompanion/Notes/` | Projets, versions, notes, forme d'onde, lecteur |
| `archive/Ghost/` | Ghost, mis de côté (non compilé) |
| `RecWidget/` | Widget « Rec » (cible à part) et ses traductions |
| `AudioCompanion/Chop/` | Découpe et réarrangement d'un jam, moteur de lecture par morceaux, export |
| `AudioCompanion/Shared/` | Couleurs, polices, composants communs, traduction (`Localization.swift`), aide, raccourci Siri |
| `AudioCompanion/*.xcstrings` | Traductions anglaises (textes, autorisation du micro, phrases Siri) |
| `AudioCompanion/Assets.xcassets` | Icône, couleur d'accent, fond de l'écran de lancement |
| `Support/Info.plist` | Types de fichiers acceptés, lecture en arrière-plan, thème sombre |

Les fichiers ajoutés dans `AudioCompanion/` sont pris en compte automatiquement par Xcode.

## Différence avec `ios-app/`

`ios-app/` est la version hybride : le site affiché dans une app. Cette version-ci la remplace. Elle utilise le même identifiant d'app, ce qui permet de l'envoyer sur l'App Store à la place de la version hybride. Les étapes App Store (TestFlight, fiche, captures) sont les mêmes que dans `ios-app/LISEZMOI-iOS.md`.

## Widget « Rec » (version 2.0)

- Code : `RecWidget/RecWidget.swift` (cible Xcode `RecWidget`, extension WidgetKit intégrée à l'app). Info.plist de l'extension : `Support/RecWidget-Info.plist`.
- Tailles : petit widget d'écran d'accueil, rond et ligne de l'écran verrouillé. Un toucher ouvre `studiobuddy://rec` : l'app passe sur Rec et lance l'enregistrement (comme le raccourci « Enregistrer une idée »).
- Signature : dans **Signing & Capabilities**, choisir la même équipe pour la cible `RecWidget` que pour l'app. Identifiant : `fr.benjaminmenard.studiobuddy.RecWidget`.
- **À chaque nouvelle version**, changer `MARKETING_VERSION` et `CURRENT_PROJECT_VERSION` dans les deux cibles (App et RecWidget) : Apple refuse un envoi où elles diffèrent.

