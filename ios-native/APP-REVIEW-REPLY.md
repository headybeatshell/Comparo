# Réponse à Apple : Guideline 2.1 (Information Needed)

Apple demande deux choses :
1. **Une vidéo de l'écran**, filmée sur un iPhone, qui commence par le lancement de l'app.
2. **Des réponses écrites** aux points 2 à 7.

Ces réponses vont à deux endroits :
- dans la **réponse au message** dans App Store Connect ;
- dans le champ **Notes** de la section « Informations pour l'examen » de la version.

Le texte ci-dessous est en anglais, la langue des examinateurs. Il décrit la **version 1.0** envoyée (Comparo, Notes, Ghost), sans Rec ni Chop.

## 1. Filmer l'écran (2 à 3 minutes)

Préparez d'abord l'iPhone :
- **Fichiers de démonstration :** dans Safari, ouvrez le lien des fichiers de démonstration (voir le texte ci-dessous). Touchez **Télécharger**, puis ouvrez le ZIP dans **Fichiers › Téléchargements** pour le décompresser.
- **Centre de contrôle :** ajoutez l'enregistrement de l'écran (Réglages › Centre de contrôle) si ce n'est pas déjà fait.
- **Écran d'accueil :** fermez Studio Buddy, puis revenez à l'écran d'accueil.

Puis filmez, sans couper :
1. Centre de contrôle › **Enregistrement de l'écran**. Le son de l'app est enregistré avec l'image.
2. Sur l'écran d'accueil, touchez l'icône **Studio Buddy**. La vidéo doit commencer par là.
3. **Comparo :** touchez « Piste A » et choisissez `mix-a.wav`, puis « Piste B » et `mix-b-master.wav`. Montrez les valeurs LUFS et true peak, touchez **Lecture**, basculez plusieurs fois avec **A** et **B**. Touchez ensuite une option de « Écouter sur » (Haut-parleur de téléphone), puis une de « Normalisation » (Spotify).
4. **Notes :** touchez **+ Nouveau projet**, nommez-le, touchez **+ Ajouter un bounce** et choisissez `mix-a.wav`. Lancez la lecture, écrivez une note, puis touchez **Mettre en B**.
5. **Ghost :** chargez `stem-kick.wav` en Stem A et `stem-bass.wav` en Stem B. Attendez l'analyse, faites défiler les résultats, puis touchez **Écouter** sur une zone.
6. Touchez le **?** en haut à droite pour montrer l'aide, puis fermez-la.
7. Arrêtez l'enregistrement (bouton rouge en haut de l'écran). La vidéo est dans Photos.

Dans App Store Connect, répondez au message d'Apple : collez le texte ci-dessous et **joignez la vidéo**. Collez aussi le même texte dans le champ **Notes** de la fiche de la version : onglet **Distribution**, version **1.0** dans la colonne de gauche, puis tout en bas de la page, section « Informations relatives à la vérification de l'app » (en anglais « App Review Information »). Cliquez sur **Enregistrer**. Si le champ est grisé pendant l'examen, ce n'est pas bloquant : la réponse au message suffit, et vous ajouterez la note au prochain envoi.

## 2. Texte à coller (en anglais)

```
Hello,

Thank you for the review. Please find the screen recording attached (recorded on a physical iPhone running the latest iOS, starting from launching the app). Answers to each point:

1. Screen recording: attached. The app has no account, no login, no user-generated content shared with others, and no paid content.

2. Purpose and audience: Studio Buddy is a set of three listening tools for musicians, music producers and mixing/mastering engineers. It helps them check and improve their mixes on their iPhone or iPad:
- Comparo plays two audio files in perfect sync and lets the user switch between them (A/B comparison) during playback, shows their loudness (LUFS, ITU-R BS.1770) and true peak, simulates other playback systems (phone speaker, cheap earbuds, car, Bluetooth speaker) and previews the volume streaming services apply (Spotify, Apple Music, YouTube).
- Notes keeps track of unfinished projects: each project has its versions (bounces) and time-stamped notes placed on the waveform.
- Ghost analyses two stems (for example kick and bass) and shows the frequency ranges where they mask each other, with EQ or sidechain advice.

3. How to use it: no login or setup is needed. The interface is in French. Sample files: https://raw.githubusercontent.com/headybeatshell/Comparo/claude/audio-ab-comparison-tool-4ksj1l/demo/studio-buddy-demo.zip (open in Safari, download, and the files appear in Files > Downloads after tapping the ZIP).
- Comparo: tap "Piste A" and choose mix-a.wav, tap "Piste B" and choose mix-b-master.wav, then tap "Lecture" (Play) and switch with the A and B buttons. "Écouter sur" (Listen on) and "Normalisation" are below.
- Notes: tap "Notes", then "+ Nouveau projet" (New project), then "+ Ajouter un bounce" (Add a bounce) and pick a file. Play it and type a note: it is placed at the current time.
- Ghost: tap "Ghost", choose stem-kick.wav as Stem A and stem-bass.wav as Stem B. The analysis runs on the device in a few seconds.
- The "?" button at the top right explains each tool.

4. External services: none. All audio playback and analysis run on the device with Apple frameworks (AVFoundation, Accelerate). The app makes no network connection, has no analytics, no advertising, no AI service, no third-party SDK.

5. Regional differences: none. The app works the same in every region.

6. Regulated industry or third-party material: not applicable. The app only plays and analyses audio files the user chooses.

7. In-App Purchase: none. There is no in-app purchase or subscription: every feature is available to every user.

Thank you.
```

## 3. Si Apple refuse encore

Envoyez-moi le nouveau message : je vous aiderai à répondre ou à corriger l'app.
