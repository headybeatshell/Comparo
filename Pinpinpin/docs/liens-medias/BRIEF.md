# Pinpin : liens vidéo et audio, et nouvelle Pinlist depuis le partage

Brief pour Claude Code. On reprend la feuille « Ajouter à Pinpin » (l'extension de partage) pour deux corrections, sans rien changer au reste de l'app.

1. **Les liens qui ne sont pas des lieux.** Aujourd'hui, une vidéo YouTube ou un titre Apple Music déclenche une recherche de lieu et tombe sur un résultat absurde, par exemple « Apple Music · Kothagudem ». Ces liens doivent afficher leur origine avec une illustration, sans plan.
2. **Créer une Pinlist sans quitter la feuille.**

Les écrans sont dans `maquettes/` et font foi pour la composition et les textes. `maquettes/reference.html` est le prototype complet, sur un écran de 390 × 844. `19-import.png` montre le cas d'un lieu, qui ne change pas.

## Avant de commencer

1. Crée une branche `import-medias`.
2. Réutilise les composants existants de la feuille : carte blanche, pastilles de Pinlist, gros bouton « Épingler », champ arrondi, pastilles de couleur de « Nouvelle Pinlist ». Aucune couleur ni aucun style nouveau.
3. Dis-moi en quelques lignes comment tu détectes le type de lien, puis attends mon accord.

## 1. Reconnaître le type de lien, avant toute recherche de lieu

Classe le lien **avant** de chercher une adresse. Si c'est une vidéo ou un titre audio, on ne cherche pas de lieu du tout.

| Type | Domaines (liste à compléter) | Origine affichée | Illustration | Fond |
|---|---|---|---|---|
| Vidéo | youtube.com, youtu.be, vimeo.com, dailymotion.com | YouTube, Vimeo, Dailymotion | `play` (bouton play jaune) | Lilas `#D9B8F3` |
| Audio | music.apple.com, open.spotify.com, deezer.com, soundcloud.com, podcasts.apple.com | Apple Music, Spotify, Deezer, SoundCloud, Podcasts | `cd` (boîtier et disque) | Orange `#EE5E37` |
| Lieu | tout le reste (Instagram, TikTok, Google Maps, sites…) | inchangé | inchangé | inchangé |

- Le nom de l'origine vient du domaine, pas du contenu de la page.
- Le titre (de la vidéo ou du morceau, avec l'artiste) vient des métadonnées du lien (og:title), comme aujourd'hui.
- Un TikTok ou un Reel Instagram reste traité comme un lieu possible : ces posts mentionnent souvent un endroit. Seuls les domaines du tableau sautent la recherche.

## 2. La feuille pour une vidéo ou un titre

Écrans : `27-import-video.png`, `28-import-audio.png`

- **Ligne de source**, en haut : la miniature du lien, puis « Une vidéo YouTube » ou « Un titre Apple Music », et dessous « Le lien et l'image restent sur le pin ».
- **Carte blanche**, à la place du plan et de l'adresse :
  - un bandeau de 104 pt de haut, coins de 20 pt, avec l'illustration `play-bandeau` ou `cd-bandeau` en remplissage ;
  - « Vidéo · pas de lieu » ou « Titre · pas de lieu » en 13 pt semi-gras gris `#5D6068` ;
  - l'origine en grand, 22 pt medium : « YouTube », « Apple Music » ;
  - le titre sur une ligne, 14 pt gris, coupé avec des points de suspension.
- **Pinlist :** aucune suggestion automatique (il n'y a pas de type de lieu). L'indication devient « · à toi de choisir ». Sans choix, le pin va dans « À trier », et l'indication le dit : « · sans choix, il ira dans « À trier » ».
- **L'image du pin** reste l'image d'illustration du lien (la miniature YouTube, la pochette), comme aujourd'hui. Les illustrations play et CD ne servent que dans la feuille ; elles servent aussi d'image de repli si le lien n'a pas d'image.

## 3. Le pin créé

- **Pas de lieu :** le pin n'a pas de coordonnées. Il n'apparaît ni sur la carte ni dans « Près de moi », et il n'a pas de rappel de proximité.
- **Sur le board :** la carte du pin affiche l'origine (« YouTube ») là où s'affiche d'habitude la distance.
- **Sur la fiche :** la ligne de distance devient « YouTube · pas de lieu ». Le bouton d'itinéraire est remplacé par « Ouvrir le lien ». Ajoute un bouton « Ajouter un lieu » qui ouvre la recherche d'adresse existante, au cas où la vidéo parle d'un endroit.
- **Confirmation :** la pastille affiche le titre, et le texte devient « Il t'attend sur ton board, avec le lien ».

## 4. Nouvelle Pinlist depuis la feuille

Écran : `29-import-nouvelle-liste.png`

- **Bouton « Nouvelle »** en **première** position de la rangée des Pinlists : un rond de 50 pt en pointillés gris `#8E919B` avec un « + ». Il est visible sans faire défiler, pour tous les types de liens.
- **Au toucher,** la carte blanche affiche le formulaire « Nouvelle Pinlist » : le champ « Nom de la Pinlist », les six couleurs de la palette, puis « Annuler » et « Créer et choisir ».
- **« Créer et choisir »** crée la liste avec l'illustration par défaut (l'oiseau), la place en tête de la rangée, la sélectionne et revient à la carte du lien. Le bouton reste inactif tant que le nom est vide.
- **Données :** l'extension écrit dans le même stockage partagé (App Group) que l'app, pour que la liste existe dès qu'on rouvre Pinpin. Pour une Pinlist à plusieurs, on la crée privée ; l'invitation se fait dans l'app.

## Fichiers fournis

- `illustrations/play@2x.png`, `illustrations/cd@2x.png` : versions carrées (520 pt) pour l'image de repli et la planche d'illustrations.
- `illustrations/play-bandeau@2x.png`, `illustrations/cd-bandeau@2x.png` : bandeaux de 330 × 104 pt pour la carte de la feuille.
- Ajoute-les au catalogue d'assets partagé entre l'app et l'extension.

## À vérifier avant de finir

- Un lien YouTube, un lien youtu.be, un titre Apple Music, un titre Spotify : jamais de recherche de lieu, jamais de plan.
- Un post Instagram avec une adresse : la feuille est la même qu'avant.
- Créer une Pinlist depuis la feuille, épingler, puis ouvrir l'app : la liste et le pin y sont.
- Un pin vidéo n'apparaît ni sur la carte ni dans « Près de moi ».
