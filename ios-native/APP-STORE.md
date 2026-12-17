# Publier Studio Buddy sur l'App Store

Guide pas à pas, avec les textes de la fiche prêts à copier-coller. Comptez une à deux heures de travail, plus l'attente de validation par Apple (inscription au programme développeur, puis examen de l'app).

## 1. S'inscrire au programme Apple Developer

1. Allez sur https://developer.apple.com/programs/enroll/ et connectez-vous avec votre identifiant Apple.
2. Choisissez **Individuel** si vous publiez en votre nom, ou **Organisation** si vous publiez au nom d'une société. Une organisation demande un numéro D-U-N-S, gratuit mais qui prend quelques jours à obtenir.
3. Payez les 99 $ par an. La validation prend en général de quelques heures à 48 heures. Vous recevez un e-mail quand c'est bon.

Le nom affiché comme vendeur sur l'App Store est votre nom (individuel) ou celui de la société (organisation).

## 2. Préparer le projet dans Xcode

1. Ouvrez `ios-native/AudioCompanion.xcodeproj`, cliquez sur **AudioCompanion** en haut à gauche, puis sur l'onglet **Signing & Capabilities**.
2. Dans **Team**, choisissez l'équipe de votre compte développeur payant (pas « Personal Team »).
3. **Bundle Identifier** : c'est l'identifiant technique de l'app. Il est invisible pour les utilisateurs, mais il ne peut plus changer une fois l'app publiée. L'actuel est `app.audiocompanion.ios`. Je conseille de le remplacer maintenant par un identifiant à vous, par exemple `fr.votrenom.studiobuddy`.
4. Onglet **General** : **Version** `1.0`, **Build** `1`. À chaque nouvel envoi, augmentez **Build** (2, 3…).

## 3. Créer l'app dans App Store Connect

1. Allez sur https://appstoreconnect.apple.com › **Apps** › **+** › **Nouvelle app**.
2. Remplissez :
   - **Plateformes** : iOS
   - **Nom** : Studio Buddy. Le nom doit être unique sur l'App Store. S'il est déjà pris, essayez « Studio Buddy – Mix A/B » ou « Studio Buddy Audio ». Le nom sous l'icône de l'iPhone restera « Studio Buddy ».
   - **Langue principale** : Français
   - **Identifiant de lot** : celui choisi à l'étape 2. Il n'apparaît dans la liste qu'une fois enregistré chez Apple. Pour l'enregistrer : https://developer.apple.com/account/resources/identifiers › **+** › **App IDs** › **App** › Description `Studio Buddy`, **Bundle ID** *Explicit* avec exactement l'identifiant saisi dans Xcode, aucune case à cocher › **Continue** › **Register**. Rechargez ensuite la page d'App Store Connect.
   - **SKU** : `studiobuddy-ios` (référence interne, libre).
   - **Accès utilisateur** : Accès complet.

## 4. Envoyer l'app

1. Dans Xcode, en haut de la fenêtre, choisissez la destination **Any iOS Device (arm64)**.
2. Menu **Product › Archive**. La compilation prend une à deux minutes.
3. La fenêtre **Organizer** s'ouvre : sélectionnez l'archive, **Distribute App** › **App Store Connect** › **Upload**, laissez les options par défaut et validez.
4. Après 10 à 30 minutes, la version apparaît dans App Store Connect, onglet **TestFlight**. Apple vous envoie un e-mail.

Le chiffrement est déjà déclaré dans l'app (aucun chiffrement propre) : la question ne sera pas posée.

## 5. Tester avec TestFlight (conseillé)

1. Dans l'onglet **TestFlight**, ajoutez-vous dans **Test interne**.
2. Installez l'app **TestFlight** sur votre iPhone, acceptez l'invitation et installez Studio Buddy.
3. C'est exactement la version qui sera publiée : vérifiez les trois outils une dernière fois.

## 6. Remplir la fiche App Store

Dans l'onglet **Distribution** (ou **App Store**), page de la version 1.0 (« iOS App 1.0 » dans la colonne de gauche). La catégorie, le classement par âge, la confidentialité et le prix sont sur d'autres pages, listées dans la colonne de gauche sous **Général** : voir plus bas.

**Build** : laissez vide tant qu'Apple n'a pas fini de traiter l'envoi (e-mail reçu, build visible dans TestFlight). Cliquez ensuite sur **Ajouter un build** et choisissez « 1.0 (1) ».

### Textes

**Sous-titre** (30 caractères max) :
```
A/B, notes et masquage audio
```

**Texte promotionnel** (170 caractères max, modifiable sans nouvel examen) :
```
Comparez deux mixes en A/B, mesurez le LUFS et le true peak, suivez vos versions et trouvez les fréquences qui se marchent dessus. Tout reste sur votre iPhone.
```

