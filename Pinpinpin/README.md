# Pinpin

Une app iPhone pour **épingler un lieu en un geste**, directement depuis l'écran verrouillé.

1. Touche le bouton **Pin** sur l'écran verrouillé.
2. L'app s'ouvre sur « Nouveau pin » : ta position est déjà en cours de récupération, la dernière catégorie utilisée est présélectionnée.
3. Choisis (ou crée) une catégorie → **Épingler**. C'est tout.

Tes pins sont ensuite visibles **sur la carte** (filtrables par catégorie) ou **en liste** (par catégorie, récents, recherche), et tu peux **partager un pin ou une catégorie entière** avec tes amis.

## Fonctionnalités

| | |
|---|---|
| **Widget écran verrouillé** | Bouton rond (`accessoryCircular`), rectangulaire ou en ligne, plus un petit widget d'écran d'accueil. Un toucher ouvre `pinpinpin://new`. |
| **Contrôle iOS 18** | Bouton « Nouveau pin » à placer à la place de la lampe torche / de l'appareil photo en bas de l'écran verrouillé, dans le Centre de contrôle ou sur le **bouton Action**. |
| **Siri & Raccourcis** | « Épingler avec Pinpin ». |
| **Nouveau pin** | Position GPS précise (s'arrête dès ±20 m ou après 10 s), adresse automatique, nom optionnel, catégories en grille, création de catégorie à la volée. |
| **Carte** | Tous les pins, couleur et icône de leur catégorie, filtre par catégorie, gros bouton pin flottant. |
| **Liste** | Catégories avec compteurs, pins récents, recherche (nom, note, adresse, catégorie), suppression par balayage. |
| **Tags** | Tags libres sur chaque pin (à la création ou sur la fiche), suggestions des tags déjà utilisés, recherche par `#tag`, inclus dans le partage. |
| **Détail d'un pin** | Modifier nom / note / catégorie, ouvrir dans Plans, partager, supprimer. |
| **Catégories** | Nom, 12 couleurs, 30 icônes ; modification et suppression (en gardant ou non les pins). |
| **Partage** | *Avec un ami Pinpin* : fichier `.pinpinpin` (AirDrop, Messages…) qui, ouvert, ajoute les pins et la catégorie chez lui, sans doublons. *Avec n'importe qui* : liens Apple Plans en texte. |

## Identité

- Nom affiché : **Pinpin** (le projet Xcode, les dossiers, le schéma d'URL `pinpinpin://` et l'extension `.pinpinpin` gardent l'ancien nom pour ne rien casser).
- Couleur principale : jaune `#FFDE00` (texte et icônes posés dessus en `#292B2D`).
- Secondaires : `#EFF0F6` (fond), `#292B2D` (texte), `#D9B8F3`, `#4558C8`, `#DFF37D`, `#EE5E37`, `#00983A`.
- Tous les tokens sont dans `Pinpinpin/Design/Theme.swift` ; le picto (rond + pointe) est dans `Shared/BrandPin.swift`.

## Lancer le projet

Prérequis : un Mac avec **Xcode 16+**, un iPhone sous **iOS 18+**.

```bash
brew install xcodegen
cd Pinpinpin
xcodegen            # génère Pinpinpin.xcodeproj à partir de project.yml
open Pinpinpin.xcodeproj
```

Dans Xcode :
1. Cible **Pinpinpin** et **PinpinpinWidget** → *Signing & Capabilities* → choisis ton équipe (un compte Apple gratuit suffit pour tester sur ton iPhone).
2. Si besoin, remplace `com.example` par ton propre préfixe dans `project.yml` (bundle IDs et type de fichier), puis relance `xcodegen`.
3. Lance sur ton iPhone.

### Ajouter le bouton sur l'écran verrouillé
- **Widget** : appui long sur l'écran verrouillé → *Personnaliser* → *Écran verrouillé* → zone des widgets → **Pinpin › Pin rapide**.
- **Contrôle** (en bas, à la place de la lampe torche) : *Personnaliser* → touche le `–` sur la lampe torche → `+` → **Nouveau pin**.
- **Bouton Action** : *Réglages › Bouton Action › Commandes* → **Nouveau pin**.

## Architecture

```
Pinpinpin/
├── project.yml                  # projet XcodeGen (app + extension widget)
├── Shared/                      # compilé dans l'app ET le widget
│   └── NewPinIntent.swift       # AppIntent « Nouveau pin », lien pinpinpin://new
├── Pinpinpin/
│   ├── Design/                  # charte : tokens (Theme.swift), composants communs, données d'aperçu
│   ├── App/                     # point d'entrée, onglets, liens profonds, import
│   ├── Models/                  # SwiftData : Pin, PinCategory (+ palette, catégories par défaut)
│   ├── Services/                # LocationService (GPS + adresse), Sharing (export/import .pinpinpin)
│   ├── Intents/                 # Raccourcis Siri / bouton Action
│   └── Views/                   # Nouveau pin, carte, liste, catégorie, détail, éditeur
└── PinpinpinWidget/             # widget écran verrouillé + contrôle iOS 18
```

SwiftUI, SwiftData, MapKit, CoreLocation, WidgetKit, AppIntents. Aucune dépendance externe, aucun serveur.

## Pistes pour la suite

- **Catégories partagées en direct** (les amis ajoutent des pins dans la même liste) : synchronisation iCloud avec CloudKit + `CKShare`. Les modèles sont déjà compatibles CloudKit (valeurs par défaut partout, relation optionnelle). Il faut un compte Apple Developer payant.
- **Sauvegarde iCloud** des pins entre ses propres appareils (`ModelConfiguration(cloudKitDatabase: .automatic)`).
- **Photo** attachée à un pin, **itinéraire** vers un pin, tri par distance.
- **App Group** pour afficher dans le widget le dernier pin ou le nombre de pins.
