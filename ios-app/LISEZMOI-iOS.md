# Audio Companion pour iPhone et iPad

Ce dossier contient l'application iOS d'Audio Companion. C'est le même outil que le site (Comparo, Notes, Ghost), emballé avec [Capacitor](https://capacitorjs.com) dans une vraie application, avec quelques ajouts natifs :

- **Le son passe même en mode silencieux** (interrupteur sur le côté de l'iPhone).
- **Les projets Notes et leurs bounces sont gardés dans l'app.** Plus besoin de réassocier les fichiers audio : ils sont copiés dans l'app et visibles dans **Fichiers › Sur mon iPhone › Audio Companion**.
- **« Ouvrir dans Audio Companion »** depuis Fichiers, AirDrop, Mail… :
  - dans Notes, avec un projet ouvert, le fichier devient une nouvelle version ;
  - sinon, il est chargé dans Comparo (en A, puis en B).
- Icône et écran de lancement aux couleurs de l'outil.

## Ce qu'il vous faut

- **Un Mac** avec **Xcode** (gratuit sur le Mac App Store, version 16 ou plus récente).
- **Node.js** 22 ou plus récent : https://nodejs.org
- **Un compte Apple Developer** (99 $ par an) pour TestFlight et l'App Store : https://developer.apple.com/programs/
  Sans compte payant, vous pouvez quand même installer l'app sur votre propre iPhone avec votre identifiant Apple, mais elle expire au bout de 7 jours.

## 1. Préparer le projet (une seule fois)

Dans le Terminal du Mac :

```
git clone -b claude/audio-ab-comparison-tool-4ksj1l https://github.com/headybeatshell/Comparo.git
cd Comparo
python3 tools/build-site.py
cd ios-app
npm install
npm run sync
npm run open
```

- `npm run sync` copie le site (`../site`) dans l'app et met à jour le projet Xcode.
- `npm run open` ouvre le projet dans Xcode.

Au premier lancement, Xcode télécharge les modules Capacitor (Swift Package Manager). Ça prend une minute.

## 2. Tester sur votre iPhone

1. Branchez l'iPhone au Mac et acceptez « Faire confiance à cet ordinateur ».
2. Sur l'iPhone : **Réglages › Confidentialité et sécurité › Mode développeur** → activer (l'iPhone redémarre).
3. Dans Xcode, cliquez sur **App** dans la colonne de gauche, puis l'onglet **Signing & Capabilities** :
   - cochez **Automatically manage signing** ;
   - dans **Team**, choisissez votre compte (ajoutez-le avec **Add an Account…** si besoin) ;
   - si Xcode signale que l'identifiant `app.audiocompanion.ios` est déjà pris, remplacez-le par un identifiant à vous, par exemple `fr.votrenom.audiocompanion` (et mettez le même dans `capacitor.config.json`).
4. En haut de la fenêtre, choisissez votre iPhone comme destination, puis cliquez sur ▶ (Run).

À vérifier sur l'iPhone :
- interrupteur silencieux activé, le son de Comparo passe quand même ;
- un projet Notes avec un bounce est toujours là, avec son audio, après avoir quitté et relancé l'app ;
- dans l'app Fichiers, un `.wav` › Partager › Audio Companion l'ouvre dans l'outil.

## 3. Envoyer sur TestFlight puis l'App Store

1. Sur https://appstoreconnect.apple.com : **Apps › +  › Nouvelle app**.
   - Plateforme iOS, nom « Audio Companion » (ou un autre s'il est pris), langue principale Français.
   - Identifiant de lot : le même que dans Xcode.
2. Dans Xcode, choisissez la destination **Any iOS Device (arm64)**, puis **Product › Archive**.
3. Dans la fenêtre Organizer qui s'ouvre : **Distribute App › App Store Connect › Upload**.
4. Après 10 à 30 minutes de traitement, la version apparaît dans **TestFlight**. Ajoutez-vous comme testeur et installez l'app TestFlight sur l'iPhone.
5. Quand tout va bien, remplissez la fiche dans App Store Connect puis **Soumettre pour vérification**.

### La fiche App Store

- **Captures d'écran** : iPhone 6,9 pouces (1320 × 2868) et, comme l'app tourne aussi sur iPad, iPad 13 pouces (2064 × 2752). Le simulateur Xcode (⌘S) les produit à la bonne taille.
- **Description, mots-clés, catégorie** : Musique (ou Utilitaires).
- **Confidentialité** : « Aucune donnée collectée ». L'app ne fait aucune requête réseau, tout reste sur l'appareil. Apple demande quand même l'adresse d'une politique de confidentialité : une page simple sur votre site qui le dit suffit.
- **Chiffrement** : déjà déclaré dans l'app (aucun chiffrement propre), la question n'est pas reposée.

### Le point d'attention : la règle 4.2

Apple refuse parfois les apps qui ne sont « qu'un site web ». Dans les notes pour l'équipe de vérification, mettez en avant ce qui est propre à l'app :

> Audio Companion fonctionne entièrement hors ligne. Il analyse l'audio sur l'appareil (mesure LUFS / true peak, détection de masquage entre deux stems), lit deux fichiers synchronisés à l'échantillon près, garde les projets et leurs fichiers audio dans l'app (visibles dans Fichiers), s'ouvre depuis « Ouvrir dans… » et lit le son même en mode silencieux.

## Mettre à jour l'app après une modification du site

```
cd Comparo
python3 tools/build-site.py
cd ios-app
npm run sync
```

Puis, dans Xcode, augmentez **Version** ou **Build** (onglet **General** de la cible App) et refaites **Product › Archive**.

## Organisation du dossier

| Chemin | Rôle |
|---|---|
| `capacitor.config.json` | Nom, identifiant et réglages de l'app |
| `scripts/copy-web.mjs` | Copie le site dans `www/` (sans le service worker, inutile dans l'app) |
| `ios/App/App/AppDelegate.swift` | Son en mode silencieux, réception des fichiers « Ouvrir dans… » |
| `ios/App/App/Info.plist` | Types de fichiers acceptés, partage via l'app Fichiers, barre d'état claire |
| `ios/App/App/Assets.xcassets` | Icône 1024 × 1024 et écran de lancement |

Les dossiers `node_modules/`, `www/` et `ios/App/App/public/` sont générés par `npm install` et `npm run sync` : ils ne sont pas dans le dépôt.