**Description** :
```
Studio Buddy réunit trois outils pour écouter, suivre et corriger vos mixes, directement sur votre iPhone ou votre iPad.

COMPARO — LA COMPARAISON A/B
• Chargez deux fichiers : ils démarrent ensemble, au même échantillon près.
• Basculez de A à B pendant la lecture, sans coupure ni décalage.
• Volume perçu (LUFS, ITU-R BS.1770) et true peak de chaque fichier.
• « Écouter sur » : simulez un haut-parleur de téléphone, des écouteurs bas de gamme, une voiture ou une enceinte Bluetooth.
• « Normalisation » : entendez vos morceaux au volume appliqué par Spotify, Apple Music ou YouTube, et voyez si un master trop compressé perd face à une référence.
• Lecture fidèle : sans option activée, le son n'est ni rééchantillonné ni traité.

NOTES — LE SUIVI DE VOS PROJETS
• Un projet par morceau, de l'idée au master.
• Vos bounces sont numérotés V1, V2, V3… et gardés dans l'app.
• Placez des notes sur la timeline pendant l'écoute : chaque note se cale à l'instant où vous commencez à écrire.
• Envoyez deux versions dans Comparo pour les comparer.

GHOST — LE DÉTECTEUR DE MASQUAGE
• Chargez deux stems (kick et basse, voix et guitare…).
• Ghost montre les fréquences où ils se marchent dessus, et à quels moments.
• Pour chaque zone : un conseil d'EQ ou de sidechain, et l'écoute isolée de la zone.

ET AUSSI
• Ouvrez vos fichiers depuis l'app Fichiers, AirDrop ou Mail avec « Ouvrir dans Studio Buddy ».
• Lecture en arrière-plan et en mode silencieux.
• WAV, AIFF, FLAC, MP3, AAC.
• Aucun compte, aucune publicité, aucune donnée collectée : tout reste sur votre appareil.
```

**Mots-clés** (100 caractères max, séparés par des virgules) :
```
mix,mastering,LUFS,true peak,comparaison,A/B,wav,bounce,stems,masquage,EQ,loudness,studio,producteur
```

**URL d'assistance** et **URL de la politique de confidentialité** :
```
https://headybeatshell.github.io/Comparo/legal/
```
Cette page est dans le dépôt (`legal/index.html`). Elle n'est en ligne que si GitHub Pages est activé sur le dépôt (Settings › Pages, branche `claude/audio-ab-comparison-tool-4ksj1l`, dossier `/ (root)`). Ouvrez le lien pour vérifier avant de l'indiquer à Apple. Vous pouvez aussi la mettre sur votre propre site.

**Copyright** : `2026 Votre nom` (ou le nom de votre société).

### Catégorie et classement (colonne de gauche › Général › Informations sur l'app)
- **Catégorie principale** : Musique. **Secondaire** : Utilitaires.
- **Classification par âge** : répondez « Non » à toutes les questions, ce qui donne 4+.

### Confidentialité de l'app (colonne de gauche › Général)
**Confidentialité de l'app** › **Commencer** › « Collectez-vous des données à partir de cette app ? » › **Non, nous ne collectons pas de données**. La fiche affichera « Aucune donnée collectée ».

### Prix (colonne de gauche › Général)
**Tarifs et disponibilité** : gratuit ou payant, et les pays de distribution. C'est votre choix.

### Captures d'écran
Apple exige des captures pour iPhone et, comme l'app fonctionne sur iPad, pour iPad :

| Appareil | Taille | Simulateur Xcode conseillé |
|---|---|---|
| iPhone 6,9 pouces | 1320 × 2868 | iPhone 16 Pro Max (ou plus récent) |
| iPad 13 pouces | 2064 × 2752 | iPad Pro 13 pouces |

1. Dans Xcode, choisissez le simulateur en haut de la fenêtre, puis ▶.
2. Glissez quelques fichiers audio dans la fenêtre du simulateur : ils arrivent dans l'app Fichiers du simulateur.
3. Mettez l'app dans un bel état (deux fichiers chargés dans Comparo, un projet Notes avec des notes, une analyse Ghost), puis **⌘S** pour enregistrer une capture sur le bureau.
4. Trois à cinq captures par appareil suffisent, par exemple une par outil, plus l'écran d'aide.

Si vous préférez ne pas faire les captures iPad, je peux limiter l'app à l'iPhone : dites-le-moi avant l'envoi.

### Informations pour l'examen
- **Coordonnées** : votre nom, téléphone et e-mail (seulement visibles par Apple).
- **Connexion requise** : non.
- **Notes** :
```
Studio Buddy fonctionne entièrement hors ligne et sans compte. Pour tester : touchez « Piste A » puis « Piste B » dans Comparo et choisissez deux fichiers audio, puis appuyez sur Lecture et basculez avec les boutons A et B. L'onglet Notes suit des projets et leurs versions ; l'onglet Ghost analyse deux stems. L'audio est lu et analysé sur l'appareil (AVAudioEngine, Accelerate) ; la lecture en arrière-plan sert à continuer l'écoute écran verrouillé. Le bouton « ? » en haut à droite explique chaque outil.
```
Si possible, joignez deux courts fichiers WAV de démonstration (pièce jointe dans la même section), pour que l'examinateur n'ait pas à en chercher.

## 7. Soumettre

1. En haut de la page de la version : **Ajouter pour examen** puis **Soumettre pour examen**.
2. Choisissez la sortie : automatique dès validation, ou manuelle.
3. L'examen prend en général de 24 à 48 heures. Si Apple demande une modification, le message arrive dans App Store Connect : envoyez-le-moi et je vous aide à corriger.
